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
/// Returns -1 when the voltage is unavailable (65535) or not positive.
int batteryPercentFromMillivolts(int mv) {
  if (mv == 65535 || mv <= 0) return -1;
  if (mv >= _dischargeTable.first[0]) return 100;
  if (mv <= _dischargeTable.last[0]) return 0;
  for (var i = 1; i < _dischargeTable.length; i++) {
    final hiMv = _dischargeTable[i - 1][0], hiPct = _dischargeTable[i - 1][1];
    final loMv = _dischargeTable[i][0], loPct = _dischargeTable[i][1];
    if (mv >= loMv) {
      final pct = loPct + (mv - loMv) * (hiPct - loPct) / (hiMv - loMv);
      return pct.round().clamp(0, 100);
    }
  }
  return 0;
}
