"""Generates synthetic SensorData CSV files for testing the processing layer.

The data imitates real sensor problems so the filters have something to do:
  - HC-SR04: measurement noise, single wrong echoes (spikes), missing echoes
  - MPU6050: noise, small gyro bias, walking vibration, impact on landing

Columns follow include/sensor_data.h (plus true_distance_cm, the distance the
noise was added to, for measuring the filter error). Units follow the Adafruit library
(m/s^2, rad/s). One sample every 50 ms (the design value, 20 Hz); use --step
to change it, e.g. --step 150 for the current mock firmware interval.
This is NOT real sensor data; it is only for developing and testing.

Usage:  python analysis/generate_test_data.py [--step 50]
Output: analysis/data/*.csv
"""

import argparse
import csv
import math
import os
import random

G = 9.80665
STEP_MS = 50
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "data")

COLUMNS = [
    "timestamp_ms", "distance_cm", "distance2_cm",
    "accel_x", "accel_y", "accel_z", "gyro_x", "gyro_y", "gyro_z",
    "tilt_deg", "battery_v",
    "distance_valid", "distance2_valid", "motion_valid", "battery_valid",
    "scenario", "true_distance_cm",
]


class Generator:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.t = 0
        self.pitch_deg = 0.0   # true cane angle from vertical (forward)
        self.rows = []
        self.gyro_bias = 0.01  # rad/s, a typical small MPU6050 offset

    # ---------------- ultrasonic
    def ultrasonic(self, true_cm):
        r = self.rng.random()
        if true_cm is None or true_cm > 400 or r < 0.03:       # no echo
            return None
        if r < 0.07:                                           # wrong echo
            return self.rng.uniform(true_cm + 40, min(400, true_cm + 250))
        noise = self.rng.gauss(0, 0.6 + 0.01 * true_cm)
        return max(2.0, true_cm + noise)

    # ---------------- one sample
    def add(self, true_cm, scenario, accel_override=None, pitch_rate_dps=0.0, walking=False):
        rng = self.rng
        self.pitch_deg += pitch_rate_dps * STEP_MS / 1000.0
        p = math.radians(self.pitch_deg)

        if accel_override is not None:
            ax, ay, az = (v * G for v in accel_override)
        else:
            ay = math.sin(p) * G
            az = math.cos(p) * G
            ax = 0.0
        vib = 0.8 if walking else 0.08
        ax += rng.gauss(0, vib)
        ay += rng.gauss(0, vib)
        az += rng.gauss(0, vib)

        sway = rng.gauss(0, 0.15) if walking else 0.0
        gx = math.radians(pitch_rate_dps) + self.gyro_bias + sway + rng.gauss(0, 0.01)
        gy = rng.gauss(0, 0.01) + (rng.gauss(0, 0.15) if walking else 0.0)
        gz = rng.gauss(0, 0.01)

        d = self.ultrasonic(true_cm)
        horizontal = math.hypot(ax, ay)
        tilt = math.degrees(math.atan2(horizontal, az))

        self.rows.append({
            "timestamp_ms": self.t,
            "distance_cm": d,
            "distance2_cm": None,
            "accel_x": ax, "accel_y": ay, "accel_z": az,
            "gyro_x": gx, "gyro_y": gy, "gyro_z": gz,
            "tilt_deg": tilt,
            "battery_v": None,
            "distance_valid": d is not None,
            "distance2_valid": False,
            "motion_valid": True,
            "battery_valid": False,
            "scenario": scenario,
            "true_distance_cm": true_cm,
        })
        self.t += STEP_MS + rng.randint(-3, 3)

    def write(self, name):
        os.makedirs(OUT_DIR, exist_ok=True)
        path = os.path.join(OUT_DIR, name)
        with open(path, "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(COLUMNS)
            for r in self.rows:
                out = []
                for c in COLUMNS:
                    v = r[c]
                    if v is None:
                        out.append("null")
                    elif isinstance(v, bool):
                        out.append("true" if v else "false")
                    elif isinstance(v, float):
                        out.append(f"{v:.3f}")
                    else:
                        out.append(str(v))
                w.writerow(out)
        print(f"{name}: {len(self.rows)} rows")


def n(seconds):
    """Number of samples for a duration."""
    return max(1, round(seconds * 1000 / STEP_MS))


def walk_to_wall():
    """Walks to a wall at a normal pace, stops, then steps back."""
    g = Generator(seed=1)
    d = 360.0
    for _ in range(n(1.5)):
        g.add(d, "standing")
    while d > 45:
        speed = 70 + 15 * math.sin(g.t / 1000 * 2 * math.pi)  # gait rhythm, cm/s
        d -= speed * STEP_MS / 1000
        g.add(d, "walking_to_wall", walking=True)
    for _ in range(n(2.0)):
        g.add(d, "standing_at_wall")
    while d < 160:
        d += 40 * STEP_MS / 1000
        g.add(d, "stepping_back", walking=True)
    for _ in range(n(1.5)):
        g.add(d, "standing")
    g.write("walk_to_wall.csv")


def fast_approach():
    """An obstacle comes closer quickly (for example a person walking towards the user)."""
    g = Generator(seed=2)
    d = 380.0
    for _ in range(n(1.2)):
        g.add(d, "standing")
    while d > 35:
        d -= 160 * STEP_MS / 1000
        g.add(d, "fast_approach")
    for _ in range(n(1.5)):
        g.add(d, "stopped")
    g.write("fast_approach.csv")


def lay_down():
    """User lays the cane on the ground on purpose: no free fall, should NOT alarm."""
    g = Generator(seed=3)
    for _ in range(n(2.0)):
        g.add(None, "upright")
    for _ in range(n(1.5)):  # 90 degrees in 1.5 s
        g.add(None, "laying_down", pitch_rate_dps=60)
    for _ in range(n(6.0)):
        g.add(None, "lying")
    for _ in range(n(1.5)):
        g.add(None, "picking_up", pitch_rate_dps=-60)
    for _ in range(n(1.5)):
        g.add(None, "upright")
    g.write("lay_down.csv")


def fall():
    """Cane is dropped: free fall, impact, lying on the ground, picked up later."""
    g = Generator(seed=4)
    for _ in range(n(2.0)):
        g.add(None, "upright", walking=True)
    for _ in range(n(0.45)):  # about 1 m drop
        g.add(None, "free_fall", accel_override=(0.02, 0.05, 0.08), pitch_rate_dps=200)
    g.add(None, "impact", accel_override=(0.4, 2.5, 1.2), pitch_rate_dps=0)
    g.pitch_deg = 88
    for _ in range(n(7.5)):
        g.add(None, "lying")
    for _ in range(n(1.2)):
        g.add(None, "picking_up", pitch_rate_dps=-75)
    g.pitch_deg = 0
    for _ in range(n(1.5)):
        g.add(None, "upright")
    g.write("fall.csv")


def main():
    global STEP_MS
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--step", type=int, default=STEP_MS, help="sample interval in ms")
    STEP_MS = parser.parse_args().step
    walk_to_wall()
    fast_approach()
    lay_down()
    fall()


if __name__ == "__main__":
    main()