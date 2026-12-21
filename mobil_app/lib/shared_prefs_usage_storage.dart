import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'battery_monitor.dart';

/// Saves the trip history as a JSON list in SharedPreferences.
class SharedPrefsUsageStorage implements UsageStorage {
  static const String storageKey = 'battery_trip_history';

  @override
  Future<List<TripRecord>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((item) => _fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // Corrupt or old data: start with an empty history.
      return [];
    }
  }

  @override
  Future<void> save(List<TripRecord> trips) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(trips.map(_toJson).toList()));
  }

  static Map<String, dynamic> _toJson(TripRecord trip) => {
    'startTime': trip.startTime.toIso8601String(),
    'endTime': trip.endTime.toIso8601String(),
    'startBattery': trip.startBattery,
    'endBattery': trip.endBattery,
  };

  static TripRecord _fromJson(Map<String, dynamic> json) => TripRecord(
    startTime: DateTime.parse(json['startTime'] as String),
    endTime: DateTime.parse(json['endTime'] as String),
    startBattery: json['startBattery'] as int,
    endBattery: json['endBattery'] as int,
  );
}
