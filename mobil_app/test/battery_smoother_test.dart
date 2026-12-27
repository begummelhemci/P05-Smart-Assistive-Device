import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_assisitive_device/battery_percent.dart';
import 'package:smart_assisitive_device/battery_smoother.dart';

// Software tests only: made-up voltages and a simulated clock.
void main() {
  late BatterySmoother smoother;
  late Duration now;

  setUp(() {
    smoother = BatterySmoother();
    now = Duration.zero;
  });

  // Sends 10 packets per second and returns the percent after each one.
  List<int> feed(int Function() mv, Duration length) {
    final shown = <int>[];
    final end = now + length;
    while (now < end) {
      now += const Duration(milliseconds: 100);
      smoother.add(mv(), now);
      shown.add(smoother.percent);
    }
    return shown;
  }

  List<int> hold(int mv, Duration length) => feed(() => mv, length);

  void expectNeverRises(List<int> shown) {
    for (var i = 1; i < shown.length; i++) {
      expect(shown[i], lessThanOrEqualTo(shown[i - 1]));
    }
  }

  test('the first value is shown directly', () {
    smoother.add(4200, now);
    expect(smoother.percent, 100);
    expect(smoother.millivolts, 4200);
  });

  test('one bad first reading is corrected by the next ones', () {
    smoother.add(3300, now);
    hold(4000, const Duration(seconds: 1));
    expect(smoother.percent, batteryPercentFromMillivolts(4000));
  });

  test('noisy readings give a stable value', () {
    final random = Random(1);
    // +/-30 mV noise and a 200 mV load dip in about 1 of 10 packets.
    int noisy() =>
        3900 +
        random.nextInt(61) -
        30 -
        (random.nextInt(10) == 0 ? 200 : 0);
    final shown = feed(noisy, const Duration(minutes: 10)).sublist(10);
    expectNeverRises(shown);
    expect(shown.first - shown.last, lessThanOrEqualTo(3));
    expect(shown.last, closeTo(batteryPercentFromMillivolts(3900), 3));
  });

  test('a discharging battery only goes down', () {
    final random = Random(2);
    // 4000 mV falling by 5 mV per minute, with +/-20 mV noise.
    int falling() => 4000 - now.inSeconds ~/ 12 + random.nextInt(41) - 20;
    final shown = feed(falling, const Duration(minutes: 30)).sublist(10);
    expectNeverRises(shown);
    expect(shown.last, lessThan(shown.first));
  });

  test('a sudden drop falls by at most 1 point per minute', () {
    hold(4200, const Duration(seconds: 5));
    final shown = hold(3800, const Duration(minutes: 10));
    expectNeverRises(shown);
    const perMinute = 600; // packets
    for (var i = perMinute; i < shown.length; i++) {
      expect(shown[i - perMinute] - shown[i], lessThanOrEqualTo(1));
    }
    expect(shown.last, inInclusiveRange(90, 91));
  });

  test('small increases are ignored', () {
    hold(3800, const Duration(minutes: 1)); // 40%
    final shown = hold(3815, const Duration(minutes: 10)); // 44%
    expect(shown.toSet(), {40});
  });

  test('a large rise shorter than 60 s is ignored', () {
    hold(3800, const Duration(minutes: 1));
    final shown = hold(3950, const Duration(seconds: 50))
      ..addAll(hold(3800, const Duration(minutes: 5)));
    expect(shown.toSet(), {40});
  });

  test('a sustained rise is accepted as charging', () {
    hold(3800, const Duration(minutes: 1));
    final before = hold(3950, kBatteryChargeConfirmTime);
    expect(before.toSet(), {40});
    hold(3950, kBatteryWindow);
    expect(smoother.percent, 70);
  });

  test('invalid readings are ignored', () {
    hold(3800, const Duration(seconds: 5));
    var i = 0;
    const invalid = [65535, 0, 2999, 4201];
    final shown = feed(
      () => i++ % 5 == 0 ? 3800 : invalid[i % 4],
      const Duration(minutes: 3),
    );
    expect(shown.toSet(), {40});
    expect(smoother.millivolts, 3800);
  });

  test('-- is shown only after 30 s without a valid reading', () {
    expect(smoother.percent, -1);
    hold(3800, const Duration(seconds: 5));
    hold(65535, kBatteryWindow);
    expect(smoother.percent, 40);
    hold(65535, const Duration(seconds: 1));
    expect(smoother.percent, -1);
    expect(smoother.millivolts, isNull);
    expect(batteryLabel(smoother.percent, estimated: false), '--');

    hold(3800, const Duration(seconds: 1));
    expect(smoother.percent, 40);
  });

  test('a valid voltage below the table is empty, not unknown', () {
    smoother.add(3200, now);
    expect(smoother.percent, 0);
  });

  test('reset starts again from the next reading', () {
    hold(3800, const Duration(minutes: 1));
    smoother.reset();
    expect(smoother.percent, -1);
    expect(smoother.millivolts, isNull);
    smoother.add(4200, now);
    expect(smoother.percent, 100);
  });
}
