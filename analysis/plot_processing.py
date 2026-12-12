"""Runs the processing on the test data and draws raw vs. filtered plots.

Usage:
    python analysis/generate_test_data.py   (creates analysis/data/*.csv)
    python analysis/plot_processing.py

Output: analysis/figures/*.png, analysis/results/*_processed.csv and a short
summary printed to the console (also saved to analysis/results/summary.txt).
"""

import math
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from sensor_processing import read_sensor_csv, process_rows, write_processed_csv

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "data")
FIG = os.path.join(HERE, "figures")
RES = os.path.join(HERE, "results")

RAW_COLOR = "#9aa5b1"
FILTERED_COLOR = "#1f4e79"
ACCENT = "#c0392b"
LEVEL_COLORS = {"2 s (DANGER)": "#e67e22", "1 s (CRITICAL)": "#c0392b"}

plt.rcParams.update({
    "font.size": 10,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.grid": True,
    "grid.alpha": 0.3,
})


def seconds(rows):
    t0 = rows[0]["timestamp_ms"]
    return [(r["timestamp_ms"] - t0) / 1000.0 for r in rows]


def load(name):
    rows = read_sensor_csv(os.path.join(DATA, name))
    processed = process_rows(rows)
    write_processed_csv(os.path.join(RES, name.replace(".csv", "_processed.csv")), processed)
    return rows, processed


def rms(values):
    values = [v for v in values if math.isfinite(v)]
    return math.sqrt(sum(v * v for v in values) / len(values)) if values else float("nan")


def distance_errors(rows, processed):
    raw_err, filt_err, spikes_raw, spikes_filt = [], [], 0, 0
    for r, p in zip(rows, processed):
        true = r.get("true_distance_cm")
        if not isinstance(true, float) or not math.isfinite(true):
            continue
        if r["distance_valid"] and math.isfinite(r["distance_cm"]):
            e = r["distance_cm"] - true
            raw_err.append(e)
            spikes_raw += abs(e) > 20
        if p["distance_valid"]:
            e = p["distance_cm"] - true
            filt_err.append(e)
            spikes_filt += abs(e) > 20
    return rms(raw_err), rms(filt_err), spikes_raw, spikes_filt


def plot_distance(rows, processed, title, path):
    t = seconds(rows)
    fig, ax = plt.subplots(figsize=(9, 4))
    true = [r.get("true_distance_cm") for r in rows]
    ax.plot(t, true, color="#2e7d32", lw=1, ls="--", label="True distance")
    raw_t = [ti for ti, r in zip(t, rows) if r["distance_valid"]]
    raw_d = [r["distance_cm"] for r in rows if r["distance_valid"]]
    ax.scatter(raw_t, raw_d, s=12, color=RAW_COLOR, label="Raw HC-SR04 reading", zorder=2)
    miss = [ti for ti, r in zip(t, rows) if not r["distance_valid"]]
    ax.scatter(miss, [5] * len(miss), marker="x", s=25, color=ACCENT, label="Missing echo", zorder=3)
    ax.plot(t, [p["distance_cm"] for p in processed], color=FILTERED_COLOR, lw=2,
            label="Filtered (median of 5)", zorder=4)
    ax.set_xlabel("Time (s)")
    ax.set_ylabel("Distance (cm)")
    ax.set_title(title, loc="left", fontweight="bold")
    ax.legend(loc="upper right", frameon=False, fontsize=9)
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def plot_ttc(rows, processed, title, path):
    t = seconds(rows)
    fig, axes = plt.subplots(3, 1, figsize=(9, 7), sharex=True)

    ax = axes[0]
    raw_t = [ti for ti, r in zip(t, rows) if r["distance_valid"]]
    ax.scatter(raw_t, [r["distance_cm"] for r in rows if r["distance_valid"]], s=10,
               color=RAW_COLOR, label="Raw")
    ax.plot(t, [p["distance_cm"] for p in processed], color=FILTERED_COLOR, lw=2, label="Filtered")
    ax.set_ylabel("Distance (cm)")
    ax.legend(frameon=False, fontsize=9)
    ax.set_title(title, loc="left", fontweight="bold")

    ax = axes[1]
    ax.plot(t, [p["approach_speed_cm_s"] for p in processed], color=FILTERED_COLOR, lw=2)
    ax.axhline(10, color=RAW_COLOR, ls=":", lw=1)
    ax.text(t[-1], 12, "min. speed for TTC", ha="right", fontsize=8, color="#555")
    ax.set_ylabel("Approach speed (cm/s)")

    ax = axes[2]
    ttc = [p["ttc_s"] if math.isfinite(p["ttc_s"]) else float("nan") for p in processed]
    ax.plot(t, ttc, color=FILTERED_COLOR, lw=2, marker="o", ms=3)
    for label, y in (("2 s (DANGER)", 2.0), ("1 s (CRITICAL)", 1.0)):
        ax.axhline(y, color=LEVEL_COLORS[label], ls="--", lw=1)
        ax.text(t[0], y + 0.1, label, fontsize=8, color=LEVEL_COLORS[label])
    ax.set_ylim(0, 6)
    ax.set_ylabel("TTC (s)")
    ax.set_xlabel("Time (s)")
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def accel_only_tilt(r):
    """Tilt from the accelerometer alone, without the gyro (for comparison)."""
    return math.degrees(math.atan2(math.hypot(r["accel_x"], r["accel_y"]), r["accel_z"]))


