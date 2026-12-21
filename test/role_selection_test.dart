import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/screens/role_selection_screen.dart';
import 'package:safarride/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

void main() {
  group('RoleSelectionScreen', () {
    testWidgets('renders role cards', (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            home: RoleSelectionScreen(),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Auth Screen')),
            ),
          ),
        ),
      );

      expect(find.text('Passenger'), findsOneWidget);
      expect(find.text('Driver'), findsOneWidget);
      expect(find.text('Book a ride fast across Karachi'), findsOneWidget);
      expect(find.text('Drive with SafarRide & earn'), findsOneWidget);
    });

    testWidgets('selecting Passenger sets auth selectedRole to passenger',
        (WidgetTester tester) async {
      AuthProvider? capturedAuth;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedAuth = context.read<AuthProvider>();
                return RoleSelectionScreen();
              },
            ),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Auth Screen')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(capturedAuth, isNotNull);
      expect(capturedAuth!.selectedRole, 'passenger');

      await tester.tap(find.text('Passenger').first);
      await tester.pumpAndSettle();

      expect(capturedAuth!.selectedRole, 'passenger');
    });

    testWidgets('selecting Driver sets auth selectedRole to driver',
        (WidgetTester tester) async {
      AuthProvider? capturedAuth;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedAuth = context.read<AuthProvider>();
                return RoleSelectionScreen();
              },
            ),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Auth Screen')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(capturedAuth, isNotNull);
      expect(capturedAuth!.selectedRole, 'passenger');

      await tester.tap(find.text('Driver').first);
      await tester.pumpAndSettle();

      expect(capturedAuth!.selectedRole, 'driver');
    });

    testWidgets('no error shown initially', (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthProvider()),
          ],
          child: MaterialApp(
            home: RoleSelectionScreen(),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Auth Screen')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('Authenticated session bypass', () {
    testWidgets('role selection screen renders with driver preselected',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
                create: (_) => AuthProvider()..setSelectedRole('driver')),
          ],
          child: MaterialApp(
            home: RoleSelectionScreen(),
            onGenerateRoute: (settings) => MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Auth Screen')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Driver'), findsOneWidget);
    });
  });
}
