
#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_MPU6050.h>
#include <Adafruit_Sensor.h>
#include <math.h>

#include "pins.h"
#include "sensor_data.h"

// Configuration
constexpr bool MOCK_MODE = true;
constexpr bool BATTERY_MEASUREMENT_ENABLED = false;

constexpr uint32_t SAMPLE_INTERVAL_MS = 150;
constexpr uint32_t ECHO_TIMEOUT_US = 30000;
constexpr uint32_t SENSOR_GAP_MS = 60;

constexpr float BATTERY_DIVIDER_RATIO = 2.0f;
constexpr uint8_t BATTERY_SAMPLES = 8;

Adafruit_MPU6050 mpu;

bool mpuReady = false;
uint32_t lastSample = 0;


// Read one HC-SR04 sensor
float readDistance(uint8_t trigPin, uint8_t echoPin) {

    digitalWrite(trigPin, LOW);
    delayMicroseconds(2);

    digitalWrite(trigPin, HIGH);
    delayMicroseconds(10);

    digitalWrite(trigPin, LOW);

    unsigned long duration =
        pulseIn(echoPin, HIGH, ECHO_TIMEOUT_US);

    if (duration == 0) {
        return NAN;
    }

    float distance = duration * 0.0343f / 2.0f;

    if (distance < 2.0f || distance > 400.0f) {
        return NAN;
    }

    return distance;
}


// Read battery voltage through voltage divider
float readBatteryVoltage() {

    if (!BATTERY_MEASUREMENT_ENABLED) {
        return NAN;
    }

    uint32_t totalMilliVolts = 0;

    for (uint8_t i = 0; i < BATTERY_SAMPLES; i++) {
        totalMilliVolts +=
            analogReadMilliVolts(Pins::BATTERY_PIN);

        delay(2);
    }

    float adcVoltage =
        (totalMilliVolts / (float)BATTERY_SAMPLES) / 1000.0f;

    return adcVoltage * BATTERY_DIVIDER_RATIO;
}


// Calculate approximate tilt angle
float calculateTilt(const SensorData& data) {

    if (!data.motion_valid) {
        return NAN;
    }

    float horizontal = sqrtf(
        data.accel_x * data.accel_x +
        data.accel_y * data.accel_y
    );

    if (hypotf(horizontal, data.accel_z) < 0.1f) {
        return NAN;
    }

    return atan2f(horizontal, data.accel_z)
           * 180.0f / PI;
}


// Read all physical sensors
SensorData readSensors() {

    SensorData data{};

    data.timestamp_ms = millis();

    // First ultrasonic sensor
    data.distance_cm = readDistance(
        Pins::TRIG_PIN,
        Pins::ECHO_PIN
    );

    data.distance_valid = isfinite(data.distance_cm);

    // Prevent ultrasonic cross-talk
    delay(SENSOR_GAP_MS);

    // Second ultrasonic sensor
    data.distance2_cm = readDistance(
        Pins::TRIG_PIN_2,
        Pins::ECHO_PIN_2
    );

    data.distance2_valid = isfinite(data.distance2_cm);

    // MPU6050
    sensors_event_t a, g, temp;

    data.motion_valid = false;

    data.accel_x = NAN;
    data.accel_y = NAN;
    data.accel_z = NAN;

    data.gyro_x = NAN;
    data.gyro_y = NAN;
    data.gyro_z = NAN;

    if (mpuReady) {

        mpu.getEvent(&a, &g, &temp);

        data.accel_x = a.acceleration.x;
        data.accel_y = a.acceleration.y;
        data.accel_z = a.acceleration.z;

        data.gyro_x = g.gyro.x;
        data.gyro_y = g.gyro.y;
        data.gyro_z = g.gyro.z;

        data.motion_valid =
            isfinite(data.accel_x) &&
            isfinite(data.accel_y) &&
            isfinite(data.accel_z) &&
            isfinite(data.gyro_x) &&
            isfinite(data.gyro_y) &&
            isfinite(data.gyro_z);
    }

    data.tilt_deg = calculateTilt(data);

    // Battery
    data.battery_v = readBatteryVoltage();
    data.battery_valid = isfinite(data.battery_v);

    return data;
}


