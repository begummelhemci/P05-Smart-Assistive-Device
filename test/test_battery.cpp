#include "battery.h"
#include "telemetry.h"
#include <cassert>
#include <iostream>

int main() {
#if defined(P05_D1_DIVIDER) && P05_D1_DIVIDER
    static_assert(Hardware::battery, "Verified divider profile must enable ADC");
#else
    static_assert(!Hardware::battery, "Normal ADC must be disabled");
#endif
    static_assert(Hardware::divider == 2.0f, "10k/10k divider");
    int reads = 0;
    assert(std::isnan(Battery::measure(false, [&] { ++reads; return 1850; })));
    assert(reads == 0);
    unsigned i = 0;
    const float average = Battery::measure(true, [&] { return i++ % 2 ? 1840 : 1860; });
    assert(i == 8 && std::fabs(average - 3.7f) < 0.0001f);

    ProcessingConfig config;
    config.batteryLowV = Hardware::lowV;
    config.batteryRecoveryV = Hardware::recoveryV;
    SensorProcessor processor(config);
    SensorData raw{};
    auto check = [&](unsigned adc, unsigned expectedMv, bool low) {
        raw.timestamp_ms += 1000;
        raw.battery_v = Battery::measure(true, [adc] { return adc; });
        raw.battery_valid = std::isfinite(raw.battery_v);
        auto p = processor.update(raw);
        auto frame = encodeFrame(p, RiskLevel::UNRELIABLE);
        assert(p.battery_valid == (expectedMv != 65535));
        assert(frame.mv == expectedMv && frame.percent == 255);
        assert(p.battery_low == low && bool(frame.flags & 2) == low);
        AlertController alerts;
        assert(alerts.update(RiskLevel::SAFE, p, 10000).soundAlert == low);
        assert(!alerts.update(RiskLevel::SAFE, p, 10200).soundAlert);
        p.distance_valid = true;
        p.distance_cm = 40;
        assert(alerts.update(RiskLevel::DANGER, p, 10200).soundAlert);
        std::cout << adc << " -> " << frame.mv << " low=" << low << '\n';
    };
    check(2100, 4200, false);
    check(1920, 3840, false);
    check(1863, 3726, false);
    check(1850, 3700, false);
    check(1750, 3500, false);
    check(1749, 3498, true);
    check(1799, 3598, true);
    check(0, 65535, false);
    check(1775, 3550, true);
    check(1800, 3600, false);
    check(1500, 3000, true);
    check(1499, 65535, false);
    check(2101, 65535, false);
    check(3100, 65535, false);
    processor.reset();
    check(1775, 3550, false);
}
