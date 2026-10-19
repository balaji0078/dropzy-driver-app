import 'dart:convert';

import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../models.dart';
import 'local_db.dart';

/// A server snapshot as stored in SQLite.
class CachedSnapshot {
  CachedSnapshot({required this.json, required this.serverTime, required this.fetchedAt});

  final Map<String, dynamic> json;

  /// `serverTime` of the response — the "Last synced" reference.
  final DateTime serverTime;

  /// Device time when the response arrived.
  final DateTime fetchedAt;

  /// Conservative age: the larger of the two clocks' views, so a device
  /// clock running behind can never make a stale "Paid" look fresh.
  Duration age(DateTime now) {
    final a = now.difference(serverTime);
    final b = now.difference(fetchedAt);
    final m = a > b ? a : b;
    return m.isNegative ? Duration.zero : m;
  }

  bool expired(DateTime now) => age(now) > CacheStore.ttl;
}

/// `manifest_cache` / `shipment_cache` (CLIENT_CONTRACTS.md §3.6), TTL 12 h.
class CacheStore {
  CacheStore(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalDb _db;
  final DateTime Function() _clock;

  static const Duration ttl = Duration(hours: 12);

  DateTime get now => _clock();

  Future<void> putManifest(String tripId, Map<String, dynamic> json, DateTime? serverTime) async {
    final now = _clock();
    await _db.db.insert(
      'manifest_cache',
      {
        'trip_id': tripId,
        'json': jsonEncode(json),
        'server_time': (serverTime ?? now).toUtc().toIso8601String(),
        'fetched_at': now.toUtc().toIso8601String(),
      },
      conflictAlgorithm: _replace,
    );
  }

  Future<CachedSnapshot?> manifest(String tripId) async {
    final rows = await _db.db.query('manifest_cache', where: 'trip_id = ?', whereArgs: [tripId]);
    return rows.isEmpty ? null : _snap(rows.first);
  }

  Future<List<CachedSnapshot>> allManifests() async {
    final rows = await _db.db.query('manifest_cache');
    return rows.map(_snap).toList();
  }

  Future<void> putShipment(Map<String, dynamic> json) async {
    final view = ShipmentView.fromJson(json);
    if (view.id.isEmpty) return;
    final now = _clock();
    await _db.db.insert(
      'shipment_cache',
      {
        'shipment_id': view.id,
        'json': jsonEncode(json),
        'server_time': (view.serverTime ?? now).toUtc().toIso8601String(),
        'fetched_at': now.toUtc().toIso8601String(),
        'dcn': view.dcn,
        'trip_id': view.tripId,
      },
      conflictAlgorithm: _replace,
    );
  }

  Future<CachedSnapshot?> shipment(String shipmentId) async {
    final rows =
        await _db.db.query('shipment_cache', where: 'shipment_id = ?', whereArgs: [shipmentId]);
    return rows.isEmpty ? null : _snap(rows.first);
  }

  /// Best cached view of a shipment: the newer of its own cached detail and
  /// its row in any cached manifest (projected into the ShipmentView shape;
  /// server values only). Expired (> 12 h) snapshots are ignored.
  Future<CachedSnapshot?> bestShipment(String shipmentId) async {
    final now = _clock();
    CachedSnapshot? best;
    final own = await shipment(shipmentId);
    if (own != null && !own.expired(now)) best = own;
    for (final m in await allManifests()) {
      if (m.expired(now)) continue;
      final items = m.json['items'];
      if (items is! List) continue;
      for (final it in items) {
        if (it is Map && '${it['shipmentId']}' == shipmentId) {
          final snap = CachedSnapshot(
            json: projectManifestItem(it.cast<String, dynamic>(), m.json),
            serverTime: m.serverTime,
            fetchedAt: m.fetchedAt,
          );
          if (best == null || snap.serverTime.isAfter(best.serverTime)) best = snap;
        }
      }
    }
    return best;
  }

  /// Offline D4: match a typed DCN against cached manifests and details.
  Future<String?> shipmentIdForDcn(String dcn) async {
    final now = _clock();
    final key = dcn.trim().toUpperCase();
    for (final m in await allManifests()) {
      if (m.expired(now)) continue;
      final items = m.json['items'];
      if (items is! List) continue;
      for (final it in items) {
        if (it is Map && '${it['dcn']}'.toUpperCase() == key) return '${it['shipmentId']}';
      }
    }
    final rows = await _db.db.query('shipment_cache', where: 'UPPER(dcn) = ?', whereArgs: [key]);
    for (final r in rows) {
      final s = _snap(r);
      if (!s.expired(now)) return r['shipment_id'] as String;
    }
    return null;
  }

  Future<void> purgeExpired() async {
    final cutoff = _clock().subtract(ttl).toUtc().toIso8601String();
    await _db.db.delete('manifest_cache', where: 'fetched_at < ?', whereArgs: [cutoff]);
    await _db.db.delete('shipment_cache', where: 'fetched_at < ?', whereArgs: [cutoff]);
  }

  CachedSnapshot _snap(Map<String, Object?> r) => CachedSnapshot(
        json: (jsonDecode(r['json'] as String) as Map).cast<String, dynamic>(),
        serverTime: DateTime.parse(r['server_time'] as String),
        fetchedAt: DateTime.parse(r['fetched_at'] as String),
      );

  /// ManifestItem → ShipmentView-shaped JSON (field renames only).
  static Map<String, dynamic> projectManifestItem(
      Map<String, dynamic> it, Map<String, dynamic> manifest) {
    final trip = manifest['trip'] is Map ? (manifest['trip'] as Map) : const {};
    final holdTypes = it['holdTypes'] is List ? it['holdTypes'] as List : const [];
    return {
      'id': it['shipmentId'],
      'dcn': it['dcn'],
      'state': it['state'],
      'stateLabel': it['stateLabel'],
      'version': it['version'],
      'route': {
        'tripId': trip['tripId'],
        'routeName': trip['routeName'],
        'operatorName': trip['operatorName'],
        'vehicleReg': trip['vehicleReg'],
        'tripStatus': trip['status'],
        'origin': it['origin'],
        'destination': it['destination'],
      },
      'parties': {'sender': it['sender'], 'receiver': it['receiver']},
      'parcel': {
        'category': it['category'],
        'declaredWeightGrams': it['declaredWeightGrams'],
        'declaredWeightDisplay': it['declaredWeightDisplay'],
      },
      'weight': {
        if (it['latestActualWeightGrams'] != null)
          'latestMeasurement': {'actualWeightGrams': it['latestActualWeightGrams']},
      },
      'surcharge': {
        'driverLabel': it['driverLabel'],
        'driverLabelText': it['driverLabelText'],
        'amountDuePaise': it['amountDuePaise'],
      },
      'cutoffAt': it['cutoffAt'],
      'warehouseRequired': it['warehouseRequired'],
      'holds': [
        for (final t in holdTypes) {'id': 'manifest-$t', 'type': t, 'status': 'ACTIVE'},
      ],
      'allowedActions': it['allowedActions'] ?? const [],
      'blockedActions': const [],
      'serverTime': manifest['serverTime'],
      '_fromManifest': true,
    };
  }
}

const _replace = ConflictAlgorithm.replace;
