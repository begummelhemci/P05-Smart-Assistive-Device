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
  test('starts at 95% and drops 1 per 5 minutes of connected time', () {
    expect(kSimulatedBatteryStartPercent, 95);
    expect(kSimulatedBatteryDropInterval, const Duration(minutes: 5));
    final battery = SimulatedBattery();
    expect(battery.percent, 95);
    expect(
      battery.addConnectedTime(const Duration(minutes: 4, seconds: 59)),
      isFalse,
    );
    expect(battery.percent, 95);
    expect(battery.addConnectedTime(const Duration(seconds: 1)), isTrue);
    expect(battery.percent, 94);
    battery.addConnectedTime(const Duration(minutes: 12));
    expect(battery.percent, 92);
    expect(battery.connectedTime, const Duration(minutes: 2));
  });

  test('never goes below 0', () {
    final battery = SimulatedBattery(percent: 1);
    battery.addConnectedTime(const Duration(hours: 1));
    expect(battery.percent, 0);
  });

  Future<dynamic> openApp(WidgetTester tester, {
    bool? simulated,
    Map<String, Object> saved = const {},
  }) async {
    SharedPreferences.setMockInitialValues(saved);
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

  // Sends one packet per second, so the app stays connected.
  Future<void> stayConnected(
    WidgetTester tester,
    dynamic state,
    Duration time,
  ) async {
    for (var i = 0; i < time.inSeconds; i++) {
      state.receive(frame());
      await tester.pump(const Duration(seconds: 1));
    }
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
    expect(find.textContaining('LOW BATTERY'), findsNothing);
    state.disconnect();
    await tester.pump();
  });

  testWidgets('no drop while disconnected', (tester) async {
    final state = await openApp(tester);
    await tester.pump(const Duration(hours: 2));
    expect(find.text('95%'), findsOneWidget);

    await stayConnected(tester, state, const Duration(minutes: 1));
    state.disconnect();
    await tester.pump(const Duration(hours: 2));
    expect(find.text('95%'), findsOneWidget);
    expect(state.simulatedBattery.connectedTime, const Duration(minutes: 1));
  });

  testWidgets('connected time adds up across disconnects', (tester) async {
    final state = await openApp(tester);
    await stayConnected(tester, state, const Duration(minutes: 3));
    state.disconnect();
    await tester.pump(const Duration(hours: 1));

    await stayConnected(tester, state, const Duration(seconds: 119));
    expect(find.text('95%'), findsOneWidget);
    await stayConnected(tester, state, const Duration(seconds: 1));
    expect(find.text('94%'), findsOneWidget);
    state.disconnect();
    await tester.pump();
  });

  testWidgets('percent and connected time continue after a restart', (
    tester,
  ) async {
    dynamic state = await openApp(tester);
    await stayConnected(tester, state, const Duration(minutes: 7));
    expect(find.text('94%'), findsOneWidget);

    // Close the app while connected, then read the saved values again.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(hours: 3));
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getInt(SimulatedBatteryStorage.percentKey), 94);
    expect(prefs.getInt(SimulatedBatteryStorage.connectedMsKey), 120000);
    expect(
      DateTime.tryParse(prefs.getString(SimulatedBatteryStorage.lastDropKey)!),
      isNotNull,
    );

    await tester.pumpWidget(const SmartAssistiveApp());
    await tester.pump();
    state = tester.state(find.byType(HomeScreen));
    expect(find.text('94%'), findsOneWidget);
    await stayConnected(tester, state, const Duration(seconds: 179));
    expect(find.text('94%'), findsOneWidget);
    await stayConnected(tester, state, const Duration(seconds: 1));
    expect(find.text('93%'), findsOneWidget);
    state.disconnect();
    await tester.pump();
  });

  testWidgets('connected time is saved while connected', (tester) async {
    final state = await openApp(tester);
    await stayConnected(tester, state, const Duration(seconds: 25));
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getInt(SimulatedBatteryStorage.connectedMsKey), 20000);
    state.disconnect();
    await tester.pump();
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
    expect(find.textContaining('LOW BATTERY'), findsNothing);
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
    await openApp(tester, saved: {SimulatedBatteryStorage.percentKey: 25});
    await tapTripButton(tester, 'Start trip');
    expect(find.text('Low Battery'), findsOneWidget);
    expect(find.textContaining('Your battery is 25%'), findsOneWidget);
  });

  testWidgets('a trip at 30% shows no warning', (tester) async {
    await openApp(tester, saved: {SimulatedBatteryStorage.percentKey: 30});
    await tapTripButton(tester, 'Start trip');
    expect(find.text('End trip'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a trip at 10% shows the critical warning', (tester) async {
    await openApp(tester, saved: {SimulatedBatteryStorage.percentKey: 10});
    await tapTripButton(tester, 'Start trip');
    expect(find.text('Critical Battery'), findsOneWidget);
  });

  testWidgets('trips are saved with the shown battery value', (tester) async {
    final state = await openApp(tester);
    await tapTripButton(tester, 'Start trip');
    await stayConnected(tester, state, kSimulatedBatteryDropInterval);
    // The trip clock is real time, so end the trip with an explicit time.
    await state.batteryMonitor.endTrip(
      state.shownBattery,
      DateTime.now().add(const Duration(minutes: 10)),
    );
    final saved = await SharedPrefsUsageStorage().load();
    expect(saved.single.startBattery, 95);
    expect(saved.single.endBattery, 94);
    state.disconnect();
    await tester.pump();
  });
}
