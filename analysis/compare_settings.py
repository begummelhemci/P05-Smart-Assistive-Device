"""Compares sample interval and median size on synthetic data (20 random runs each).

Usage: python analysis/compare_settings.py
Shows how far behind the filtered distance is while walking to an obstacle.
"""

import math
import statistics

import generate_test_data as gen
from sensor_processing import ProcessingConfig, SensorProcessor


def run(step_ms, median_size, speed_cm_s, seeds=range(20)):
    gen.STEP_MS = step_ms
    rms_values, too_far = [], []
    for seed in seeds:
        g = gen.Generator(seed=100 + seed)
        d = 360.0
        for _ in range(gen.n(1.5)):
            g.add(d, "standing")
        while d > 45:
            d -= speed_cm_s * step_ms / 1000
            g.add(d, "approach")
        processor = SensorProcessor(ProcessingConfig(median_size=median_size))
        errors = []
        for r in g.rows:
            r = dict(r)
            r["distance_valid"] = r["distance_cm"] is not None
            if r["distance_cm"] is None:
                r["distance_cm"] = float("nan")
            out = processor.update(r)
            if out["distance_valid"]:
                errors.append(out["distance_cm"] - r["true_distance_cm"])
        rms_values.append(math.sqrt(sum(e * e for e in errors) / len(errors)))
        too_far.append(100 * sum(e > 20 for e in errors) / len(errors))
    return statistics.mean(rms_values), statistics.mean(too_far)


def main():
    print("interval  median  walking (70 cm/s)           fast (160 cm/s)")
    print("                  RMS     >20 cm too far      RMS     >20 cm too far")
    for step in (50, 150):
        for size in (3, 5):
            w = run(step, size, 70)
            f = run(step, size, 160)
            print(f"{step:5d} ms  {size:6d}  {w[0]:5.1f} cm  {w[1]:6.1f} %"
                  f"          {f[0]:5.1f} cm  {f[1]:6.1f} %")


if __name__ == "__main__":
    main()
