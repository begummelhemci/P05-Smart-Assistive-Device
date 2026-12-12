#include "sensor_processing.h"

#include <cmath>
#include <limits>

namespace {

const float NaN = std::numeric_limits<float>::quiet_NaN();
const float INF = std::numeric_limits<float>::infinity();
const float STANDARD_GRAVITY = 9.80665f;  // m/s^2 per g
const float RAD_TO_DEG = 57.2957795f;
const float MAX_MOTION_GAP_S = 1.0f;      // longer gap -> restart tilt from accelerometer

}  // namespace

// ============================================================
//  DistanceFilter
// ============================================================

DistanceFilter::DistanceFilter(const ProcessingConfig& config)
    : config_(config) {
    reset();
}

void DistanceFilter::reset() {
    count_ = 0;
    index_ = 0;
    valid_ = false;
    hasLastValid_ = false;
    lastValidMs_ = 0;
    filtered_ = NaN;
    hasPrevious_ = false;
    previousCm_ = NaN;
    previousMs_ = 0;
    speed_ = 0.0f;
}

int DistanceFilter::medianSize() const {
    if (config_.medianSize < 1) return 1;
    if (config_.medianSize > MAX_MEDIAN_SIZE) return MAX_MEDIAN_SIZE;
    return config_.medianSize;
}

float DistanceFilter::median() const {
    float sorted[MAX_MEDIAN_SIZE];
    for (int i = 0; i < count_; i++) {
        sorted[i] = buffer_[i];
    }
    for (int i = 1; i < count_; i++) {  // insertion sort, at most 5 values
        float key = sorted[i];
        int j = i - 1;
        while (j >= 0 && sorted[j] > key) {
            sorted[j + 1] = sorted[j];
            j--;
        }
        sorted[j + 1] = key;
    }
    // With an even count (buffer still filling) take the lower middle value:
    // the closer distance is the safer choice.
    return sorted[(count_ - 1) / 2];
}

void DistanceFilter::update(uint32_t timestampMs, float rawCm, bool rawValid) {
    const bool usable = rawValid && std::isfinite(rawCm) &&
                        rawCm >= config_.minDistanceCm &&
                        rawCm <= config_.maxDistanceCm;

    if (!usable) {
        // A single bad echo keeps the last good value.
        // Only a long run of bad echoes makes the distance invalid.
        if (!hasLastValid_ ||
            timestampMs - lastValidMs_ >= config_.invalidTimeoutMs) {
            const bool hadValid = hasLastValid_;
            const uint32_t lastValid = lastValidMs_;
            reset();
            hasLastValid_ = hadValid;
            lastValidMs_ = lastValid;
        }
        return;
    }

    // Median filter removes single wrong readings
    const int size = medianSize();
    buffer_[index_] = rawCm;
    index_ = (index_ + 1) % size;
    if (count_ < size) {
        count_++;
    }
    filtered_ = median();
    valid_ = true;
    hasLastValid_ = true;
    lastValidMs_ = timestampMs;

    // Approach speed, smoothed with a time based low-pass filter
    if (hasPrevious_ && timestampMs > previousMs_) {
        const float dt = (timestampMs - previousMs_) / 1000.0f;
        const float instant = (previousCm_ - filtered_) / dt;
        const float a = dt / (config_.speedTimeConstantS + dt);
        speed_ += a * (instant - speed_);
    }
    hasPrevious_ = true;
    previousCm_ = filtered_;
    previousMs_ = timestampMs;
}

float DistanceFilter::distanceCm() const {
    return valid_ ? filtered_ : NaN;
}

float DistanceFilter::ttcS() const {
    if (!valid_ || speed_ <= config_.minApproachSpeedCmS) {
        return INF;
    }
    return filtered_ / speed_;
}

// ============================================================
//  SensorProcessor
// ============================================================

SensorProcessor::SensorProcessor(const ProcessingConfig& config)
    : config_(config), distance1_(config_), distance2_(config_) {
    reset();
}

void SensorProcessor::reset() {
    distance1_.reset();
    distance2_.reset();

    hasMotion_ = false;
    lastMotionMs_ = 0;
    pitchDeg_ = 0.0f;
    rollDeg_ = 0.0f;
    tiltDeg_ = NaN;
    totalAccelG_ = NaN;

    freeFallSeen_ = false;
    freeFallMs_ = 0;
    lyingSeen_ = false;
    lyingStartMs_ = 0;
    fallAlarm_ = false;
    fallAlarmStartMs_ = 0;
}

