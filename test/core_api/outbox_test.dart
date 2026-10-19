import 'dart:convert';
import 'dart:io';

import 'package:dropzy_driver/core_api/api_client.dart';
import 'package:dropzy_driver/core_api/api_error.dart';
import 'package:dropzy_driver/core_api/driver_api.dart';
import 'package:dropzy_driver/core_api/local/cache_store.dart';
import 'package:dropzy_driver/core_api/local/local_db.dart';
import 'package:dropzy_driver/core_api/local/outbox_store.dart';
import 'package:dropzy_driver/core_api/local/sync_engine.dart';
import 'package:dropzy_driver/core_api/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

http.Response ok(int status, Object data, {Map<String, String> headers = const {}}) =>
    http.Response(jsonEncode({'data': data}), status,
        headers: {'content-type': 'application/json', ...headers});

http.Response err(int status, String code, {Map<String, dynamic>? details}) => http.Response(
    jsonEncode({
      'error': {'code': code, 'message': 'server says $code', 'correlationId': 'corr_x', 'details': details}
    }),
    status,
    headers: {'content-type': 'application/json'});

/// A request the fake server saw.
class Seen {
  Seen(this.path, this.key, this.body);
  final String path;
  final String? key;
  final String body;
}

void main() {
  sqfliteFfiInit();

  late LocalDb db;
  late DateTime now;
  late List<Seen> seen;
  late Future<http.Response> Function(http.Request r) server;
  late OutboxStore store;
  late SyncEngine engine;
  late List<String> rejectedRefreshes;

  final t0 = DateTime.utc(2026, 10, 19, 10);

  Future<void> build() async {
    final api = CoreApiClient(
      baseUrl: 'http://api.test/api/v1',
      tokens: MemoryTokenStore(access: 'a', refresh: 'r'),
      httpClient: MockClient((r) async {
        seen.add(Seen(r.url.path.replaceFirst('/api/v1', ''), r.headers['Idempotency-Key'],
            utf8.decode(r.bodyBytes, allowMalformed: true)));
        return server(r);
      }),
    );
    store = OutboxStore(db, clock: () => now);
    engine = SyncEngine(
      store: store,
      api: api,
      cache: CacheStore(db, clock: () => now),
      clock: () => now,
      autoSchedule: false,
      fileExists: (p) async => File(p).existsSync(),
      onRejected: (item, e) async => rejectedRefreshes.add(item.shipmentId ?? item.tripId ?? ''),
    );
    await engine.start();
  }

  setUp(() async {
    db = await LocalDb.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    now = t0;
    seen = [];
    rejectedRefreshes = [];
    server = (r) async => ok(201, {'result': 'APPLIED'});
    await build();
  });

  tearDown(() async {
    engine.dispose();
    await db.close();
  });

  OutboxDraft loaded(String shipmentId) => DriverCommands.custody(
      shipmentId: shipmentId, tripId: 'trip-1', type: 'LOADED', deviceTime: now, dcn: 'DCN-$shipmentId');

  OutboxDraft departed() => DriverCommands.tripEvent(tripId: 'trip-1', type: 'DEPARTED', deviceTime: now);

  Future<OutboxItem> item(String id) async => (await store.byId(id))!;

  group('global FIFO', () {
    test('DEPARTED waits until all earlier LOADED records synced (across shipments)', () async {
      var online = false;
      server = (r) async {
        if (!online) throw const SocketException('offline');
        return ok(201, {'result': 'APPLIED'});
      };
      final a = await engine.enqueueOnly(loaded('s1'));
      final b = await engine.enqueueOnly(loaded('s2'));
      final c = await engine.enqueueOnly(departed());

      await engine.runOnce();
      // Only the head was attempted; nothing behind it was sent.
      expect(seen.map((s) => s.path), ['/shipments/s1/custody-events']);
      expect((await item(a.id)).status, OutboxStatus.pending);
      expect((await item(b.id)).attempts, 0);
      expect((await item(c.id)).attempts, 0);

      online = true;
      seen.clear();
      await engine.retryNow();
      expect(seen.map((s) => s.path), [
        '/shipments/s1/custody-events',
        '/shipments/s2/custody-events',
        '/driver/trips/trip-1/events',
      ]);
      for (final i in [a, b, c]) {
        expect((await item(i.id)).status, OutboxStatus.synced);
      }
      expect(jsonDecode(seen.last.body)['type'], 'DEPARTED');
    });

    test('DEPARTED depends_on every earlier LOADED / ACCEPTED_AT_ORIGIN of its trip', () async {
      final a = await engine.enqueueOnly(DriverCommands.custody(
          shipmentId: 's1', tripId: 'trip-1', type: 'ACCEPTED_AT_ORIGIN', deviceTime: now));
      final b = await engine.enqueueOnly(loaded('s1'));
      final other = await engine.enqueueOnly(DriverCommands.custody(
          shipmentId: 'x', tripId: 'trip-2', type: 'LOADED', deviceTime: now));
      final d = await engine.enqueueOnly(departed());
      expect((await item(d.id)).dependsOn.toSet(), {a.id, b.id});
      expect((await item(d.id)).dependsOn, isNot(contains(other.id)));
      // A rejected LOADED has reached the server, so DEPARTED still goes out.
      server = (r) async => r.url.path.contains('/s1/')
          ? err(409, 'SURCHARGE_PAYMENT_REQUIRED', details: {'amountDuePaise': 4720})
          : ok(201, {'result': 'APPLIED'});
      await engine.runOnce();
      expect((await item(b.id)).status, OutboxStatus.rejected);
      expect((await item(d.id)).status, OutboxStatus.synced);
      expect(seen.last.path, '/driver/trips/trip-1/events');
    });

    test('a rejected record does not block the records behind it', () async {
      server = (r) async => r.url.path.contains('/s1/')
          ? err(409, 'SHIPMENT_STATE_CONFLICT', details: {'reason': 'OUT_OF_ORDER'})
          : ok(201, {'result': 'APPLIED'});
      final a = await engine.enqueueOnly(loaded('s1'));
      final b = await engine.enqueueOnly(departed());
      await engine.runOnce();
      expect((await item(a.id)).status, OutboxStatus.rejected);
      expect((await item(b.id)).status, OutboxStatus.synced);
      expect(seen.map((s) => s.path), ['/shipments/s1/custody-events', '/driver/trips/trip-1/events']);
    });
  });

  group('depends_on', () {
    test('measurement waits for the evidence upload and gets its evidenceId patched in', () async {
      final dir = await Directory.systemTemp.createTemp('dropzy_ev');
      final photo = File('${dir.path}/scale.jpg')..writeAsBytesSync([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
      var online = false;
      server = (r) async {
        if (!online) throw const SocketException('offline');
        if (r.url.path.endsWith('/evidence')) return ok(201, {'id': 'ev-42', 'kind': 'WEIGHT_SCALE_PHOTO'});
        return ok(201, {'measurementId': 'm-1', 'shipment': {'id': 's1', 'state': 'READY_FOR_ORIGIN_HANDOFF'}});
      };
      final ev = await engine.enqueueOnly(DriverCommands.evidence(
          shipmentId: 's1',
          tripId: 'trip-1',
          filePath: photo.path,
          kind: 'WEIGHT_SCALE_PHOTO',
          capturedAt: now,
          idempotencyKey: 'ev-key-0001'));
      final m = await engine.enqueueOnly(
          DriverCommands.measurement(
              shipmentId: 's1',
              tripId: 'trip-1',
              value: '0.80',
              unit: 'kg',
              measuredAt: now,
              idempotencyKey: 'm-key-00001'),
          dependsOn: [ev.id]);

      await engine.runOnce();
      expect(seen.length, 1); // only the upload was tried
      expect((await item(m.id)).body!.containsKey('evidenceId'), isFalse);

      online = true;
      seen.clear();
      await engine.retryNow();
      expect(seen.map((s) => s.path), ['/evidence', '/shipments/s1/weight-measurements']);
      expect(seen.first.key, 'ev-key-0001');
      final body = jsonDecode(seen.last.body) as Map;
      expect(body['evidenceId'], 'ev-42');
      expect(body['actualWeight'], {'value': '0.80', 'unit': 'kg'});
      expect(body.keys.where((k) => k.toLowerCase().contains('amount')), isEmpty);
      expect(seen.last.key, 'm-key-00001');
      final mm = await item(m.id);
      expect(mm.status, OutboxStatus.synced);
      expect(mm.serverRef, 'm-1');
      expect((await item(ev.id)).serverRef, 'ev-42');
      // The shipment returned with the result was cached.
      expect(await CacheStore(db, clock: () => now).shipment('s1'), isNotNull);
      await dir.delete(recursive: true);
    });

    test('a rejected upload rejects its dependant without sending it', () async {
      final dir = await Directory.systemTemp.createTemp('dropzy_ev');
      final photo = File('${dir.path}/scale.jpg')..writeAsBytesSync([1, 2, 3]);
      server = (r) async => err(422, 'VALIDATION_ERROR');
      final ev = await engine.enqueueOnly(DriverCommands.evidence(
          shipmentId: 's1',
          tripId: 't',
          filePath: photo.path,
          kind: 'WEIGHT_SCALE_PHOTO',
          capturedAt: now,
          idempotencyKey: 'ev-key-0002'));
      final m = await engine.enqueueOnly(
          DriverCommands.measurement(
              shipmentId: 's1', tripId: 't', value: '800', unit: 'g', measuredAt: now, idempotencyKey: 'm-key-00002'),
          dependsOn: [ev.id]);
      await engine.runOnce();
      expect(seen.map((s) => s.path), ['/evidence']);
      expect((await item(m.id)).status, OutboxStatus.rejected);
      expect((await item(m.id)).lastErrorCode, 'DEPENDENCY_REJECTED');
      await dir.delete(recursive: true);
    });
  });

  group('result classification', () {
    test('static table', () {
      CoreApiException e(int s, String c, [Map<String, dynamic>? d]) =>
          CoreApiException(statusCode: s, code: c, message: c, details: d);
      expect(SyncEngine.classify(CoreApiException.network()), SyncDisposition.retry);
      expect(SyncEngine.classify(e(500, 'INTERNAL_ERROR')), SyncDisposition.retry);
      expect(SyncEngine.classify(e(503, 'SERVICE_UNAVAILABLE')), SyncDisposition.retry);
      expect(SyncEngine.classify(e(429, 'RATE_LIMITED')), SyncDisposition.retry);
      expect(SyncEngine.classify(SessionEndedException()), SyncDisposition.retry);
      expect(SyncEngine.classify(e(409, 'SHIPMENT_STATE_CONFLICT')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(409, 'SURCHARGE_PAYMENT_REQUIRED')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(409, 'PAYMENT_PENDING')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(409, 'WAREHOUSE_HOLD_ACTIVE')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(403, 'TRIP_ASSIGNMENT_MISMATCH')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(422, 'EVIDENCE_REQUIRED')), SyncDisposition.reject);
      expect(SyncEngine.classify(e(409, 'IDEMPOTENCY_CONFLICT', {'reason': 'PAYLOAD_MISMATCH'})),
          SyncDisposition.reject);
      expect(SyncEngine.classify(e(409, 'IDEMPOTENCY_CONFLICT', {'reason': 'IN_PROGRESS'})),
          SyncDisposition.retry);
    });

    test('2xx, DUPLICATE_IGNORED and replays are SYNCED', () async {
      final responses = [
        ok(201, {'result': 'APPLIED'}),
        ok(200, {'result': 'DUPLICATE_IGNORED'}),
        ok(201, {'result': 'APPLIED'}, headers: {'idempotent-replayed': 'true'}),
      ];
      server = (r) async => responses.removeAt(0);
      final ids = [
        (await engine.enqueueOnly(loaded('s1'))).id,
        (await engine.enqueueOnly(loaded('s2'))).id,
        (await engine.enqueueOnly(loaded('s3'))).id,
      ];
      await engine.runOnce();
      for (final id in ids) {
        final i = await item(id);
        expect(i.status, OutboxStatus.synced);
        expect(i.syncedAt, now);
      }
    });

    test('409 gate code → REJECTED with §6 copy and the shipment refreshed', () async {
      server = (r) async =>
          err(409, 'SURCHARGE_PAYMENT_REQUIRED', details: {'amountDuePaise': 4720, 'currency': 'INR'});
      final out = await engine.submit(loaded('s9'));
      expect(out.rejected, isTrue);
      expect(out.item.lastErrorCode, 'SURCHARGE_PAYMENT_REQUIRED');
      expect(out.item.lastErrorMessage,
          'Cannot proceed: extra weight charge of ₹47.20 is unpaid. Ask the customer to pay in the Dropzy app. Do not accept cash or screenshots.');
      expect(rejectedRefreshes, ['s9']);
      expect(engine.rejectedFor('s9').length, 1);
    });

    test('403 and 422 are REJECTED; 5xx and network stay PENDING', () async {
      server = (r) async => err(403, 'TRIP_ASSIGNMENT_MISMATCH');
      expect((await engine.submit(loaded('a'))).item.lastErrorMessage, 'This parcel is not on your trip.');
      server = (r) async => err(422, 'VALIDATION_ERROR');
      expect((await engine.submit(loaded('b'))).rejected, isTrue);
      server = (r) async => err(503, 'SERVICE_UNAVAILABLE');
      final c = await engine.submit(loaded('c'));
      expect(c.queued, isTrue);
      expect(c.item.status, OutboxStatus.pending);
      expect(c.item.lastErrorCode, 'SERVICE_UNAVAILABLE');
    });
  });

  group('retries', () {
    test('backoff 5 s, 15 s, 60 s, then every 5 min; key never changes', () async {
      server = (r) async => throw const SocketException('offline');
      final a = await engine.enqueueOnly(loaded('s1'));
      final waits = <Duration>[];
      for (var n = 0; n < 5; n++) {
        await engine.runOnce();
        final i = await item(a.id);
        waits.add(i.nextAttemptAt!.difference(now));
        // Not due yet: nothing is sent.
        final before = seen.length;
        now = now.add(const Duration(seconds: 1));
        await engine.runOnce();
        expect(seen.length, before);
        now = i.nextAttemptAt!;
      }
      expect(waits, [
        const Duration(seconds: 5),
        const Duration(seconds: 15),
        const Duration(seconds: 60),
        const Duration(minutes: 5),
        const Duration(minutes: 5),
      ]);
      expect(seen.length, 5);
      expect(seen.map((s) => s.key).toSet().length, 1);
      expect(seen.first.key, (await item(a.id)).idempotencyKey);
      expect(SyncEngine.backoff(7), const Duration(minutes: 5));
    });

    test('records older than 48 h wait for the driver to confirm', () async {
      final old = await engine.enqueueOnly(loaded('old'));
      now = now.add(const Duration(hours: 49));
      final fresh = await engine.enqueueOnly(loaded('new'));
      await engine.runOnce();
      expect(seen, isEmpty);
      expect(engine.awaitingConfirmation?.id, old.id);

      await engine.confirmOld(old.id, send: true);
      expect(seen.map((s) => s.path),
          ['/shipments/old/custody-events', '/shipments/new/custody-events']);
      expect((await item(fresh.id)).status, OutboxStatus.synced);
    });

    test('declining an old record discards it and the queue moves on', () async {
      final old = await engine.enqueueOnly(loaded('old'));
      now = now.add(const Duration(hours: 49));
      await engine.enqueueOnly(loaded('new'));
      await engine.runOnce();
      await engine.confirmOld(old.id, send: false);
      expect((await item(old.id)).status, OutboxStatus.rejected);
      expect(seen.map((s) => s.path), ['/shipments/new/custody-events']);
    });

    test('an interrupted SENDING record is re-sent with the same key after restart', () async {
      final a = await engine.enqueueOnly(loaded('s1'));
      final i = await item(a.id);
      i.status = OutboxStatus.sending;
      await store.update(i);
      engine.dispose();
      await build();
      expect(seen.single.key, a.idempotencyKey);
      expect((await item(a.id)).status, OutboxStatus.synced);
    });
  });
}
