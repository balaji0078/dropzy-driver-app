import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/constants.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'connectivity.dart';
import 'copy.dart';
import 'driver_api.dart';
import 'local/cache_store.dart';
import 'local/local_db.dart';
import 'local/outbox_store.dart';
import 'local/photo_store.dart';
import 'local/sync_engine.dart';
import 'models.dart';
import 'token_store.dart';

/// Wiring for the CORE_API=true app: one API client, one SQLite database,
/// one outbox engine.
class CoreServices {
  CoreServices._({
    required this.prefs,
    required this.tokens,
    required this.api,
    required this.auth,
    required this.driver,
    required this.db,
    required this.cache,
    required this.outbox,
    required this.sync,
    required this.photos,
    required this.connectivity,
  });

  final SharedPreferences prefs;
  final TokenStore tokens;
  final CoreApiClient api;
  final AuthApi auth;
  final DriverApi driver;
  final LocalDb db;
  final CacheStore cache;
  final OutboxStore outbox;
  final SyncEngine sync;
  final PhotoStore photos;
  final ConnectivityMonitor connectivity;

  /// Stable install id sent as `X-Device-Id` and in the OTP verify `device`.
  String get deviceId {
    var id = prefs.getString(AppConfig.kDeviceId);
    if (id == null || id.isEmpty) {
      id = const Uuid().v4();
      prefs.setString(AppConfig.kDeviceId, id);
    }
    return id;
  }

  static Future<CoreServices> create() async {
    final prefs = await SharedPreferences.getInstance();
    final tokens = SecureTokenStore();
    final connectivity = ConnectivityMonitor();
    late CoreServices self;
    final api = CoreApiClient(
      baseUrl: AppConfig.apiBaseUrl,
      tokens: tokens,
      deviceId: () async => self.deviceId,
    );
    api.onReachability = connectivity.reportReachable;
    final db = await LocalDb.open();
    final cache = CacheStore(db);
    final outbox = OutboxStore(db);
    final driver = DriverApi(api);
    final sync = SyncEngine(
      store: outbox,
      api: api,
      cache: cache,
      onRejected: (item, e) async {
        // §3.6: a rejected record refreshes the shipment it was about.
        if (item.shipmentId != null) {
          final s = await driver.shipment(item.shipmentId!);
          await cache.putShipment(s.raw);
        } else if (item.tripId != null) {
          final m = await driver.manifest(item.tripId!);
          await cache.putManifest(item.tripId!, m.raw, m.serverTime);
        }
      },
    );
    self = CoreServices._(
      prefs: prefs,
      tokens: tokens,
      api: api,
      auth: AuthApi(api),
      driver: driver,
      db: db,
      cache: cache,
      outbox: outbox,
      sync: sync,
      photos: PhotoStore(),
      connectivity: connectivity,
    );
    connectivity.onRegained = () => sync.retryNow();
    await connectivity.start();
    await cache.purgeExpired();
    for (final f in await outbox.purgeSynced(const Duration(hours: 24))) {
      await self.photos.delete(f);
    }
    return self;
  }
}

enum CoreAuthStatus { unknown, signedOut, signedIn }

/// Driver session (D1): OTP login, role check, token lifecycle.
class CoreSession extends ChangeNotifier {
  CoreSession(this.s) {
    s.api.onSessionEnded = _sessionEnded;
  }

  final CoreServices s;
  static const _kMe = 'core.me';

  CoreAuthStatus status = CoreAuthStatus.unknown;
  Me? me;

  /// Message for the login screen (session ended / not a driver).
  String? notice;

  OtpChallenge? challenge;
  String? phone;

  Future<void> bootstrap() async {
    final token = await s.tokens.accessToken();
    if (token == null || token.isEmpty) {
      _set(CoreAuthStatus.signedOut);
      return;
    }
    try {
      me = await s.auth.me();
      await s.prefs.setString(_kMe, jsonEncode(me!.toJson()));
    } on SessionEndedException {
      return; // _sessionEnded already moved to login
    } on CoreApiException catch (e) {
      if (e.isNetwork || e.isServerError) {
        // Offline start: keep working from the cache with the last profile.
        me = _cachedMe();
      }
      if (me == null) {
        await s.tokens.clear();
        _set(CoreAuthStatus.signedOut);
        return;
      }
    }
    if (!me!.isDriver) {
      notice = DriverCopy.notADriver;
      try {
        await s.auth.logout();
      } catch (_) {/* best effort */}
      await _signOutLocally();
      return;
    }
    await _signedIn();
  }

  Me? _cachedMe() {
    final raw = s.prefs.getString(_kMe);
    if (raw == null) return null;
    try {
      return Me.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<OtpChallenge> requestOtp(String phoneNumber) async {
    phone = phoneNumber;
    challenge = await s.auth.requestOtp(phoneNumber);
    notice = null;
    notifyListeners();
    return challenge!;
  }

  /// Throws [CoreApiException] (OTP errors) or a [CoreApiException] with code
  /// NOT_A_DRIVER / MFA_REQUIRED carrying the exact copy.
  Future<void> verify(String code) async {
    final c = challenge;
    if (c == null || phone == null) throw StateError('Request an OTP first');
    final result = await s.auth.verifyOtp(
        challengeId: c.challengeId, phone: phone!, code: code, deviceId: s.deviceId);
    if (result.mfaRequired || result.accessToken == null) {
      throw CoreApiException(
          statusCode: 401, code: 'MFA_REQUIRED', message: DriverCopy.mfaNotSupported);
    }
    await s.tokens.save(
        accessToken: result.accessToken!, refreshToken: result.refreshToken ?? '');
    s.api.sessionStarted();
    final user = result.user ?? await s.auth.me();
    if (!user.isDriver) {
      try {
        await s.auth.logout();
      } catch (_) {}
      await s.tokens.clear();
      notice = DriverCopy.notADriver;
      _set(CoreAuthStatus.signedOut);
      throw CoreApiException(statusCode: 403, code: 'NOT_A_DRIVER', message: DriverCopy.notADriver);
    }
    // Local cache/outbox belong to one driver: wipe if someone else used
    // this device before.
    final prev = s.prefs.getString(AppConfig.kLocalOwnerUserId);
    if (prev != null && prev != user.id) await s.db.wipe();
    await s.prefs.setString(AppConfig.kLocalOwnerUserId, user.id);
    me = user;
    await s.prefs.setString(_kMe, jsonEncode(user.toJson()));
    challenge = null;
    notice = null;
    await _signedIn();
  }

  Future<void> _signedIn() async {
    _set(CoreAuthStatus.signedIn);
    await s.sync.start();
  }

  /// Manual logout. [discardUnsynced] wipes the outbox and caches.
  Future<void> logout({bool discardUnsynced = false}) async {
    try {
      await s.auth.logout();
    } catch (_) {/* best effort */}
    if (discardUnsynced) {
      await s.db.wipe();
      await s.prefs.remove(AppConfig.kLocalOwnerUserId);
    }
    await _signOutLocally();
  }

  Future<void> _signOutLocally() async {
    s.sync.stop();
    await s.tokens.clear();
    await s.prefs.remove(_kMe);
    me = null;
    _set(CoreAuthStatus.signedOut);
  }

  void _sessionEnded() {
    s.sync.stop();
    me = null;
    notice = SessionEndedException.sessionEndedMessage;
    _set(CoreAuthStatus.signedOut);
  }

  void _set(CoreAuthStatus st) {
    status = st;
    notifyListeners();
  }
}
