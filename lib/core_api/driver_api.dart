import 'dart:io' show Platform;

import 'api_client.dart';
import 'local/outbox_store.dart';
import 'models.dart';

/// `/auth/*` and `/me` (D1).
class AuthApi {
  AuthApi(this._api);
  final CoreApiClient _api;

  Future<OtpChallenge> requestOtp(String phone) async {
    final r = await _api.post('/auth/otp/request', body: {'phone': phone}, auth: false);
    return OtpChallenge.fromJson(r.map);
  }

  Future<AuthResult> verifyOtp({
    required String challengeId,
    required String phone,
    required String code,
    required String deviceId,
  }) async {
    String platform;
    try {
      platform = Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'other');
    } catch (_) {
      platform = 'other';
    }
    final r = await _api.post('/auth/otp/verify', auth: false, body: {
      'challengeId': challengeId,
      'phone': phone,
      'code': code,
      'appVariant': 'driver',
      'device': {'deviceId': deviceId, 'platform': platform, 'name': 'Dropzy Driver'},
    });
    return AuthResult.fromJson(r.map);
  }

  Future<Me> me() async => Me.fromJson((await _api.get('/me')).map);

  Future<void> logout() async {
    await _api.post('/auth/logout');
  }
}

/// Driver core endpoints (online calls). Queueable commands are built by
/// [DriverCommands] and sent through the outbox instead.
class DriverApi {
  DriverApi(this._api);
  final CoreApiClient _api;

  Future<List<DriverTrip>> trips() async {
    final r = await _api.get('/driver/trips');
    return r.list.whereType<Map>().map((m) => DriverTrip.fromJson(m.cast())).toList();
  }

  Future<Manifest> manifest(String tripId) async =>
      Manifest.fromJson((await _api.get('/driver/trips/$tripId/manifest')).map);

  Future<ShipmentView> scanQr(String token) async =>
      ShipmentView.fromJson((await _api.get('/scan/resolve', query: {'qr': token})).map);

  Future<ShipmentView> scanDcn(String dcn) async =>
      ShipmentView.fromJson((await _api.get('/scan/resolve', query: {'dcn': dcn})).map);

  Future<ShipmentView> shipment(String id) async =>
      ShipmentView.fromJson((await _api.get('/shipments/$id')).map);

  /// Server-side evaluation only — persists nothing; never queued.
  Future<MeasurementPreview> previewWeight(String id,
      {required String value, required String unit, required String idempotencyKey}) async {
    final r = await _api.post('/shipments/$id/weight-measurements/preview',
        body: {
          'actualWeight': {'value': value, 'unit': unit},
        },
        idempotencyKey: idempotencyKey);
    return MeasurementPreview.fromJson(r.map);
  }

  Future<CoreResponse> uploadEvidence({
    required String filePath,
    required String kind,
    required String shipmentId,
    required DateTime capturedAt,
    required String idempotencyKey,
  }) =>
      _api.postMultipart('/evidence',
          fields: DriverCommands.evidenceFields(kind, shipmentId, capturedAt),
          file: UploadFile(field: 'file', path: filePath),
          idempotencyKey: idempotencyKey);

  Future<CoreResponse> weightException(String id,
          {required String reasonCode,
          String? notes,
          String? evidenceId,
          required String idempotencyKey}) =>
      _api.post('/shipments/$id/weight-exceptions',
          body: {
            'reasonCode': reasonCode,
            if (notes != null && notes.isNotEmpty) 'notes': notes,
            if (evidenceId != null) 'evidenceId': evidenceId,
          },
          idempotencyKey: idempotencyKey);

  /// Online-only custody commands (REJECTED_AT_ORIGIN, DELIVERED_TO_RECEIVER).
  Future<CoreResponse> custody(String id, Map<String, dynamic> body,
          {required String idempotencyKey}) =>
      _api.post('/shipments/$id/custody-events', body: body, idempotencyKey: idempotencyKey);

  Future<ReceiverOtpIssued> issueReceiverOtp(String id, {required String idempotencyKey}) async {
    // rev 2: empty body — the server derives the purpose (STOP_HANDOVER).
    final r = await _api.post('/shipments/$id/receiver-otp', idempotencyKey: idempotencyKey);
    return ReceiverOtpIssued.fromJson(r.map);
  }

  /// "Report safety issue": driver-placed IDENTITY / SAFETY hold (T28,
  /// `POST /shipments/{id}/holds`). Online only.
  Future<CoreResponse> placeHold(String id,
          {required String type,
          required String reasonCode,
          required String reason,
          String? evidenceId,
          required String idempotencyKey}) =>
      _api.post('/shipments/$id/holds',
          body: {
            'type': type,
            'reasonCode': reasonCode,
            'reason': reason,
            if (evidenceId != null) 'evidenceId': evidenceId,
            'deviceTime': DateTime.now().toUtc().toIso8601String(),
          },
          idempotencyKey: idempotencyKey);

