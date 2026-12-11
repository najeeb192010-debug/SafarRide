import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_theme.dart';
import 'routes.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SafarRideApp());
}

class SafarRideApp extends StatelessWidget {
  const SafarRideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: AppRoutes.providers,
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