def plot_motion(cases, path):
    fig, axes = plt.subplots(2, len(cases), figsize=(10, 5.5), sharey="row")
    for col, (title, rows, processed) in enumerate(cases):
        t = seconds(rows)
        ax = axes[0][col]
        ax.plot(t, [accel_only_tilt(r) for r in rows], color=RAW_COLOR, lw=1, label="Accelerometer only")
        ax.plot(t, [p["tilt_deg"] for p in processed], color=FILTERED_COLOR, lw=2,
                label="Complementary filter")
        ax.axhline(60, color=ACCENT, ls="--", lw=1)
        ax.set_title(title, loc="left", fontweight="bold")
        ax.set_ylim(-5, 120)
        if col == 0:
            ax.set_ylabel("Tilt from vertical (°)")
            ax.text(t[0], 63, "lying > 60°", fontsize=8, color=ACCENT)

        ax = axes[1][col]
        ax.plot(t, [p["total_accel_g"] for p in processed], color=FILTERED_COLOR, lw=1.5)
        ax.axhline(0.4, color=ACCENT, ls="--", lw=1)
        if col == 0:
            ax.set_ylabel("Total acceleration (g)")
            ax.text(t[0], 0.45, "free fall < 0.4 g", fontsize=8, color=ACCENT)
        ax.set_xlabel("Time (s)")
        for axis in (axes[0][col], axes[1][col]):
            on = [ti for ti, p in zip(t, processed) if p["fall_detected"]]
            if on:
                axis.axvspan(min(on), max(on), color=ACCENT, alpha=0.12, lw=0)
        if any(p["fall_detected"] for p in processed):
            axes[0][col].text(t[-1], 105, "FALL ALARM", ha="right", color=ACCENT,
                              fontweight="bold", fontsize=9)
        else:
            axes[0][col].text(t[-1], 105, "no alarm", ha="right", color="#2e7d32",
                              fontweight="bold", fontsize=9)
    handles, labels = axes[0][0].get_legend_handles_labels()
    fig.legend(handles, labels, loc="lower center", ncol=2, frameon=False, fontsize=9)
    fig.tight_layout(rect=(0, 0.05, 1, 1))
    fig.savefig(path, dpi=150)
    plt.close(fig)


