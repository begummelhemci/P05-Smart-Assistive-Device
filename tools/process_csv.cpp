// Runs the C++ processing layer on a SensorData CSV file on a PC.
// Used to check that the C++ code and analysis/sensor_processing.py agree,
// and to process recorded sensor logs with exactly the firmware code.
//
// Build: g++ -std=c++17 -Iinclude tools/process_csv.cpp src/sensor_processing.cpp -o process_csv
// Run:   process_csv analysis/data/walk_to_wall.csv > walk_to_wall_cpp.csv

#include "sensor_processing.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <map>
#include <sstream>
#include <string>
#include <vector>

namespace {

std::vector<std::string> split(const std::string& line) {
    std::vector<std::string> parts;
    std::stringstream ss(line);
    std::string item;
    while (std::getline(ss, item, ',')) {
        if (!item.empty() && item.back() == '\r') item.pop_back();
        parts.push_back(item);
    }
    return parts;
}

struct Row {
    std::map<std::string, std::string> values;

    float number(const std::string& key) const {
        auto it = values.find(key);
        if (it == values.end() || it->second.empty() || it->second == "null") return NAN;
        return std::strtof(it->second.c_str(), nullptr);
    }
    bool flag(const std::string& key) const {
        auto it = values.find(key);
        return it != values.end() && it->second == "true";
    }
};

std::string fmt(float v) {
    if (std::isnan(v)) return "null";
    if (std::isinf(v)) return "inf";
    char buffer[32];
    std::snprintf(buffer, sizeof(buffer), "%.4f", v);
    return buffer;
}

const char* fmt(bool v) { return v ? "true" : "false"; }

}  // namespace

int main(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "usage: process_csv <sensor_data.csv>" << std::endl;
        return 2;
    }
    std::ifstream file(argv[1]);
    if (!file) {
        std::cerr << "cannot open " << argv[1] << std::endl;
        return 2;
    }

    std::string line;
    std::getline(file, line);
    const std::vector<std::string> header = split(line);

    std::cout << "timestamp_ms,distance_cm,distance_valid,approach_speed_cm_s,ttc_s,"
                 "distance1_cm,distance2_cm,tilt_deg,total_accel_g,motion_valid,"
                 "free_fall,fall_detected,battery_v,battery_valid,battery_low\n";

    SensorProcessor processor;
    while (std::getline(file, line)) {
        if (line.empty()) continue;
        const std::vector<std::string> cells = split(line);
        Row row;
        for (size_t i = 0; i < header.size() && i < cells.size(); i++) {
            row.values[header[i]] = cells[i];
        }

        SensorData s{};
        s.timestamp_ms = static_cast<uint32_t>(row.number("timestamp_ms"));
        s.distance_cm = row.number("distance_cm");
        s.distance2_cm = row.number("distance2_cm");
        s.accel_x = row.number("accel_x");
        s.accel_y = row.number("accel_y");
        s.accel_z = row.number("accel_z");
        s.gyro_x = row.number("gyro_x");
        s.gyro_y = row.number("gyro_y");
        s.gyro_z = row.number("gyro_z");
        s.tilt_deg = row.number("tilt_deg");
        s.battery_v = row.number("battery_v");
        s.distance_valid = row.flag("distance_valid");
        s.distance2_valid = row.flag("distance2_valid");
        s.motion_valid = row.flag("motion_valid");
        s.battery_valid = row.flag("battery_valid");

        const ProcessedData p = processor.update(s);
        std::cout << p.timestamp_ms << ',' << fmt(p.distance_cm) << ',' << fmt(p.distance_valid) << ','
                  << fmt(p.approach_speed_cm_s) << ',' << fmt(p.ttc_s) << ','
                  << fmt(p.distance1_cm) << ',' << fmt(p.distance2_cm) << ','
                  << fmt(p.tilt_deg) << ',' << fmt(p.total_accel_g) << ',' << fmt(p.motion_valid) << ','
                  << fmt(p.free_fall) << ',' << fmt(p.fall_detected) << ','
                  << fmt(p.battery_v) << ',' << fmt(p.battery_valid) << ',' << fmt(p.battery_low) << '\n';
    }
    return 0;
}
