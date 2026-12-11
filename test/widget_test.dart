import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/main.dart';

void main() {
  testWidgets('SafarRideApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SafarRideApp());
    await tester.pump();
    expect(find.byType(SafarRideApp), findsOneWidget);
  });
}
