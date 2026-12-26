import 'dart:typed_data';

// Sertec 603450, 1S. Match firmware telemetry bounds, not discharge cutoffs.
bool validBatteryVoltage(int mv) => mv >= 3000 && mv <= 4200;

// Single-cell Li-Po discharge table: (millivolts, percent), highest first.
// NOTE: This table is approximate. Check it against the real battery
// (measure voltage at known charge levels) and adjust the points.
const List<List<int>> _dischargeTable = [
  [4200, 100],
  [4150, 95],
  [4110, 90],
  [4080, 85],
  [4020, 80],
  [3980, 75],
  [3950, 70],
  [3910, 65],
  [3870, 60],
  [3850, 55],
  [3840, 50],
  [3820, 45],
  [3800, 40],
  [3790, 35],
  [3770, 30],
  [3750, 25],
  [3730, 20],
  [3710, 15],
  [3690, 10],
  [3610, 5],
  [3270, 0],
];

/// Converts battery voltage in millivolts to a percentage (0..100).
/// Only estimate within the table. Its endpoints are not safety thresholds.
int batteryPercentFromMillivolts(int mv) {
  if (mv > _dischargeTable.first[0] || mv < _dischargeTable.last[0]) {
    return -1;
  }
  for (var i = 1; i < _dischargeTable.length; i++) {
    final hiMv = _dischargeTable[i - 1][0], hiPct = _dischargeTable[i - 1][1];
    final loMv = _dischargeTable[i][0], loPct = _dischargeTable[i][1];
    if (mv >= loMv) {
      final pct = loPct + (mv - loMv) * (hiPct - loPct) / (hiMv - loMv);
      return pct.round();
    }
  }
  return -1;
}

/// Called after BLE v1 frame validation. Only 255 requests estimation.
({int percent, String voltage, bool estimated, bool low}) readBattery(ByteData frame) {
  final reported = frame.getUint8(3);
  final mv = frame.getUint16(8, Endian.little);
  final estimate = batteryPercentFromMillivolts(mv);
  final estimated = reported == 255 && estimate >= 0;
  final valid = validBatteryVoltage(mv);
  return (
    percent: reported <= 100 ? reported : (estimated ? estimate : -1),
    voltage: valid ? '${(mv / 1000).toStringAsFixed(2)} V' : '--',
    estimated: estimated,
    low: valid && (frame.getUint8(2) & 2) != 0,
  );
}

/// Battery text for the UI. A percent calculated from voltage is marked as an
/// estimate because the calibration is not confirmed.
String batteryLabel(int percent, {required bool estimated}) {
  if (percent < 0) return '--';
  return estimated ? '~$percent% (est.)' : '$percent%';
}
