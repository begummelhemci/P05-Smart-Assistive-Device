#include "telemetry.h"
#include <cassert>
#include <iostream>

void checkPattern(float cm, uint32_t period) {
    SensorData raw{};
    raw.distance_valid = true;
    raw.distance_cm = cm;
    SensorProcessor processor;
    const auto data = processor.update(raw);
    const auto risk = detectObstacle(cm, data.ttc_s, true, RiskLevel::SAFE);
    AlertController alerts;
    const uint32_t start = UINT32_MAX - 329;
    for (uint32_t dt = 0; dt <= 3000; ++dt) {
        const auto out = alerts.update(risk, data, start + dt);
        const bool expected = period && dt % period < 100;
        if (out.soundAlert != expected) {
            std::cerr << "cadence mismatch cm=" << cm << " period=" << period
                      << " dt=" << dt << " on=" << out.soundAlert
                      << " expected=" << expected << '\n';
            std::abort();
        }
        assert(out.vibrationAlert == getWarningOutput(risk).vibrationAlert);
    }
}

int main() {
    checkPattern(400, 2000);
    checkPattern(300, 2000);
    checkPattern(299.9f, 1500);
    checkPattern(200, 1500);
    checkPattern(199.9f, 1000);
    checkPattern(100, 1000);
    checkPattern(99.9f, 500);
    checkPattern(50, 500);
    checkPattern(49.9f, 250);
    checkPattern(20.1f, 250);
    checkPattern(20, 100); // no gap
    checkPattern(19.9f, 100);
    checkPattern(2, 100);

    ProcessedData p{};
    p.distance_valid = true;
    p.distance_cm = 350;
    p.ttc_s = 5;
    AlertController alerts;
    auto sample = [&](uint32_t ms) {
        const auto risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, RiskLevel::SAFE);
        return alerts.update(risk, p, ms);
    };
    assert(sample(0).soundAlert);
    assert(!sample(100).soundAlert);
    p.ttc_s = 1.99f;
    assert(sample(150).soundAlert); // early danger starts during the slow gap
    p.distance_cm = 180;
    assert(!sample(250).soundAlert);
    assert(sample(400).soundAlert);
    p.ttc_s = 1;
    assert(!sample(500).soundAlert);
    p.ttc_s = 0.99f;
    assert(sample(550).soundAlert && sample(700).soundAlert);
    p.ttc_s = 2;
    assert(sample(750).soundAlert); // distance band changed, new cycle starts immediately
    p.distance_valid = false;
    p.ttc_s = 0;
    assert(!sample(800).soundAlert);
    p.battery_low = true;
    assert(sample(10000).soundAlert && !sample(10200).soundAlert);
    p.fall_detected = true;
    auto out = sample(10500);
    assert(out.soundAlert && out.vibrationAlert);
    p.fall_detected = false;
    assert(!sample(10600).soundAlert);
    std::cout << "Buzzer cadence, rollover, TTC, priorities and vibration passed\n";
}
