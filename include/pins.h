
#pragma once

#include <Arduino.h>

namespace Pins {
    constexpr uint8_t BUZZER = D6, IN1 = D8, IN2 = D9;

    // HC-SR04
    constexpr uint8_t TRIG_PIN = D2;
    constexpr uint8_t ECHO_PIN = D3;

    // MPU6050
    constexpr uint8_t MPU_SDA_PIN = D4;
    constexpr uint8_t MPU_SCL_PIN = D5;

    // Battery voltage measurement
    constexpr uint8_t BATTERY_PIN = D1;
}
