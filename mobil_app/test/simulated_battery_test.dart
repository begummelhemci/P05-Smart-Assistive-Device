import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_assisitive_device/main.dart';
import 'package:smart_assisitive_device/shared_prefs_usage_storage.dart';
import 'package:smart_assisitive_device/simulated_battery.dart';

// Valid BLE v1 frame: SAFE, low battery flag, 250 cm, tilt 12.3°, 3800 mV.
List<int> frame() {
  final data = ByteData(16)
    ..setUint8(0, 1)
    ..setUint8(2, 2)
    ..setUint8(3, 255)
    ..setUint16(4, 2500, Endian.little)
    ..setUint16(6, 123, Endian.little)
    ..setUint16(8, 3800, Endian.little);
  return data.buffer.asUint8List();
}

void main() {
  group('simulatedBatteryPercent', () {
    test('starts at 95', () {
      expect(simulatedBatteryPercent(Duration.zero), 95);
    });

    test('drops 1 every 5 minutes', () {
      expect(simulatedBatteryPercent(const Duration(minutes: 4, seconds: 59)), 95);
      expect(simulatedBatteryPercent(const Duration(minutes: 5)), 94);
      expect(simulatedBatteryPercent(const Duration(minutes: 9, seconds: 59)), 94);
      expect(simulatedBatteryPercent(const Duration(minutes: 10)), 93);
    });

    test('never goes below 0', () {
      expect(simulatedBatteryPercent(kSimulatedBatteryDropInterval * 95), 0);
      expect(simulatedBatteryPercent(const Duration(days: 30)), 0);
    });
  });

  Future<dynamic> openApp(WidgetTester tester, {bool? simulated}) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      simulated == null
          ? const SmartAssistiveApp()
          : SmartAssistiveApp(useSimulatedBattery: simulated),
    );
    await tester.pump();
    final dynamic state = tester.state(find.byType(HomeScreen));
    // No vibration or speech plugin in tests.
    state.vibrationEnabled = false;
    state.soundEnabled = false;
    return state;
  }

  Future<void> tapTripButton(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('the app starts at 95% and ignores the device battery', (
    tester,
  ) async {
    final state = await openApp(tester);
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('Average usage: 30% per trip'), findsOneWidget);

    state.receive(frame());
    await tester.pump();
    expect(find.text('95%'), findsOneWidget);
    expect(find.textContaining('3.80'), findsNothing);
    expect(find.text('Voltage unavailable'), findsNothing);
    expect(find.text('250'), findsOneWidget);
    expect(find.text('Tilt 12.3°'), findsOneWidget);
    expect(find.text('LOW BATTERY'), findsOneWidget);

    state.disconnect();
    await tester.pump(kSimulatedBatteryDropInterval);
    expect(find.text('94%'), findsOneWidget);
    await tester.pump(kSimulatedBatteryDropInterval);
    expect(find.text('93%'), findsOneWidget);
  });

  testWidgets('kUseSimulatedBattery = false uses the real device value', (
    tester,
  ) async {
    final state = await openApp(tester, simulated: false);
    expect(find.text('95%'), findsNothing);
    expect(find.text('Voltage unavailable'), findsOneWidget);

    state.receive(frame());
    await tester.pump();
    expect(state.shownBattery, 40);
    expect(find.text('~40% (est.)'), findsOneWidget);
    expect(find.text('3.80 V'), findsOneWidget);
    state.disconnect();
    await tester.pump();
  });

  testWidgets('the demo switch is gone from Settings', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Alert Preferences'), findsOneWidget);
    expect(find.textContaining('Demo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a first trip below 30% shows the low warning', (tester) async {
    await openApp(tester);
    await tester.pump(kSimulatedBatteryDropInterval * 65);
    await tapTripButton(tester, 'Start trip');
    expect(find.byType(AlertDialog), findsNothing); // 30% is not below 30%
    await tapTripButton(tester, 'End trip');

    await tester.pump(kSimulatedBatteryDropInterval);
    await tapTripButton(tester, 'Start trip');
    expect(find.text('Low Battery'), findsOneWidget);
    expect(find.textContaining('Your battery is 29%'), findsOneWidget);
  });

  testWidgets('a trip at 10% shows the critical warning', (tester) async {
    await openApp(tester);
    await tester.pump(kSimulatedBatteryDropInterval * 85);
    await tapTripButton(tester, 'Start trip');
    expect(find.text('Critical Battery'), findsOneWidget);
  });

  testWidgets('trips are saved with the shown battery value', (tester) async {
    final state = await openApp(tester);
    await tapTripButton(tester, 'Start trip');
    await tester.pump(kSimulatedBatteryDropInterval * 2);
    // The trip clock is real time, so end the trip with an explicit time.
    await state.batteryMonitor.endTrip(
      state.shownBattery,
      DateTime.now().add(const Duration(minutes: 10)),
    );
    final saved = await SharedPrefsUsageStorage().load();
    expect(saved.single.startBattery, 95);
    expect(saved.single.endBattery, 93);
  });
}
