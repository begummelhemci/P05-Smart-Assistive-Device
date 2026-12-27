#include "telemetry.h"
#include "battery.h"
#include "imu.h"
#include "hardware_config.h"
#include <Arduino.h>
#include <Wire.h>
#include <BLE.h>
#include "pins.h"
namespace hw = Hardware;
constexpr uint32_t ECHO_TIMEOUT_US = 30000;
ProcessingConfig config() {
    ProcessingConfig c;
    c.batteryLowV = hw::lowV;
    c.batteryRecoveryV = hw::recoveryV;
    return c;
}
SensorProcessor processor(config());
RiskLevel risk = RiskLevel::UNRELIABLE;
BLECharacteristic streamChr;
bool bleReady = false;

bool startRadio() {
    if (!BLE.begin("P05")) return false;
    auto server = BLE.createServer();
    if (!server) return false;
    server.onDisconnect([](BLEServer, const BLEConnInfo&, uint8_t) {
        BLE.startAdvertising();
    });
    BLEUUID id("a3250001-9412-4972-b05a-0b78292e4b19");
    auto service = server.createService(id);
    if (!service) return false;
    streamChr = service.createCharacteristic(
        BLEUUID("a3250002-9412-4972-b05a-0b78292e4b19"),
        BLEProperty::Read | BLEProperty::Notify, BLEPermission::ReadOpen);
    if (!streamChr || !server.start()) return false;
    auto adv = BLE.getAdvertising();
    adv.addServiceUUID(id);
    return !!adv.start();
}

uint8_t imuAddress = 0;
bool busStarted = false;

uint8_t probe(uint8_t address) {
    Wire.beginTransmission(address);
    return Wire.endTransmission();
}

void busError(const char* op, uint8_t address, uint8_t code) {
    Serial.printf("[I2C] %s 0x%02X code=%u (%s) SDA=%d SCL=%d\n",
        op, address, code, code == 2 ? "NACK" : code == 5 ? "timeout" : "bus error",
        digitalRead(Pins::MPU_SDA_PIN), digitalRead(Pins::MPU_SCL_PIN));
}

bool startBus() {
    Serial.printf("[I2C] SDA=D4/GPIO%u SCL=D5/GPIO%u 100 kHz\n",
                  Pins::MPU_SDA_PIN, Pins::MPU_SCL_PIN);
    if (!Wire.begin(Pins::MPU_SDA_PIN, Pins::MPU_SCL_PIN, 100000)) {
        Serial.println("[I2C] Wire.begin failed; check pin assignment");
        return false;
    }
    Wire.setTimeOut(10);
    // Scan once. Abort on bus errors to avoid repeated timeouts.
    unsigned found = 0;
    for (uint8_t a = 0x08; a <= 0x77; ++a) {
        uint8_t code = probe(a);
        if (!code) {
            Serial.printf("[I2C] ACK 0x%02X\n", a);
            ++found;
        } else if (code != 2) {
            busError("scan aborted at", a, code);
            break;
        }
    }
    Serial.printf("[I2C] devices found=%u\n", found);
    return true;
}

// Read a complete burst, rejecting short transfers and stuck buses.
bool readRegisters(uint8_t reg, uint8_t* buf, size_t n) {
    Wire.beginTransmission(imuAddress);
    Wire.write(reg);
    uint8_t code = Wire.endTransmission(false);
    if (code) {
        busError("register select", imuAddress, code);
        return false;
    }
    size_t received = Wire.requestFrom(imuAddress, n);
    if (received == n) received = Wire.readBytes(buf, n);
    if (received == n) return true;
    Serial.printf("[IMU] 0x%02X reg=0x%02X read %u/%u bytes\n",
                  imuAddress, reg, unsigned(received), unsigned(n));
    return false;
}
bool configureRegister(uint8_t reg, uint8_t value) {
    Wire.beginTransmission(imuAddress);
    Wire.write(reg);
    Wire.write(value);
    uint8_t code = Wire.endTransmission();
    if (code) {
        Serial.printf("[IMU] write failed reg=0x%02X\n", reg);
        busError("configure", imuAddress, code);
        return false;
    }
    uint8_t actual;
    if (!readRegisters(reg, &actual, 1)) return false;
    if (actual == value) return true;
    Serial.printf("[IMU] 0x%02X reg=0x%02X expected=0x%02X got=0x%02X\n",
                  imuAddress, reg, value, actual);
    return false;
}

bool findImu() {
    if (!busStarted) busStarted = startBus();
    if (!busStarted) return false;
    uint8_t selected = 0;
    for (uint8_t a = 0x68; a <= 0x69; ++a) {
        uint8_t code = probe(a);
        if (code) {
            busError("probe", a, code);
            continue;
        }
        imuAddress = a;
        uint8_t id;
        if (!readRegisters(0x75, &id, 1)) continue;
        auto model = Imu::identify(id);
        const char* name = model == Imu::Model::Mpu6050 ? "MPU6050" :
                           model == Imu::Model::Mpu6500 ? "MPU6500" : "unsupported";
        Serial.printf("[IMU] 0x%02X WHO_AM_I=0x%02X %s\n", a, id, name);
        if (!selected && Imu::configure(model, configureRegister)) {
            selected = a;
            Serial.printf("[%s] configured at 0x%02X (+/-2 g, +/-250 deg/s)\n", name, a);
        }
    }
    imuAddress = selected;
    if (!selected) Serial.println("[IMU] unavailable; check power, GND, SDA/D4, SCL/D5, pull-ups and AD0; retry in 2 s");
    return selected != 0;
}
bool motion(SensorData& d) {
    static bool ready = false;
    static uint32_t retry = 0;
    if (!ready) {
        if (int32_t(d.timestamp_ms - retry) < 0) return false;
        retry = d.timestamp_ms + 2000;
        ready = findImu();
        return false;
    }
    uint8_t b[14];
    bool complete = readRegisters(0x3b, b, sizeof b);
    bool zeros = true, ones = true;
    if (complete) {
        for (auto x : b) { zeros &= x == 0; ones &= x == 255; }
        if (zeros || ones) Serial.printf("[IMU] invalid burst: all 0x%02X\n", b[0]);
    }
    if (!complete || zeros || ones) {
        Serial.println("[IMU] motion invalid; retry in 2 s");
        ready = false;
        retry = d.timestamp_ms + 2000;
        return false;
    }
    Imu::decode(b, d);
    return true;
}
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

    // Target 20-400 cm. Keep valid close echoes (2 to <20 cm) for CRITICAL.
    if (distance < 2.0f || distance > 400.0f) {
        return NAN;
    }

    return distance;
}