ProcessedData SensorProcessor::update(const SensorData& raw) {
    ProcessedData out{};
    out.timestamp_ms = raw.timestamp_ms;

    // ---------- Distance ----------
    distance1_.update(raw.timestamp_ms, raw.distance_cm, raw.distance_valid);
    distance2_.update(raw.timestamp_ms, raw.distance2_cm, raw.distance2_valid);

    out.distance1_cm = distance1_.distanceCm();
    out.distance2_cm = distance2_.distanceCm();

    // Use the most dangerous value of the valid sensors
    out.distance_valid = distance1_.valid() || distance2_.valid();
    out.distance_cm = NaN;
    out.approach_speed_cm_s = 0.0f;
    out.ttc_s = INF;

    const DistanceFilter* filters[2] = {&distance1_, &distance2_};
    bool first = true;
    for (const DistanceFilter* f : filters) {
        if (!f->valid()) {
            continue;
        }
        if (first || f->distanceCm() < out.distance_cm) {
            out.distance_cm = f->distanceCm();
        }
        if (first || f->approachSpeedCmS() > out.approach_speed_cm_s) {
            out.approach_speed_cm_s = f->approachSpeedCmS();
        }
        first = false;
        if (f->ttcS() < out.ttc_s) {
            out.ttc_s = f->ttcS();
        }
    }

    // ---------- Motion and fall ----------
    updateMotion(raw, out);
    updateFall(raw.timestamp_ms, out);

    // ---------- Battery ----------
    out.battery_valid = raw.battery_valid && std::isfinite(raw.battery_v);
    out.battery_v = out.battery_valid ? raw.battery_v : NaN;
    out.battery_low = out.battery_valid && raw.battery_v < config_.batteryLowV;

    return out;
}

void SensorProcessor::updateMotion(const SensorData& raw, ProcessedData& out) {
    const bool usable = raw.motion_valid &&
                        std::isfinite(raw.accel_x) && std::isfinite(raw.accel_y) &&
                        std::isfinite(raw.accel_z) && std::isfinite(raw.gyro_x) &&
                        std::isfinite(raw.gyro_y);

    out.motion_valid = usable;
    if (!usable) {
        out.tilt_deg = NaN;
        out.total_accel_g = NaN;
        out.free_fall = false;
        return;
    }

    // Library units -> g and deg/s
    const float ax = raw.accel_x / STANDARD_GRAVITY;
    const float ay = raw.accel_y / STANDARD_GRAVITY;
    const float az = raw.accel_z / STANDARD_GRAVITY;
    const float gx = raw.gyro_x * RAD_TO_DEG;
    const float gy = raw.gyro_y * RAD_TO_DEG;

    totalAccelG_ = std::sqrt(ax * ax + ay * ay + az * az);
    const bool freeFall = totalAccelG_ < config_.freeFallG;

    const float accelPitch = std::atan2(ay, az) * RAD_TO_DEG;
    const float accelRoll = std::atan2(-ax, std::sqrt(ay * ay + az * az)) * RAD_TO_DEG;

    const float dt = hasMotion_ ? (raw.timestamp_ms - lastMotionMs_) / 1000.0f : 0.0f;

    if (!hasMotion_ || dt <= 0.0f || dt > MAX_MOTION_GAP_S) {
        // Start (or restart) from the accelerometer angle
        if (!freeFall) {
            pitchDeg_ = accelPitch;
            rollDeg_ = accelRoll;
        }
    } else {
        // Complementary filter: gyro is good short term, accelerometer long term
        pitchDeg_ += gx * dt;
        rollDeg_ += gy * dt;
        if (!freeFall) {  // accelerometer gives no angle during free fall
            const float alpha = config_.tiltTimeConstantS / (config_.tiltTimeConstantS + dt);
            pitchDeg_ = alpha * pitchDeg_ + (1.0f - alpha) * accelPitch;
            rollDeg_ = alpha * rollDeg_ + (1.0f - alpha) * accelRoll;
        }
    }
    hasMotion_ = true;
    lastMotionMs_ = raw.timestamp_ms;

    // Angle from vertical (0 = upright)
    float c = std::cos(pitchDeg_ / RAD_TO_DEG) * std::cos(rollDeg_ / RAD_TO_DEG);
    if (c > 1.0f) c = 1.0f;
    if (c < -1.0f) c = -1.0f;
    tiltDeg_ = std::acos(c) * RAD_TO_DEG;

    out.tilt_deg = tiltDeg_;
    out.total_accel_g = totalAccelG_;
    out.free_fall = freeFall;
}

void SensorProcessor::updateFall(uint32_t now, ProcessedData& out) {
    if (out.motion_valid) {
        if (out.free_fall) {
            freeFallSeen_ = true;
            freeFallMs_ = now;
            lyingSeen_ = false;
        }

        const bool recentFall = freeFallSeen_ &&
            now - freeFallMs_ < config_.fallWindowMs + config_.lyingTimeMs;

        if (!fallAlarm_ && recentFall && tiltDeg_ > config_.lyingTiltDeg) {
            if (!lyingSeen_) {
                lyingSeen_ = true;
                lyingStartMs_ = now;
            }
            if (now - lyingStartMs_ >= config_.lyingTimeMs) {
                fallAlarm_ = true;
                fallAlarmStartMs_ = now;
                freeFallSeen_ = false;
                lyingSeen_ = false;
            }
        } else if (tiltDeg_ <= config_.lyingTiltDeg) {
            lyingSeen_ = false;
        }

        // Alarm ends when the cane is picked up again
        if (fallAlarm_ && tiltDeg_ < config_.uprightTiltDeg) {
            fallAlarm_ = false;
        }
    }

    // ...or after the maximum alarm time
    if (fallAlarm_ && now - fallAlarmStartMs_ > config_.fallAlarmMaxMs) {
        fallAlarm_ = false;
    }

    out.fall_detected = fallAlarm_;
}
