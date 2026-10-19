import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'local_db.dart';

enum OutboxStatus { pending, sending, synced, rejected }

extension OutboxStatusDb on OutboxStatus {
  String get db => switch (this) {
        OutboxStatus.pending => 'PENDING',
        OutboxStatus.sending => 'SENDING',
        OutboxStatus.synced => 'SYNCED',
        OutboxStatus.rejected => 'REJECTED',
      };

  static OutboxStatus parse(String s) => switch (s) {
        'SENDING' => OutboxStatus.sending,
        'SYNCED' => OutboxStatus.synced,
        'REJECTED' => OutboxStatus.rejected,
        _ => OutboxStatus.pending,
      };
}

/// Kinds of queueable records (CLIENT_CONTRACTS.md §3.6 "Queueable offline").
class OutboxKind {
  OutboxKind._();
  static const evidence = 'EVIDENCE_UPLOAD';
  static const measurement = 'WEIGHT_MEASUREMENT';
  static String custody(String type) => 'CUSTODY_$type';
  static String trip(String type) => 'TRIP_$type';
}

/// One queued command. [idempotencyKey] is fixed at creation and never
/// changes across retries.
class OutboxItem {
  OutboxItem({
    required this.id,
    required this.seq,
    required this.idempotencyKey,
    required this.method,
    required this.path,
    this.body,
    this.dependsOn = const [],
    this.shipmentId,
    this.tripId,
    required this.kind,
    required this.createdAtDevice,
    this.status = OutboxStatus.pending,
    this.attempts = 0,
    this.lastErrorCode,
    this.lastErrorMessage,
    this.syncedAt,
    this.nextAttemptAt,
    this.serverRef,
    this.filePath,
    this.confirmedOld = false,
    this.dismissed = false,
    this.title,
    this.dcn,
  });

  final String id;
  final int seq;
  final String idempotencyKey;
  final String method;
  final String path;
  Map<String, dynamic>? body;
  /// `depends_on`: queue ids this record waits for (JSON array in SQLite).
  final List<String> dependsOn;
  final String? shipmentId;
  final String? tripId;
  final String kind;
  final DateTime createdAtDevice;
  OutboxStatus status;
  int attempts;
  String? lastErrorCode;
  String? lastErrorMessage;
  DateTime? syncedAt;
  DateTime? nextAttemptAt;

  /// Id returned by the server for this record (e.g. evidenceId) — patched
  /// into dependants.
  String? serverRef;

  /// Persisted photo for evidence uploads (app documents dir).
  final String? filePath;
  bool confirmedOld;
  bool dismissed;
  final String? title;
  final String? dcn;

  bool get isOpen => status == OutboxStatus.pending || status == OutboxStatus.sending;
  bool get isMultipart => filePath != null;

  /// Custody / trip event type (`LOADED`, `DEPARTED`, …) or null.
  String? get eventType {
    if (kind.startsWith('CUSTODY_')) return kind.substring(8);
    if (kind.startsWith('TRIP_')) return kind.substring(5);
    return null;
  }

  Map<String, Object?> toRow() => {
        'id': id,
        'seq': seq,
        'idempotency_key': idempotencyKey,
        'method': method,
        'path': path,
        'body_json': body == null ? null : jsonEncode(body),
        'depends_on': dependsOn.isEmpty ? null : jsonEncode(dependsOn),
        'shipment_id': shipmentId,
        'trip_id': tripId,
        'kind': kind,
        'created_at_device': createdAtDevice.toUtc().toIso8601String(),
        'status': status.db,
        'attempts': attempts,
        'last_error_code': lastErrorCode,
        'last_error_message': lastErrorMessage,
        'synced_at': syncedAt?.toUtc().toIso8601String(),
        'next_attempt_at': nextAttemptAt?.toUtc().toIso8601String(),
        'server_ref': serverRef,
        'file_path': filePath,
        'confirmed_old': confirmedOld ? 1 : 0,
        'dismissed': dismissed ? 1 : 0,
        'title': title,
        'dcn': dcn,
      };

  static List<String> _deps(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final v = jsonDecode(raw);
      if (v is List) return v.map((e) => '$e').toList();
    } catch (_) {/* legacy single id */}
    return [raw];
  }

  static OutboxItem fromRow(Map<String, Object?> r) {
    DateTime? dt(Object? v) => v == null ? null : DateTime.parse(v as String);
    final body = r['body_json'] as String?;
    return OutboxItem(
      id: r['id'] as String,
      seq: r['seq'] as int,
      idempotencyKey: r['idempotency_key'] as String,
      method: r['method'] as String,
      path: r['path'] as String,
      body: body == null ? null : (jsonDecode(body) as Map).cast<String, dynamic>(),
      dependsOn: _deps(r['depends_on'] as String?),
      shipmentId: r['shipment_id'] as String?,
      tripId: r['trip_id'] as String?,
      kind: r['kind'] as String,
      createdAtDevice: DateTime.parse(r['created_at_device'] as String),
      status: OutboxStatusDb.parse(r['status'] as String),
      attempts: (r['attempts'] as int?) ?? 0,
      lastErrorCode: r['last_error_code'] as String?,
      lastErrorMessage: r['last_error_message'] as String?,
      syncedAt: dt(r['synced_at']),
      nextAttemptAt: dt(r['next_attempt_at']),
      serverRef: r['server_ref'] as String?,
      filePath: r['file_path'] as String?,
      confirmedOld: (r['confirmed_old'] as int?) == 1,
      dismissed: (r['dismissed'] as int?) == 1,
      title: r['title'] as String?,
      dcn: r['dcn'] as String?,
    );
  }
}

