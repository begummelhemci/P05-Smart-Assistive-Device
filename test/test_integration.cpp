#include "telemetry.h"
#include <cassert>
int main() {
    SensorProcessor processor;
    SensorData raw{};
    raw.distance_valid = raw.battery_valid = true;
    raw.distance_cm = 35;
    raw.battery_v = 3.4f;
    auto p = processor.update(raw);
    auto risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, RiskLevel::SAFE);
    assert(risk == RiskLevel::CRITICAL);
    auto out = alerts(risk, false, false, 500);
    assert(out.soundAlert && out.vibrationAlert);
    auto f = encodeFrame(p, risk);
    assert(f.mm == 350 && f.mv == 3400 && f.flags == 2 && f.percent == 255);
    assert(f.tiltTenths == 65535 && alerts(RiskLevel::SAFE, false, true, 100).soundAlert);
    raw.distance_valid = raw.battery_valid = false;
    raw.timestamp_ms = 50;
    assert(processor.update(raw).distance_valid);
    raw.timestamp_ms = 500;
    p = processor.update(raw);
    assert(!p.distance_valid && !p.battery_low);
    assert(encodeFrame(p, RiskLevel::UNRELIABLE).mm == 65535);
    assert(alerts(RiskLevel::UNRELIABLE, true, false, 500).vibrationAlert);
}
