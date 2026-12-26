import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/battery_monitor.dart';
import 'package:smart_assisitive_device/battery_percent.dart';

// Software tests only: the voltages are made up, no real battery is discharged.
void main() {
  // BLE v1 frame with percent = 255, as sent by the firmware.
  ({int percent, String voltage, bool estimated, bool low}) read(int mv) {
    final frame = ByteData(16)
      ..setUint8(0, 1)
      ..setUint8(3, 255)
      ..setUint16(8, mv, Endian.little);
    return readBattery(frame);
  }

  test('3726 mV is shown as an estimate of about 19%', () {
    final reading = read(3726);
    expect(reading.percent, closeTo(19, 1));
    expect(reading.estimated, isTrue);
    expect(reading.voltage, '3.73 V');
    expect(
      batteryLabel(reading.percent, estimated: reading.estimated),
      '~${reading.percent}% (est.)',
    );
  });

  test('65535 mV is shown as --', () {
    final reading = read(65535);
    expect(reading.percent, -1);
    expect(reading.voltage, '--');
    expect(
      batteryLabel(reading.percent, estimated: reading.estimated),
      '--',
    );
  });

  test('just below the table the percent is unknown but voltage is shown', () {
    final reading = read(3200);
    expect(reading.percent, -1);
    expect(reading.voltage, '3.20 V');
  });

  test('a percent reported by the firmware is not marked as an estimate', () {
    expect(batteryLabel(42, estimated: false), '42%');
  });

  group('trip logic', () {
    final start = DateTime(2026, 1, 1, 9);
    late BatteryMonitor monitor;

    setUp(() => monitor = BatteryMonitor(InMemoryUsageStorage()));

    test('estimated values feed trip history and the low warning', () async {
      final from = read(4000).percent, to = read(3800).percent;
      for (var i = 0; i < kMinTripsForAverage; i++) {
        final begin = start.add(Duration(hours: i));
        monitor.startTrip(from, begin);
        expect(
          await monitor.endTrip(to, begin.add(const Duration(minutes: 30))),
          isTrue,
        );
      }
      expect(monitor.averageUsagePercent, from - to);

      final now = read(3726);
      final result = monitor.checkBeforeTrip(now.percent, estimated: true);
      expect(result.level, BatteryWarningLevel.low);
      expect(result.message, contains('Your battery is about ${now.percent}%'));
    });

    test('a very low estimate is critical', () {
      final result = monitor.checkBeforeTrip(
        read(3500).percent,
        estimated: true,
      );
      expect(result.level, BatteryWarningLevel.critical);
      expect(result.message, contains('critically low at about'));
    });

    test('unknown battery gives no warning and starts no trip', () {
      expect(monitor.checkBeforeTrip(-1).level, BatteryWarningLevel.none);
      monitor.startTrip(-1, start);
      expect(monitor.isTripActive, isFalse);
    });

    test('unknown battery keeps the trip active until it is known', () async {
      monitor.startTrip(50, start);
      final end = start.add(const Duration(minutes: 30));
      expect(await monitor.endTrip(-1, end), isFalse);
      expect(monitor.isTripActive, isTrue);
      expect(await monitor.endTrip(40, end), isTrue);
      expect(monitor.trips.single.usedPercent, 10);
    });
  });
}
