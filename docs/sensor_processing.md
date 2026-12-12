# Sensor Data Processing

Owner: Burakhan Büyüklüoğlu

This layer turns the raw sensor values from the sensor layer (`SensorData`, Berkay)
into filtered values for obstacle detection (Rukiye), the warning system (Mohammed)
and the AI / data logging side (Emirhan).

![Processing flow](sensor_processing_diagram_en.png)

Turkish version: [sensor_processing_diagram_tr.png](sensor_processing_diagram_tr.png)

## Files

| File | What it is |
|---|---|
| `include/sensor_processing.h`, `src/sensor_processing.cpp` | The processing layer. Standard C++ only (no Arduino calls), so it runs on the ESP32-S3 and on a PC. |
| `test/test_sensor_processing.cpp` | 35 tests, same style as `test_obstacle_detection.cpp`. |
| `analysis/sensor_processing.py` | The same algorithm in Python, for plots and data analysis. |
| `analysis/generate_test_data.py` | Synthetic test data with realistic sensor problems (noise, wrong echoes, missing echoes, walking vibration). **Not real sensor data.** |
| `analysis/plot_processing.py` | Runs the processing and draws the raw vs. filtered plots in `analysis/figures/`. |
| `tools/process_csv.cpp`, `tools/compare_cpp_python.py` | Run the C++ code on a CSV file and check that C++ and Python give the same results. |
| `docs/draw_processing_diagram.py` | Draws the flow diagram above. |

## How to use it in the firmware

```cpp
#include "sensor_processing.h"
#include "obstacle_detection.h"

SensorProcessor processor;              // one instance, keeps the filter state
RiskLevel risk = RiskLevel::SAFE;

void loop() {
    SensorData raw = readSensors();      // sensor layer
    ProcessedData p = processor.update(raw);

    risk = detectObstacle(p.distance_cm, p.ttc_s, p.distance_valid, risk);
    // p.fall_detected, p.battery_low -> warning system
    // p                                -> CSV / BLE logging
}
```

`ProcessedData` fields:

| Field | Meaning |
|---|---|
| `distance_cm`, `distance_valid` | Median-filtered distance (nearest valid sensor). NaN and `false` after 500 ms without a valid echo. |
| `approach_speed_cm_s` | Positive = obstacle getting closer. |
| `ttc_s` | Time to collision = distance / speed. `+infinity` when not approaching (or slower than 10 cm/s); `detectObstacle()` already ignores non-finite TTC. |
| `distance1_cm`, `distance2_cm` | Filtered value per ultrasonic sensor (the second one is optional). |
| `tilt_deg` | Angle from vertical, complementary filter (gyro + accelerometer). |
| `total_accel_g`, `free_fall` | Total acceleration in g; `free_fall` when below 0.4 g. |
| `fall_detected` | Free fall, then lying (> 60°) for 1 s. Ends when the cane is picked up (< 30°) or after 10 s. Laying the cane down without free fall does **not** trigger it. |
| `battery_v`, `battery_low` | `battery_low` below 3.5 V. |

Units expected from `SensorData` are the Adafruit MPU6050 library units:
acceleration in m/s², gyro in rad/s. The processing converts them to g and °/s.
All thresholds are in `ProcessingConfig`.

## Run the tests and plots on a PC

```
g++ -std=c++17 -Iinclude test/test_sensor_processing.cpp src/sensor_processing.cpp src/obstacle_detection.cpp -o test_sensor_processing
./test_sensor_processing

python analysis/generate_test_data.py
python analysis/plot_processing.py

g++ -std=c++17 -Iinclude tools/process_csv.cpp src/sensor_processing.cpp -o process_csv
python tools/compare_cpp_python.py ./process_csv
```

Python needs `matplotlib`.

## Results on the synthetic test data (50 ms sampling)

From `analysis/results/summary.txt`:

- Walking to a wall: RMS error **29.0 cm raw → 5.1 cm filtered**. Errors above 20 cm:
  9 raw readings, 0 after filtering. Missing echoes are bridged.
- Fast approach (160 cm/s): TTC < 2 s already at 281 cm and TTC < 1 s at 161 cm,
  **0.75 s earlier** than the 50 cm distance limit alone.
- Fall detection: laying the cane down → no alarm; dropping it → alarm 1.0 s after
  landing, cleared when it is picked up.
- Berkay's `test/sensor_samples.csv` is read and processed without changes.
- C++ and Python results are identical on all test files.

![Distance filter](../analysis/figures/distance_filter.png)
![TTC](../analysis/figures/ttc.png)
![Fall detection](../analysis/figures/fall_detection.png)

## Open points for the team

1. **Sample interval.** The design is 50 ms (20 Hz). The mock firmware uses 150 ms
   because of the gap between two ultrasonic sensors. The median filter lags about
   two samples behind, so at 150 ms the obstacle looks up to 30 cm farther away than
   it is while walking. Walking at 70 cm/s, 20 synthetic runs each
   (`python analysis/compare_settings.py`):

   | Interval | Median | Walking RMS error | Readings > 20 cm too far |
   |---|---|---|---|
   | 50 ms | 5 | 7.5 cm | 0.1 % |
   | 150 ms | 3 | 11.6 cm | 6.8 % |
   | 150 ms | 5 | 20.3 cm | 52.8 % |

   The component list has only **one** HC-SR04, so 50 ms is possible. If 150 ms stays,
   set `ProcessingConfig::medianSize = 3`.
2. **Second ultrasonic sensor.** The code supports it, but the component list has one.
3. **HC-SR04 is a 5 V sensor.** Its Echo output is 5 V and the ESP32-S3 pins are not
   5 V tolerant: the Echo line needs a voltage divider (for example 1 kΩ + 2 kΩ).
4. **Tilt while walking.** A long cane is held at an angle. The real angle while
   walking must be measured, so the 60° "lying" limit does not cause false fall alarms.
5. **No echo at all** gives `distance_valid = false`, which `detectObstacle()` reports
   as `UNRELIABLE`. With an HC-SR04 this also happens when nothing is within 4 m.
   We should agree how the warning system reacts to it.
6. All numbers above come from synthetic data. They must be repeated with the real
   sensors.
