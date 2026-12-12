"""Checks that the C++ processing (firmware) and the Python version agree.

Usage: python tools/compare_cpp_python.py <path to built process_csv executable>
Compares every file in analysis/data/ and test/sensor_samples.csv.
"""

import csv
import io
import math
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "analysis"))
from sensor_processing import read_sensor_csv, process_rows, PROCESSED_COLUMNS  # noqa: E402

TOLERANCE = {"tilt_deg": 0.05, "total_accel_g": 1e-3, "approach_speed_cm_s": 0.05,
             "ttc_s": 0.01, "distance_cm": 1e-3, "distance1_cm": 1e-3, "distance2_cm": 1e-3,
             "battery_v": 1e-3}


def as_value(text):
    if text in ("true", "false"):
        return text == "true"
    if text == "null":
        return float("nan")
    return float(text)


def same(a, b, tol):
    if isinstance(a, bool) or isinstance(b, bool):
        return bool(a) == bool(b)
    if math.isnan(a) and math.isnan(b):
        return True
    if math.isinf(a) or math.isinf(b):
        return a == b
    return abs(a - b) <= tol


def compare(exe, path):
    cpp_out = subprocess.run([exe, path], capture_output=True, text=True, check=True).stdout
    cpp = list(csv.DictReader(io.StringIO(cpp_out)))
    py = process_rows(read_sensor_csv(path))
    if len(cpp) != len(py):
        return [f"row count differs: C++ {len(cpp)}, Python {len(py)}"]
    problems = []
    for i, (c, p) in enumerate(zip(cpp, py)):
        for col in PROCESSED_COLUMNS:
            a = as_value(c[col])
            b = p[col]
            if not same(a, b, TOLERANCE.get(col, 1e-6)):
                problems.append(f"row {i} {col}: C++ {c[col]}, Python {b}")
    return problems


def main():
    exe = sys.argv[1]
    files = [os.path.join(ROOT, "analysis", "data", f)
             for f in sorted(os.listdir(os.path.join(ROOT, "analysis", "data"))) if f.endswith(".csv")]
    files.append(os.path.join(ROOT, "test", "sensor_samples.csv"))
    failed = False
    for f in files:
        problems = compare(exe, f)
        name = os.path.relpath(f, ROOT)
        if problems:
            failed = True
            print(f"DIFFERENT: {name} ({len(problems)} values)")
            for p in problems[:5]:
                print("   ", p)
        else:
            print(f"SAME: {name}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
