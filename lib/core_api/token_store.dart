import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/constants.dart';

/// Access/refresh token persistence (CLIENT_CONTRACTS.md §1.3: secure storage).
abstract class TokenStore {
  Future<String?> accessToken();
  Future<String?> refreshToken();
  Future<void> save({required String accessToken, required String refreshToken});
  Future<void> clear();
}

/// Tokens in the platform keystore/keychain via flutter_secure_storage, with an
/// in-memory copy so every request does not hit the platform channel.
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  bool _loaded = false;
  String? _access;
  String? _refresh;

  Future<void> _load() async {
    if (_loaded) return;
    try {
      _access = await _storage.read(key: AppConfig.kCoreAccessToken);
      _refresh = await _storage.read(key: AppConfig.kCoreRefreshToken);
    } catch (_) {
      // Keystore unavailable/corrupted: behave as signed out.
      _access = null;
      _refresh = null;
    }
    _loaded = true;
  }

  @override
  Future<String?> accessToken() async {
    await _load();
    return _access;
  }

  @override
  Future<String?> refreshToken() async {
    await _load();
    return _refresh;
  }

  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    _access = accessToken;
    _refresh = refreshToken;
    _loaded = true;
    await _storage.write(key: AppConfig.kCoreAccessToken, value: accessToken);
    await _storage.write(key: AppConfig.kCoreRefreshToken, value: refreshToken);
  }

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _loaded = true;
    try {
      await _storage.delete(key: AppConfig.kCoreAccessToken);
      await _storage.delete(key: AppConfig.kCoreRefreshToken);
    } catch (_) {/* nothing to clear */}
  }
}

/// Volatile store (tests).
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore({String? access, String? refresh})
      : _access = access,
        _refresh = refresh;

  String? _access;
  String? _refresh;

  @override
  Future<String?> accessToken() async => _access;

  @override
  Future<String?> refreshToken() async => _refresh;

  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
  }
}
