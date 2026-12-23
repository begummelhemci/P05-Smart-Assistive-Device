#pragma once
#include "sensor_processing.h"
#include "warning_system.h"
#include <cmath>

inline WarningOutput alerts(RiskLevel risk, bool fall, bool low, uint32_t ms) {
    auto output = getWarningOutput(risk);
    if (fall) return {true, true};
    if (low && ms % 10000 < 200) output.soundAlert = true;
    return output;
}

// ESP32 little endian, 16 bytes. 65535 means unavailable.
struct Frame {
    uint8_t version, risk, flags, percent;
    uint16_t mm, tiltTenths, mv, milliG;
    uint32_t ms;
};
static_assert(sizeof(Frame) == 16, "BLE frame size");
inline uint16_t scaled(float x) {
    return x >= 0 && x < 65534.5f ? uint16_t(x + .5f) : 65535;
}
inline Frame encodeFrame(const ProcessedData& d, RiskLevel risk) {
    return {1, uint8_t(risk), uint8_t(d.fall_detected | (d.battery_low << 1) |
            (d.free_fall << 2)), 255, scaled(d.distance_cm * 10),
            scaled(d.tilt_deg * 10), scaled(d.battery_v * 1000),
            scaled(d.total_accel_g * 1000), d.timestamp_ms};
}
