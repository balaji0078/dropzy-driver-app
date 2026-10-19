import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api_client.dart';
import '../api_error.dart';
import '../copy.dart';
import 'cache_store.dart';
import 'outbox_store.dart';

/// What to do with a queued record after a send attempt.
enum SyncDisposition { synced, retry, reject }

/// Result of [SyncEngine.submit].
class SubmitOutcome {
  SubmitOutcome(this.item, {this.response, this.error});
  final OutboxItem item;
  final CoreResponse? response;
  final CoreApiException? error;

  bool get synced => item.status == OutboxStatus.synced;
  bool get rejected => item.status == OutboxStatus.rejected;

  /// Still waiting on the device (offline, server unreachable, or behind
  /// earlier records in the queue).
  bool get queued => item.isOpen;
}

/// Sends the outbox (CLIENT_CONTRACTS.md §3.6):
///
/// * ONE global FIFO per device: the oldest open record is sent first and a
///   record that must be retried blocks every later one (a trip `DEPARTED`
///   never overtakes earlier queued `LOADED` records).
/// * `depends_on`: a record waits for its dependency's server id (evidence
///   upload → `evidenceId`), which is patched into its body before sending.
/// * Results: 2xx (incl. `DUPLICATE_IGNORED` and idempotent replays) →
///   SYNCED; network / 5xx / 429 / auth → stays PENDING with backoff
///   5 s, 15 s, 60 s, then every 5 min; 403 / 409 / 422 / other 4xx and gate
///   codes → REJECTED with the §6 copy (the shipment is refreshed through
///   [onRejected]).
/// * The idempotency key of a record never changes.
/// * Records older than 48 h are only sent after the driver confirms.
class SyncEngine extends ChangeNotifier {
  SyncEngine({
    required this.store,
    required this.api,
    this.cache,
    DateTime Function()? clock,
    this.onRejected,
    this.onSynced,
    Future<bool> Function(String path)? fileExists,
    this.autoSchedule = true,
  })  : _clock = clock ?? DateTime.now,
        _fileExists = fileExists ?? ((p) => File(p).exists());

  final OutboxStore store;
  final CoreApiClient api;
  final CacheStore? cache;
  final DateTime Function() _clock;
  final Future<bool> Function(String path) _fileExists;

  /// Background retries (30 s tick / backoff timers). Off in unit tests.
  final bool autoSchedule;

  /// Called after a record is REJECTED (refresh the shipment / manifest).
  final Future<void> Function(OutboxItem item, CoreApiException error)? onRejected;

  /// Called after a record is SYNCED.
  final Future<void> Function(OutboxItem item, CoreResponse response)? onSynced;

  static const Duration confirmAfter = Duration(hours: 48);
  static const Duration tick = Duration(seconds: 30);

  /// Backoff after the n-th consecutive failed attempt of a record.
  static Duration backoff(int attempts) {
    if (attempts <= 1) return const Duration(seconds: 5);
    if (attempts == 2) return const Duration(seconds: 15);
    if (attempts == 3) return const Duration(seconds: 60);
    return const Duration(minutes: 5);
  }

  static SyncDisposition classify(CoreApiException e) {
    if (e is SessionEndedException) return SyncDisposition.retry;
    if (e.isNetwork) return SyncDisposition.retry;
    if (e.statusCode >= 500) return SyncDisposition.retry;
    if (e.statusCode == 429 || e.statusCode == 408 || e.statusCode == 401) {
      return SyncDisposition.retry;
    }
    // Same key still being processed by the server: try again later.
    if (e.code == 'IDEMPOTENCY_CONFLICT' && e.reason != 'PAYLOAD_MISMATCH') {
      return SyncDisposition.retry;
    }
    return SyncDisposition.reject;
  }

  List<OutboxItem> _items = const [];
  OutboxItem? _awaitingConfirmation;
  Future<void>? _running;
  Timer? _timer;
  bool _disposed = false;
  final Map<String, CoreResponse> _responses = {};
  final Map<String, CoreApiException> _errors = {};

  /// Visible records (D12), FIFO order.
  List<OutboxItem> get items => _items;

  /// The head record when it is older than 48 h and not yet confirmed.
  OutboxItem? get awaitingConfirmation => _awaitingConfirmation;

  bool get isRunning => _running != null;

  int get openCount => _items.where((i) => i.isOpen).length;