  Future<List<AppNotification>> notifications({int page = 1, int limit = 50}) async {
    final r = await _api.get('/me/notifications', query: {'page': '$page', 'limit': '$limit'});
    return r.list.whereType<Map>().map((m) => AppNotification.fromJson(m.cast())).toList();
  }

  Future<int> unreadCount() async {
    final r = await _api.get('/me/notifications/unread-count');
    final v = r.map['unread'];
    return v is num ? v.toInt() : 0;
  }

  Future<void> markRead(String id, {required String idempotencyKey}) =>
      _api.post('/me/notifications/$id/read', idempotencyKey: idempotencyKey);

  Future<void> markAllRead({required String idempotencyKey}) =>
      _api.post('/me/notifications/read-all', idempotencyKey: idempotencyKey);
}

/// Builders for queueable records (CLIENT_CONTRACTS.md §3.6). Each body
/// carries `deviceTime` / `measuredAtDevice` captured when the driver acted.
class DriverCommands {
  DriverCommands._();

  static const queueableCustody = {
    'ORIGIN_CHECK_STARTED',
    'ACCEPTED_AT_ORIGIN',
    'LOADED',
    'TRANSIT_HANDOFF',
    'ARRIVED_AT_DESTINATION',
    'WAREHOUSE_HANDOFF',
  };

  static const queueableTripEvents = {'BOARDING_STARTED', 'DEPARTED', 'ARRIVED_FINAL'};

  static const custodyTitles = {
    'ORIGIN_CHECK_STARTED': 'Weight check started',
    'ACCEPTED_AT_ORIGIN': 'Accepted',
    'LOADED': 'Loaded on bus',
    'TRANSIT_HANDOFF': 'Handed to colleague',
    'ARRIVED_AT_DESTINATION': 'Arrived',
    'WAREHOUSE_HANDOFF': 'Handed to warehouse',
  };

  static const tripEventTitles = {
    'BOARDING_STARTED': 'Boarding started',
    'DEPARTED': 'Departed',
    'ARRIVED_FINAL': 'Arrived at final stop',
  };

  static String _now(DateTime t) => t.toUtc().toIso8601String();

  static Map<String, String> evidenceFields(String kind, String shipmentId, DateTime capturedAt) =>
      {'kind': kind, 'shipmentId': shipmentId, 'capturedAtDevice': _now(capturedAt)};

  static OutboxDraft custody({
    required String shipmentId,
    required String tripId,
    required String type,
    required DateTime deviceTime,
    String? dcn,
    String? stopId,
    String? counterpartyUserId,
    String? reasonCode,
    String? notes,
  }) {
    assert(queueableCustody.contains(type));
    return OutboxDraft(
      method: 'POST',
      path: '/shipments/$shipmentId/custody-events',
      kind: OutboxKind.custody(type),
      shipmentId: shipmentId,
      tripId: tripId,
      dcn: dcn,
      title: custodyTitles[type] ?? type,
      body: {
        'type': type,
        'tripId': tripId,
        'deviceTime': _now(deviceTime),
        if (stopId != null) 'stopId': stopId,
        if (counterpartyUserId != null) 'counterpartyUserId': counterpartyUserId,
        if (reasonCode != null) 'reasonCode': reasonCode,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
  }

  static OutboxDraft tripEvent({
    required String tripId,
    required String type,
    required DateTime deviceTime,
    String? routeName,
  }) {
    assert(queueableTripEvents.contains(type));
    return OutboxDraft(
      method: 'POST',
      path: '/driver/trips/$tripId/events',
      kind: OutboxKind.trip(type),
      tripId: tripId,
      title: '${tripEventTitles[type] ?? type}${routeName == null ? '' : ' · $routeName'}',
      body: {'type': type, 'deviceTime': _now(deviceTime)},
    );
  }

  /// Measurement body; `evidenceId` is patched in from the evidence upload it
  /// depends on when that has synced.
  static OutboxDraft measurement({
    required String shipmentId,
    required String? tripId,
    required String value,
    required String unit,
    required DateTime measuredAt,
    String? dcn,
    required String idempotencyKey,
  }) =>
      OutboxDraft(
        method: 'POST',
        path: '/shipments/$shipmentId/weight-measurements',
        kind: OutboxKind.measurement,
        shipmentId: shipmentId,
        tripId: tripId,
        dcn: dcn,
        title: 'Weight $value $unit',
        idempotencyKey: idempotencyKey,
        body: {
          'actualWeight': {'value': value, 'unit': unit},
          'measuredAtDevice': _now(measuredAt),
        },
      );

  static OutboxDraft evidence({
    required String shipmentId,
    required String? tripId,
    required String filePath,
    required String kind,
    required DateTime capturedAt,
    String? dcn,
    required String idempotencyKey,
  }) =>
      OutboxDraft(
        method: 'POST',
        path: '/evidence',
        kind: OutboxKind.evidence,
        shipmentId: shipmentId,
        tripId: tripId,
        dcn: dcn,
        filePath: filePath,
        title: 'Scale photo',
        idempotencyKey: idempotencyKey,
        body: {'fields': evidenceFields(kind, shipmentId, capturedAt)},
      );
}
