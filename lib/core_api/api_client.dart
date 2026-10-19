import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'api_error.dart';
import 'token_store.dart';

/// Successful core response (`{"data": ..., "meta": ...}` unwrapped).
class CoreResponse {
  CoreResponse({
    required this.statusCode,
    required this.data,
    this.meta,
    this.replayed = false,
    this.correlationId,
  });

  final int statusCode;
  final dynamic data;
  final Map<String, dynamic>? meta;

  /// `Idempotent-Replayed: true` — the server returned the stored response of
  /// an earlier request with the same Idempotency-Key (treated as success).
  final bool replayed;
  final String? correlationId;

  Map<String, dynamic> get map =>
      data is Map ? (data as Map).cast<String, dynamic>() : <String, dynamic>{};

  List<dynamic> get list => data is List ? data as List : const [];
}

/// Multipart file part for `POST /evidence`.
class UploadFile {
  const UploadFile({required this.field, required this.path, this.filename});
  final String field;
  final String path;
  final String? filename;
}

/// HTTP client for the PRD v2 core API (CLIENT_CONTRACTS.md §1).
///
/// * 15 s timeout per request; transport failures become
///   [CoreApiException.network].
/// * Every mutating call outside `/auth/*` carries `Idempotency-Key`; callers
///   pass the key created when the user action was created and reuse it for
///   retries (the client generates one only if none was given, and reuses it
///   for its own refresh-and-retry).
/// * `X-Correlation-Id: corr_<20 hex>` per request and `X-Device-Id`.
/// * Error envelope → [CoreApiException]. 401 UNAUTHENTICATED → one
///   single-flight `POST /auth/refresh` shared by concurrent callers, then one
///   retry; SESSION_REVOKED / failed refresh → [onSessionEnded] and
///   [SessionEndedException].
class CoreApiClient {
  CoreApiClient({
    required this.baseUrl,
    required this.tokens,
    http.Client? httpClient,
    Future<String> Function()? deviceId,
    this.timeout = const Duration(seconds: 15),
    Random? random,
  })  : _http = httpClient ?? http.Client(),
        _deviceId = deviceId,
        _random = random ?? Random.secure();

  final String baseUrl;
  final TokenStore tokens;
  final Duration timeout;
  final http.Client _http;
  final Future<String> Function()? _deviceId;
  final Random _random;

  /// Called once when the session cannot be recovered.
  void Function()? onSessionEnded;

  /// Called with `true` after any HTTP response and `false` after a transport
  /// failure (drives the offline banner together with connectivity_plus).
  void Function(bool reachable)? onReachability;

  Future<bool>? _refreshing;
  bool _sessionEnded = false;

  static const _uuid = Uuid();

  /// A new idempotency key (UUID v4) for a new user action.
  static String newIdempotencyKey() => _uuid.v4();

  /// `corr_` + 20 random hex characters.
  String newCorrelationId() {
    const hex = '0123456789abcdef';
    final b = StringBuffer('corr_');
    for (var i = 0; i < 20; i++) {
      b.write(hex[_random.nextInt(16)]);
    }
    return b.toString();
  }

  /// Resets the "session ended" latch after a new login.
  void sessionStarted() => _sessionEnded = false;

  Uri uri(String path, [Map<String, String>? query]) {
    final u = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return u;
    return u.replace(queryParameters: {...u.queryParameters, ...query});
  }

  Future<CoreResponse> get(String path, {Map<String, String>? query, bool auth = true}) =>
      send('GET', path, query: query, auth: auth);

  Future<CoreResponse> post(String path,
          {Object? body, String? idempotencyKey, bool auth = true}) =>
      send('POST', path, body: body, idempotencyKey: idempotencyKey, auth: auth);

  /// Multipart POST (evidence upload).
  Future<CoreResponse> postMultipart(
    String path, {
    required Map<String, String> fields,
    required UploadFile file,
    String? idempotencyKey,
  }) =>
      send('POST', path, fields: fields, file: file, idempotencyKey: idempotencyKey);