  List<OutboxItem> openFor({String? shipmentId, String? tripId}) => _items
      .where((i) =>
          i.isOpen &&
          (shipmentId == null || i.shipmentId == shipmentId) &&
          (tripId == null || i.tripId == tripId))
      .toList();

  List<OutboxItem> rejectedFor(String shipmentId) => _items
      .where((i) => i.status == OutboxStatus.rejected && i.shipmentId == shipmentId)
      .toList();

  bool _enabled = false;

  /// Loads state, recovers interrupted sends and starts sending (after
  /// sign-in).
  Future<void> start() async {
    _enabled = true;
    await store.resetSending();
    await reload();
    await runOnce();
  }

  /// Stops sending (signed out / session ended). Records stay queued.
  void stop() {
    _enabled = false;
    _timer?.cancel();
  }

  Future<void> reload() async {
    _items = await store.visible();
    _notify();
  }

  /// Queue a record and try to send it right away (behind anything already
  /// queued). Completes when the record is synced, rejected, or left queued.
  Future<SubmitOutcome> submit(OutboxDraft draft, {List<String> dependsOn = const []}) async {
    final item = await store.enqueue(draft, dependsOn: await _withAutoDeps(draft, dependsOn));
    await reload();
    while (_running != null) {
      await _running;
    }
    await runOnce();
    final fresh = await store.byId(item.id) ?? item;
    return SubmitOutcome(fresh, response: _responses.remove(item.id), error: _errors.remove(item.id));
  }

  /// Queue without sending now (used for the evidence half of a pair, whose
  /// dependant is submitted right after).
  Future<OutboxItem> enqueueOnly(OutboxDraft draft, {List<String> dependsOn = const []}) async {
    final item = await store.enqueue(draft, dependsOn: await _withAutoDeps(draft, dependsOn));
    await reload();
    return item;
  }

  /// A trip `DEPARTED` depends on every LOADED / ACCEPTED_AT_ORIGIN record of
  /// that trip queued before it (§3.6 rev 2).
  Future<List<String>> _withAutoDeps(OutboxDraft d, List<String> deps) async {
    if (d.kind != OutboxKind.trip('DEPARTED') || d.tripId == null) return deps;
    final before = (await store.open())
        .where((o) =>
            o.tripId == d.tripId &&
            (o.kind == OutboxKind.custody('LOADED') ||
                o.kind == OutboxKind.custody('ACCEPTED_AT_ORIGIN')))
        .map((o) => o.id);
    return {...deps, ...before}.toList();
  }

  /// "Retry now" (D12) and connectivity regained: ignore backoff once.
  Future<void> retryNow() async {
    for (final i in await store.open()) {
      if (i.nextAttemptAt != null) {
        i.nextAttemptAt = null;
        await store.update(i);
      }
    }
    await runOnce();
  }

  /// Answer to "Send this record from {time}?".
  Future<void> confirmOld(String id, {required bool send}) async {
    final item = await store.byId(id);
    if (item == null || !item.isOpen) return;
    if (send) {
      item.confirmedOld = true;
      await store.update(item);
    } else {
      await _reject(item, 'DISCARDED_ON_DEVICE', 'Not sent — discarded on this device.');
    }
    _awaitingConfirmation = null;
    await reload();
    await runOnce();
  }

  Future<void> dismiss(String id) async {
    await store.dismiss(id);
    await reload();
  }

  /// Single-flight queue run.
  Future<void> runOnce() => _running ??= _run().whenComplete(() {
        _running = null;
        _schedule();
      });

