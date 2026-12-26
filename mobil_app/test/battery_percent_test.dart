import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/battery_percent.dart';

void main() {
  test('unavailable or invalid voltage gives -1', () {
    expect(batteryPercentFromMillivolts(65535), -1);
    expect(batteryPercentFromMillivolts(0), -1);
    expect(batteryPercentFromMillivolts(-5), -1);
  });

  test('rejects voltages outside the single-cell table', () {
    expect(batteryPercentFromMillivolts(4200), 100);
    for (final mv in [1, 3000, 3269, 4201, 4300, 65534]) {
      expect(batteryPercentFromMillivolts(mv), -1);
    }
  });

  test('BLE v1 frame matches test_integration.cpp', () {
    final frame = ByteData.sublistView(Uint8List.fromList([
      1, 3, 2, 255, 94, 1, 255, 255, 72, 13, 255, 255, 0, 0, 0, 0,
    ]));
    expect(readBattery(frame), (percent: 2, voltage: '3.40 V', estimated: true, low: true));
    frame.setUint16(8, 65535, Endian.little);
    expect(readBattery(frame), (percent: -1, voltage: '--', estimated: false, low: false));
    frame.setUint16(8, 3100, Endian.little);
    expect(readBattery(frame), (percent: -1, voltage: '3.10 V', estimated: false, low: true));
    frame.setUint8(2, 0);
    frame.setUint16(8, 3700, Endian.little);
    expect(readBattery(frame).percent, 13);
    frame.setUint16(8, 3840, Endian.little);
    expect(readBattery(frame).percent, 50);
    frame.setUint8(3, 101);
    expect(readBattery(frame).percent, -1);
    frame.setUint8(3, 0);
    expect(readBattery(frame), (percent: 0, voltage: '3.84 V', estimated: false, low: false));
  });

  test('exact table points', () {
    const points = {
      4200: 100, 4150: 95, 4110: 90, 4080: 85, 4020: 80, 3980: 75,
      3950: 70, 3910: 65, 3870: 60, 3850: 55, 3840: 50, 3820: 45,
      3800: 40, 3790: 35, 3770: 30, 3750: 25, 3730: 20, 3710: 15,
      3690: 10, 3610: 5, 3270: 0,
    };
    points.forEach((mv, pct) {
      expect(batteryPercentFromMillivolts(mv), pct, reason: '$mv mV');
    });
  });

  test('value between two points is interpolated', () {
    expect(batteryPercentFromMillivolts(4175), 98); // 4150=95 .. 4200=100
    expect(batteryPercentFromMillivolts(3650), 8); // 3610=5 .. 3690=10 -> 7.5
    expect(batteryPercentFromMillivolts(3440), 3); // 3270=0 .. 3610=5 -> 2.5
  });

  test('table range always gives 0..100', () {
    for (var mv = 3270; mv <= 4200; mv++) {
      final pct = batteryPercentFromMillivolts(mv);
      expect(pct, inInclusiveRange(0, 100), reason: '$mv mV');
    }
  });
}
