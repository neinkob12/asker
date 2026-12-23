#!/usr/bin/env python3
"""Klänge zum Rauchen (Auftrag 66): Feuerzeug, Zug, Ausatmen, Wegschnippen. Selbst erzeugt, keine Aufnahmen.
Aufruf: python3 tools/build_smoke_audio.py  (danach --import). Der zweite Funke des Feuerzeugs liegt 0,24 s nach dem ersten, wie in `HandSmoke`."""
import os

import numpy as np

import build_life_audio as life
from build_feel_audio import mix, noise, ping
from build_life_audio import SR, fft_filter, normalize, rng_for

life.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "smoke")
os.makedirs(life.OUT, exist_ok=True)


def air(name, dur, lo, hi, rise, fall):
    n = int(SR * dur)
    x = np.arange(n) / n
    env = np.minimum(1, x / rise) * np.clip((1 - x) / fall, 0, 1) ** 1.5
    wob = 1 + 0.18 * fft_filter(rng_for(name + "w").standard_normal(n), hi=9) * 30
    return fft_filter(rng_for(name).standard_normal(n), lo=lo, hi=hi) * env * np.clip(wob, 0.4, 1.6)


def save(name, x, db):
    life.write_wav(name, normalize(np.concatenate([x, np.zeros(400)]), db))


rasp = lambda k, at: mix(0.9 * noise("ra%s" % k, 0.05, 2200, 7500, 0.018, at), 0.4 * noise("rb%s" % k, 0.02, 700, 2600, 0.005, at), ping(3400, 0.05, 0.008, at, 0.12))
save("lighter", mix(rasp("1", 0.0), rasp("2", 0.24), 0.22 * noise("gas", 0.75, 500, 3000, 0.35, 0.27)), -8)
crackle = np.zeros(int(SR * 0.65))
r = rng_for("crackle")
for at in r.uniform(0.08, 0.58, 16):
    i, m = int(at * SR), int(SR * 0.004)
    crackle[i:i + m] += r.standard_normal(m) * np.exp(-np.arange(m) / (m / 4)) * r.uniform(0.1, 0.4)
save("drag", mix(normalize(air("dr", 0.65, 1400, 6000, 0.3, 0.25), -10), 0.5 * fft_filter(crackle, lo=1500, hi=9000)), -12)
save("exhale", air("ex", 1.0, 350, 2600, 0.12, 0.75), -11)
save("flick", mix(noise("fl", 0.03, 900, 5000, 0.006), 0.3 * noise("fl2", 0.1, 1500, 5000, 0.03, 0.02)), -12)
