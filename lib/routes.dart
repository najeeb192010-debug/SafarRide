import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/ride_provider.dart';
import 'providers/wallet_provider.dart';
import 'providers/safety_provider.dart';
import 'screens/onboarding_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/phone_verification_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/ride_request_screen.dart';
import 'screens/ride_tracking_screen.dart';
import 'screens/ride_history_screen.dart';
import 'screens/wallet_screen.dart';
import 'screens/add_money_screen.dart';
import 'screens/payment_methods_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/safety_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/support_screen.dart';
import 'screens/emergency_contacts_screen.dart';
import 'screens/driver_registration_screen.dart';
import 'screens/driver_dashboard_screen.dart';

class AppRoutes {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String phoneVerification = '/phone-verification';
  static const String home = '/home';
  static const String map = '/map';
  static const String rideRequest = '/ride-request';
  static const String rideTracking = '/ride-tracking';
  static const String rideHistory = '/ride-history';
  static const String wallet = '/wallet';
  static const String addMoney = '/add-money';
  static const String paymentMethods = '/payment-methods';
  static const String safety = '/safety';
  static const String emergencyContacts = '/emergency-contacts';
  static const String profile = '/profile';
  static const String settings = '/settings';
  static const String notifications = '/notifications';
  static const String support = '/support';
  static const String driverRegistration = '/driver-registration';
  static const String driverDashboard = '/driver-dashboard';

  static Map<String, WidgetBuilder> get routes => {
        splash: (context) => const _SplashWrapper(),
        onboarding: (context) => OnboardingScreen(),
        login: (context) => const LoginScreen(),
        register: (context) => const RegisterScreen(),
        phoneVerification: (context) => const PhoneVerificationScreen(),
        home: (context) => const HomeScreen(),
        map: (context) => const MapScreen(),
        rideRequest: (context) => const RideRequestScreen(),
        rideTracking: (context) => const RideTrackingScreen(),
        rideHistory: (context) => const RideHistoryScreen(),
        wallet: (context) => const WalletScreen(),
        addMoney: (context) => const AddMoneyScreen(),
        paymentMethods: (context) => const PaymentMethodsScreen(),
        safety: (context) => const SafetyScreen(),
        profile: (context) => const ProfileScreen(),
        settings: (context) => const SettingsScreen(),
        notifications: (context) => const NotificationsScreen(),
        support: (context) => const SupportScreen(),
        emergencyContacts: (context) => const EmergencyContactsScreen(),
        driverRegistration: (context) => const DriverRegistrationScreen(),
        driverDashboard: (context) => const DriverDashboardScreen(),
      };

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case rideTracking:
        final args = settings.arguments as Map<String, dynamic>?;
        return MaterialPageRoute(
          builder: (context) => RideTrackingScreen(
            rideId: args?['rideId'],
            initialArgs: args,
          ),
          settings: settings,
        );
      default:
        return MaterialPageRoute(
          builder: (context) => _NotFoundScreen(),
          settings: settings,
        );
    }
  }

  static List<ChangeNotifierProvider<dynamic>> get providers => [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<RideProvider>(create: (_) => RideProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => WalletProvider()),
        ChangeNotifierProvider<SafetyProvider>(create: (_) => SafetyProvider()),
      ];
}

class _SplashWrapper extends StatefulWidget {
  const _SplashWrapper();

  @override
  State<_SplashWrapper> createState() => _SplashWrapperState();
}

class _SplashWrapperState extends State<_SplashWrapper> {
  bool _didNavigate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didNavigate) return;
      _didNavigate = true;
      bool isLoggedIn = false;
      try {
        isLoggedIn = context.read<AuthProvider>().isLoggedIn;
      } catch (_) {
        isLoggedIn = false;
      }
      Navigator.pushReplacementNamed(
        context,
        isLoggedIn ? AppRoutes.home : AppRoutes.onboarding,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).primaryColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.directions_car,
              size: 80,
              color: Colors.white,
            ),
            const SizedBox(height: 16),
            Text(
              'SafarRide',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotFoundScreen extends StatelessWidget {
  const _NotFoundScreen();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('Not Found')));
  }
}
