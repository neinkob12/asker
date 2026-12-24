#!/usr/bin/env python3
"""Erzeugt die Klänge der Autodetails (Auftrag 67, docs/details-autos.md) als WAV nach assets/audio/cardetails/.

  python3 godot/tools/build_cardetails_audio.py

Alles selbst synthetisiert (numpy), feste Samen je Klang. Danach einmal `godot --headless --path godot --import`.

  tire_bang_0..1   Reifen platzt: harter Knall, Gummi klatscht
  tire_hiss_0      Luft entweicht nach einem Stich, wird leiser und tiefer
  rim_loop         Felge auf Asphalt: Schleifen und Schlagen, Schleife ohne Naht
  rattle_0..2      lose Haube oder Tür schlägt im Schloss
  latch_0..1       Klappe springt auf: Schloss reißt, Blech federt
  bike_pop_0       kleine Verpuffung (Moped, Motorrad)
"""
import os

import numpy as np

import build_impact_audio as base
from build_impact_audio import env, fade_out, highpass, lowpass, normalize, rng_for, thump, tvec, write_wav
from build_wreck_audio import noise, ring, tube

base.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "cardetails")


def tire_bang(i):
    r, t = rng_for("bang%d" % i), tvec(0.9)
    x = thump(t, 0.0, 240 - 30 * i, 62, 0.07, 1.1) + noise(t, 0.0, 0.028, 1.7, r, 350, 9000)
    x += noise(t, 0.02, 0.22, 0.30, r, 900, 5200)                       # die Luft faucht nach
    for k in range(4):
        x += thump(t, 0.07 + 0.075 * k, 120, 70, 0.03, 0.30 * 0.75 ** k)     # Gummi klatscht
    return x


def tire_hiss(_i):
    r, t = rng_for("hiss"), tvec(2.6)
    n = r.standard_normal(len(t))
    high = lowpass(highpass(n, 2600), 9500)
    low = lowpass(highpass(n, 900), 3600)
    k = np.clip(t / 2.4, 0, 1)
    return (high * (1 - k) ** 1.4 + low * 0.8 * k * (1 - k)) * (1 - np.exp(-t / 0.01)) * (0.92 + 0.08 * np.sin(2 * np.pi * 31 * t))


def rim_loop():
    sec = 2.0
    r, t = rng_for("rim"), tvec(sec)
    n = len(t)
    f = np.fft.rfftfreq(n, t[1])
    shape = 0.7 * np.exp(-((f - 1700) / 900) ** 2) + 0.5 * np.exp(-((f - 3900) / 1500) ** 2) + 0.5 * np.exp(-((f - 320) / 160) ** 2)
    x = np.fft.irfft(shape * np.exp(1j * r.uniform(0, 6.28, len(f))), n)
    x /= np.abs(x).max()
    turn = 5.0                                                          # Umdrehungen je Sekunde bei Tonhöhe 1
    gate = 0.45 + 0.55 * np.clip(np.sin(2 * np.pi * turn * t) + 0.35 * np.sin(2 * np.pi * 3 * turn * t + 1), 0, 1.2)
    x = x * gate
    for hz, a in ((611, 0.10), (1433, 0.07), (2210, 0.05)):
        x += a * np.sin(2 * np.pi * round(hz * sec) / sec * t) * gate
    return x


def rattle(i):
    r, t = rng_for("rattle%d" % i), tvec(0.5)
    x = thump(t, 0.0, 190, 95, 0.035, 0.8) + tube(t, 0.0, 285 + 60 * i, 0.09, 0.4, r) + noise(t, 0.0, 0.012, 0.9, r, 700, 6000)
    at = 0.075 + 0.02 * i
    return x + 0.45 * (thump(t, at, 170, 95, 0.03, 0.8) + tube(t, at, 300 + 50 * i, 0.07, 0.35, r) + noise(t, at, 0.01, 0.7, r, 700, 6000))


def latch(i):
    r, t = rng_for("latch%d" % i), tvec(0.9)
    x = noise(t, 0.0, 0.012, 1.4, r, 1500, 9000) + thump(t, 0.0, 210, 80, 0.05, 1.0)
    wob = 1 + 0.35 * np.sin(2 * np.pi * (11 + 3 * i) * t) * np.exp(-t / 0.3)          # das Blech wabert
    return x + ring(t, 0.01, [148 + 20 * i, 233, 371, 552], [0.35, 0.28, 0.2, 0.12], [0.5, 0.4, 0.3, 0.2], r) * wob


def bike_pop(_i):
    r, t = rng_for("pop"), tvec(1.6)
    rush = lowpass(r.standard_normal(len(t)), 700) * 6 * env(t, 0.05, 0.4)
    return thump(t, 0.0, 120, 38, 0.2, 1.3, 0.06) + rush * 0.35 + noise(t, 0.0, 0.05, 0.7, r, 200, 4000) + noise(t, 0.12, 0.35, 0.18, r, 600, 5000)


if __name__ == "__main__":
    for fn, n, db in ((tire_bang, 2, -2), (tire_hiss, 1, -9), (rattle, 3, -7), (latch, 2, -5), (bike_pop, 1, -2)):
        for i in range(n):
            write_wav("%s_%d" % (fn.__name__, i), normalize(fade_out(fn(i)), db))
    write_wav("rim_loop", normalize(rim_loop(), -7))
    print("fertig:", base.OUT)
