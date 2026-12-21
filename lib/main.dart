import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'app_theme.dart';
import 'routes.dart';
import 'providers/auth_provider.dart';
import 'providers/ride_provider.dart';
import 'providers/ride_quote_provider.dart';
import 'providers/wallet_provider.dart';
import 'providers/safety_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'UI Error: ${details.exceptionAsString()}',
            style: const TextStyle(color: Colors.red, fontSize: 13),
          ),
        ),
      ),
    );
  };
  runApp(const SafarRideApp());
}

class SafarRideApp extends StatelessWidget {
  const SafarRideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<RideProvider>(create: (_) => RideProvider()),
        ChangeNotifierProvider<RideQuoteProvider>(create: (_) => RideQuoteProvider()),
        ChangeNotifierProvider<WalletProvider>(create: (_) => WalletProvider()),
        ChangeNotifierProvider<SafetyProvider>(create: (_) => SafetyProvider()),
      ],
      child: MaterialApp(
        title: 'SafarRide',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        initialRoute: AppRoutes.splash,
        routes: AppRoutes.routes,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
