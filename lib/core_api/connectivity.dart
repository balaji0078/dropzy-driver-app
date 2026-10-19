import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Online = the device has a network AND the last request reached the server.
class ConnectivityMonitor extends ChangeNotifier {
  ConnectivityMonitor({Connectivity? connectivity}) : _c = connectivity;

  final Connectivity? _c;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _deviceOnline = true;
  bool _serverReachable = true;

  /// Fired when connectivity comes back (sync the outbox, refresh screens).
  VoidCallback? onRegained;

  bool get online => _deviceOnline && _serverReachable;
  bool get offline => !online;

  Future<void> start() async {
    final c = _c ?? Connectivity();
    try {
      _apply(await c.checkConnectivity(), notify: false);
    } catch (_) {/* plugin unavailable: assume online */}
    _sub = c.onConnectivityChanged.listen((r) => _apply(r), onError: (_) {});
  }

  void _apply(List<ConnectivityResult> r, {bool notify = true}) {
    final was = online;
    _deviceOnline = r.any((x) => x != ConnectivityResult.none);
    if (_deviceOnline) _serverReachable = true; // give the server a fresh chance
    if (notify && was != online) notifyListeners();
    if (!was && online) onRegained?.call();
  }

  /// Fed by the API client after every request.
  void reportReachable(bool reachable) {
    if (_serverReachable == reachable) return;
    final was = online;
    _serverReachable = reachable;
    if (was != online) notifyListeners();
    if (!was && online) onRegained?.call();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
