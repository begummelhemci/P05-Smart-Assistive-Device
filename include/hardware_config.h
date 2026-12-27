#pragma once
namespace Hardware {
constexpr bool sonar = true, imu = true, buzzer = true, motor = true;
#if defined(P05_D1_DIVIDER) && P05_D1_DIVIDER
constexpr bool battery = true;
#else
constexpr bool battery = false;
#endif
// Sertec 603450, 1S Li-Po, 3.7 V / 1200 mAh. D1 sees half the pack voltage.
constexpr float r1Ohm = 10000, r2Ohm = 10000;
constexpr float divider = (r1Ohm + r2Ohm) / r2Ohm;
constexpr float calibrationGain = 1.0f; // pending comparison with a meter
constexpr float minV = 3.0f, maxV = 4.2f; // telemetry validation only
constexpr float lowV = 3.5f, recoveryV = 3.6f;
static_assert(divider > 1 && calibrationGain > 0 && minV > 0 &&
              minV < lowV && lowV < recoveryV && recoveryV < maxV &&
              maxV / divider < 3.1f, "Check divider and battery limits");
}
