import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/ride_provider.dart';
import 'providers/wallet_provider.dart';
import 'providers/safety_provider.dart';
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
        splash: (context) => _SplashWrapper(),
        onboarding: (context) => _OnboardingScreen(),
        login: (context) => _LoginScreen(),
        register: (context) => _RegisterScreen(),
        phoneVerification: (context) => _PhoneVerificationScreen(),
        home: (context) => _HomeScreen(),
        map: (context) => _MapScreen(),
        rideRequest: (context) => _RideRequestScreen(),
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

  static List<ChangeNotifierProvider> get providers => [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => RideProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider()),
        ChangeNotifierProvider(create: (_) => SafetyProvider()),
      ];
}

class _SplashWrapper extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (auth.isLoggedIn) {
            Navigator.pushReplacementNamed(context, AppRoutes.home);
          } else {
            Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
          }
        });
        return Scaffold(
          backgroundColor: Theme.of(context).primaryColor,
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.directions_car,
                  size: 80,
                  color: Colors.white,
                ),
                SizedBox(height: 16),
                Text(
                  'SafarRide',
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                SizedBox(height: 8),
                Text(
                  'Karachi ki Sawari',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                ),
                SizedBox(height: 32),
                CircularProgressIndicator(
                  color: Colors.white,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.directions_car, size: 100, color: Theme.of(context).primaryColor),
              SizedBox(height: 24),
              Text('Welcome to SafarRide', style: Theme.of(context).textTheme.displayMedium),
              SizedBox(height: 16),
              Text('Karachi ki apni ride service', style: Theme.of(context).textTheme.bodyLarge),
              SizedBox(height: 48),
              ElevatedButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.login),
                child: Text('Get Started'),
              ),
              SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.register),
                child: Text('Create Account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Login')),
      body: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(decoration: InputDecoration(labelText: 'Phone Number', prefixText: '+92 ')),
            SizedBox(height: 16),
            TextField(decoration: InputDecoration(labelText: 'Password'), obscureText: true),
            SizedBox(height: 24),
            Consumer<AuthProvider>(
              builder: (context, auth, _) => ElevatedButton(
                onPressed: auth.isLoading ? null : () => auth.login(context),
                child: auth.isLoading ? CircularProgressIndicator(color: Colors.white) : Text('Login'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.register),
              child: Text('Don\'t have an account? Register'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegisterScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();

    return Scaffold(
      appBar: AppBar(title: Text('Register')),
      body: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(controller: nameController, decoration: InputDecoration(labelText: 'Full Name')),
            SizedBox(height: 16),
            TextField(controller: phoneController, decoration: InputDecoration(labelText: 'Phone Number', prefixText: '+92 ')),
            SizedBox(height: 16),
            TextField(controller: emailController, decoration: InputDecoration(labelText: 'Email')),
            SizedBox(height: 16),
            TextField(controller: passwordController, decoration: InputDecoration(labelText: 'Password'), obscureText: true),
            SizedBox(height: 24),
            Consumer<AuthProvider>(
              builder: (context, auth, _) => ElevatedButton(
                onPressed: auth.isLoading ? null : () => auth.register(
                  context,
                  name: nameController.text,
                  phone: phoneController.text,
                  email: emailController.text,
                  password: passwordController.text,
                ),
                child: auth.isLoading ? CircularProgressIndicator(color: Colors.white) : Text('Register'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhoneVerificationScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Verify Phone')),
      body: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Enter OTP sent to your phone', style: Theme.of(context).textTheme.bodyLarge),
            SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(6, (index) => SizedBox(
                width: 48,
                child: TextField(
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 1,
                  decoration: InputDecoration(counterText: ''),
                ),
              )),
            ),
            SizedBox(height: 24),
            ElevatedButton(onPressed: () {}, child: Text('Verify')),
            TextButton(onPressed: () {}, child: Text('Resend OTP')),
          ],
        ),
      ),
    );
  }
}