// Generate simulated sensor data
SensorData generateMockData() {

    SensorData data{};

    const float distances1[] = {
        250, 150, 80, 30, 31, 150, 30
    };

    const float distances2[] = {
        300, 180, 100, 45, 46, 180, 45
    };

    static uint8_t index = 0;

    data.timestamp_ms = millis();

    data.distance_cm = distances1[index];
    data.distance2_cm = distances2[index];

    index = (index + 1) % 7;

    data.accel_x = 0.02f;
    data.accel_y = 0.01f;
    data.accel_z = 9.81f;

    data.gyro_x = 0.10f;
    data.gyro_y = -0.20f;
    data.gyro_z = 0.0f;

    data.distance_valid = true;
    data.distance2_valid = true;
    data.motion_valid = true;

    data.battery_v = NAN;
    data.battery_valid = false;

    data.tilt_deg = calculateTilt(data);

    return data;
}


// Print JSON values
void printValue(float value) {

    if (isfinite(value)) {
        Serial.print(value, 3);
    } else {
        Serial.print("null");
    }
}


// JSON output for team integration
void printJSON(const SensorData& data) {

    Serial.print("{\"timestamp_ms\":");
    Serial.print(data.timestamp_ms);

    Serial.print(",\"distance_cm\":");
    printValue(data.distance_cm);

    Serial.print(",\"distance2_cm\":");
    printValue(data.distance2_cm);

    Serial.print(",\"accel_x\":");
    printValue(data.accel_x);

    Serial.print(",\"accel_y\":");
    printValue(data.accel_y);

    Serial.print(",\"accel_z\":");
    printValue(data.accel_z);

    Serial.print(",\"gyro_x\":");
    printValue(data.gyro_x);

    Serial.print(",\"gyro_y\":");
    printValue(data.gyro_y);

    Serial.print(",\"gyro_z\":");
    printValue(data.gyro_z);

    Serial.print(",\"tilt_deg\":");
    printValue(data.tilt_deg);

    Serial.print(",\"battery_v\":");
    printValue(data.battery_v);

    Serial.print(",\"distance_valid\":");
    Serial.print(data.distance_valid ? "true" : "false");

    Serial.print(",\"distance2_valid\":");
    Serial.print(data.distance2_valid ? "true" : "false");

    Serial.print(",\"motion_valid\":");
    Serial.print(data.motion_valid ? "true" : "false");

    Serial.print(",\"battery_valid\":");
    Serial.print(data.battery_valid ? "true" : "false");

    Serial.print(",\"mock\":");
    Serial.print(MOCK_MODE ? "true" : "false");

    Serial.println("}");
}


// Initialization
void setup() {

    Serial.begin(115200);

    if (!MOCK_MODE) {

        pinMode(Pins::TRIG_PIN, OUTPUT);
        pinMode(Pins::ECHO_PIN, INPUT);

        pinMode(Pins::TRIG_PIN_2, OUTPUT);
        pinMode(Pins::ECHO_PIN_2, INPUT);

        digitalWrite(Pins::TRIG_PIN, LOW);
        digitalWrite(Pins::TRIG_PIN_2, LOW);

        analogReadResolution(12);

        Wire.begin(
            Pins::MPU_SDA_PIN,
            Pins::MPU_SCL_PIN
        );

        mpuReady = mpu.begin();
    }
}


// Main loop
void loop() {

    uint32_t now = millis();

    if (now - lastSample < SAMPLE_INTERVAL_MS) {
        return;
    }

    lastSample = now;

    SensorData data = MOCK_MODE
        ? generateMockData()
        : readSensors();

    printJSON(data);
}
