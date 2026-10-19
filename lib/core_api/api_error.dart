/// Typed error for the PRD v2 core API (error envelope, CLIENT_CONTRACTS.md §1.2).
///
/// `{"error":{"code","message","correlationId","details"}}` is mapped 1:1.
/// Transport failures (no HTTP response: offline, DNS, TLS, timeout) use
/// [statusCode] 0 and [code] [CoreApiException.networkCode].
class CoreApiException implements Exception {
  CoreApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    Map<String, dynamic>? details,
    this.correlationId,
  }) : details = details ?? const {};

  factory CoreApiException.network([String? message]) => CoreApiException(
        statusCode: 0,
        code: networkCode,
        message: message ?? 'Cannot reach the server. Check your connection.',
      );

  static const String networkCode = 'NETWORK_ERROR';

  final int statusCode;
  final String code;
  final String message;
  final Map<String, dynamic> details;
  final String? correlationId;

  bool get isNetwork => statusCode == 0;
  bool get isServerError => statusCode >= 500;
  bool get isUnauthorized => statusCode == 401;

  /// `details.reason` (e.g. OUT_OF_ORDER, PAYLOAD_MISMATCH, WRONG_CODE).
  String? get reason => details['reason']?.toString();

  @override
  String toString() => 'CoreApiException($statusCode $code: $message)';
}

/// Thrown after the session could not be recovered (401 SESSION_REVOKED or a
/// failed refresh). The UI returns to login with [sessionEndedMessage].
class SessionEndedException extends CoreApiException {
  SessionEndedException({super.correlationId})
      : super(statusCode: 401, code: 'SESSION_REVOKED', message: sessionEndedMessage);

  static const String sessionEndedMessage = 'Your session has ended. Please log in again.';
}
