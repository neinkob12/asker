#!/usr/bin/env python3
"""Erzeugt die Klänge für demolierte Straßendinge (Auftrag 65, docs/hindernisse.md) als WAV nach assets/audio/wreck/.

  python3 godot/tools/build_wreck_audio.py

Alles selbst synthetisiert (numpy), feste Samen je Klang. Danach einmal `godot --headless --path godot --import`.

  snap_0..1     Mast reißt: harter Schlag, Stahl knallt
  creak_0..1    Mast knickt: Stahl biegt sich und ächzt
  clang_0..2    Rohr oder Blech schlägt auf den Boden und klingt nach
  dent_0..1     Stoß gegen einen Pfosten: kurz, dumpf
  glass_0..1    Lampenglas zersplittert
  buzz_0..2     Kabel am Stumpf: kurzer Funken
  crunch_0..2   Roller oder Rad unter dem Auto: Kunststoff und Rohr brechen
  scrape_0..1   Metall schrammt über Asphalt
  skid_loop     Reifen quietscht (Handbremse der Zweiräder, `SkidFx`): Schleife ohne Naht
"""
import os

import numpy as np

import build_impact_audio as base
from build_impact_audio import env, fade_out, highpass, lowpass, normalize, rng_for, thump, tvec, write_wav

base.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "wreck")


def ring(t, at, freqs, taus, amps, r):
    """Nachklang von Stahl: verstimmte Teiltöne, jeder klingt für sich aus."""
    tt = np.clip(t - at, 0, None)
    out = np.zeros_like(t)
    for f, tau, a in zip(freqs, taus, amps):
        out += a * np.sin(2 * np.pi * f * tt + r.uniform(0, 6.28)) * env(tt, 0.0006, tau)
    return out * (t >= at)


def tube(t, at, f, tau, amp, r):
    """Rohr: Teiltöne eines Stabs (1 : 2,76 : 5,40 : 8,93)."""
    k = np.array([1.0, 2.76, 5.40, 8.93]) * r.uniform(0.985, 1.015, 4)
    return ring(t, at, f * k, tau * np.array([1.0, 0.7, 0.42, 0.2]), amp * np.array([1.0, 0.7, 0.45, 0.25]), r)


def noise(t, at, tau, amp, r, lo, hi):
    n = lowpass(highpass(r.standard_normal(len(t)), lo), hi)
    return n * env(np.clip(t - at, 0, None), 0.0008, tau) * (t >= at) * amp


def snap(i):
    r, t = rng_for("snap%d" % i), tvec(1.1)
    x = thump(t, 0.0, 170, 55, 0.09, 1.0) + noise(t, 0.0, 0.03, 1.6, r, 900, 9000) + tube(t, 0.004, 196 + 31 * i, 0.32, 0.55, r)
    return x + noise(t, 0.035 + 0.01 * i, 0.02, 1.0, r, 1800, 9000) + tube(t, 0.06, 420 + 40 * i, 0.2, 0.25, r)


def creak(i):
    r, t = rng_for("creak%d" % i), tvec(1.2)
    f = 150 + 60 * i + 90 * t + 22 * np.sin(2 * np.pi * (5 + i) * t)
    ph = 2 * np.pi * np.cumsum(f) / base.SR
    stick = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(26 + 18 * np.sin(2 * np.pi * 2.1 * t)) / base.SR))      # Haften und Gleiten
    x = (np.sin(ph) + 0.6 * np.sin(2.7 * ph) + 0.4 * np.sin(4.3 * ph)) * lowpass(stick, 300) * env(t, 0.03, 0.4) * 0.8
    return x + thump(t, 0.0, 140, 60, 0.08, 1.0) + noise(t, 0.0, 0.03, 0.8, r, 700, 6000)


def clang(i):
    r, t = rng_for("clang%d" % i), tvec(1.7)
    x = np.zeros_like(t)
    at, a = 0.0, 1.0
    for _ in range(4):                                     # schlägt auf und federt nach
        x += thump(t, at, 120, 60, 0.05, 0.7 * a) + tube(t, at, (233, 187, 311)[i] * r.uniform(0.99, 1.01), 0.5, 0.6 * a, r) + noise(t, at, 0.012, 0.9 * a, r, 1500, 9000)
        at += 0.24 * a + 0.03
        a *= 0.45
    return x


