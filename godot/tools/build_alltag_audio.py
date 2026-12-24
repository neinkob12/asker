#!/usr/bin/env python3
"""Klänge des Alltags (Auftrag 69 H, docs/alltag.md) nach assets/audio/alltag/: alles selbst synthetisiert, feste Samen.

Tierstimmen entstehen wie echte: ein Stimmton mit Obertönen, dessen Höhe einen Bogen fährt, dazu Atemrauschen, beides durch die
Resonanzen eines Mauls (zwei bis drei Formanten). Aufruf `python3 godot/tools/build_alltag_audio.py`, danach einmal `--import`.
"""
import os
import wave

import numpy as np
from scipy.signal import lfilter

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "alltag")


def band(r, n, lo, hi, tilt=0.0):
    f = np.fft.rfftfreq(n, 1 / SR)
    a = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f / 1000, 0.02) ** tilt
    x = np.fft.irfft(a * np.exp(1j * r.uniform(0, 2 * np.pi, len(f))), n)
    return x / np.std(x)


def line(n, points):
    """Verlauf durch [(Anteil 0..1, Wert), …], weich verbunden"""
    x = np.linspace(0, 1, n)
    p, v = zip(*points)
    y = np.interp(x, p, v)
    k = max(int(n * 0.03), 3)
    pad = np.pad(y, k, mode="edge")
    return np.convolve(pad, np.ones(2 * k + 1) / (2 * k + 1), "valid")[:n]


def formants(x, rows):
    out = np.zeros_like(x)
    for f, bw, g in rows:
        p = np.exp(-np.pi * bw / SR)
        out += lfilter([1 - p], [1, -2 * p * np.cos(2 * np.pi * f / SR), p * p], x) * g
    return out


def voice(r, sec, pitch, env, rows, breath=0.2, rough=0.0, tilt=1.1):
    n = int(sec * SR)
    f0 = line(n, pitch) * (1 + 0.012 * band(r, n, 2, 30))
    if rough:
        f0 = f0 * (1 + rough * band(r, n, 40, 160))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    x = np.zeros(n)
    for h in range(1, 40):
        x += np.where(f0 * h < SR * 0.45, np.sin(h * ph), 0) / h ** tilt
    x = x / np.std(x) + breath * band(r, n, 300, 7000)
    x = formants(x, rows) + 0.02 * x
    x = x * line(n, env)
    return x / np.max(np.abs(x))


def noise_hits(r, sec, hits, lo, hi, tau, tilt=0.0):
    """Rascheln: viele kurze Rauschstöße"""
    n = int(sec * SR)
    e = np.zeros(n)
    for _ in range(hits):
        i = int(r.beta(1.6, 2.2) * n * 0.9)
        k = np.arange(min(int(tau * 7 * SR), n - i))
        e[i:i + len(k)] += np.exp(-k / (tau * r.uniform(0.5, 1.8) * SR)) * r.uniform(0.2, 1)
    return band(r, n, lo, hi, tilt) * e


def tones(r, sec, rows, attack=0.0008):
    """Anschlag aus Eigentönen: [(Hz, Abklingzeit s, Stärke)]"""
    n = int(sec * SR)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * t + r.uniform(0, 6)) * np.exp(-t / d) * g for f, d, g in rows)
    return x * np.minimum(t / attack, 1)


def put(x, y, at, g=1.0):
    i = int(at * SR)
    if i + len(y) > len(x):
        x = np.pad(x, (0, i + len(y) - len(x)))
    x[i:i + len(y)] += y * g
    return x


