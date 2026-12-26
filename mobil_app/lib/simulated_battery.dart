import 'package:shared_preferences/shared_preferences.dart';

const bool kUseSimulatedBattery = true;
const int kSimulatedBatteryStartPercent = 95;
const Duration kSimulatedBatteryDropInterval = Duration(minutes: 5);

int simulatedBatteryPercent(int startPercent, int drops) =>
    (startPercent - drops).clamp(0, 100);

class SimulatedBatteryStorage {
  static const String percentKey = 'simulated_battery_percent';
  static const String lastDropKey = 'simulated_battery_last_drop';

  Future<int> loadPercent() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(percentKey) ?? kSimulatedBatteryStartPercent;
    return saved.clamp(0, 100);
  }

  Future<void> save(int percent, DateTime lastDrop) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(percentKey, percent);
    await prefs.setString(lastDropKey, lastDrop.toIso8601String());
  }
}