def dent(i):
    r, t = rng_for("dent%d" % i), tvec(0.6)
    return thump(t, 0.0, 150, 70, 0.06, 1.0) + tube(t, 0.0, 262 + 45 * i, 0.13, 0.4, r) + noise(t, 0.0, 0.015, 0.7, r, 600, 5000)


def glass(i):
    r, t = rng_for("glass%d" % i), tvec(1.2)
    x = noise(t, 0.0, 0.03, 1.0, r, 3000, 14000)
    for _ in range(26):
        at = abs(r.normal(0.02, 0.14)) + r.uniform(0, 0.12)
        x += ring(t, at, [r.uniform(2600, 8200)], [r.uniform(0.02, 0.09)], [r.uniform(0.12, 0.45)], r)
    return x


def buzz(i):
    r, t = rng_for("buzz%d" % i), tvec(0.45)
    gate = lowpass((r.random(len(t) // 400 + 1) > 0.45).astype(float).repeat(400)[: len(t)], 900)
    x = np.sign(np.sin(2 * np.pi * 100 * t)) * 0.4 + r.standard_normal(len(t)) * 0.7
    return highpass(x, 1200) * gate * env(t, 0.001, 0.13)


def crunch(i):
    r, t = rng_for("crunch%d" % i), tvec(0.8)
    x = thump(t, 0.0, 130, 62, 0.06, 1.0)
    for _ in range(9):
        at = r.uniform(0, 0.16)
        x += noise(t, at, r.uniform(0.006, 0.02), r.uniform(0.5, 1.2), r, 700, 7000)
    return x + tube(t, 0.01, 480 + 90 * i, 0.12, 0.35, r) + tube(t, 0.09, 720 - 60 * i, 0.09, 0.2, r)


def scrape(i):
    r, t = rng_for("scrape%d" % i), tvec(0.9)
    n = highpass(r.standard_normal(len(t)), 1400)
    wob = 0.6 + 0.4 * lowpass(r.standard_normal(len(t)), 30) * 12
    x = lowpass(n, 6500) * np.clip(wob, 0.1, 1.6) * env(t, 0.03, 0.3)
    return x + 0.25 * np.sin(2 * np.pi * (1500 + 180 * i) * t) * np.clip(wob, 0, 1.5) * env(t, 0.03, 0.2)


def skid_loop():
    """Gummi auf Asphalt: raues Rauschen und ein paar eng verstimmte, flatternde Töne. Alles aus ganzen Schwingungen, damit die Schleife schließt."""
    sec = 1.6
    r, t = rng_for("skid"), tvec(sec)
    n = len(t)
    f = np.fft.rfftfreq(n, t[1])
    shape = np.exp(-((f - 1050) / 420) ** 2) + 0.35 * np.exp(-((f - 2300) / 700) ** 2) + 0.25 * (f > 200) * (f < 5200)
    x = np.fft.irfft(shape * np.exp(1j * r.uniform(0, 6.28, len(f))), n)
    x /= np.abs(x).max()
    for hz, amp, wob, depth in ((880, 0.34, 9, 1.6), (911, 0.28, 13, 1.2), (1325, 0.16, 7, 2.0), (1790, 0.09, 17, 1.0)):
        k = round(hz * sec) / sec
        w = round(wob * sec) / sec
        x += amp * np.sin(2 * np.pi * k * t + depth * np.sin(2 * np.pi * w * t + r.uniform(0, 6.28)))
    flutter = 1 + 0.18 * np.sin(2 * np.pi * round(23 * sec) / sec * t)
    return x * flutter


if __name__ == "__main__":
    for fn, n, db in ((snap, 2, -2), (creak, 2, -5), (clang, 3, -4), (dent, 2, -5), (glass, 2, -5), (buzz, 3, -8), (crunch, 3, -3), (scrape, 2, -9)):
        for i in range(n):
            write_wav("%s_%d" % (fn.__name__, i), normalize(fade_out(fn(i)), db))
    write_wav("skid_loop", normalize(skid_loop(), -6))
    print("fertig:", base.OUT)
