/// App-wide constants for the Dropzy Driver app.
class AppConfig {
  AppConfig._();

  /// Same Go backend as the customer app + admin.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://18.60.129.43:8080/api/v1',
  );

  static const String appName = 'Dropzy Driver';

  /// Demo OTP accepted by the reference build.
  static const String demoOtp = '1234';

  // Persisted keys
  static const String kAccessToken = 'accessToken';
  static const String kRefreshToken = 'refreshToken';
  static const String kMobile = 'mobile';
}
