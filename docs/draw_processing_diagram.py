"""Draws the sensor data processing flow diagram (English and Turkish).

Usage:  python docs/draw_processing_diagram.py
Output: docs/sensor_processing_diagram_en.png / _tr.png (and .svg)
"""

import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

HERE = os.path.dirname(os.path.abspath(__file__))

INK = "#1d2b36"
MUTED = "#5b6770"
SENSOR = ("#eef2f6", "#7a8a99")
MINE = ("#e3eef9", "#1f4e79")
OUTPUT = ("#eef7ee", "#2e7d32")
DATA = ("#fff6e0", "#b7791f")

TEXT = {
    "en": {
        "title": "Smart Cane – Sensor Data Processing Flow",
        "subtitle": "20 samples per second (50 ms). No camera, no LiDAR: one forward ultrasonic sensor and one IMU.",
        "layer_sensor": "Sensor layer (Berkay)",
        "layer_mine": "Sensor data processing (Burakhan)",
        "layer_out": "Uses the results",
        "us": "HC-SR04\nultrasonic\n(forward)",
        "imu": "MPU6050\naccelerometer\n+ gyroscope",
        "bat": "Battery\n(voltage divider\n+ ADC)",
        "raw": "SensorData\n(raw values)\n\ncm\nm/s²\nrad/s\nV\n+ valid flags",
        "d1": "Range check\n2–400 cm\nmissing echo\n→ invalid",
        "d2": "Hold last value\nup to 500 ms,\nthen distance\ninvalid",
        "d3": "Median filter\n(last 5 readings)\nremoves wrong\nechoes",
        "d4": "Approach speed\n(cm/s, smoothed\nover time)",
        "d5": "Time to collision\nTTC = distance\n/ speed\n(if > 10 cm/s)",
        "m1": "Unit conversion\nm/s² → g\nrad/s → °/s",
        "m2": "Total\nacceleration (g)\nfree fall < 0.4 g",
        "m3": "Complementary\nfilter → tilt (°)\ngyro short term,\naccel long term",
        "m4": "Fall detection\nfree fall, then\nlying > 60°\nfor 1 s",
        "b1": "Battery low\n< 3.5 V",
        "proc": "ProcessedData\n\ndistance\nspeed, TTC\ntilt, accel\nfall\nbattery",
        "o1": "Obstacle detection\n(Rukiye)\nwarning level 0–3",
        "o2": "Warning system\n(Mohammed)\nvibration + sound",
        "o3": "AI + data logging\n(Emirhan)\nCSV for training",
        "note": "Safety rule: the AI can never switch off a critical distance warning.",
    },
    "tr": {
        "title": "Akıllı Baston – Sensör Veri İşleme Akışı",
        "subtitle": "Saniyede 20 ölçüm (50 ms). Kamera ve LiDAR yok: bir ileri bakan ultrasonik sensör ve bir IMU.",
        "layer_sensor": "Sensör katmanı (Berkay)",
        "layer_mine": "Sensör veri işleme (Burakhan)",
        "layer_out": "Sonuçları kullananlar",
        "us": "HC-SR04\nultrasonik\n(ileri)",
        "imu": "MPU6050\nivmeölçer\n+ jiroskop",
        "bat": "Pil\n(gerilim bölücü\n+ ADC)",
        "raw": "SensorData\n(ham veri)\n\ncm\nm/s²\nrad/s\nV\n+ geçerlilik",
        "d1": "Aralık kontrolü\n2–400 cm\nyankı yoksa\n→ geçersiz",
        "d2": "Son değeri tut\n500 ms'ye kadar,\nsonra mesafe\ngeçersiz",
        "d3": "Medyan filtresi\n(son 5 ölçüm)\nhatalı yankıları\natar",
        "d4": "Yaklaşma hızı\n(cm/s, zamana\ngöre yumuşatılmış)",
        "d5": "Çarpışmaya kalan\nsüre (TTC)\n= mesafe / hız\n(> 10 cm/s ise)",
        "m1": "Birim dönüşümü\nm/s² → g\nrad/s → °/s",
        "m2": "Toplam ivme (g)\nserbest düşüş\n< 0,4 g",
        "m3": "Tamamlayıcı\nfiltre → eğim (°)\njiroskop kısa,\nivme uzun vade",
        "m4": "Düşme algılama\nserbest düşüş,\nsonra 1 s boyunca\n> 60° yatık",
        "b1": "Pil düşük\n< 3,5 V",
        "proc": "ProcessedData\n\nmesafe\nhız, TTC\neğim, ivme\ndüşme\npil",
        "o1": "Engel tespiti\n(Rukiye)\nuyarı seviyesi 0–3",
        "o2": "Uyarı sistemi\n(Mohammed)\ntitreşim + ses",
        "o3": "Yapay zekâ + kayıt\n(Emirhan)\neğitim için CSV",
        "note": "Güvenlik kuralı: yapay zekâ kritik mesafe uyarısını asla kapatamaz.",
    },
}


def box(ax, x, y, w, h, text, colors, size=8.5, bold=False):
    fill, edge = colors
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.12",
                                fc=fill, ec=edge, lw=1.4))
    ax.text(x + w / 2, y + h / 2, text, ha="center", va="center", fontsize=size,
            color=INK, fontweight="bold" if bold else "normal", linespacing=1.25)


def arrow(ax, x1, y1, x2, y2, color=MUTED):
    ax.annotate("", xy=(x2, y2), xytext=(x1, y1),
                arrowprops=dict(arrowstyle="-|>", color=color, lw=1.3, shrinkA=0, shrinkB=0))


