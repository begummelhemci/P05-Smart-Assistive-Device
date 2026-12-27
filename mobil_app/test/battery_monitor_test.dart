import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/battery_monitor.dart';

void main() {
  final base = DateTime(2026, 1, 1, 9);
  late InMemoryUsageStorage storage;
  late BatteryMonitor monitor;

  // Records one trip of [minutes] length that drops from [start] to [end].
  Future<bool> trip(int start, int end, {int minutes = 30}) {
    final begin = base.add(Duration(hours: monitor.trips.length));
    monitor.startTrip(start, begin);
    return monitor.endTrip(end, begin.add(Duration(minutes: minutes)));
  }

  setUp(() async {
    storage = InMemoryUsageStorage();
    monitor = BatteryMonitor(storage);
    await monitor.init();
  });

  test('the default 30% average is used from the first trip', () {
    expect(monitor.averageUsagePercent, 30);
    expect(monitor.checkBeforeTrip(30).level, BatteryWarningLevel.none);
    expect(monitor.checkBeforeTrip(29).level, BatteryWarningLevel.low);
  });

  test('the real average replaces the default after 3 trips', () async {
    await trip(100, 88);
    await trip(100, 90);
    expect(monitor.averageUsagePercent, kDefaultTripUsagePercent);
    await trip(100, 86);
    expect(monitor.averageUsagePercent, 12);
    expect(monitor.checkBeforeTrip(12).level, BatteryWarningLevel.none);
    expect(monitor.checkBeforeTrip(11).level, BatteryWarningLevel.low);
  });

  test('enough battery gives no warning', () async {
    for (var i = 0; i < 3; i++) {
      await trip(100, 70);
    }
    final result = monitor.checkBeforeTrip(80);
    expect(result.level, BatteryWarningLevel.none);
    expect(result.message, isEmpty);
  });

  test('battery below average gives low warning', () async {
    for (var i = 0; i < 3; i++) {
      await trip(100, 70);
    }
    expect(monitor.averageUsagePercent, 30);
    final result = monitor.checkBeforeTrip(20);
    expect(result.level, BatteryWarningLevel.low);
    expect(
      result.message,
      'Your battery is 20%, but you usually use about 30% per trip. '
      'Please take your charger or plan a shorter trip.',
    );
  });

  test('battery at or below 10% is critical even with no history', () {
    expect(monitor.checkBeforeTrip(10).level, BatteryWarningLevel.critical);
    expect(monitor.checkBeforeTrip(5).level, BatteryWarningLevel.critical);
    expect(monitor.checkBeforeTrip(11).level, BatteryWarningLevel.low);
  });

  test('short trips and charged trips are not saved', () async {
    expect(await trip(100, 80, minutes: 4), isFalse); // too short
    expect(await trip(50, 80), isFalse); // charged during trip
    expect(await trip(60, 60), isFalse); // no usage
    expect(await trip(100, 80, minutes: 5), isTrue); // exactly 5 minutes
    expect(monitor.trips.length, 1);
    expect((await storage.load()).length, 1);
  });

  test('only the last 10 trips are averaged', () async {
    for (var i = 0; i < 5; i++) {
      await trip(100, 10); // old trips: 90% each
    }
    for (var i = 0; i < 10; i++) {
      await trip(100, 80); // recent trips: 20% each
    }
    expect(monitor.trips.length, 15);
    expect(monitor.averageUsagePercent, 20);
  });

  test('history is loaded from storage', () async {
    for (var i = 0; i < 3; i++) {
      await trip(100, 70);
    }
    final reloaded = BatteryMonitor(storage);
    await reloaded.init();
    expect(reloaded.averageUsagePercent, 30);
  });
}
