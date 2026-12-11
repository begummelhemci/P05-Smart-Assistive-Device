
#pragma once

#include <stdint.h>

struct SensorData {

    uint32_t timestamp_ms;

    float distance_cm;
    float distance2_cm;

    float accel_x;
    float accel_y;
    float accel_z;

    float gyro_x;
    float gyro_y;
    float gyro_z;

    float tilt_deg;

    float battery_v;

    bool distance_valid;
    bool distance2_valid;
    bool motion_valid;
    bool battery_valid;
};
