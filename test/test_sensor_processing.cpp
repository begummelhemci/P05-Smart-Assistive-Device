// Tests for the sensor data processing layer.
// Build on a PC, for example:
//   g++ -std=c++17 -Iinclude test/test_sensor_processing.cpp src/sensor_processing.cpp src/obstacle_detection.cpp -o test_sensor_processing

#include "sensor_processing.h"
#include "obstacle_detection.h"

#include <cmath>
#include <iostream>
#include <limits>

int passedTests = 0;
int failedTests = 0;

const float NaN = std::numeric_limits<float>::quiet_NaN();
const float G = 9.80665f;

void check(const char* name, bool condition, float value = NaN) {
    if (condition) {
        std::cout << "PASSED: " << name << std::endl;
        passedTests++;
    } else {
        std::cerr << "FAILED: " << name;
        if (!std::isnan(value)) {
            std::cerr << " | Value: " << value;
        }
        std::cerr << std::endl;
        failedTests++;
    }
}

bool near(float actual, float expected, float tolerance) {
    return std::isfinite(actual) && std::fabs(actual - expected) <= tolerance;
}

// Upright, still cane with valid readings
SensorData sample(uint32_t t, float d1, bool v1 = true,
                  float d2 = NaN, bool v2 = false) {
    SensorData s{};
    s.timestamp_ms = t;
    s.distance_cm = d1;
    s.distance_valid = v1;
    s.distance2_cm = d2;
    s.distance2_valid = v2;
    s.accel_x = 0.0f;
    s.accel_y = 0.0f;
    s.accel_z = G;
    s.gyro_x = 0.0f;
    s.gyro_y = 0.0f;
    s.gyro_z = 0.0f;
    s.tilt_deg = 0.0f;
    s.motion_valid = true;
    s.battery_v = NaN;
    s.battery_valid = false;
    return s;
}

SensorData motion(uint32_t t, float axG, float ayG, float azG) {
    SensorData s = sample(t, 250.0f);
    s.accel_x = axG * G;
    s.accel_y = ayG * G;
    s.accel_z = azG * G;
    return s;
}

const uint32_t STEP = 150;  // same sample interval as the sensor firmware

