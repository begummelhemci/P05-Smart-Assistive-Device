"""Python version of src/sensor_processing.cpp (Burakhan Büyüklüoğlu).

Used to analyse recorded or synthetic sensor data on a PC and to draw the
raw vs. filtered plots for the report. The logic is kept identical to the C++
code; tools/compare_cpp_python.py checks that both give the same results.

Input rows use the SensorData fields (see include/sensor_data.h):
    distance: cm, acceleration: m/s^2, gyro: rad/s, battery: V
"""

import csv
import math
from dataclasses import dataclass

NAN = float("nan")
INF = float("inf")
STANDARD_GRAVITY = 9.80665
RAD_TO_DEG = 57.2957795
MAX_MOTION_GAP_S = 1.0


@dataclass
class ProcessingConfig:
    median_size: int = 5   # 50 ms sampling -> 5, 150 ms sampling -> 3
    min_distance_cm: float = 2.0
    max_distance_cm: float = 400.0
    invalid_timeout_ms: int = 500
    speed_time_constant_s: float = 0.12
    min_approach_speed_cm_s: float = 10.0

    tilt_time_constant_s: float = 1.0
    free_fall_g: float = 0.4
    lying_tilt_deg: float = 60.0
    upright_tilt_deg: float = 30.0
    fall_window_ms: int = 2000
    lying_time_ms: int = 1000
    fall_alarm_max_ms: int = 10000

    battery_low_v: float = 3.5


def _finite(x):
    return x is not None and math.isfinite(x)


