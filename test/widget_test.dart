import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/main.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('SafarRideApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SafarRideApp());
    await tester.pump();
    expect(find.byType(SafarRideApp), findsOneWidget);
  });
}
