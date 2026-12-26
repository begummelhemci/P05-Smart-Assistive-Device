/// Battery percent shown when demo mode is switched on.
const int kDemoBatteryStartPercent = 95;

/// The simulated battery loses 1 point each time this much time passes.
const Duration kDemoBatteryDropInterval = Duration(minutes: 5);

/// Simulated battery percent, [elapsed] after demo mode was switched on.
int demoBatteryPercent(Duration elapsed) {
  final drops = elapsed.inMicroseconds ~/ kDemoBatteryDropInterval.inMicroseconds;
  return (kDemoBatteryStartPercent - drops).clamp(0, kDemoBatteryStartPercent);
}
