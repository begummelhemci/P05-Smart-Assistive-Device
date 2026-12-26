import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_assisitive_device/main.dart';

// Valid BLE v1 frame: DANGER, low battery, 85 cm, tilt 12.3°, 3726 mV.
List<int> frame({int mv = 3726}) {
  final data = ByteData(16)
    ..setUint8(0, 1)
    ..setUint8(1, 2)
    ..setUint8(2, 2)
    ..setUint8(3, 255)
    ..setUint16(4, 850, Endian.little)
    ..setUint16(6, 123, Endian.little)
    ..setUint16(8, mv, Endian.little);
  return data.buffer.asUint8List();
}

void main() {
  // The state class is private, but its methods can be called dynamically.
  Future<dynamic> openApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmartAssistiveApp(useSimulatedBattery: false));
    await tester.pump();
    final dynamic state = tester.state(find.byType(HomeScreen));
    state.vibrationEnabled = false; // no vibration plugin in tests
    return state;
  }

  FilledButton tripButton(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );

  Color? statusColor(WidgetTester tester, String label) =>
      tester.widget<Text>(find.text(label)).style?.color;

  void expectLive(WidgetTester tester) {
    expect(statusColor(tester, 'Online'), const Color(0xFF239B75));
    expect(find.text('85'), findsOneWidget);
    expect(find.text('DANGER'), findsNWidgets(2));
    expect(find.text('Tilt 12.3°'), findsOneWidget);
    expect(find.textContaining('% (est.)'), findsOneWidget);
    expect(find.text('3.73 V'), findsOneWidget);
    expect(find.text('LOW BATTERY'), findsOneWidget);
    expect(tripButton(tester, 'Start trip').onPressed, isNotNull);
  }

  void expectCleared(WidgetTester tester) {
    expect(statusColor(tester, 'Offline'), Colors.red);
    expect(find.text('85'), findsNothing);
    expect(find.text('--'), findsNWidgets(2)); // distance and battery
    expect(find.text('DANGER'), findsNothing);
    expect(find.text('UNRELIABLE'), findsNWidgets(2));
    expect(find.text('No telemetry'), findsOneWidget);
    expect(find.text('Voltage unavailable'), findsOneWidget);
    expect(find.text('LOW BATTERY'), findsNothing);
    expect(tripButton(tester, 'Start trip').onPressed, isNull);
  }

  testWidgets('data clears after 2 s without packets', (tester) async {
    final state = await openApp(tester);
    state.receive(frame());
    await tester.pump();
    expectLive(tester);

    await tester.pump(const Duration(milliseconds: 1900));
    expectLive(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expectCleared(tester);
  });

  testWidgets('battery is smoothed and restarts after a disconnect', (
    tester,
  ) async {
    final state = await openApp(tester);
    for (var i = 0; i < 20; i++) {
      state.receive(frame(mv: 3800));
    }
    state.receive(frame(mv: 3500));
    state.receive(frame(mv: 65535));
    await tester.pump();
    expect(find.text('~40% (est.)'), findsOneWidget);
    expect(find.text('3.80 V'), findsOneWidget);

    state.disconnect();
    state.receive(frame(mv: 4200));
    await tester.pump();
    expect(find.text('~100% (est.)'), findsOneWidget);
    state.disconnect();
    await tester.pump();
  });

  testWidgets('invalid packets do not keep old data alive', (tester) async {
    final state = await openApp(tester);
    state.receive(frame());
    await tester.pump(const Duration(milliseconds: 1500));
    state.receive(<int>[1, 2, 3]);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expectCleared(tester);
  });

  testWidgets('data clears on disconnect and returns afterwards', (
    tester,
  ) async {
    final state = await openApp(tester);
    state.receive(frame());
    await tester.pump();
    state.disconnect();
    await tester.pump();
    expectCleared(tester);

    state.receive(frame());
    await tester.pump();
    expectLive(tester);
    state.disconnect();
    await tester.pump();
  });
}
