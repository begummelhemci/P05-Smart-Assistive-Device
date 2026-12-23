#pragma once
namespace Hardware {
constexpr bool sonar = true, imu = true, buzzer = true, motor = true;
constexpr bool battery = false;
constexpr float divider = 0, lowV = 0, maxV = 0;
static_assert(!battery || (divider > 1 && lowV > 0 && maxV > lowV),
              "Verify divider and pack thresholds");
}