int main() {
    // 1. MEDIAN FILTER
    {
        SensorProcessor p;
        ProcessedData out{};
        const float readings[] = {100, 100, 100, 300, 100, 100};
        uint32_t t = 0;
        for (float r : readings) {
            out = p.update(sample(t, r));
            t += STEP;
        }
        check("Median removes single outlier", near(out.distance_cm, 100.0f, 0.01f), out.distance_cm);
    }
    {
        SensorProcessor p;
        p.update(sample(0, 250));
        ProcessedData out = p.update(sample(50, 150));
        check("Buffer filling: closer of two values is used", near(out.distance_cm, 150.0f, 0.01f),
              out.distance_cm);
    }
    {
        ProcessingConfig config;
        config.medianSize = 3;
        SensorProcessor p(config);
        ProcessedData out{};
        const float readings[] = {200, 200, 200, 100, 100};
        uint32_t t = 0;
        for (float r : readings) {
            out = p.update(sample(t, r));
            t += STEP;
        }
        check("Median of 3 follows a step after 2 samples", near(out.distance_cm, 100.0f, 0.01f),
              out.distance_cm);
    }

    // 2. INVALID READINGS
    {
        SensorProcessor p;
        p.update(sample(0, 120));
        p.update(sample(150, 120));
        ProcessedData out = p.update(sample(300, NaN, false));
        check("Single invalid reading keeps last value",
              out.distance_valid && near(out.distance_cm, 120.0f, 0.01f), out.distance_cm);

        out = p.update(sample(450, NaN, false));
        out = p.update(sample(600, NaN, false));
        check("Invalid for 450 ms is still held", out.distance_valid);

        out = p.update(sample(750, NaN, false));
        check("Invalid for 600 ms becomes invalid",
              !out.distance_valid && std::isnan(out.distance_cm));

        out = p.update(sample(900, 80));
        check("First valid reading after timeout", out.distance_valid && near(out.distance_cm, 80.0f, 0.01f));
        check("Speed restarts after timeout", near(out.approach_speed_cm_s, 0.0f, 0.01f),
              out.approach_speed_cm_s);
    }
    {
        SensorProcessor p;
        ProcessedData out = p.update(sample(0, 450));
        check("Reading above 400 cm is rejected", !out.distance_valid);
        out = p.update(sample(150, 1.0f));
        check("Reading below 2 cm is rejected", !out.distance_valid);
    }

    // 3. APPROACH SPEED AND TTC
    {
        SensorProcessor p;
        ProcessedData out{};
        float d = 300.0f;
        for (uint32_t t = 0; t <= 1500; t += STEP) {  // 100 cm/s
            out = p.update(sample(t, d));
            d -= 100.0f * STEP / 1000.0f;
        }
        check("Approach speed about 100 cm/s", near(out.approach_speed_cm_s, 100.0f, 10.0f),
              out.approach_speed_cm_s);
        check("TTC = distance / speed",
              near(out.ttc_s, out.distance_cm / out.approach_speed_cm_s, 0.001f), out.ttc_s);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        for (uint32_t t = 0; t <= 1500; t += STEP) {
            out = p.update(sample(t, 150));
        }
        check("Still obstacle: no TTC", std::isinf(out.ttc_s), out.ttc_s);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        float d = 50.0f;
        for (uint32_t t = 0; t <= 1500; t += STEP) {
            out = p.update(sample(t, d));
            d += 80.0f * STEP / 1000.0f;
        }
        check("Moving away: negative speed", out.approach_speed_cm_s < -60.0f, out.approach_speed_cm_s);
        check("Moving away: no TTC", std::isinf(out.ttc_s), out.ttc_s);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        float d = 200.0f;
        for (uint32_t t = 0; t <= 1500; t += STEP) {  // 5 cm/s, too slow
            out = p.update(sample(t, d));
            d -= 5.0f * STEP / 1000.0f;
        }
        check("Very slow approach: no TTC", std::isinf(out.ttc_s), out.ttc_s);
    }

    // 4. TWO ULTRASONIC SENSORS
    {
        SensorProcessor p;
        ProcessedData out = p.update(sample(0, 150, true, 90, true));
        check("Nearest of two sensors is used", near(out.distance_cm, 90.0f, 0.01f), out.distance_cm);
        check("Per sensor values are kept",
              near(out.distance1_cm, 150.0f, 0.01f) && near(out.distance2_cm, 90.0f, 0.01f));

        SensorProcessor q;
        out = q.update(sample(0, NaN, false, 70, true));
        check("Second sensor alone is enough", out.distance_valid && near(out.distance_cm, 70.0f, 0.01f));
    }

    // 5. UNITS AND TILT
    {
        SensorProcessor p;
        ProcessedData out = p.update(motion(0, 0, 0, 1));
        check("9.81 m/s^2 is 1 g", near(out.total_accel_g, 1.0f, 0.001f), out.total_accel_g);
        check("Upright cane: tilt about 0", near(out.tilt_deg, 0.0f, 0.5f), out.tilt_deg);
    }
    {
        SensorProcessor p;
        SensorData s = sample(0, 250);
        s.gyro_x = 1.0f;  // rad/s
        p.update(s);
        s.timestamp_ms = 100;
        s.accel_z = 0.0f;  // no accelerometer help (free fall), gyro only
        ProcessedData out = p.update(s);
        check("Gyro rad/s converted to deg/s", near(out.tilt_deg, 5.73f, 0.05f), out.tilt_deg);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        for (uint32_t t = 0; t <= 5000; t += STEP) {
            out = p.update(motion(t, 0, 1, 0));
        }
        check("Lying cane: tilt about 90", near(out.tilt_deg, 90.0f, 1.0f), out.tilt_deg);
    }
    {
        SensorProcessor p;
        SensorData s = sample(0, 250);
        s.motion_valid = false;
        s.accel_x = s.accel_y = s.accel_z = NaN;
        ProcessedData out = p.update(s);
        check("Invalid motion data: tilt NaN", !out.motion_valid && std::isnan(out.tilt_deg));
    }

    // 6. FALL DETECTION
    {
        SensorProcessor p;
        ProcessedData out{};
        uint32_t t = 0;
        for (; t <= 1500; t += STEP) out = p.update(motion(t, 0, 0, 1));
        for (; t <= 8000; t += STEP) {  // slowly laid down, no free fall
            out = p.update(motion(t, 0, 1, 0));
            if (out.fall_detected) break;
        }
        check("Laying cane down: no fall alarm", !out.fall_detected);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        uint32_t t = 0;
        for (; t <= 1500; t += STEP) out = p.update(motion(t, 0, 0, 1));
        for (int i = 0; i < 3; i++, t += STEP) out = p.update(motion(t, 0, 0, 0.05f));
        check("Free fall is seen", out.free_fall);

        uint32_t lyingStart = t;
        uint32_t alarmAt = 0;
        for (; t <= lyingStart + 4000; t += STEP) {
            out = p.update(motion(t, 0, 1, 0));
            if (out.fall_detected && alarmAt == 0) alarmAt = t;
        }
        check("Free fall + lying: fall alarm", alarmAt != 0);
        check("Alarm within 3 s of landing", alarmAt != 0 && alarmAt - lyingStart <= 3000,
              static_cast<float>(alarmAt - lyingStart));

        for (int i = 0; i < 40 && out.fall_detected; i++, t += STEP) {
            out = p.update(motion(t, 0, 0, 1));
        }
        check("Alarm ends when cane is picked up", !out.fall_detected);
    }
    {
        SensorProcessor p;
        ProcessedData out{};
        uint32_t t = 0;
        for (; t <= 1500; t += STEP) out = p.update(motion(t, 0, 0, 1));
        for (int i = 0; i < 3; i++, t += STEP) out = p.update(motion(t, 0, 0, 0.05f));
        bool alarmSeen = false;
        for (uint32_t end = t + 16000; t <= end; t += STEP) {
            out = p.update(motion(t, 0, 1, 0));
            alarmSeen = alarmSeen || out.fall_detected;
        }
        check("Alarm stops after 10 s even if cane stays down", alarmSeen && !out.fall_detected);
    }

    // 7. BATTERY
    {
        SensorProcessor p;
        SensorData s = sample(0, 250);
        s.battery_v = 3.4f;
        s.battery_valid = true;
        check("Battery below 3.5 V is low", p.update(s).battery_low);
        s.battery_v = 3.9f;
        check("Battery 3.9 V is fine", !p.update(s).battery_low);
        s.battery_valid = false;
        check("Unknown battery is not low", !p.update(s).battery_low);
    }

    // 8. TOGETHER WITH OBSTACLE DETECTION
    {
        SensorProcessor p;
        RiskLevel risk = RiskLevel::SAFE;
        ProcessedData out{};
        float d = 250.0f;
        RiskLevel riskAt150 = RiskLevel::SAFE;
        for (uint32_t t = 0; t <= 2000; t += STEP) {  // fast approach, 100 cm/s
            out = p.update(sample(t, d));
            risk = detectObstacle(out.distance_cm, out.ttc_s, out.distance_valid, risk);
            if (out.distance_cm <= 150.0f && riskAt150 == RiskLevel::SAFE) riskAt150 = risk;
            d -= 100.0f * STEP / 1000.0f;
        }
        check("Fast approach: DANGER already near 150 cm (TTC)", riskAt150 == RiskLevel::DANGER,
              static_cast<float>(riskAt150));

        RiskLevel r = RiskLevel::SAFE;
        SensorProcessor q;
        for (uint32_t t = 0; t <= 900; t += STEP) {
            out = q.update(sample(t, NaN, false));
            r = detectObstacle(out.distance_cm, out.ttc_s, out.distance_valid, r);
        }
        check("No echo at all: UNRELIABLE", r == RiskLevel::UNRELIABLE, static_cast<float>(r));
    }

    std::cout << "\n------------------------" << std::endl;
    std::cout << "Passed: " << passedTests << std::endl;
    std::cout << "Failed: " << failedTests << std::endl;
    std::cout << "------------------------" << std::endl;

    if (failedTests == 0) {
        std::cout << "All tests passed!" << std::endl;
        return 0;
    }
    std::cout << "Some tests failed!" << std::endl;
    return 1;
}
