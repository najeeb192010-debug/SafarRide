import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/ride_provider.dart';
import 'providers/ride_quote_provider.dart';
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
import 'screens/destination_screen.dart';
import 'screens/driver_registration_screen.dart';
import 'screens/driver_login_screen.dart';
import 'screens/driver_dashboard_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/route_preview_screen.dart';
import 'screens/scanning_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/vehicle_selection_screen.dart';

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
  static const String driverLogin = '/driver-login';
  static const String driverDashboard = '/driver-dashboard';
  static const String destination = '/destination';
  static const String vehicleSelection = '/vehicle-selection';
  static const String routePreview = '/route-preview';
  static const String scanning = '/scanning';
  static const String roleSelection = '/role-selection';
  static const String driverRegister = '/driver-register';

  static Map<String, WidgetBuilder> get routes => {
        splash: (context) => const SplashScreen(),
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
        driverLogin: (context) => const DriverLoginScreen(),
        driverDashboard: (context) => const DriverDashboardScreen(),
        destination: (context) => const DestinationScreen(),
        vehicleSelection: (context) => const VehicleSelectionScreen(),
        routePreview: (context) => const RoutePreviewScreen(),
        scanning: (context) => const ScanningScreen(),
        roleSelection: (context) => const RoleSelectionScreen(),
        driverRegister: (context) => const DriverRegistrationScreen(),
      };

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final String? name = settings.name;

    if (name == null) {
      return _fallbackRoute(settings);
    }

    switch (name) {
      case rideTracking:
        return _buildRideTrackingRoute(settings);

      default:
        final builder = routes[name];
        if (builder != null) {
          return MaterialPageRoute(
            builder: builder,
            settings: settings,
          );
        }
        return _fallbackRoute(settings);
    }
  }

  static Route<dynamic> _buildRideTrackingRoute(RouteSettings settings) {
    final args = settings.arguments;
    String? rideId;
    Map<String, dynamic>? initialArgs;

    if (args is Map<String, dynamic>) {
      rideId = args['rideId'] as String?;
      initialArgs = args;
    } else if (args is String) {
      rideId = args;
      initialArgs = <String, dynamic>{'rideId': args};
    }

    return MaterialPageRoute(
      builder: (context) => RideTrackingScreen(
        rideId: rideId,
        initialArgs: initialArgs,
      ),
      settings: settings,
    );
  }

  static Route<dynamic> _fallbackRoute(RouteSettings settings) {
    return MaterialPageRoute(
      builder: (context) => _FallbackScreen(
        requestedRoute: settings.name,
        routeArgs: settings.arguments,
      ),
      settings: settings,
    );
  }

  static List<ChangeNotifierProvider<dynamic>> get providers => [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<RideProvider>(create: (_) => RideProvider()),
        ChangeNotifierProvider<RideQuoteProvider>(
            create: (_) => RideQuoteProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => WalletProvider()),
        ChangeNotifierProvider<SafetyProvider>(create: (_) => SafetyProvider()),
      ];
}

class _FallbackScreen extends StatelessWidget {
  final String? requestedRoute;
  final dynamic routeArgs;

  const _FallbackScreen({
    this.requestedRoute,
    this.routeArgs,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.route_outlined,
                size: 80,
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.5),
              ),
              const SizedBox(height: 24),
              Text(
                'Page Not Found',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'The route "$requestedRoute" does not exist.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
                    ),
                textAlign: TextAlign.center,
              ),
              if (routeArgs != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Arguments: $routeArgs',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                          fontFamily: 'monospace',
                        ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.splash,
                  (route) => false,
                ),
                icon: const Icon(Icons.home),
                label: const Text('Go to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