  Future<void> _run() async {
    while (!_disposed && _enabled) {
      final open = await store.open();
      if (open.isEmpty) {
        _awaitingConfirmation = null;
        break;
      }
      final head = open.first;
      final now = _clock();
      if (head.nextAttemptAt != null && head.nextAttemptAt!.isAfter(now)) break;
      if (!head.confirmedOld && now.difference(head.createdAtDevice) > confirmAfter) {
        _awaitingConfirmation = head;
        _notify();
        break;
      }
      _awaitingConfirmation = null;

      // depends_on: an evidence upload must have SYNCED (its server id is
      // patched into the body); any other dependency (LOADED /
      // ACCEPTED_AT_ORIGIN before DEPARTED) must have reached the server,
      // i.e. be SYNCED or REJECTED.
      var waiting = false;
      String? rejectedDep;
      for (final depId in head.dependsOn) {
        final dep = await store.byId(depId);
        if (dep == null) continue; // purged after syncing
        if (dep.kind == OutboxKind.evidence) {
          if (dep.status == OutboxStatus.rejected) {
            rejectedDep = dep.lastErrorMessage ?? 'rejected';
            break;
          }
          if (dep.status != OutboxStatus.synced) {
            waiting = true;
            break;
          }
          if (dep.serverRef != null && head.body?['evidenceId'] != dep.serverRef) {
            head.body = {...?head.body, 'evidenceId': dep.serverRef};
            await store.update(head);
          }
        } else if (dep.isOpen) {
          waiting = true;
          break;
        }
      }
      if (rejectedDep != null) {
        await _reject(head, 'DEPENDENCY_REJECTED',
            'The photo for this record could not be uploaded: $rejectedDep');
        continue;
      }
      if (waiting) break; // cannot happen in FIFO order; never skip ahead

      if (head.filePath != null && !await _fileExists(head.filePath!)) {
        await _reject(head, 'FILE_MISSING', 'The saved photo is missing on this device.');
        continue;
      }

      head.status = OutboxStatus.sending;
      await store.update(head);
      await reload();

      try {
        final res = await _send(head);
        head
          ..status = OutboxStatus.synced
          ..syncedAt = _clock()
          ..attempts = head.attempts + 1
          ..nextAttemptAt = null
          ..lastErrorCode = null
          ..lastErrorMessage = null
          ..serverRef = _serverRef(head, res);
        await store.update(head);
        _responses[head.id] = res;
        await _cacheResult(res);
        await reload();
        if (onSynced != null) await onSynced!(head, res);
      } on CoreApiException catch (e) {
        switch (classify(e)) {
          case SyncDisposition.retry:
            final n = head.attempts + 1;
            head
              ..status = OutboxStatus.pending
              ..attempts = n
              ..nextAttemptAt = _clock().add(backoff(n))
              ..lastErrorCode = e.code
              ..lastErrorMessage = e.message;
            await store.update(head);
            _errors[head.id] = e;
            await reload();
            return; // FIFO: everything behind waits
          case SyncDisposition.reject:
          case SyncDisposition.synced:
            _errors[head.id] = e;
            await _reject(head, e.code, DriverCopy.forError(e));
            if (onRejected != null) {
              try {
                await onRejected!(head, e);
              } catch (_) {/* refresh is best effort */}
            }
        }
      }
    }
  }

  Future<CoreResponse> _send(OutboxItem i) {
    if (i.filePath != null) {
      final fields = <String, String>{};
      (i.body?['fields'] as Map?)?.forEach((k, v) {
        if (v != null) fields['$k'] = '$v';
      });
      return api.postMultipart(i.path,
          fields: fields,
          file: UploadFile(field: 'file', path: i.filePath!),
          idempotencyKey: i.idempotencyKey);
    }
    return api.send(i.method, i.path, body: i.body, idempotencyKey: i.idempotencyKey);
  }

  static String? _serverRef(OutboxItem i, CoreResponse res) {
    final d = res.map;
    if (i.kind == OutboxKind.evidence) return d['id']?.toString();
    if (i.kind == OutboxKind.measurement) return d['measurementId']?.toString();
    return (d['custodyEventId'] ?? d['eventId'])?.toString();
  }

  Future<void> _cacheResult(CoreResponse res) async {
    final c = cache;
    if (c == null) return;
    final s = res.map['shipment'];
    if (s is Map) {
      try {
        await c.putShipment(s.cast<String, dynamic>());
      } catch (_) {}
    }
  }

  Future<void> _reject(OutboxItem item, String code, String message) async {
    item
      ..status = OutboxStatus.rejected
      ..attempts = item.attempts + 1
      ..nextAttemptAt = null
      ..lastErrorCode = code
      ..lastErrorMessage = message;
    await store.update(item);
    await reload();
  }

  void _schedule() {
    _timer?.cancel();
    if (_disposed || !autoSchedule || !_enabled) return;
    final open = _items.where((i) => i.isOpen).toList();
    if (open.isEmpty) return;
    var wait = tick;
    final next = open.first.nextAttemptAt;
    if (next != null) {
      final d = next.difference(_clock());
      if (d < wait) wait = d.isNegative ? Duration.zero : d;
    }
    _timer = Timer(wait, () => runOnce());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
