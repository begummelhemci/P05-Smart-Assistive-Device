#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_MPU6050.h>
#include <Adafruit_Sensor.h>
#include <math.h>

const int TRIG_PIN = D2;
const int ECHO_PIN = D3;
const int BATTERY_PIN = D1;

const bool BATTERY_MEASUREMENT_ENABLED = false;

Adafruit_MPU6050 mpu;
bool mpuReady = false;

// Read ultrasonic distance
float readDistance() {
    digitalWrite(TRIG_PIN, LOW);
    delayMicroseconds(2);
    digitalWrite(TRIG_PIN, HIGH);
    delayMicroseconds(10);
    digitalWrite(TRIG_PIN, LOW);

    long duration = pulseIn(ECHO_PIN, HIGH, 30000);

    if (duration == 0) {
        return NAN;
    }

    return duration * 0.0343 / 2;
}

// Read battery voltage
float readBatteryVoltage() {
    if (!BATTERY_MEASUREMENT_ENABLED) {
        return NAN;
    }

    return analogReadMilliVolts(BATTERY_PIN) * 2.0 / 1000.0;
}

// Print valid JSON values
void printValue(float value) {
    if (!isfinite(value)) {
        Serial.print("null");
    } else {
        Serial.print(value, 3);
    }
}

void setup() {
    Serial.begin(115200);

    pinMode(TRIG_PIN, OUTPUT);
    pinMode(ECHO_PIN, INPUT);

    Wire.begin(D4, D5);
    mpuReady = mpu.begin();
}

void loop() {
    float distance = readDistance();
    float battery = readBatteryVoltage();

    sensors_event_t a, g, temp;

    bool motionReady = mpuReady &&
        mpu.getEvent(&a, &g, &temp);

    Serial.print("{\"distance_cm\":");
    printValue(distance);

    Serial.print(",\"accel_x\":");
    printValue(motionReady ? a.acceleration.x : NAN);

    Serial.print(",\"accel_y\":");
    printValue(motionReady ? a.acceleration.y : NAN);

    Serial.print(",\"accel_z\":");
    printValue(motionReady ? a.acceleration.z : NAN);

    Serial.print(",\"gyro_x\":");
    printValue(motionReady ? g.gyro.x : NAN);

    Serial.print(",\"gyro_y\":");
    printValue(motionReady ? g.gyro.y : NAN);

    Serial.print(",\"gyro_z\":");
    printValue(motionReady ? g.gyro.z : NAN);

    Serial.print(",\"battery_v\":");
    printValue(battery);

    Serial.println("}");

    delay(500);
}