class DistanceFilter:
    MAX_MEDIAN_SIZE = 5

    def __init__(self, config):
        self.config = config
        self.reset()

    def reset(self):
        self.buffer = []
        self.valid = False
        self.has_last_valid = False
        self.last_valid_ms = 0
        self.filtered = NAN
        self.has_previous = False
        self.previous_cm = NAN
        self.previous_ms = 0
        self.speed = 0.0

    def update(self, t, raw_cm, raw_valid):
        c = self.config
        usable = (raw_valid and _finite(raw_cm)
                  and c.min_distance_cm <= raw_cm <= c.max_distance_cm)
        if not usable:
            if not self.has_last_valid or t - self.last_valid_ms >= c.invalid_timeout_ms:
                had, last = self.has_last_valid, self.last_valid_ms
                self.reset()
                self.has_last_valid, self.last_valid_ms = had, last
            return

        size = max(1, min(self.MAX_MEDIAN_SIZE, c.median_size))
        self.buffer.append(raw_cm)
        if len(self.buffer) > size:
            self.buffer.pop(0)
        s = sorted(self.buffer)
        self.filtered = s[(len(s) - 1) // 2]  # even count: the closer (safer) value
        self.valid = True
        self.has_last_valid = True
        self.last_valid_ms = t

        if self.has_previous and t > self.previous_ms:
            dt = (t - self.previous_ms) / 1000.0
            instant = (self.previous_cm - self.filtered) / dt
            a = dt / (c.speed_time_constant_s + dt)
            self.speed += a * (instant - self.speed)
        self.has_previous = True
        self.previous_cm = self.filtered
        self.previous_ms = t

    def distance_cm(self):
        return self.filtered if self.valid else NAN

    def ttc_s(self):
        if not self.valid or self.speed <= self.config.min_approach_speed_cm_s:
            return INF
        return self.filtered / self.speed


class SensorProcessor:
    def __init__(self, config=None):
        self.config = config or ProcessingConfig()
        self.d1 = DistanceFilter(self.config)
        self.d2 = DistanceFilter(self.config)
        self.reset()

    def reset(self):
        self.d1.reset()
        self.d2.reset()
        self.has_motion = False
        self.last_motion_ms = 0
        self.pitch = 0.0
        self.roll = 0.0
        self.tilt = NAN
        self.free_fall_seen = False
        self.free_fall_ms = 0
        self.lying_seen = False
        self.lying_start_ms = 0
        self.fall_alarm = False
        self.fall_alarm_start_ms = 0

    def update(self, raw):
        c = self.config
        t = int(raw["timestamp_ms"])
        out = {"timestamp_ms": t}

        self.d1.update(t, raw.get("distance_cm"), raw.get("distance_valid", False))
        self.d2.update(t, raw.get("distance2_cm"), raw.get("distance2_valid", False))
        out["distance1_cm"] = self.d1.distance_cm()
        out["distance2_cm"] = self.d2.distance_cm()

        out["distance_valid"] = self.d1.valid or self.d2.valid
        dist, speed, ttc = NAN, 0.0, INF
        first = True
        for f in (self.d1, self.d2):
            if not f.valid:
                continue
            if first or f.distance_cm() < dist:
                dist = f.distance_cm()
            if first or f.speed > speed:
                speed = f.speed
            ttc = min(ttc, f.ttc_s())
            first = False
        out["distance_cm"] = dist
        out["approach_speed_cm_s"] = speed
        out["ttc_s"] = ttc

        self._update_motion(raw, out)
        self._update_fall(t, out)

        bv = raw.get("battery_v")
        out["battery_valid"] = bool(raw.get("battery_valid", False)) and _finite(bv)
        out["battery_v"] = bv if out["battery_valid"] else NAN
        out["battery_low"] = out["battery_valid"] and bv < c.battery_low_v
        return out

    def _update_motion(self, raw, out):
        c = self.config
        keys = ("accel_x", "accel_y", "accel_z", "gyro_x", "gyro_y")
        usable = bool(raw.get("motion_valid", False)) and all(_finite(raw.get(k)) for k in keys)
        out["motion_valid"] = usable
        if not usable:
            out["tilt_deg"] = NAN
            out["total_accel_g"] = NAN
            out["free_fall"] = False
            return

        ax = raw["accel_x"] / STANDARD_GRAVITY
        ay = raw["accel_y"] / STANDARD_GRAVITY
        az = raw["accel_z"] / STANDARD_GRAVITY
        gx = raw["gyro_x"] * RAD_TO_DEG
        gy = raw["gyro_y"] * RAD_TO_DEG

        total = math.sqrt(ax * ax + ay * ay + az * az)
        free_fall = total < c.free_fall_g
        accel_pitch = math.atan2(ay, az) * RAD_TO_DEG
        accel_roll = math.atan2(-ax, math.sqrt(ay * ay + az * az)) * RAD_TO_DEG

        t = int(raw["timestamp_ms"])
        dt = (t - self.last_motion_ms) / 1000.0 if self.has_motion else 0.0
        if not self.has_motion or dt <= 0 or dt > MAX_MOTION_GAP_S:
            if not free_fall:
                self.pitch, self.roll = accel_pitch, accel_roll
        else:
            self.pitch += gx * dt
            self.roll += gy * dt
            if not free_fall:
                alpha = c.tilt_time_constant_s / (c.tilt_time_constant_s + dt)
                self.pitch = alpha * self.pitch + (1 - alpha) * accel_pitch
                self.roll = alpha * self.roll + (1 - alpha) * accel_roll
        self.has_motion = True
        self.last_motion_ms = t

        cos_t = math.cos(self.pitch / RAD_TO_DEG) * math.cos(self.roll / RAD_TO_DEG)
        cos_t = max(-1.0, min(1.0, cos_t))
        self.tilt = math.acos(cos_t) * RAD_TO_DEG

        out["tilt_deg"] = self.tilt
        out["total_accel_g"] = total
        out["free_fall"] = free_fall

    def _update_fall(self, now, out):
        c = self.config
        if out["motion_valid"]:
            if out["free_fall"]:
                self.free_fall_seen = True
                self.free_fall_ms = now
                self.lying_seen = False
            recent = self.free_fall_seen and now - self.free_fall_ms < c.fall_window_ms + c.lying_time_ms
            if not self.fall_alarm and recent and self.tilt > c.lying_tilt_deg:
                if not self.lying_seen:
                    self.lying_seen = True
                    self.lying_start_ms = now
                if now - self.lying_start_ms >= c.lying_time_ms:
                    self.fall_alarm = True
                    self.fall_alarm_start_ms = now
                    self.free_fall_seen = False
                    self.lying_seen = False
            elif self.tilt <= c.lying_tilt_deg:
                self.lying_seen = False
            if self.fall_alarm and self.tilt < c.upright_tilt_deg:
                self.fall_alarm = False
        if self.fall_alarm and now - self.fall_alarm_start_ms > c.fall_alarm_max_ms:
            self.fall_alarm = False
        out["fall_detected"] = self.fall_alarm


# ---------------------------------------------------------------- CSV helpers

def _parse(value):
    v = value.strip()
    if v == "" or v.lower() in ("null", "nan"):
        return NAN
    if v.lower() == "true":
        return True
    if v.lower() == "false":
        return False
    try:
        return float(v)
    except ValueError:
        return v


def read_sensor_csv(path):
    """Reads a SensorData CSV. Missing columns are treated as invalid."""
    with open(path, newline="", encoding="utf-8") as f:
        rows = []
        for r in csv.DictReader(f):
            row = {k: _parse(v) for k, v in r.items()}
            for flag in ("distance_valid", "distance2_valid", "motion_valid", "battery_valid"):
                row[flag] = row.get(flag) is True
            rows.append(row)
    return rows


PROCESSED_COLUMNS = [
    "timestamp_ms", "distance_cm", "distance_valid", "approach_speed_cm_s", "ttc_s",
    "distance1_cm", "distance2_cm", "tilt_deg", "total_accel_g", "motion_valid",
    "free_fall", "fall_detected", "battery_v", "battery_valid", "battery_low",
]


def process_rows(rows, config=None):
    p = SensorProcessor(config)
    return [p.update(r) for r in rows]


def write_processed_csv(path, processed):
    def fmt(v):
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, float):
            if math.isnan(v):
                return "null"
            if math.isinf(v):
                return "inf"
            return f"{v:.4f}"
        return str(v)

    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(PROCESSED_COLUMNS)
        for p in processed:
            w.writerow([fmt(p[c]) for c in PROCESSED_COLUMNS])
