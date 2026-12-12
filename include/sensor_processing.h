#pragma once

// Sensor data processing layer (Burakhan Büyüklüoğlu)
//
// Takes raw SensorData from the sensor layer (Berkay) and produces filtered
// values for obstacle detection (Rukiye) and the AI/logging side (Emirhan).
//
//   SensorData (raw)  ->  SensorProcessor::update()  ->  ProcessedData
//
// Units expected in SensorData (Adafruit MPU6050 library):
//   distance: cm, acceleration: m/s^2, gyro: rad/s, battery: V
//
// This file uses only the C++ standard library so it can be built and tested
// on a PC as well as on the ESP32-S3.

#include <stdint.h>
#include "sensor_data.h"

struct ProcessingConfig {
    // Ultrasonic
    // Median window. The median lags about (size / 2) samples behind, so:
    //   50 ms sampling -> 5 (design value), 150 ms sampling -> 3
    int medianSize = 5;                // 1..5
    float minDistanceCm = 2.0f;
    float maxDistanceCm = 400.0f;
    uint32_t invalidTimeoutMs = 500;   // no valid echo this long -> distance invalid
    float speedTimeConstantS = 0.12f;  // smoothing of approach speed
    float minApproachSpeedCmS = 10.0f; // slower than this -> no TTC

    // IMU
    float tiltTimeConstantS = 1.0f;    // complementary filter: gyro short term, accel long term
    float freeFallG = 0.4f;            // total acceleration below this -> free fall
    float lyingTiltDeg = 60.0f;        // tilt above this -> cane is lying down
    float uprightTiltDeg = 30.0f;      // tilt below this -> cane picked up again
    uint32_t fallWindowMs = 2000;      // time allowed between free fall and lying down
    uint32_t lyingTimeMs = 1000;       // must stay lying this long
    uint32_t fallAlarmMaxMs = 10000;   // fall alarm ends after this

    // Battery
    float batteryLowV = 3.5f;
};

struct ProcessedData {
    uint32_t timestamp_ms;

    // Distance: nearest valid sensor after median filtering
    float distance_cm;          // NaN when invalid
    bool distance_valid;
    float approach_speed_cm_s;  // positive = obstacle getting closer
    float ttc_s;                // time to collision, +infinity when not approaching

    // Per sensor filtered distance (NaN when that sensor is invalid)
    float distance1_cm;
    float distance2_cm;

    // Motion
    float tilt_deg;             // 0 = upright, 90 = lying
    float total_accel_g;        // about 1.0 when still
    bool motion_valid;
    bool free_fall;
    bool fall_detected;

    // Battery
    float battery_v;
    bool battery_valid;
    bool battery_low;
};

// Processing for one ultrasonic sensor (median filter, approach speed, TTC)
class DistanceFilter {
public:
    static const int MAX_MEDIAN_SIZE = 5;

    explicit DistanceFilter(const ProcessingConfig& config);

    void reset();
    void update(uint32_t timestampMs, float rawCm, bool rawValid);

    bool valid() const { return valid_; }
    float distanceCm() const;
    float approachSpeedCmS() const { return speed_; }
    float ttcS() const;

private:
    float median() const;
    int medianSize() const;

    const ProcessingConfig& config_;
    float buffer_[MAX_MEDIAN_SIZE];
    int count_;
    int index_;
    bool valid_;
    bool hasLastValid_;
    uint32_t lastValidMs_;
    float filtered_;
    bool hasPrevious_;
    float previousCm_;
    uint32_t previousMs_;
    float speed_;
};

class SensorProcessor {
public:
    explicit SensorProcessor(const ProcessingConfig& config = ProcessingConfig());

    void reset();
    ProcessedData update(const SensorData& raw);

private:
    void updateMotion(const SensorData& raw, ProcessedData& out);
    void updateFall(uint32_t now, ProcessedData& out);

    ProcessingConfig config_;
    DistanceFilter distance1_;
    DistanceFilter distance2_;

    bool hasMotion_;
    uint32_t lastMotionMs_;
    float pitchDeg_;
    float rollDeg_;
    float tiltDeg_;
    float totalAccelG_;

    bool freeFallSeen_;
    uint32_t freeFallMs_;
    bool lyingSeen_;
    uint32_t lyingStartMs_;
    bool fallAlarm_;
    uint32_t fallAlarmStartMs_;
};
