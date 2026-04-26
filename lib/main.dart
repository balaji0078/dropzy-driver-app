import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'config/constants.dart';
import 'config/theme.dart';
import 'models/parcel.dart';
import 'providers/auth_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/bookings/walk_in_booking_screen.dart';
import 'screens/scanning/scan_screen.dart';
import 'screens/parcels/parcels_screen.dart';
import 'screens/parcels/parcel_detail_screen.dart';
import 'screens/route/route_screen.dart';
import 'screens/earnings/earnings_screen.dart';
import 'screens/profile/profile_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DropzyDriverApp());
}

class DropzyDriverApp extends StatelessWidget {
  const DropzyDriverApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        theme: AppTheme.getTheme(),
        home: _buildHome(),
        routes: {
          '/login': (context) => LoginScreen(),
          '/dashboard': (context) => MainNavigationScreen(),
          '/booking-form': (context) => WalkInBookingScreen(),
          '/scan': (context) => ScanScreen(),
          '/parcels': (context) => ParcelsScreen(),
          '/route': (context) => RouteScreen(),
          '/earnings': (context) => EarningsScreen(),
          '/profile': (context) => ProfileScreen(),
        },
        onGenerateRoute: (settings) {
          if (settings.name == '/parcel-detail') {
            final parcel = settings.arguments as Parcel;
            return MaterialPageRoute(
              builder: (context) => ParcelDetailScreen(parcel: parcel),
            );
          }
          return null;
        },
      ),
    );
  }

  Widget _buildHome() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        return FutureBuilder(
          future: authProvider.initialize(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (authProvider.isLoggedIn) {
              return MainNavigationScreen();
            } else {
              return LoginScreen();
            }
          },
        );
      },
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;

  final List<Widget> _screens = [
    DashboardScreen(),
    WalkInBookingScreen(),
    ScanScreen(),
    ParcelsScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() => _selectedIndex = index);
        },
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_box),
            label: 'Booking',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.qr_code),
            label: 'Scan',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping),
            label: 'Parcels',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
