import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/core_services.dart';
import '../splash_screen.dart';
import 'login_screen.dart';
import 'trips_screen.dart';

/// Root of the CORE_API=true driver app (PRD v2 screens D1–D13).
class CoreDriverApp extends StatelessWidget {
  const CoreDriverApp({super.key, required this.services});
  final CoreServices services;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<CoreServices>.value(value: services),
        ChangeNotifierProvider<CoreSession>(create: (_) => CoreSession(services)..bootstrap()),
        ChangeNotifierProvider.value(value: services.connectivity),
        ChangeNotifierProvider.value(value: services.sync),
      ],
      child: MaterialApp(
        title: 'Dropzy Driver',
        debugShowCheckedModeBanner: false,
        theme: buildDropzyTheme(),
        home: const _CoreRootGate(),
      ),
    );
  }
}

class _CoreRootGate extends StatelessWidget {
  const _CoreRootGate();

  @override
  Widget build(BuildContext context) {
    final status = context.select<CoreSession, CoreAuthStatus>((s) => s.status);
    switch (status) {
      case CoreAuthStatus.unknown:
        return const SplashScreen();
      case CoreAuthStatus.signedIn:
        return const TripsScreen();
      case CoreAuthStatus.signedOut:
        return const CoreLoginScreen();
    }
  }
}
