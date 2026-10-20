/// App-wide constants for the Dropzy Driver app.
class AppConfig {
  AppConfig._();

  /// Same Go backend as the customer app + admin.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://16.112.168.63:8080/api/v1',
  );

  /// PRD v2 core contract (`--dart-define=CORE_API=true`).
  ///
  /// When true the app uses only the core endpoints documented in
  /// CLIENT_CONTRACTS.md (phone OTP, /driver/trips, /scan/resolve, custody
  /// events, server-side weight preview …) and the offline outbox. When false
  /// the legacy mock-backend screens below `lib/screens/` are used unchanged.
  static const bool coreApi = bool.fromEnvironment('CORE_API', defaultValue: false);

  static const String appName = 'Dropzy Driver';

  /// Demo OTP accepted by the reference build (legacy path only).
  static const String demoOtp = '1234';

  // Persisted keys
  static const String kAccessToken = 'accessToken';
  static const String kRefreshToken = 'refreshToken';
  static const String kMobile = 'mobile';

  // Core (CORE_API=true) keys.
  static const String kCoreAccessToken = 'core.accessToken';
  static const String kCoreRefreshToken = 'core.refreshToken';
  static const String kDeviceId = 'core.deviceId';
  static const String kLocalOwnerUserId = 'core.localOwnerUserId';
}
