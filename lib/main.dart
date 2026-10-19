import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/constants.dart';
import 'core/theme.dart';
import 'core_api/core_services.dart';
import 'state/services.dart';
import 'state/auth_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/v2/core_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: DropzyColors.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // PRD v2 core contract (--dart-define=CORE_API=true): core endpoints only,
  // offline outbox, server-side weight/payment decisions.
  if (AppConfig.coreApi) {
    final services = await CoreServices.create();
    runApp(CoreDriverApp(services: services));
    return;
  }

  // Legacy mock-backend build (CORE_API=false, default).
  final services = Services();

  runApp(
    MultiProvider(
      providers: [
        Provider<Services>.value(value: services),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(services)..bootstrap(),
        ),
      ],
      child: const DriverApp(),
    ),
  );
}

class DriverApp extends StatelessWidget {
  const DriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dropzy Driver',
      debugShowCheckedModeBanner: false,
      theme: buildDropzyTheme(),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    switch (auth.status) {
      case AuthStatus.unknown:
        return const SplashScreen();
      case AuthStatus.authenticated:
        return const DashboardScreen();
      case AuthStatus.unauthenticated:
        return const LoginScreen();
    }
  }
}
