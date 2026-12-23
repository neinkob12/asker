#!/usr/bin/env python3
"""Erzeugt die Klänge des Kletterns als WAV nach assets/audio/climb/ (System `climb`, docs/klettern.md).

  python3 godot/tools/build_climb_audio.py        # danach einmal: godot --headless --path godot --import

Alles gerechnet (numpy), feste Samen, keine Aufnahmen: hand_metal_0..2 (Hand oder Schuh auf Autoblech), hand_stone_0..2 (Hand auf
Stein oder Beton), effort_0..2 (kurzes Schnaufen beim Hochdrücken, keine Stimme).
"""
import os

import numpy as np

import build_life_audio as life
from build_life_audio import SR, fft_filter, normalize, rng_for

life.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "climb")


def hit(name, metal, k):
    r = rng_for(name)
    n = int(SR * (0.42 if metal else 0.2))
    t = np.arange(n) / SR
    slap = fft_filter(r.standard_normal(n), lo=250, hi=2600) * np.exp(-t / 0.012) * np.minimum(t / 0.0012, 1)
    body = np.sin(2 * np.pi * (95 if metal else 130) * (1 + 0.1 * k) * t) * np.exp(-t / 0.035)
    x = 0.8 * slap / np.max(np.abs(slap)) + 0.55 * body
    if metal:                                   # das Blech gibt nach und schwingt dumpf nach
        for f, a, d in [(172, 0.5, 0.10), (263, 0.34, 0.08), (418, 0.2, 0.05), (655, 0.09, 0.03)]:
            x += a * np.sin(2 * np.pi * f * (1 + 0.06 * k + r.uniform(-0.02, 0.02)) * t + r.uniform(0, 6)) * np.exp(-t / d)
    else:                                       # die Haut rutscht noch einen Fingerbreit
        x += 0.16 * fft_filter(r.standard_normal(n), lo=1200, hi=4200) * np.exp(-((t - 0.05) / 0.03) ** 2)
    life.write_wav(name, normalize(x * np.minimum(1, (n - np.arange(n)) / (SR * 0.02)), -7.0))


def effort(name, k):
    r = rng_for(name)
    dur = 0.42 + 0.06 * k
    n = int(SR * dur)
    t = np.arange(n) / SR
    noise = r.standard_normal(n)
    # gepresster Atem: erst angehalten, dann durch den fast geschlossenen Mund
    out = fft_filter(noise, lo=420, hi=1500) + 0.5 * fft_filter(noise, lo=1700, hi=3400)
    env = np.minimum(t / 0.05, 1) ** 1.5 * np.exp(-np.maximum(t - 0.1, 0) / (0.09 + 0.02 * k))
    x = out / np.max(np.abs(out)) * env
    f0 = 96 - 8 * k
    x += 0.10 * fft_filter(np.sign(np.sin(2 * np.pi * f0 * t * (1 - 0.15 * t))), lo=200, hi=700) * env
    life.write_wav(name, normalize(x * np.minimum(1, (n - np.arange(n)) / (SR * 0.03)), -10.0))


if __name__ == "__main__":
    for i in range(3):
        hit("hand_metal_%d" % i, True, i)
        hit("hand_stone_%d" % i, False, i)
        effort("effort_%d" % i, i)