def draw(lang):
    t = TEXT[lang]
    fig, ax = plt.subplots(figsize=(16, 8.4))
    ax.set_xlim(0, 20)
    ax.set_ylim(0, 10.5)
    ax.axis("off")

    ax.text(0.2, 10.2, t["title"], fontsize=16, fontweight="bold", color=INK, va="top")
    ax.text(0.2, 9.65, t["subtitle"], fontsize=10, color=MUTED, va="top")

    # Layer backgrounds
    ax.add_patch(FancyBboxPatch((0.15, 0.6), 4.15, 8.4, boxstyle="round,pad=0,rounding_size=0.2",
                                fc="#f7f8fa", ec="none"))
    ax.add_patch(FancyBboxPatch((4.45, 0.6), 12.95, 8.4, boxstyle="round,pad=0,rounding_size=0.2",
                                fc="#f2f7fc", ec=MINE[1], lw=1.2, ls=(0, (4, 3))))
    ax.add_patch(FancyBboxPatch((17.5, 0.6), 2.4, 8.4, boxstyle="round,pad=0,rounding_size=0.2",
                                fc="#f5faf5", ec="none"))
    ax.text(2.2, 8.75, t["layer_sensor"], ha="center", fontsize=10, fontweight="bold", color=MUTED)
    ax.text(10.9, 8.75, t["layer_mine"], ha="center", fontsize=10.5, fontweight="bold", color=MINE[1])
    ax.text(18.7, 8.75, t["layer_out"], ha="center", fontsize=10, fontweight="bold", color=OUTPUT[1])

    lanes = {"d": 6.7, "m": 4.0, "b": 1.55}
    bh = 1.55

    # Sensors
    box(ax, 0.35, lanes["d"] - bh / 2, 1.9, bh, t["us"], SENSOR)
    box(ax, 0.35, lanes["m"] - bh / 2, 1.9, bh, t["imu"], SENSOR)
    box(ax, 0.35, lanes["b"] - bh / 2, 1.9, bh, t["bat"], SENSOR)
    box(ax, 2.7, 0.85, 1.45, 7.6, t["raw"], DATA, size=8.5, bold=False)
    for y in lanes.values():
        arrow(ax, 2.25, y, 2.7, y)

    # Distance lane
    xs = [4.65, 6.85, 9.05, 11.25, 13.45]
    w = 1.95
    for key, x in zip(("d1", "d2", "d3", "d4", "d5"), xs):
        box(ax, x, lanes["d"] - bh / 2, w, bh, t[key], MINE)
    arrow(ax, 4.15, lanes["d"], xs[0], lanes["d"])
    for a, b in zip(xs, xs[1:]):
        arrow(ax, a + w, lanes["d"], b, lanes["d"])

    # Motion lane
    mx = [4.65, 6.85, 9.05, 11.25]
    for key, x in zip(("m1", "m2", "m3", "m4"), mx):
        box(ax, x, lanes["m"] - bh / 2, w, bh, t[key], MINE)
    arrow(ax, 4.15, lanes["m"], mx[0], lanes["m"])
    arrow(ax, mx[0] + w, lanes["m"], mx[1], lanes["m"])
    arrow(ax, mx[1] + w, lanes["m"], mx[2], lanes["m"])
    arrow(ax, mx[2] + w, lanes["m"], mx[3], lanes["m"])
    # free fall signal also goes straight to fall detection
    ax.annotate("", xy=(mx[3] + 0.5, lanes["m"] - bh / 2), xytext=(mx[1] + 1.0, lanes["m"] - bh / 2),
                arrowprops=dict(arrowstyle="-|>", color=MUTED, lw=1.1,
                                connectionstyle="arc3,rad=0.35", shrinkA=0, shrinkB=0))

    # Battery lane
    box(ax, 4.65, lanes["b"] - bh / 2, w, bh, t["b1"], MINE)
    arrow(ax, 4.15, lanes["b"], 4.65, lanes["b"])

    # ProcessedData
    pbox_x, pbox_w = 15.95, 1.0
    ax.add_patch(FancyBboxPatch((pbox_x - 0.25, 0.85), pbox_w + 0.5, 7.6,
                                boxstyle="round,pad=0.02,rounding_size=0.12",
                                fc=DATA[0], ec=DATA[1], lw=1.4))
    ax.text(pbox_x + pbox_w / 2, 4.65, t["proc"], ha="center", va="center", fontsize=8.5,
            color=INK, linespacing=1.25)
    arrow(ax, xs[-1] + w, lanes["d"], pbox_x - 0.25, lanes["d"])
    arrow(ax, mx[-1] + w, lanes["m"], pbox_x - 0.25, lanes["m"])
    arrow(ax, 4.65 + w, lanes["b"], pbox_x - 0.25, lanes["b"])

    # Outputs
    ox, ow = 17.6, 2.2
    outs = [("o1", 6.7), ("o2", 4.0), ("o3", 1.55)]
    for key, y in outs:
        box(ax, ox, y - bh / 2, ow, bh, t[key], OUTPUT)
        arrow(ax, pbox_x + pbox_w + 0.25, y, ox, y)
    # obstacle level drives the warning system
    arrow(ax, ox + ow / 2, 6.7 - bh / 2, ox + ow / 2, 4.0 + bh / 2, color=OUTPUT[1])

    ax.text(0.2, 0.25, t["note"], fontsize=9.5, color="#c0392b", fontweight="bold")

    fig.tight_layout()
    for ext in ("png", "svg"):
        fig.savefig(os.path.join(HERE, f"sensor_processing_diagram_{lang}.{ext}"),
                    dpi=170 if ext == "png" else None)
    plt.close(fig)


if __name__ == "__main__":
    for language in ("en", "tr"):
        draw(language)
    print("done")
