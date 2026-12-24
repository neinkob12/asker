#!/usr/bin/env python3
"""Klänge des Systems hausleben (Auftrag 69, docs/hausleben.md) nach assets/hausleben/audio/: alles selbst synthetisiert, feste Samen.

  markise_motor, markise_kurbel      Schleifen: Rohrmotor mit Getriebe; Kurbel mit Kegelrad, Knarren des Gestells
  markise_halt                       Gelenkarme rasten, Rohr klappert
  markise_guss                       Regenwasser schwappt vom Tuch aufs Pflaster
  tuch_riss_0..2                     Schuss durchs Tuch

Aufruf `python3 godot/tools/build_hausleben_audio.py`, danach `godot --headless --path godot --import`.
"""
import os
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "hausleben", "audio")
JOBS = {}


def job(f):
    JOBS[f.__name__] = f
    return f


def band(r, n, lo, hi, tilt=0.0):
    f = np.fft.rfftfreq(n, 1 / SR)
    a = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f / 1000, 0.02) ** tilt
    x = np.fft.irfft(a * np.exp(1j * r.uniform(0, 2 * np.pi, len(f))), n)
    return x / np.std(x)


def ring(r, modes, dur, decay, scale=1.0):
    """Angeschlagenes Metall oder Holz: gedämpfte Eigentöne [(Hz, Stärke)]."""
    t = np.arange(int(dur * SR)) / SR
    x = np.zeros_like(t)
    for k, (f, g) in enumerate(modes):
        x += g * np.sin(2 * np.pi * f * scale * r.uniform(0.985, 1.015) * t + r.uniform(0, 6)) * np.exp(-t / (decay / (1 + 0.35 * k)))
    return x * np.minimum(t / 0.0008, 1)


def add(x, at, y, loop=False):
    i = int(at * SR)
    if loop:
        np.add.at(x, (i + np.arange(len(y))) % len(x), y)
    else:
        y = y[:max(len(x) - i, 0)]
        x[i:i + len(y)] += y


def norm(x, peak=0.7):
    return x / np.max(np.abs(x)) * peak


def fade(x, a=0.002, b=0.05):
    n = len(x)
    e = np.minimum(np.arange(n) / (a * SR), 1) * np.minimum((n - np.arange(n)) / (b * SR), 1)
    return x * np.clip(e, 0, 1)


@job
def markise_motor():
    r = np.random.default_rng(6901)
    n = SR * 3
    t = np.arange(n) / SR
    wow = 1 + 0.02 * np.sin(2 * np.pi * t / 1.5)
    x = np.zeros(n)
    for f, g in ((100, 0.8), (200, 0.45), (300, 0.22), (400, 0.2), (700, 0.10), (1133, 0.09), (1166, 0.06), (2266, 0.035)):      # Vielfache von 1/3 Hz: nahtlos
        x += g * np.sin(2 * np.pi * round(f * 3) / 3 * t + r.uniform(0, 6))
    x = x * wow * (1 + 0.10 * np.sin(2 * np.pi * 8 * t)) + band(r, n, 300, 2400, -0.3) * 0.16
    for k in range(9):                                      # Tuch läuft über die Rolle, das Gestell ächzt leise
        add(x, k / 3 + r.uniform(0, 0.1), fade(band(r, int(0.16 * SR), 900, 5000)) * r.uniform(0.02, 0.07), True)
    return norm(x, 0.5)


@job
def markise_kurbel():
    r = np.random.default_rng(6902)
    turn, turns = 1.12, 3
    n = int(SR * turn * turns)
    x = band(r, n, 200, 1400, -0.4) * 0.015
    for k in range(turns):
        for j in range(14):                                 # Zähne des Kegelrads
            at = k * turn + j / 14 * turn + r.normal(0, 0.004)
            g = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * (j / 14 - 0.15)))
            add(x, at % (n / SR), ring(r, [(1850, 0.5), (3120, 0.4), (4700, 0.2), (760, 0.35)], 0.09, 0.013) * g * 0.35, True)
        add(x, k * turn + 0.38, creak(r, 0.42, 250, 390) * 0.22, True)
        add(x, k * turn + 0.86, ring(r, [(410, 0.7), (980, 0.4), (1730, 0.3)], 0.2, 0.035) * 0.22, True)      # die Stange schlägt in der Öse
    return norm(x, 0.6)


def creak(r, dur, f0, f1):
    """Quietschen aus Haften und Gleiten: ein Zug kurzer Impulse durch ein paar Eigentöne."""
    n = int(dur * SR)
    x = np.zeros(n + SR // 4)
    at = 0.0
    while at < dur:
        p = at / dur
        f = (f0 + (f1 - f0) * p) * r.uniform(0.96, 1.04)
        add(x, at, ring(r, [(f * 2.1, 0.6), (f * 5.3, 0.5), (2900, 0.2)], 0.03, 0.006) * np.sin(np.pi * p) ** 0.6)
        at += 1 / f
    return norm(fade(x[:n]), 1.0)


@job
def markise_halt():
    r = np.random.default_rng(6903)
    x = np.zeros(int(0.9 * SR))
    for at, g, s in ((0.0, 1.0, 1.0), (0.055, 0.5, 1.12), (0.16, 0.28, 0.93), (0.30, 0.12, 1.05)):
        add(x, at, ring(r, [(168, 1.0), (392, 0.7), (905, 0.45), (1510, 0.25), (2630, 0.15)], 0.5, 0.075, s) * g)
    add(x, 0.0, fade(band(r, int(0.3 * SR), 150, 1800, -0.5)) * np.exp(-np.arange(int(0.3 * SR)) / (0.06 * SR)) * 0.25)
    return norm(fade(x))


@job
def markise_guss():
    r = np.random.default_rng(6904)
    n = int(2.2 * SR)
    t = np.arange(n) / SR
    env = np.interp(t, [0, 0.25, 0.42, 0.7, 1.2, 2.2], [0, 0.03, 1.0, 0.6, 0.16, 0])
    x = (band(r, n, 250, 2200, -0.2) * 0.6 + band(r, n, 2500, 11000, -0.2) * 0.4) * env
    for _ in range(260):
        at = 0.35 + r.gamma(1.6, 0.28)
        if at < 2.1:
            f = r.uniform(600, 2600)
            k = np.arange(int(0.05 * SR))
            add(x, at, np.sin(2 * np.pi * f * (1 + k / len(k) * 0.3) * k / SR) * np.exp(-k / (r.uniform(0.004, 0.012) * SR)) * r.uniform(0.1, 0.5))
    return norm(fade(x))


@job
def tuch_riss():
    out = []
    for s in range(3):
        r = np.random.default_rng(6910 + s)
        n = int(0.45 * SR)
        t = np.arange(n) / SR
        x = band(r, n, 700, 7000, -0.2) * np.exp(-t / 0.018) + band(r, n, 90, 420) * np.exp(-t / 0.07) * 0.8
        x += band(r, n, 200, 1600) * np.clip(np.sin(2 * np.pi * 9 * t), 0, 1) * np.exp(-t / 0.12) * 0.25          # das Tuch schlägt nach
        out.append(norm(fade(x)))
    return out


def write(name, x):
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, f in JOBS.items():
        x = f()
        if isinstance(x, list):
            for k, y in enumerate(x):
                write(f"{name}_{k}", y)
        else:
            write(name, x)
        print(name, "ok")
