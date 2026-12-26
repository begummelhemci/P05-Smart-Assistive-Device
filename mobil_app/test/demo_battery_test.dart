import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_assisitive_device/demo_battery.dart';
import 'package:smart_assisitive_device/main.dart';
import 'package:smart_assisitive_device/shared_prefs_usage_storage.dart';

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
  group('demoBatteryPercent', () {
    test('starts at 95', () {
      expect(demoBatteryPercent(Duration.zero), 95);
    });

    test('drops 1 every 5 minutes', () {
      expect(demoBatteryPercent(const Duration(minutes: 4, seconds: 59)), 95);
      expect(demoBatteryPercent(const Duration(minutes: 5)), 94);
      expect(demoBatteryPercent(const Duration(minutes: 9, seconds: 59)), 94);
      expect(demoBatteryPercent(const Duration(minutes: 10)), 93);
    });

    test('never goes below 0', () {
      expect(demoBatteryPercent(kDemoBatteryDropInterval * 95), 0);
      expect(demoBatteryPercent(const Duration(days: 30)), 0);
    });
  });

  Future<dynamic> openApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmartAssistiveApp());
    await tester.pump();
    return tester.state(find.byType(HomeScreen));
  }

  // Uses the real switch on the Settings page, then opens the Dashboard.
  Future<void> tapDemoSwitch(WidgetTester tester, {required bool wasOn}) async {
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    final tile = find.widgetWithText(
      SwitchListTile,
      'Demo battery (simulated)',
    );
    await tester.ensureVisible(tile);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(tile).value, wasOn);
    await tester.tap(tile);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Dashboard'));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('demo replaces only the battery; off returns to real data', (
    tester,
  ) async {
    final state = await openApp(tester);
    await tapDemoSwitch(tester, wasOn: false);

    state.receive(frame());
    await tester.pump();
    expect(find.text('95% (simulated)'), findsOneWidget);
    expect(find.text('3.80 V'), findsNothing);
    expect(find.text('LOW BATTERY'), findsNothing);
    expect(find.text('250'), findsOneWidget);
    expect(find.text('Tilt 12.3°'), findsOneWidget);

    await tapDemoSwitch(tester, wasOn: true);
    state.receive(frame());
    await tester.pump();
    expect(find.textContaining('(simulated)'), findsNothing);
    expect(find.text('~40% (est.)'), findsOneWidget);
    expect(find.text('3.80 V'), findsOneWidget);
    expect(find.text('LOW BATTERY'), findsOneWidget);

    state.disconnect();
    await tester.pump();
  });

  testWidgets('the shown value drops while offline and restarts at 95', (
    tester,
  ) async {
    await openApp(tester);
    await tapDemoSwitch(tester, wasOn: false);
    await tester.pump(kDemoBatteryDropInterval);
    expect(find.text('94% (simulated)'), findsOneWidget);
    await tester.pump(kDemoBatteryDropInterval);
    expect(find.text('93% (simulated)'), findsOneWidget);

    await tapDemoSwitch(tester, wasOn: true);
    expect(find.text('Voltage unavailable'), findsOneWidget);
    await tapDemoSwitch(tester, wasOn: false);
    expect(find.text('95% (simulated)'), findsOneWidget);
  });

  testWidgets('trips use the simulated value and are not saved', (
    tester,
  ) async {
    final state = await openApp(tester);
    await tapDemoSwitch(tester, wasOn: false);
    await state.toggleTrip();
    await tester.pump();
    expect(find.text('End trip'), findsOneWidget);
    expect(state.trips.isTripActive, isTrue);
    expect(state.batteryMonitor.isTripActive, isFalse);

    // The trip clock is real time, so end the trip with an explicit time.
    await tester.pump(kDemoBatteryDropInterval * 2);
    final saved = await state.trips.endTrip(
      state.shownBattery,
      DateTime.now().add(const Duration(minutes: 10)),
    );
    expect(saved, isTrue);
    expect(state.trips.trips.single.startBattery, 95);
    expect(state.trips.trips.single.endBattery, 93);
    expect(state.batteryMonitor.trips, isEmpty);
    expect(await SharedPrefsUsageStorage().load(), isEmpty);
  });
}
