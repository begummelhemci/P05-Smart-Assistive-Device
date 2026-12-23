#pragma once
#include "sensor_data.h"

namespace Imu {
enum class Model : uint8_t { Unknown, Mpu6050 = 0x68, Mpu6500 = 0x70 };

inline Model identify(uint8_t id) {
    if (id == 0x68) return Model::Mpu6050;
    if (id == 0x70) return Model::Mpu6500;
    return Model::Unknown;
}

template<class WriteVerified>
bool configure(Model model, WriteVerified write) {
    if (model != Model::Mpu6050 && model != Model::Mpu6500) return false;
    return write(0x6B, 0x01) && // wake, PLL clock
           write(0x6C, 0x00) && // enable all six axes
           write(0x1B, 0x00) && // +/-250 degrees/s
           write(0x1C, 0x00) && // +/-2 g
           write(0x1A, 0x05) && // DLPF near 10 Hz for 20 Hz host reads
           (model != Model::Mpu6500 || write(0x1D, 0x05)) && // ACCEL_CONFIG2
           write(0x19, 0x00);   // 1 kHz internal updates
}

inline void decode(const uint8_t (&b)[14], SensorData& d) {
    // Both models use big-endian signed samples from 0x3B. Skip temperature.
    auto sample = [&](int i) { return int16_t((b[i] << 8) | b[i+1]); };
    constexpr float accel = 9.80665f / 16384.0f; // m/s^2 per count
    constexpr float gyro = 0.01745329252f / 131.0f; // rad/s per count
    d.accel_x = sample(0) * accel;
    d.accel_y = sample(2) * accel;
    d.accel_z = sample(4) * accel;
    d.gyro_x = sample(8) * gyro;
    d.gyro_y = sample(10) * gyro;
    d.gyro_z = sample(12) * gyro;
}
}