def write(name, x, peak=0.7):
    x = np.asarray(x, float)
    x = x - np.mean(x)
    x = x / np.max(np.abs(x)) * peak
    k = min(int(0.006 * SR), len(x) // 4)
    if name != "rollen" and name != "hecheln":
        x[-k:] *= np.linspace(1, 0, k)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def things(r):
    for i in range(2):
        write(f"tuete_{i}", noise_hits(r, 0.5, 34, 900, 8000, 0.006, 0.3) + 0.35 * noise_hits(r, 0.5, 4, 90, 400, 0.03))
        write(f"papier_{i}", noise_hits(r, 0.34, 22, 1600, 9500, 0.004, 0.2), 0.45)
        thud = tones(r, 0.16, [(118 + 20 * i, 0.03, 1), (205, 0.018, 0.5)])
        write(f"frucht_{i}", put(thud, noise_hits(r, 0.05, 3, 300, 2500, 0.006), 0.0, 0.12), 0.6)
        crack = noise_hits(r, 0.22, 9, 2000, 9000, 0.0025) + 0.5 * noise_hits(r, 0.22, 5, 250, 1500, 0.02)
        write(f"ei_{i}", crack, 0.5)
        wet = noise_hits(r, 0.3, 7, 180, 1800, 0.022, -0.4) + 0.3 * noise_hits(r, 0.3, 14, 1500, 6000, 0.005)
        write(f"matsch_{i}", wet, 0.6)
        clicks = np.zeros(int(0.3 * SR))
        for k in range(3):
            clicks = put(clicks, tones(r, 0.05, [(1500 + 400 * k, 0.006, 1), (3300, 0.004, 0.7)]), 0.0 + 0.06 * k + 0.012 * k * k, 0.8 ** k)
        write(f"kamelle_{i}", clicks, 0.4)
        jingle = np.zeros(int(0.5 * SR))
        for k in range(9):
            jingle = put(jingle, tones(r, 0.12, [(r.uniform(3200, 5200), 0.03, 1), (r.uniform(5600, 9000), 0.02, 0.7), (r.uniform(1800, 2600), 0.012, 0.3)]), r.uniform(0, 0.36), r.uniform(0.3, 1))
        write(f"schluessel_{i}", jingle, 0.4)
    write("dose", put(tones(r, 0.4, [(620, 0.05, 1), (1430, 0.04, 0.8), (2650, 0.03, 0.6), (4100, 0.02, 0.4)]), tones(r, 0.2, [(700, 0.03, 1), (1500, 0.02, 0.6)]), 0.13, 0.4), 0.5)
    write("becher", put(noise_hits(r, 0.6, 26, 400, 6000, 0.012, -0.3), tones(r, 0.1, [(320, 0.018, 1), (820, 0.01, 0.5)]), 0.0, 1.6), 0.6)
    write("karton", put(tones(r, 0.25, [(140, 0.04, 1), (260, 0.03, 0.6), (470, 0.015, 0.3)]), noise_hits(r, 0.2, 8, 500, 5000, 0.008), 0.0, 0.25), 0.6)
    write("paket", put(tones(r, 0.4, [(74, 0.06, 1), (128, 0.05, 0.8), (240, 0.03, 0.4)]), noise_hits(r, 0.3, 12, 300, 3500, 0.012), 0.01, 0.25), 0.75)
    write("handy", put(tones(r, 0.2, [(900, 0.012, 1), (2300, 0.008, 0.8), (3900, 0.006, 0.5)]), noise_hits(r, 0.16, 12, 4000, 13000, 0.003), 0.02, 0.6), 0.6)
    write("stock", tones(r, 0.12, [(410, 0.012, 1), (980, 0.008, 0.5), (190, 0.02, 0.5)]), 0.45)
    write("schach", put(tones(r, 0.12, [(860, 0.012, 1), (1750, 0.007, 0.5), (320, 0.015, 0.4)]), tones(r, 0.06, [(900, 0.008, 1)]), 0.05, 0.3), 0.5)
    write("schachuhr", put(tones(r, 0.1, [(1500, 0.006, 1), (3100, 0.004, 0.8), (260, 0.012, 0.6)]), tones(r, 0.06, [(2100, 0.005, 1)]), 0.035, 0.5), 0.5)
    write("muenzen", sum((put(np.zeros(int(0.5 * SR)), tones(r, 0.3, [(r.uniform(4200, 5600), 0.05, 1), (r.uniform(7000, 9500), 0.03, 0.6)]), a, g)[:int(0.5 * SR)] for a, g in [(0, 1), (0.07, 0.6), (0.13, 0.7), (0.2, 0.3)])), 0.45)
    # Rollen auf Platten: Rauschen, darin alle paar Zentimeter eine Fuge (zwei Räder)
    n = SR * 2
    x = band(r, n, 160, 2600, -0.5) * 0.4
    for k in range(9):
        for d in (0.0, 0.028):
            i = int(((k / 9 + d) % 1) * n)
            j = np.arange(int(0.05 * SR))
            x[(i + j) % n] += np.sin(2 * np.pi * 145 * j / SR) * np.exp(-j / (0.009 * SR)) * 2.4 + r.normal(size=len(j)) * np.exp(-j / (0.004 * SR)) * 0.9
    write("rollen", x, 0.55)


def people(r):
    for sex, f in (("m", 1.0), ("f", 1.5)):
        x = np.zeros(int(0.95 * SR))
        ein = band(r, int(0.36 * SR), 700, 5000, 0.2) * line(int(0.36 * SR), [(0, 0), (0.7, 0.35), (1, 0)])
        x = put(x, ein, 0.0, 0.35)
        ha = voice(r, 0.12, [(0, 170 * f), (1, 260 * f)], [(0, 0), (0.3, 1), (1, 0.6)], [(700 * f ** 0.3, 120, 1), (1250, 160, 0.6)], 0.5)
        x = put(x, ha, 0.40, 0.8)
        n = int(0.3 * SR)
        x = put(x, band(r, n, 2200, 9000, 0.2) * line(n, [(0, 0), (0.05, 1), (0.35, 0.5), (1, 0)]), 0.5, 0.32)
        x = put(x, voice(r, 0.26, [(0, 330 * f), (0.2, 260 * f), (1, 150 * f)], [(0, 0), (0.08, 1), (0.5, 0.5), (1, 0)], [(330, 90, 1), (2300, 200, 0.5)], 0.8), 0.5, 0.6)
        write(f"niesen_{sex}", x, 0.6)
        gasp = band(r, int(0.28 * SR), 900, 5500, 0.1) * line(int(0.28 * SR), [(0, 0), (0.15, 1), (1, 0)])
        write(f"schreck_{sex}", put(gasp * 0.5, voice(r, 0.2, [(0, 300 * f), (1, 420 * f)], [(0, 0), (0.2, 1), (1, 0)], [(800, 120, 1), (1300, 150, 0.7)], 0.7), 0.05, 0.4), 0.4)
        lach = np.zeros(int(0.9 * SR))
        for k in range(4):
            lach = put(lach, voice(r, 0.13, [(0, (230 - 14 * k) * f), (1, (180 - 12 * k) * f)], [(0, 0), (0.15, 1), (1, 0)], [(680, 110, 1), (1200, 140, 0.7), (2600, 200, 0.2)], 0.6), 0.19 * k, 0.9 ** k)
        write(f"lachen_{sex}", lach, 0.45)
    sip = band(r, int(0.42 * SR), 1300, 6500, 0.1) * line(int(0.42 * SR), [(0, 0), (0.2, 0.5), (0.8, 1), (1, 0)]) * (1 + 0.6 * np.sign(band(r, int(0.42 * SR), 20, 60)))
    write("schluerfen", sip, 0.25)
    write("biss", noise_hits(r, 0.3, 16, 900, 7000, 0.006) + 0.4 * noise_hits(r, 0.3, 4, 150, 700, 0.02), 0.35)
    write("klick", tones(r, 0.09, [(2600, 0.004, 1), (4700, 0.003, 0.7)]) + put(np.zeros(int(0.09 * SR)), tones(r, 0.04, [(2100, 0.004, 1)]), 0.04)[:int(0.09 * SR)], 0.35)


MAUL = {"klein": 1.75, "mittel": 1.15, "gross": 0.78}


def dogs(r):
    for name, m in MAUL.items():
        for i in range(3):
            sec = 0.13 + 0.07 / m + 0.02 * i
            p = 430 * m * (1 + 0.06 * (i - 1))
            x = voice(r, sec, [(0, p * 0.75), (0.25, p * 1.25), (1, p * 0.55)], [(0, 0), (0.08, 1), (0.45, 0.7), (1, 0)],
                      [(620 * m ** 0.7, 170, 1), (1350 * m ** 0.6, 220, 0.75), (2900 * m ** 0.4, 350, 0.3)], 0.55, 0.10, 0.75)
            write(f"bellen_{name}_{i}", put(x, x, sec + 0.10, 0.75) if i == 2 else x, 0.75)
        g = voice(r, 1.1, [(0, 88 * m), (0.5, 100 * m), (1, 80 * m)], [(0, 0), (0.2, 0.8), (0.8, 1), (1, 0)], [(420 * m ** 0.5, 140, 1), (1100, 240, 0.3)], 0.35, 0.22, 0.8)
        write(f"knurren_{name}", g * (1 + 0.5 * band(r, len(g), 18, 32)), 0.5)
        write(f"winseln_{name}", voice(r, 0.6, [(0, 900 * m ** 0.5), (0.4, 1350 * m ** 0.5), (1, 760 * m ** 0.5)], [(0, 0), (0.2, 0.8), (0.7, 0.6), (1, 0)], [(1200, 300, 1), (2600, 400, 0.4)], 0.12, 0.0, 1.8), 0.35)
    n = int(1.6 * SR)
    x = np.zeros(n)
    for k in range(10):
        j = int((k / 10) * n)
        q = int(0.12 * SR)
        x[j:j + q] += (band(r, q, 700 if k % 2 else 1100, 5200, -0.1) * line(q, [(0, 0), (0.3, 1), (1, 0)]))[:n - j] * (1.0 if k % 2 else 0.6)
    write("hecheln", x, 0.3)
    n = int(0.9 * SR)
    x = np.zeros(n)
    for k in range(5):
        x = put(x, band(r, int(0.09 * SR), 1500, 8000, 0.1) * line(int(0.09 * SR), [(0, 0), (0.25, 1), (1, 0)]), 0.02 + 0.16 * k + r.uniform(0, 0.02), r.uniform(0.6, 1))
    write("schnueffeln", x, 0.3)
    x = np.zeros(int(1.2 * SR))
    for k in range(6):
        x = put(x, noise_hits(r, 0.11, 5, 350, 3600, 0.008), 0.19 * k, 1)
        x = put(x, tones(r, 0.06, [(r.uniform(600, 1000), 0.014, 1)]), 0.19 * k + 0.05, 0.5)
    write("schlabbern", x, 0.45)


def others(r):
    for i in range(2):
        write(f"miau_{i}", voice(r, 0.7 + 0.15 * i, [(0, 520), (0.3, 760 + 80 * i), (0.7, 650), (1, 430)], [(0, 0), (0.15, 0.7), (0.5, 1), (1, 0)],
                                 [(900, 140, 0.7), (1700, 200, 1), (3300, 300, 0.4)], 0.12, 0.0, 1.0), 0.45)
    n = int(0.7 * SR)
    write("fauchen", band(r, n, 1800, 9000, 0.0) * line(n, [(0, 0), (0.1, 1), (0.6, 0.7), (1, 0)]), 0.45)
    n = int(1.6 * SR)
    write("schnurren", band(r, n, 60, 700, -0.8) * (0.35 + np.maximum(np.sin(2 * np.pi * 25 * np.arange(n) / SR), 0)) * line(n, [(0, 0), (0.1, 1), (0.9, 1), (1, 0)]), 0.35)
    for i in range(2):
        x = np.zeros(int(0.45 * SR))
        for k in range(3 + i):
            x = put(x, voice(r, 0.06, [(0, 3300), (0.5, 4600 + 400 * i), (1, 3600)], [(0, 0), (0.3, 1), (1, 0)], [(4200, 900, 1)], 0.2, 0.05, 2.0), 0.1 * k + r.uniform(0, 0.02), r.uniform(0.5, 1))
        write(f"quieken_{i}", x, 0.3)
        x = np.zeros(int(0.8 * SR))
        for k in range(4 + i * 2):
            f = r.uniform(3400, 4600)
            q = int(r.uniform(0.045, 0.09) * SR)
            t = np.linspace(0, 1, q)
            s = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.28 * np.sin(np.pi * (t * 1.4 + r.uniform(0, 0.6))))) / SR)
            x = put(x, s * np.sin(np.pi * t) ** 0.7, 0.13 * k + r.uniform(0, 0.04), r.uniform(0.5, 1))
        write(f"tschilpen_{i}", x, 0.3)
        x = np.zeros(int(1.6 * SR))
        for k in range(4 - i):
            p = 980 - 70 * k
            x = put(x, voice(r, 0.34, [(0, p * 0.8), (0.18, p * 1.35), (0.5, p * 1.12), (1, p * 0.72)], [(0, 0), (0.12, 1), (0.6, 0.8), (1, 0)], [(1500, 260, 1), (2900, 350, 0.8)], 0.15, 0.03, 0.8), 0.36 * k, 0.95 ** k)
        write(f"moewe_{i}", x, 0.5)
    # Flügelschlag eines Spatzenschwarms
    x = np.zeros(int(0.7 * SR))
    for k in range(26):
        x = put(x, band(r, int(0.03 * SR), 500, 4200, -0.2) * line(int(0.03 * SR), [(0, 0), (0.3, 1), (1, 0)]), 0.6 * (k / 26) ** 1.2 + r.uniform(0, 0.01), (1 - k / 30))
    write("flattern", x, 0.4)
    # Karneval: Pauke und Schellen, ein kurzer Marschtakt (eigene Folge, keine bekannte Melodie)
    x = np.zeros(int(3.84 * SR))
    for k, (a, kind) in enumerate([(0, "p"), (0.48, "s"), (0.96, "p"), (1.2, "p"), (1.44, "s"), (1.92, "p"), (2.4, "s"), (2.64, "s"), (2.88, "p"), (3.12, "p"), (3.36, "s")]):
        y = tones(r, 0.4, [(62, 0.13, 1), (98, 0.08, 0.6), (180, 0.03, 0.3)]) if kind == "p" else noise_hits(r, 0.2, 7, 4500, 14000, 0.012)
        x = put(x, y / np.max(np.abs(y)), a, 1.0 if kind == "p" else 0.35)
    write("trommel", x[:int(3.84 * SR)], 0.6)


if __name__ == "__main__":
    things(np.random.default_rng(6901))
    people(np.random.default_rng(6902))
    dogs(np.random.default_rng(6903))
    others(np.random.default_rng(6904))
    files = sorted(os.listdir(OUT))
    print(len([f for f in files if f.endswith(".wav")]), "Klänge,", sum(os.path.getsize(os.path.join(OUT, f)) for f in files) // 1024, "KB")
