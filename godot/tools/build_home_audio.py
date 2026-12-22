#!/usr/bin/env python3
"""Klänge der eigenen Wohnung (Auftrag 56, Strang `wohnung`), alles selbst synthetisiert, Ergebnis in assets/audio/home/.

  python3 godot/tools/build_home_audio.py        danach einmal `godot --headless --path godot --import`

  door_0/1.wav   Zimmertür: Klinke und kurzes Knarren      gate.wav     Metalltor: Riegel, Quietschen, Brummen der Angeln
  gate_shut.wav  Torflügel schlägt an                      shower.wav   Dusche (Schleife, 3 s, periodisch)
  switch.wav     Lichtschalter                              fridge.wav   Kühlschranktür mit Gummidichtung
"""
import os
import wave

import numpy as np

from build_life_audio import SR, fft_filter, normalize, rng_for

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "home")


def save(name, x, peak=-6.0):
    x = normalize(x, peak)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def t_of(sec):
    return np.arange(int(SR * sec)) / SR


def knock(n, at, freq, decay, amp, rng):
    t = np.arange(n) / SR - at
    e = np.where(t >= 0, np.exp(-np.maximum(t, 0) / decay), 0.0)
    return amp * e * (np.sin(2 * np.pi * freq * t) + 0.5 * rng.standard_normal(n))


def creak(t, start, length, f0, f1, amp, rate, rng):
    """Knarren: ein Reibgeräusch aus unregelmäßigen Pulsen, durch wenige Resonanzen gefärbt."""
    k = np.clip((t - start) / length, 0, 1)
    env = np.sin(np.pi * k) ** 0.7 * (k > 0) * (k < 1)
    freq = rate * (1 + 0.35 * np.sin(2 * np.pi * 1.7 * k + 1.0))
    phase = np.cumsum(freq * (1 + 0.12 * fft_filter(rng.standard_normal(len(t)), hi=30))) / SR
    pulse = (np.mod(phase, 1.0) < 0.12).astype(float)
    res = fft_filter(pulse, lo=f0, hi=f1)
    return amp * env * res / (np.max(np.abs(res)) + 1e-9)


def main():
    os.makedirs(OUT, exist_ok=True)
    for i in range(2):
        rng = rng_for("door%d" % i)
        t = t_of(0.75)
        x = knock(len(t), 0.0, 900, 0.012, 0.5, rng) + knock(len(t), 0.05, 420, 0.02, 0.6, rng)
        x += creak(t, 0.12, 0.45, 260, 1500, 0.35 + 0.1 * i, 42 + 9 * i, rng)
        save("door_%d" % i, x * np.minimum(1, (0.75 - t) / 0.05), -8)
    rng = rng_for("gate")
    t = t_of(1.9)
    x = sum(knock(len(t), 0.0, f, 0.06, a, rng) for f, a in ((310, 0.5), (745, 0.35), (1390, 0.2)))
    x += creak(t, 0.2, 1.4, 500, 2600, 0.32, 78, rng) + creak(t, 0.35, 1.2, 90, 400, 0.4, 24, rng)
    k = np.clip((t - 0.45) / 0.9, 0, 1)
    x += 0.1 * np.sin(np.pi * k) ** 2 * np.sin(2 * np.pi * np.cumsum(1050 + 160 * np.sin(2 * np.pi * 1.1 * t)) / SR)
    save("gate", x * np.minimum(1, (1.9 - t) / 0.1), -7)
    rng = rng_for("gate_shut")
    t = t_of(0.9)
    x = sum(knock(len(t), 0.0, f, d, a, rng) for f, d, a in ((95, 0.12, 0.9), (240, 0.16, 0.6), (530, 0.2, 0.3), (1220, 0.1, 0.2)))
    save("gate_shut", fft_filter(x, hi=3200) * np.minimum(1, (0.9 - t) / 0.1), -6)
    rng = rng_for("shower")
    n = SR * 3
    x = fft_filter(rng.standard_normal(n), lo=700, hi=6500) + 0.7 * fft_filter(rng.standard_normal(n), lo=120, hi=500)
    lump = 1 + 0.25 * fft_filter(rng.standard_normal(n), hi=14) / 0.05 * 0.05
    save("shower", x * lump, -14)
    rng = rng_for("switch")
    t = t_of(0.12)
    save("switch", knock(len(t), 0.0, 1900, 0.006, 0.8, rng) + knock(len(t), 0.03, 1200, 0.008, 0.5, rng), -10)
    rng = rng_for("fridge")
    t = t_of(0.5)
    x = knock(len(t), 0.0, 160, 0.03, 0.8, rng) + 0.3 * fft_filter(rng.standard_normal(len(t)), lo=300, hi=1800) * np.exp(-t / 0.09)
    x += sum(knock(len(t), at, f, 0.03, 0.12, rng) for at, f in ((0.14, 2300), (0.2, 2750)))
    save("fridge", x, -10)


if __name__ == "__main__":
    main()
