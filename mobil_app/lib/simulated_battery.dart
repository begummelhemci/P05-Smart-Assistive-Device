const bool kUseSimulatedBattery = true;
const int kSimulatedBatteryStartPercent = 95;
const Duration kSimulatedBatteryDropInterval = Duration(minutes: 5);

int simulatedBatteryPercent(Duration elapsed) {
  final drops =
      elapsed.inMicroseconds ~/ kSimulatedBatteryDropInterval.inMicroseconds;
  return (kSimulatedBatteryStartPercent - drops).clamp(
    0,
    kSimulatedBatteryStartPercent,
  );
}
