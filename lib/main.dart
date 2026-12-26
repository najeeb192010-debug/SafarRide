import 'package:firebase_core/firebase_core.dart';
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

bool _firebaseInitFailed = false;
String _firebaseInitError = '';

Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp();
  } on FirebaseException catch (e) {
    _firebaseInitFailed = true;
    _firebaseInitError = e.message ?? 'Firebase initialization failed';
  } catch (e) {
    _firebaseInitFailed = true;
    _firebaseInitError = e.toString();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeFirebase();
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
    if (_firebaseInitFailed) {
      return MaterialApp(
        title: 'SafarRide',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Firebase initialization failed',
                    style:
                        AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _firebaseInitError,
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<RideProvider>(create: (_) => RideProvider()),
        ChangeNotifierProvider<RideQuoteProvider>(
            create: (_) => RideQuoteProvider()),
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
