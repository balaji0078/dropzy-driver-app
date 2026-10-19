import 'dart:convert';

import 'package:dropzy_driver/core_api/api_client.dart';
import 'package:dropzy_driver/core_api/api_error.dart';
import 'package:dropzy_driver/core_api/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(int status, Object body, {Map<String, String> headers = const {}}) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...headers});

http.Response err(int status, String code, {Map<String, dynamic>? details}) => json(status, {
      'error': {
        'code': code,
        'message': 'msg $code',
        'correlationId': 'corr_0123456789abcdef0123',
        if (details != null) 'details': details,
      }
    });

void main() {
  late List<http.Request> seen;

  CoreApiClient client(MockClientHandler h, {TokenStore? tokens, Duration? timeout}) {
    return CoreApiClient(
      baseUrl: 'http://api.test/api/v1',
      tokens: tokens ?? MemoryTokenStore(access: 'old', refresh: 'r1'),
      httpClient: MockClient((r) {
        seen.add(r);
        return h(r);
      }),
      deviceId: () async => 'device-123',
      timeout: timeout ?? const Duration(seconds: 15),
    );
  }

  setUp(() => seen = []);

  test('headers: idempotency key on mutating core calls, correlation and device ids', () async {
    final api = client((r) async => json(201, {'data': {'ok': true}}));
    await api.post('/shipments/s1/custody-events', body: {'type': 'LOADED'}, idempotencyKey: 'key-abc-123');
    await api.get('/driver/trips');
    await api.post('/auth/otp/request', body: {'phone': '9000000001'}, auth: false);

    expect(seen[0].headers['Idempotency-Key'], 'key-abc-123');
    expect(seen[0].headers['Authorization'], 'Bearer old');
    expect(seen[0].headers['X-Device-Id'], 'device-123');
    expect(seen[0].headers['X-Correlation-Id'], matches(RegExp(r'^corr_[0-9a-f]{20}$')));
    expect(jsonDecode(seen[0].body), {'type': 'LOADED'});
    expect(seen[1].headers.containsKey('Idempotency-Key'), isFalse);
    expect(seen[2].headers.containsKey('Idempotency-Key'), isFalse);
    expect(seen[2].headers.containsKey('Authorization'), isFalse);
    expect(seen[0].headers['X-Correlation-Id'], isNot(seen[1].headers['X-Correlation-Id']));
  });

  test('a mutating call without a key still gets a UUID key', () async {
    final api = client((r) async => json(200, {'data': {}}));
    await api.post('/me/notifications/read-all');
    expect(seen.single.headers['Idempotency-Key'],
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });

  test('envelope unwrapping, meta and Idempotent-Replayed', () async {
    final api = client((r) async => json(200, {
          'data': [1, 2],
          'meta': {'page': 1, 'total': 2}
        }, headers: {'idempotent-replayed': 'true'}));
    final res = await api.get('/me/notifications');
    expect(res.list, [1, 2]);
    expect(res.meta!['total'], 2);
    expect(res.replayed, isTrue);
  });

  test('error envelope becomes a typed exception', () async {
    final api = client((r) async =>
        err(409, 'SURCHARGE_PAYMENT_REQUIRED', details: {'amountDuePaise': 4720}));
    try {
      await api.post('/shipments/s1/custody-events', body: {}, idempotencyKey: 'k-12345678');
      fail('expected exception');
    } on CoreApiException catch (e) {
      expect(e.statusCode, 409);
      expect(e.code, 'SURCHARGE_PAYMENT_REQUIRED');
      expect(e.message, 'msg SURCHARGE_PAYMENT_REQUIRED');
      expect(e.details['amountDuePaise'], 4720);
      expect(e.correlationId, 'corr_0123456789abcdef0123');
    }
  });

  test('transport failure and timeout are network errors', () async {
    final down = client((r) async => throw http.ClientException('connection refused'));
    await expectLater(down.get('/driver/trips'),
        throwsA(isA<CoreApiException>().having((e) => e.isNetwork, 'isNetwork', true)));

    final slow = client((r) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return json(200, {'data': {}});
    }, timeout: const Duration(milliseconds: 20));
    await expectLater(slow.get('/driver/trips'),
        throwsA(isA<CoreApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });

  test('401 → single-flight refresh shared by concurrent requests, retried with the same key',
      () async {
    final tokens = MemoryTokenStore(access: 'old', refresh: 'r1');
    var refreshCalls = 0;
    final api = client((r) async {
      if (r.url.path.endsWith('/auth/refresh')) {
        refreshCalls++;
        expect(jsonDecode(r.body), {'refreshToken': 'r1'});
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return json(200, {
          'data': {'mfaRequired': false, 'accessToken': 'new', 'refreshToken': 'r2'}
        });
      }
      if (r.headers['Authorization'] == 'Bearer old') return err(401, 'UNAUTHENTICATED');
      return json(200, {'data': {'path': r.url.path}});
    }, tokens: tokens);

    final results = await Future.wait([
      api.get('/driver/trips'),
      api.get('/me'),
      api.post('/shipments/s1/custody-events', body: {'type': 'LOADED'}, idempotencyKey: 'same-key-1'),
    ]);
    expect(refreshCalls, 1);
    expect(results.map((r) => r.map['path']),
        ['/api/v1/driver/trips', '/api/v1/me', '/api/v1/shipments/s1/custody-events']);
    expect(await tokens.accessToken(), 'new');
    expect(await tokens.refreshToken(), 'r2');
    final custody = seen.where((r) => r.url.path.endsWith('/custody-events')).toList();
    expect(custody.length, 2);
    expect(custody.map((r) => r.headers['Idempotency-Key']).toSet(), {'same-key-1'});
    expect(custody.last.headers['Authorization'], 'Bearer new');
  });

  test('SESSION_REVOKED ends the session without refreshing', () async {
    final tokens = MemoryTokenStore(access: 'old', refresh: 'r1');
    var ended = 0;
    final api = client((r) async {
      if (r.url.path.endsWith('/auth/refresh')) fail('must not refresh');
      return err(401, 'SESSION_REVOKED');
    }, tokens: tokens)
      ..onSessionEnded = () => ended++;
    await expectLater(api.get('/me'), throwsA(isA<SessionEndedException>()));
    await expectLater(api.get('/me'), throwsA(isA<SessionEndedException>()));
    expect(ended, 1);
    expect(await tokens.accessToken(), isNull);
  });

  test('failed refresh logs out with the session-ended message', () async {
    var ended = 0;
    final api = client((r) async {
      if (r.url.path.endsWith('/auth/refresh')) return err(401, 'SESSION_REVOKED');
      return err(401, 'UNAUTHENTICATED');
    })
      ..onSessionEnded = () => ended++;
    await expectLater(
        api.get('/driver/trips'),
        throwsA(isA<SessionEndedException>().having(
            (e) => e.message, 'message', 'Your session has ended. Please log in again.')));
    expect(ended, 1);
  });

  test('refresh hitting a server outage does not log out', () async {
    var ended = 0;
    final api = client((r) async {
      if (r.url.path.endsWith('/auth/refresh')) return err(503, 'SERVICE_UNAVAILABLE');
      return err(401, 'UNAUTHENTICATED');
    })
      ..onSessionEnded = () => ended++;
    await expectLater(api.get('/driver/trips'),
        throwsA(isA<CoreApiException>().having((e) => e.statusCode, 'status', 503)));
    expect(ended, 0);
  });

  test('refresh response with refreshToken null keeps the current refresh token', () async {
    final tokens = MemoryTokenStore(access: 'old', refresh: 'r1');
    final api = client((r) async {
      if (r.url.path.endsWith('/auth/refresh')) {
        return json(200, {
          'data': {'mfaRequired': false, 'accessToken': 'new', 'refreshToken': null}
        });
      }
      if (r.headers['Authorization'] == 'Bearer old') return err(401, 'UNAUTHENTICATED');
      return json(200, {'data': {}});
    }, tokens: tokens);
    await api.get('/me');
    expect(await tokens.accessToken(), 'new');
    expect(await tokens.refreshToken(), 'r1');
  });
}
