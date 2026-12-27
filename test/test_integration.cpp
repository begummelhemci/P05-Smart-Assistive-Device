#include "telemetry.h"
#include <cassert>
#include <cstring>
#include <initializer_list>
int main() {
    SensorProcessor processor;
    SensorData raw{};
    raw.distance_valid = raw.battery_valid = true;
    raw.distance_cm = 35;
    raw.battery_v = 3.4f;
    auto p = processor.update(raw);
    auto risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, RiskLevel::SAFE);
    assert(risk == RiskLevel::DANGER);
    AlertController alerts;
    auto out = alerts.update(risk, p, 500);
    assert(out.soundAlert && out.vibrationAlert);
    out = alerts.update(risk, p, 650);
    assert(!out.soundAlert && out.vibrationAlert);
    auto f = encodeFrame(p, risk);
    // BLE v1 fixture shared with mobil_app/test/battery_percent_test.dart.
    const uint8_t expected[] = {
        1, 2, 2, 255, 94, 1, 255, 255, 72, 13, 255, 255, 0, 0, 0, 0
    };
    static_assert(sizeof(expected) == sizeof(Frame), "BLE frame length");
    assert(std::memcmp(&f, expected, sizeof f) == 0);
    assert(f.mm == 350 && f.mv == 3400 && f.flags == 2 && f.percent == 255);
    assert(f.tiltTenths == 65535);
    raw.distance_valid = raw.battery_valid = false;
    raw.timestamp_ms = 50;
    assert(processor.update(raw).distance_valid);
    raw.timestamp_ms = 500;
    p = processor.update(raw);
    assert(!p.distance_valid && !p.battery_low);
    assert(encodeFrame(p, RiskLevel::UNRELIABLE).mv == 65535);
    assert(encodeFrame(p, RiskLevel::UNRELIABLE).mm == 65535);
    p.fall_detected = true;
    assert(alerts.update(RiskLevel::UNRELIABLE, p, 1000).vibrationAlert);

    // Valid echoes closer than the 20 cm target still drive both local alerts.
    for (float cm : {2.0f, 19.9f, 20.0f}) {
        processor.reset();
        raw.distance_valid = true;
        raw.distance_cm = cm;
        p = processor.update(raw);
        risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, RiskLevel::SAFE);
        assert(p.distance_valid && risk == RiskLevel::CRITICAL);
        out = alerts.update(risk, p, raw.timestamp_ms);
        assert(out.soundAlert && out.vibrationAlert);
    }
}
