
#pragma once

#include <Arduino.h>

namespace Pins {

    // HC-SR04
    constexpr uint8_t TRIG_PIN = D2;
    constexpr uint8_t ECHO_PIN = D3;

    // MPU6050
    constexpr uint8_t MPU_SDA_PIN = D4;
    constexpr uint8_t MPU_SCL_PIN = D5;

    // Battery voltage measurement
    constexpr uint8_t BATTERY_PIN = D1;
}