/// Description of a record to queue (built by `DriverCommands`).
class OutboxDraft {
  OutboxDraft({
    required this.method,
    required this.path,
    required this.kind,
    this.body,
    this.shipmentId,
    this.tripId,
    this.filePath,
    this.title,
    this.dcn,
    this.idempotencyKey,
  });

  final String method;
  final String path;
  final String kind;
  final Map<String, dynamic>? body;
  final String? shipmentId;
  final String? tripId;
  final String? filePath;
  final String? title;
  final String? dcn;

  /// Key created with the user action; generated here when null.
  final String? idempotencyKey;
}

/// The `outbox` table: ONE global FIFO per device ordered by [OutboxItem.seq].
class OutboxStore {
  OutboxStore(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalDb _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  Database get _d => _db.db;

  Future<OutboxItem> enqueue(OutboxDraft d, {List<String> dependsOn = const []}) async {
    return _d.transaction((txn) async {
      final r = await txn.rawQuery('SELECT COALESCE(MAX(seq), 0) AS m FROM outbox');
      final seq = ((r.first['m'] as int?) ?? 0) + 1;
      final item = OutboxItem(
        id: _uuid.v4(),
        seq: seq,
        idempotencyKey: d.idempotencyKey ?? _uuid.v4(),
        method: d.method,
        path: d.path,
        body: d.body,
        dependsOn: dependsOn,
        shipmentId: d.shipmentId,
        tripId: d.tripId,
        kind: d.kind,
        createdAtDevice: _clock(),
        filePath: d.filePath,
        title: d.title,
        dcn: d.dcn,
      );
      await txn.insert('outbox', item.toRow());
      return item;
    });
  }

  Future<void> update(OutboxItem item) =>
      _d.update('outbox', item.toRow(), where: 'id = ?', whereArgs: [item.id]);

  Future<OutboxItem?> byId(String id) async {
    final rows = await _d.query('outbox', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : OutboxItem.fromRow(rows.first);
  }

  /// PENDING/SENDING items in global FIFO order. `seq` is the insertion
  /// order, i.e. `created_at_device` order — but immune to the device clock
  /// being changed, which could otherwise put a DEPARTED before the LOADED
  /// records it depends on and stall the queue.
  Future<List<OutboxItem>> open() async {
    final rows = await _d.query('outbox',
        where: "status IN ('PENDING','SENDING')", orderBy: 'seq ASC');
    return rows.map(OutboxItem.fromRow).toList();
  }

  /// Everything the driver may still look at (D12), FIFO order.
  Future<List<OutboxItem>> visible() async {
    final rows =
        await _d.query('outbox', where: 'dismissed = 0', orderBy: 'seq ASC');
    return rows.map(OutboxItem.fromRow).toList();
  }

  /// Crash recovery: an item left SENDING is re-sent with the same key.
  Future<void> resetSending() =>
      _d.update('outbox', {'status': 'PENDING'}, where: "status = 'SENDING'");

  Future<void> dismiss(String id) =>
      _d.update('outbox', {'dismissed': 1}, where: "id = ? AND status IN ('SYNCED','REJECTED')",
          whereArgs: [id]);

  /// Removes synced items older than [age]; returns their photo paths.
  Future<List<String>> purgeSynced(Duration age) async {
    final cutoff = _clock().subtract(age).toUtc().toIso8601String();
    final rows = await _d.query('outbox',
        where: "status = 'SYNCED' AND synced_at < ?", whereArgs: [cutoff]);
    final ids = rows.map((r) => r['id'] as String).toList();
    // Keep rows that an open item still depends on.
    final open = await this.open();
    final needed = open.expand((o) => o.dependsOn).toSet();
    final purge = ids.where((id) => !needed.contains(id)).toList();
    final files = <String>[];
    for (final r in rows) {
      if (purge.contains(r['id']) && r['file_path'] != null) files.add(r['file_path'] as String);
    }
    for (final id in purge) {
      await _d.delete('outbox', where: 'id = ?', whereArgs: [id]);
    }
    return files;
  }

  Future<void> clear() => _d.delete('outbox');
}