// Read battery voltage through voltage divider
float readBatteryVoltage(uint32_t now) {
    static uint32_t last = 0;
    static float volts = NAN;
    if (hw::battery && now - last >= 1000) {
        last = now;
        volts = Battery::measure(hw::battery, [] {
            return analogReadMilliVolts(Pins::BATTERY_PIN);
        });
    }
    return volts;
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
void printJSON(const SensorData& data, const ProcessedData& p,
               uint32_t buzzerPeriodMs, bool buzzerOn) {

    Serial.print("{\"timestamp_ms\":");
    Serial.print(data.timestamp_ms);

    Serial.print(",\"distance_cm\":");
    printValue(data.distance_cm);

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
    if (hw::battery) Serial.print(",\"battery_calibrated\":false");

    Serial.print(",\"distance_valid\":");
    Serial.print(data.distance_valid ? "true" : "false");

    Serial.print(",\"motion_valid\":");
    Serial.print(data.motion_valid ? "true" : "false");

    Serial.print(",\"battery_valid\":");
    Serial.print(data.battery_valid ? "true" : "false");

    Serial.print(",\"mock\":false,\"filtered_cm\":");
    printValue(p.distance_cm);
    Serial.print(",\"fall_detected\":");
    Serial.print(p.fall_detected ? "true" : "false");
    Serial.print(",\"battery_low\":");
    Serial.print(p.battery_low ? "true" : "false");
    Serial.print(",\"ttc_s\":");
    printValue(p.ttc_s);
    Serial.print(",\"buzzer_period_ms\":");
    Serial.print(buzzerPeriodMs);
    Serial.print(",\"buzzer_on\":");
    Serial.print(buzzerOn ? "true" : "false");
    Serial.print(",\"motor_on\":");
    Serial.print(hw::motor && (risk == RiskLevel::DANGER ||
                               risk == RiskLevel::CRITICAL ||
                               p.fall_detected) ? "true" : "false");

    Serial.printf(",\"risk\":%d}\n", int(risk));
}


void setup() {
    Serial.begin(115200);
    if (hw::sonar) {
        pinMode(Pins::TRIG_PIN, OUTPUT);
        digitalWrite(Pins::TRIG_PIN, LOW);
        pinMode(Pins::ECHO_PIN, INPUT);
    }
    if (hw::battery) {
        analogReadResolution(12);
        // D1 is the only ADC input. Set attenuation before channel creation.
        analogSetAttenuation(ADC_11db);
        Serial.println("[D1] battery measurement UNCALIBRATED (nominal divider 2.0)");
    }
    if (hw::buzzer) {
        pinMode(Pins::BUZZER, OUTPUT);
        digitalWrite(Pins::BUZZER, LOW);
    }
    if (hw::motor) {
        pinMode(Pins::IN2, OUTPUT);
        digitalWrite(Pins::IN2, LOW);
        pinMode(Pins::IN1, OUTPUT);
        digitalWrite(Pins::IN1, LOW);
    }
    bleReady = startRadio();
    if (!bleReady) Serial.println("BLE unavailable");
    if (hw::imu) busStarted = startBus();
}

void loop() {
    static uint32_t last = 0, ping = 0;
    uint32_t now = millis();
    if (now - last < 50) return;
    last = now;
    SensorData d{};
    d.timestamp_ms = now;
    d.accel_x = d.accel_y = d.accel_z = NAN;
    d.gyro_x = d.gyro_y = d.gyro_z = NAN;
    d.motion_valid = hw::imu && motion(d);
    d.distance_cm = NAN;
    if (hw::sonar && millis() - ping >= 100) {
        ping = millis();
        d.distance_cm = readDistance(Pins::TRIG_PIN, Pins::ECHO_PIN);
    }
    d.distance_valid = isfinite(d.distance_cm);
    d.battery_v = readBatteryVoltage(now);
    d.battery_valid = isfinite(d.battery_v);
    auto p = processor.update(d);
    risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, risk);
    static AlertController alerts;
    auto output = alerts.update(risk, p, now);
    if (hw::buzzer) digitalWrite(Pins::BUZZER, output.soundAlert);
    if (hw::motor) digitalWrite(Pins::IN1, output.vibrationAlert);
    if (bleReady) {
        Frame frame = encodeFrame(p, risk);
        streamChr.setValue(reinterpret_cast<uint8_t*>(&frame), sizeof frame);
        if (streamChr.getSubscribedCount()) streamChr.notify();
    }
    d.tilt_deg = p.tilt_deg;
    printJSON(d, p, alerts.buzzerPeriodMs(), output.soundAlert);
}
