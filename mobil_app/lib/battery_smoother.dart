import 'battery_percent.dart';

/// Voltage readings from this long ago until now are used for the median.
const Duration kBatteryWindow = Duration(seconds: 30);

/// The percent follows the median freely for this many valid readings after a
/// reset (about half a second), so one bad first reading is not kept.
const int kBatterySettleReadings = 10;

/// The displayed percent drops by at most 1 point in this time.
const Duration kBatteryDropInterval = Duration(minutes: 1);

/// A rise of at least this many points can mean the device is charging.
const int kBatteryChargeRisePoints = 5;

/// The rise must last this long before it is accepted as charging.
const Duration kBatteryChargeConfirmTime = Duration(seconds: 60);

/// Makes the voltage-based battery percent behave like a phone battery: it
/// goes down slowly and only goes up when the device is charging.
class BatterySmoother {
  final List<({Duration time, int mv})> _window = [];
  int _settleCount = 0;
  int _displayed = -1;
  Duration _lastDrop = Duration.zero;
  Duration? _riseStart;

  /// Median voltage of the window, or null without a recent valid reading.
  int? get millivolts {
    if (_window.isEmpty) return null;
    final sorted = [for (final r in _window) r.mv]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : ((sorted[mid - 1] + sorted[mid]) / 2).round();
  }

  /// Percent to display, or -1 without a recent valid reading.
  int get percent => _window.isEmpty ? -1 : _displayed;

  /// Call for every packet, also when [mv] is invalid, so that old readings
  /// expire. [now] must come from a clock that never goes back.
  void add(int mv, Duration now) {
    _window.removeWhere((r) => now - r.time > kBatteryWindow);
    final valid = validBatteryVoltage(mv);
    if (valid) _window.add((time: now, mv: mv));

    final median = millivolts;
    if (median == null) {
      _riseStart = null;
      return;
    }
    // A valid voltage below the discharge table means the battery is empty.
    final estimate = batteryPercentFromMillivolts(median);
    final target = estimate < 0 ? 0 : estimate;

    if (_settleCount < kBatterySettleReadings) {
      if (valid) _settleCount++;
      _displayed = target;
      _lastDrop = now;
      return;
    }

    if (target >= _displayed + kBatteryChargeRisePoints) {
      final start = _riseStart ??= now;
      if (now - start >= kBatteryChargeConfirmTime) {
        _displayed = target;
        _lastDrop = now;
        _riseStart = null;
      }
      return;
    }
    _riseStart = null;

    if (target < _displayed && now - _lastDrop >= kBatteryDropInterval) {
      _displayed--;
      _lastDrop = now;
    }
  }

  void reset() {
    _window.clear();
    _settleCount = 0;
    _displayed = -1;
    _lastDrop = Duration.zero;
    _riseStart = null;
  }
}