class _HomeScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('SafarRide'),
          bottom: TabBar(
            tabs: [
              Tab(icon: Icon(Icons.home), text: 'Home'),
              Tab(icon: Icon(Icons.history), text: 'History'),
              Tab(icon: Icon(Icons.account_circle), text: 'Profile'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _HomeTab(),
            _RideHistoryTab(),
            _ProfileTab(),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => Navigator.pushNamed(context, AppRoutes.map),
          child: Icon(Icons.add_location),
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            child: ListTile(
              leading: Icon(Icons.location_on, color: Theme.of(context).primaryColor),
              title: Text('Pickup Location'),
              subtitle: Text('Set pickup location'),
              onTap: () => Navigator.pushNamed(context, AppRoutes.map),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.flag, color: Colors.red),
              title: Text('Drop Location'),
              subtitle: Text('Set drop location'),
              onTap: () => Navigator.pushNamed(context, AppRoutes.map),
            ),
          ),
          SizedBox(height: 24),
          Consumer<RideProvider>(
            builder: (context, ride, _) => ElevatedButton(
              onPressed: ride.isLoading ? null : () => Navigator.pushNamed(context, AppRoutes.rideRequest),
              child: ride.isLoading ? CircularProgressIndicator(color: Colors.white) : Text('Request Ride'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RideHistoryTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(child: Text('Ride History - Coming Soon'));
  }
}

class _ProfileTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).primaryColor,
              child: Icon(Icons.person, color: Colors.white),
            ),
            title: Text('John Doe'),
            subtitle: Text('john@example.com'),
          ),
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.wallet, color: Theme.of(context).primaryColor),
                title: Text('Wallet'),
                trailing: Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, AppRoutes.wallet),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.security, color: Theme.of(context).primaryColor),
                title: Text('Safety'),
                trailing: Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, AppRoutes.safety),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.settings, color: Theme.of(context).primaryColor),
                title: Text('Settings'),
                trailing: Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, AppRoutes.settings),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.help, color: Theme.of(context).primaryColor),
                title: Text('Support'),
                trailing: Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, AppRoutes.support),
              ),
            ],
          ),
        ),
        SizedBox(height: 16),
        Consumer<AuthProvider>(
          builder: (context, auth, _) => OutlinedButton(
            onPressed: auth.isLoading ? null : () => auth.logout(context),
            child: Text('Logout'),
          ),
        ),
      ],
    );
  }
}

class _MapScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Select Location')),
      body: Center(child: Text('Google Map - Coming Soon')),
    );
  }
}

class _RideRequestScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Request Ride')),
      body: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.local_taxi, color: Theme.of(context).primaryColor),
                        SizedBox(width: 12),
                        Text('Bike', style: Theme.of(context).textTheme.titleLarge),
                      ],
                    ),
                    SizedBox(height: 16),
                    Text('PKR 150 - 200', style: Theme.of(context).textTheme.displayMedium?.copyWith(color: Theme.of(context).primaryColor)),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.directions_car, color: Theme.of(context).primaryColor),
                        SizedBox(width: 12),
                        Text('Car', style: Theme.of(context).textTheme.titleLarge),
                      ],
                    ),
                    SizedBox(height: 16),
                    Text('PKR 300 - 450', style: Theme.of(context).textTheme.displayMedium?.copyWith(color: Theme.of(context).primaryColor)),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.airport_shuttle, color: Theme.of(context).primaryColor),
                        SizedBox(width: 12),
                        Text('Rickshaw', style: Theme.of(context).textTheme.titleLarge),
                      ],
                    ),
                    SizedBox(height: 16),
                    Text('PKR 100 - 150', style: Theme.of(context).textTheme.displayMedium?.copyWith(color: Theme.of(context).primaryColor)),
                  ],
                ),
              ),
            ),
            Spacer(),
            Consumer<RideProvider>(
              builder: (context, ride, _) => ElevatedButton(
                onPressed: ride.isLoading ? null : () => ride.requestRide(context),
                child: ride.isLoading ? CircularProgressIndicator(color: Colors.white) : Text('Confirm Ride'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotFoundScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Page Not Found')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('404 - Page Not Found', style: Theme.of(context).textTheme.headlineMedium),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.home),
              child: Text('Go Home'),
            ),
          ],
        ),
      ),
    );
  }
}