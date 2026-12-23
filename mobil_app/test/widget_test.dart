import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_assisitive_device/main.dart';

void main() {
  testWidgets('Smart Assistive App loads successfully', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmartAssistiveApp());
    await tester.pump();
    expect(find.text('Offline'), findsOneWidget);

    expect(find.text('Dashboard'), findsNWidgets(2));
    expect(find.text('SMART ASSISTIVE'), findsOneWidget);
  });
}
