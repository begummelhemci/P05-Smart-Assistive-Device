import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/battery_percent.dart';

void main() {
  test('unavailable or invalid voltage gives -1', () {
    expect(batteryPercentFromMillivolts(65535), -1);
    expect(batteryPercentFromMillivolts(0), -1);
    expect(batteryPercentFromMillivolts(-5), -1);
  });

  test('4200 mV and above gives 100', () {
    expect(batteryPercentFromMillivolts(4200), 100);
    expect(batteryPercentFromMillivolts(4300), 100);
    expect(batteryPercentFromMillivolts(65534), 100);
  });

  test('3270 mV and below gives 0', () {
    expect(batteryPercentFromMillivolts(3270), 0);
    expect(batteryPercentFromMillivolts(3000), 0);
    expect(batteryPercentFromMillivolts(1), 0);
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

  test('result is always within 0..100', () {
    for (var mv = 1; mv < 65535; mv += 7) {
      final pct = batteryPercentFromMillivolts(mv);
      expect(pct, inInclusiveRange(0, 100), reason: '$mv mV');
    }
  });
}