  /// Generic request used by the services and by the offline outbox.
  Future<CoreResponse> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Map<String, String>? fields,
    UploadFile? file,
    String? idempotencyKey,
    bool auth = true,
  }) async {
    final m = method.toUpperCase();
    final needsKey = m != 'GET' && !path.startsWith('/auth/');
    final key = needsKey ? (idempotencyKey ?? newIdempotencyKey()) : idempotencyKey;
    final req = _Req(m, path, query, body, fields, file, key, auth);

    final tokenUsed = auth ? await tokens.accessToken() : null;
    var res = await _sendOnce(req, tokenUsed);
    if (res.statusCode == 401 && auth) {
      final err = _errorFrom(res);
      if (err.code == 'SESSION_REVOKED') {
        await _endSession();
        throw SessionEndedException(correlationId: err.correlationId);
      }
      // Another request may already have rotated the token while this one was
      // in flight: retry with the new token without refreshing again.
      final current = await tokens.accessToken();
      final recovered =
          (current != null && current != tokenUsed) ? true : await _refreshSingleFlight();
      if (!recovered) {
        await _endSession();
        throw SessionEndedException(correlationId: err.correlationId);
      }
      res = await _sendOnce(req, await tokens.accessToken());
      if (res.statusCode == 401) {
        await _endSession();
        throw SessionEndedException(correlationId: _errorFrom(res).correlationId);
      }
    }
    return _handle(res);
  }

  // ─── internals ───

  Future<http.Response> _sendOnce(_Req r, String? token) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'X-Correlation-Id': newCorrelationId(),
      if (_deviceId != null) 'X-Device-Id': await _deviceId(),
      if (r.auth && token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (r.idempotencyKey != null) 'Idempotency-Key': r.idempotencyKey!,
    };
    try {
      final http.BaseRequest request;
      if (r.file != null) {
        final mp = http.MultipartRequest(r.method, uri(r.path, r.query))
          ..headers.addAll(headers)
          ..fields.addAll(r.fields ?? const {});
        mp.files.add(await http.MultipartFile.fromPath(r.file!.field, r.file!.path,
            filename: r.file!.filename));
        request = mp;
      } else {
        final rq = http.Request(r.method, uri(r.path, r.query))..headers.addAll(headers);
        if (r.body != null) {
          rq.headers['Content-Type'] = 'application/json; charset=utf-8';
          rq.body = jsonEncode(r.body);
        }
        request = rq;
      }
      final streamed = await _http.send(request).timeout(timeout);
      final res = await http.Response.fromStream(streamed).timeout(timeout);
      onReachability?.call(true);
      return res;
    } catch (_) {
      onReachability?.call(false);
      throw CoreApiException.network();
    }
  }

  Future<bool> _refreshSingleFlight() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final rt = await tokens.refreshToken();
    if (rt == null || rt.isEmpty) return false;
    final res = await _sendOnce(
      _Req('POST', '/auth/refresh', null, {'refreshToken': rt}, null, null, null, false),
      null,
    );
    // A server outage is not a reason to log the driver out.
    if (res.statusCode >= 500 || res.statusCode == 429) throw _errorFrom(res);
    if (res.statusCode < 200 || res.statusCode >= 300) return false;
    final data = _decode(res.body);
    final d = (data is Map && data['data'] is Map) ? data['data'] as Map : data;
    if (d is! Map) return false;
    final access = d['accessToken']?.toString();
    final refresh = d['refreshToken']?.toString() ?? rt;
    if (access == null || access.isEmpty) return false;
    await tokens.save(accessToken: access, refreshToken: refresh);
    return true;
  }

  Future<void> _endSession() async {
    if (_sessionEnded) return;
    _sessionEnded = true;
    await tokens.clear();
    onSessionEnded?.call();
  }

  CoreResponse _handle(http.Response res) {
    final corr = res.headers['x-correlation-id'];
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = _decode(res.body);
      dynamic data = decoded;
      Map<String, dynamic>? meta;
      if (decoded is Map && decoded.containsKey('data')) {
        data = decoded['data'];
        if (decoded['meta'] is Map) meta = (decoded['meta'] as Map).cast<String, dynamic>();
      }
      return CoreResponse(
        statusCode: res.statusCode,
        data: data,
        meta: meta,
        replayed: (res.headers['idempotent-replayed'] ?? '').toLowerCase() == 'true',
        correlationId: corr,
      );
    }
    throw _errorFrom(res);
  }

  CoreApiException _errorFrom(http.Response res) {
    final decoded = _decode(res.body);
    final corr = res.headers['x-correlation-id'];
    if (decoded is Map && decoded['error'] is Map) {
      final e = (decoded['error'] as Map).cast<String, dynamic>();
      return CoreApiException(
        statusCode: res.statusCode,
        code: e['code']?.toString() ?? 'HTTP_${res.statusCode}',
        message: e['message']?.toString() ?? 'Request failed (${res.statusCode}).',
        details: e['details'] is Map ? (e['details'] as Map).cast<String, dynamic>() : null,
        correlationId: e['correlationId']?.toString() ?? corr,
      );
    }
    return CoreApiException(
      statusCode: res.statusCode,
      code: res.statusCode >= 500 ? 'SERVICE_UNAVAILABLE' : 'HTTP_${res.statusCode}',
      message: 'Request failed (${res.statusCode}).',
      correlationId: corr,
    );
  }

  static dynamic _decode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}

class _Req {
  _Req(this.method, this.path, this.query, this.body, this.fields, this.file, this.idempotencyKey,
      this.auth);
  final String method;
  final String path;
  final Map<String, String>? query;
  final Object? body;
  final Map<String, String>? fields;
  final UploadFile? file;
  final String? idempotencyKey;
  final bool auth;
}
