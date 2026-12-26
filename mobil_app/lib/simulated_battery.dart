import 'package:shared_preferences/shared_preferences.dart';

const bool kUseSimulatedBattery = true;
const int kSimulatedBatteryStartPercent = 95;
const Duration kSimulatedBatteryDropInterval = Duration(minutes: 5);
const Duration kSimulatedBatteryTick = Duration(seconds: 1);
const Duration kSimulatedBatterySaveInterval = Duration(seconds: 10);

class SimulatedBattery {
  SimulatedBattery({
    this.percent = kSimulatedBatteryStartPercent,
    this.connectedTime = Duration.zero,
  });

  int percent;
  Duration connectedTime;

  bool addConnectedTime(Duration time) {
    final before = percent;
    connectedTime += time;
    while (connectedTime >= kSimulatedBatteryDropInterval) {
      connectedTime -= kSimulatedBatteryDropInterval;
      if (percent > 0) percent--;
    }
    return percent != before;
  }
}

class SimulatedBatteryStorage {
  static const String percentKey = 'simulated_battery_percent';
  static const String lastDropKey = 'simulated_battery_last_drop';
  static const String connectedMsKey = 'simulated_battery_connected_ms';

  Future<SimulatedBattery> load() async {
    final prefs = await SharedPreferences.getInstance();
    final percent = prefs.getInt(percentKey) ?? kSimulatedBatteryStartPercent;
    final connectedMs = prefs.getInt(connectedMsKey) ?? 0;
    return SimulatedBattery(
      percent: percent.clamp(0, 100),
      connectedTime: Duration(
        milliseconds: connectedMs.clamp(
          0,
          kSimulatedBatteryDropInterval.inMilliseconds,
        ),
      ),
    );
  }

  Future<void> save(SimulatedBattery battery, {DateTime? lastDrop}) async {
    final percent = battery.percent;
    final connectedMs = battery.connectedTime.inMilliseconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(percentKey, percent);
    await prefs.setInt(connectedMsKey, connectedMs);
    if (lastDrop != null) {
      await prefs.setString(lastDropKey, lastDrop.toIso8601String());
    }
  }
}
