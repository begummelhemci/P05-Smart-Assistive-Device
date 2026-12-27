#pragma once
#include "sensor_processing.h"
#include "warning_system.h"
#include <cmath>

class AlertController {
    uint32_t periodMs_ = 0;
    uint32_t nextToggleMs_ = 0;
    bool buzzerOn_ = false;

    bool obstacleSound(const ProcessedData& data, uint32_t now) {
        const float cm = data.distance_cm;
        if (!data.distance_valid || !std::isfinite(cm) || cm < 0) {
            periodMs_ = 0;
            buzzerOn_ = false;
            return false;
        }
        const auto approach = ttcRisk(data.ttc_s);
        if (cm <= 20 || approach == RiskLevel::CRITICAL) {
            periodMs_ = 0;
            buzzerOn_ = true;
            return true;
        }
        // Distance bands describe the nominal cadence. TTC can only make the
        // warning earlier/faster, never silence it.
        uint32_t requested = 0;
        if (cm >= 300 && cm <= 400) requested = 2000;
        else if (cm >= 200) requested = 1500;
        else if (cm >= 100) requested = 1000;
        else if (cm >= 50) requested = 500;
        else if (cm > 20) requested = 250;
        if (approach == RiskLevel::DANGER)
            requested = requested ? (requested < 250 ? requested : 250) : 250;

        if (!requested) {
            periodMs_ = 0;
            buzzerOn_ = false;
            return false;
        }
        if (requested != periodMs_) {
            periodMs_ = requested;
            buzzerOn_ = true;
            nextToggleMs_ = now + 100;
            return true;
        }
        if (static_cast<int32_t>(now - nextToggleMs_) >= 0) {
            buzzerOn_ = !buzzerOn_;
            const uint32_t phase = periodMs_ - 100;
            const uint32_t interval = buzzerOn_ ? 100 : phase;
            const uint32_t late = now - nextToggleMs_;
            nextToggleMs_ += interval;
            if (late >= interval) nextToggleMs_ += (late / interval) * interval;
        }
        return buzzerOn_;
    }

public:
    WarningOutput update(RiskLevel risk, const ProcessedData& data, uint32_t now) {
        if (data.fall_detected) {
            periodMs_ = 0;
            buzzerOn_ = true;
            return {true, true};
        }
        auto output = getWarningOutput(risk);
        output.soundAlert = obstacleSound(data, now) ||
                            (data.battery_low && now % 10000 < 200);
        return output;
    }
    uint32_t buzzerPeriodMs() const { return periodMs_; }
};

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
