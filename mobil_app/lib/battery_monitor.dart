// Low-battery warning based on the user's average battery usage per trip.
//
// Pure Dart logic: no widgets, UI, sound or vibration. The app decides how
// to show or speak the returned message.

/// A trip shorter than this is not recorded.
const Duration kMinTripDuration = Duration(minutes: 5);

/// Only the most recent trips up to this count are averaged.
const int kMaxTripsForAverage = 10;

/// Until this many trips are recorded, [kDefaultTripUsagePercent] is used.
const int kMinTripsForAverage = 3;

/// Assumed battery usage per trip while there are too few recorded trips.
const int kDefaultTripUsagePercent = 30;

/// At or below this battery percent the warning is always critical.
const int kCriticalBatteryPercent = 10;

/// One finished trip of the cane.
class TripRecord {
  final DateTime startTime;
  final DateTime endTime;

  /// Battery percent (0-100) at the start of the trip.
  final int startBattery;

  /// Battery percent (0-100) at the end of the trip.
  final int endBattery;

  const TripRecord({
    required this.startTime,
    required this.endTime,
    required this.startBattery,
    required this.endBattery,
  });

  int get usedPercent => startBattery - endBattery;

  Duration get duration => endTime.difference(startTime);
}

/// Where trip history is kept. A SharedPreferences version can be added later.
abstract class UsageStorage {
  Future<List<TripRecord>> load();
  Future<void> save(List<TripRecord> trips);
}

/// Keeps trip history in memory only (lost when the app closes).
class InMemoryUsageStorage implements UsageStorage {
  List<TripRecord> _trips = [];

  @override
  Future<List<TripRecord>> load() async => List.unmodifiable(_trips);

  @override
  Future<void> save(List<TripRecord> trips) async {
    _trips = List.of(trips);
  }
}

enum BatteryWarningLevel { none, low, critical }

class BatteryCheckResult {
  final BatteryWarningLevel level;

  /// Short English message; empty when [level] is none.
  final String message;

  const BatteryCheckResult(this.level, this.message);
}

class BatteryMonitor {
  final UsageStorage storage;
  final List<TripRecord> _trips = [];

  DateTime? _tripStartTime;
  int? _tripStartBattery;

  BatteryMonitor(this.storage);

  /// Loads saved trips from [storage]. Call once before using the monitor.
  Future<void> init() async {
    _trips
      ..clear()
      ..addAll(await storage.load());
  }

  List<TripRecord> get trips => List.unmodifiable(_trips);

  bool get isTripActive => _tripStartTime != null;

  /// Does nothing when the battery level is unknown (negative).
  void startTrip(int batteryPercent, DateTime now) {
    if (batteryPercent < 0) return;
    _tripStartTime = now;
    _tripStartBattery = batteryPercent;
  }

  /// Ends the current trip. Returns true if it was saved.
  ///
  /// A trip is saved only if it lasted at least [kMinTripDuration] and used
  /// some battery (trips where the device was charged are ignored).
  /// If the battery level is unknown (negative), the trip stays active so it
  /// can be ended once a reading is available.
  Future<bool> endTrip(int batteryPercent, DateTime now) async {
    if (batteryPercent < 0) return false;
    final startTime = _tripStartTime;
    final startBattery = _tripStartBattery;
    _tripStartTime = null;
    _tripStartBattery = null;
    if (startTime == null || startBattery == null) return false;

    final trip = TripRecord(
      startTime: startTime,
      endTime: now,
      startBattery: startBattery,
      endBattery: batteryPercent,
    );
    if (trip.duration < kMinTripDuration || trip.usedPercent <= 0) {
      return false;
    }

    _trips.add(trip);
    await storage.save(_trips);
    return true;
  }

  /// Average battery used per trip over the last [kMaxTripsForAverage] trips,
  /// or [kDefaultTripUsagePercent] if fewer than [kMinTripsForAverage] trips are
  /// recorded.
  double get averageUsagePercent {
    if (_trips.length < kMinTripsForAverage) {
      return kDefaultTripUsagePercent.toDouble();
    }
    final start = _trips.length > kMaxTripsForAverage
        ? _trips.length - kMaxTripsForAverage
        : 0;
    final recent = _trips.sublist(start);
    final total = recent.fold<int>(0, (sum, t) => sum + t.usedPercent);
    return total / recent.length;
  }

  /// An unknown (negative) battery level gives no warning. Set [estimated] when
  /// the percent was calculated from voltage, so the message says "about".
  BatteryCheckResult checkBeforeTrip(
    int currentBattery, {
    bool estimated = false,
  }) {
    if (currentBattery < 0) {
      return const BatteryCheckResult(BatteryWarningLevel.none, '');
    }
    final shown = estimated ? 'about $currentBattery%' : '$currentBattery%';
    if (currentBattery <= kCriticalBatteryPercent) {
      return BatteryCheckResult(
        BatteryWarningLevel.critical,
        'Your battery is critically low at $shown. '
        'Please charge your device before your trip.',
      );
    }
    final average = averageUsagePercent;
    if (currentBattery < average) {
      return BatteryCheckResult(
        BatteryWarningLevel.low,
        'Your battery is $shown, but you usually use about '
        '${average.round()}% per trip. '
        'Please take your charger or plan a shorter trip.',
      );
    }
    return const BatteryCheckResult(BatteryWarningLevel.none, '');
  }
}
