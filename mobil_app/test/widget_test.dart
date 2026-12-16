import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/main.dart';

void main() {
  testWidgets('Smart Assistive App loads successfully', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SmartAssistiveApp());

    expect(find.text('Dashboard'), findsNWidgets(2));
    expect(find.text('SMART ASSISTIVE'), findsOneWidget);
  });
}