def first_time(rows, processed, condition):
    t = seconds(rows)
    for ti, r, p in zip(t, rows, processed):
        if condition(r, p):
            return ti
    return None


def main():
    os.makedirs(FIG, exist_ok=True)
    os.makedirs(RES, exist_ok=True)
    lines = []

    walk, walk_p = load("walk_to_wall.csv")
    plot_distance(walk, walk_p, "Walking to a wall: raw vs. filtered distance",
                  os.path.join(FIG, "distance_filter.png"))
    raw_rms, filt_rms, sp_raw, sp_filt = distance_errors(walk, walk_p)
    valid_raw = sum(r["distance_valid"] for r in walk)
    valid_filt = sum(p["distance_valid"] for p in walk_p)
    lines += [
        "Walking to a wall",
        f"  samples: {len(walk)}, missing echoes: {len(walk) - valid_raw}",
        f"  RMS error raw: {raw_rms:.1f} cm, filtered: {filt_rms:.1f} cm",
        f"  errors > 20 cm  raw: {sp_raw}, filtered: {sp_filt}",
        f"  samples with a valid distance  raw: {valid_raw}, filtered: {valid_filt}",
    ]

    fast, fast_p = load("fast_approach.csv")
    plot_ttc(fast, fast_p, "Fast approach (160 cm/s): speed and time to collision",
             os.path.join(FIG, "ttc.png"))
    t_danger = first_time(fast, fast_p, lambda r, p: p["ttc_s"] < 2.0)
    t_crit = first_time(fast, fast_p, lambda r, p: p["ttc_s"] < 1.0)
    t_50 = first_time(fast, fast_p, lambda r, p: p["distance_valid"] and p["distance_cm"] < 50)
    d_at = lambda tt: next(p["distance_cm"] for ti, p in zip(seconds(fast), fast_p) if ti == tt)
    raw_rms, filt_rms, sp_raw, sp_filt = distance_errors(fast, fast_p)
    lines += [
        "Fast approach (160 cm/s)",
        f"  RMS error raw: {raw_rms:.1f} cm, filtered: {filt_rms:.1f} cm",
        f"  TTC < 2 s first at t={t_danger:.2f} s, distance {d_at(t_danger):.0f} cm",
        f"  TTC < 1 s first at t={t_crit:.2f} s, distance {d_at(t_crit):.0f} cm",
        f"  distance < 50 cm first at t={t_50:.2f} s"
        f"  -> TTC warns {t_50 - t_crit:.2f} s earlier than distance alone",
    ]

    lay, lay_p = load("lay_down.csv")
    fall, fall_p = load("fall.csv")
    plot_motion([("Cane laid down on purpose", lay, lay_p),
                 ("Cane dropped (fall)", fall, fall_p)],
                os.path.join(FIG, "fall_detection.png"))
    land = first_time(fall, fall_p, lambda r, p: r["scenario"] == "impact")
    alarm = first_time(fall, fall_p, lambda r, p: p["fall_detected"])
    lines += [
        "Fall detection",
        f"  laid down on purpose: alarm = {any(p['fall_detected'] for p in lay_p)}",
        f"  dropped: alarm = {alarm is not None}, "
        f"{(alarm - land):.2f} s after landing" if alarm is not None else "  dropped: no alarm",
        f"  dropped: alarm ends after pick-up = {not fall_p[-1]['fall_detected']}",
    ]

    berkay = read_sensor_csv(os.path.join(HERE, "..", "test", "sensor_samples.csv"))
    berkay_p = process_rows(berkay)
    lines += [
        "Berkay's test/sensor_samples.csv",
        f"  {len(berkay)} rows processed; filtered distances: "
        + ", ".join("-" if not p["distance_valid"] else f"{p['distance_cm']:.0f}" for p in berkay_p),
    ]

    text = "\n".join(lines)
    print(text)
    with open(os.path.join(RES, "summary.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")


if __name__ == "__main__":
    main()
