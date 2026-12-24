#!/usr/bin/env python3
"""Erzeugt die Klänge für Rhein und Pfützen (Auftrag 67, docs/wasser.md) als WAV nach assets/audio/water/.

  python3 godot/tools/build_water_audio.py

Alles selbst synthetisiert (numpy), feste Samen je Klang. Danach einmal `godot --headless --path godot --import`.

  splash_small_0..2   Kleines fällt ins Wasser
  splash_big_0..1     Auto oder Mensch: tiefer Schlag, breites Rauschen, Tropfen fallen zurück
  swim_0..3           ein Schwimmzug
  bubbles_0..1        Luft steigt aus einem sinkenden Wagen
  climb_out           jemand steigt aus dem Wasser: Schwall und Tropfen
  puddle_drive_0..2   Reifen durch eine Pfütze
  puddle_step_0..2    Schuh in einer Pfütze
"""
import os

import numpy as np

import build_impact_audio as base
from build_impact_audio import env, fade_out, highpass, lowpass, normalize, rng_for, thump, tvec, write_wav

base.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "water")


def blip(t, at, f, tau, amp, rise=0.55):
    """Blase: Sinus, dessen Ton kurz nach oben zieht (so klingt ein Tropfen, der Luft einschließt)."""
    tt = np.clip(t - at, 0, None)
    ph = 2 * np.pi * np.cumsum(f * (1 + rise * (1 - np.exp(-tt / tau)))) / base.SR
    return np.sin(ph) * env(tt, 0.0015, tau) * (t >= at) * amp


def drops(t, r, n, start, stop, lo, hi, amp):
    x = np.zeros_like(t)
    for _ in range(n):
        x += blip(t, r.uniform(start, stop), np.exp(r.uniform(np.log(lo), np.log(hi))), r.uniform(0.006, 0.03), amp * r.uniform(0.3, 1.0))
    return x


def wash(t, r, lo, hi, attack, tau, amp):
    n = highpass(lowpass(r.standard_normal(len(t)), hi), lo)
    n /= np.std(n)
    lump = 1.0 + 0.7 * lowpass(r.standard_normal(len(t)), 18) * 60 / 3
    return n * np.clip(lump, 0.1, 2.2) * env(t, attack, tau) * amp


def splash_small(i):
    r, t = rng_for("wsmall%d" % i), tvec(0.8)
    return blip(t, 0.0, 260 + 70 * i, 0.05, 0.9) + wash(t, r, 700, 6500, 0.004, 0.09, 0.33) + drops(t, r, 16, 0.04, 0.45, 500, 2600, 0.28)


def splash_big(i):
    r, t = rng_for("wbig%d" % i), tvec(2.6)
    x = thump(t, 0.0, 120, 42, 0.16, 1.5) + wash(t, r, 160, 3800, 0.012, 0.42, 0.55)
    late = np.concatenate([np.zeros(int(0.38 * base.SR)), wash(t, r, 500, 6000, 0.12, 0.5, 0.4)])[: len(t)]
    return x + late + drops(t, r, 60, 0.3, 2.0, 380, 2400, 0.2) + blip(t, 0.09, 95, 0.12, 0.6)


def swim(i):
    r, t = rng_for("wswim%d" % i), tvec(1.0)
    return wash(t, r, 350, 3000, 0.13, 0.2, 0.3) + drops(t, r, 14, 0.12, 0.75, 420, 1700, 0.24)


def bubbles(i):
    r, t = rng_for("wbub%d" % i), tvec(2.2)
    x = drops(t, r, 85, 0.0, 1.85, 130, 720, 0.4)
    return x + 0.12 * wash(t, r, 120, 900, 0.2, 1.0, 1.0)


def climb_out():
    r, t = rng_for("wout"), tvec(2.2)
    return wash(t, r, 400, 4500, 0.06, 0.28, 0.42) + drops(t, r, 70, 0.25, 2.0, 600, 3200, 0.22)


def puddle_drive(i):
    r, t = rng_for("wdrive%d" % i), tvec(0.75)
    return wash(t, r, 600 + 150 * i, 7500, 0.018, 0.13, 0.6) + drops(t, r, 18, 0.1, 0.55, 700, 3000, 0.16) + thump(t, 0.0, 110, 60, 0.05, 0.4)


def puddle_step(i):
    r, t = rng_for("wstep%d" % i), tvec(0.42)
    return wash(t, r, 800, 6500, 0.004, 0.045, 0.4) + blip(t, 0.012, 340 + 60 * i, 0.03, 0.45) + drops(t, r, 9, 0.03, 0.26, 700, 3000, 0.24)


if __name__ == "__main__":
    jobs = [("splash_small_%d", splash_small, 3, -5), ("splash_big_%d", splash_big, 2, -2), ("swim_%d", swim, 4, -9), ("bubbles_%d", bubbles, 2, -9),
            ("puddle_drive_%d", puddle_drive, 3, -5), ("puddle_step_%d", puddle_step, 3, -9)]
    for name, fn, n, db in jobs:
        for k in range(n):
            write_wav(name % k, fade_out(normalize(fn(k), db), 40))
    write_wav("climb_out", fade_out(normalize(climb_out(), -7), 60))
