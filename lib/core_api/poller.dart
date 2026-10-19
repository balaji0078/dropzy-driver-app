import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'api_error.dart';

/// Screen polling (CLIENT_CONTRACTS.md §1.9): pauses while the app is in the
/// background, fetches once immediately on resume, and backs off ×2 (max
/// 60 s) after consecutive network errors.
class Poller with WidgetsBindingObserver {
  Poller({required this.interval, required this.task, this.maxBackoff = const Duration(seconds: 60)});

  /// Current interval (may change, e.g. 5 s while a payment is pending).
  final Duration Function() interval;
  final Future<void> Function() task;
  final Duration maxBackoff;

  Timer? _timer;
  Future<void>? _inFlight;
  bool _active = false;
  bool _foreground = true;
  int _networkErrors = 0;

  void start() {
    if (_active) return;
    _active = true;
    WidgetsBinding.instance.addObserver(this);
    refreshNow();
  }

  void stop() {
    _active = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  /// Fetch now (pull-to-refresh, after an action) and reschedule.
  Future<void> refreshNow() => _inFlight ??= _tick().whenComplete(() => _inFlight = null);

  /// Re-arm the timer with the current [interval] (e.g. after it changed).
  void reschedule() => _schedule();

  Future<void> _tick() async {
    _timer?.cancel();
    if (!_active) return;
    try {
      await task();
      _networkErrors = 0;
    } on CoreApiException catch (e) {
      if (e.isNetwork || e.isServerError) _networkErrors++;
    } catch (_) {/* screen shows its own error */}
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_active || !_foreground) return;
    var d = interval();
    if (_networkErrors > 0) {
      final cap = d > maxBackoff ? d : maxBackoff;
      final ms = d.inMilliseconds * pow(2, min(_networkErrors, 6)).toInt();
      d = Duration(milliseconds: min(ms, cap.inMilliseconds));
    }
    _timer = Timer(d, refreshNow);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_foreground) {
        _foreground = true;
        refreshNow();
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _foreground = false;
      _timer?.cancel();
    }
  }
}
