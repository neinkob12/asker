#!/usr/bin/env python3
"""Klänge des Kleinlebens (Auftrag 56, System `finds`) als WAV nach assets/audio/finds/. Alles synthetisiert, feste Samen.

  python3 godot/tools/build_finds_audio.py        danach einmal `godot --headless --path godot --import`

  coin_0..2   Münze aufheben (helles Klimpern)      note_0..1   Schein (Papierrascheln)
  can_0..3    Dose getreten (Blech, scheppert)      glass_0..2  Flasche rollt an
  bag_0..2    Sack oder Tüte (Plastik raschelt)
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "finds")


def band(x, lo, hi):
    f = np.fft.rfft(x)
    q = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(q, 1)) ** 4) / (1 + (q / hi) ** 4)
    return np.fft.irfft(f * g, len(x))


def ring(t, at, freqs, taus, amps, rng):
    tt = np.clip(t - at, 0, None)
    out = np.zeros_like(t)
    for f, tau, a in zip(freqs, taus, amps):
        out += (t >= at) * a * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * np.exp(-tt / tau) * (1 - np.exp(-tt / .0006))
    return out


def write(name, x, peak_db):
    x = x - x.mean()
    n = int(.012 * SR)
    x[-n:] *= np.linspace(1, 0, n) ** 2
    x *= 10 ** (peak_db / 20) / np.max(np.abs(x))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def main():
    os.makedirs(OUT, exist_ok=True)
    for i in range(3):
        r = np.random.default_rng(100 + i)
        t = np.arange(int(.42 * SR)) / SR
        base = 4300 + 380 * i
        x = np.zeros_like(t)
        for at, a in ((.0, 1.0), (.055 + .01 * i, .6), (.1 + .012 * i, .32)):
            x += a * ring(t, at, [base, base * 1.47, base * 2.09, base * 2.56], [.09, .07, .045, .03], [1, .7, .45, .25], r)
        write("coin_%d" % i, x, -8)
    for i in range(4):
        r = np.random.default_rng(200 + i)
        t = np.arange(int(.62 * SR)) / SR
        x = np.zeros_like(t)
        at, gap, a = 0.0, .15 + .02 * i, 1.0
        while at < .5:
            b = r.uniform(.9, 1.1)
            x += a * ring(t, at, [820 * b, 1540 * b, 2370 * b, 3900 * b], [.028, .022, .016, .01], [1, .8, .7, .35], r)
            x += a * .55 * band(r.standard_normal(len(t)), 1200, 6000) * (t >= at) * np.exp(-np.clip(t - at, 0, None) / .012)
            at += gap
            gap = max(.02, gap * r.uniform(.6, .8))
            a *= .62
        write("can_%d" % i, x, -7)
    for i in range(3):
        r = np.random.default_rng(300 + i)
        t = np.arange(int(.55 * SR)) / SR
        b = 1 + .08 * i
        x = ring(t, 0, [1980 * b, 3320 * b, 5150 * b], [.07, .05, .03], [1, .6, .3], r)
        x += .45 * ring(t, .12 + .02 * i, [1960 * b, 3290 * b], [.06, .04], [1, .5], r)
        roll = band(r.standard_normal(len(t)), 500, 2600) * (.5 + .5 * np.sin(2 * np.pi * 13 * t)) * np.exp(-t / .22)
        x += .25 * roll / np.max(np.abs(roll))
        write("glass_%d" % i, x, -8)
    for name, count, lo, hi, dur in (("bag", 3, 900, 7000, .42), ("note", 2, 2200, 9000, .3)):
        for i in range(count):
            r = np.random.default_rng((400 if name == "bag" else 500) + i)
            t = np.arange(int(dur * SR)) / SR
            e = np.zeros_like(t)
            for _ in range(26 if name == "bag" else 12):
                at = r.uniform(0, dur * .75)
                e += r.uniform(.2, 1) * (t >= at) * np.exp(-np.clip(t - at, 0, None) / r.uniform(.004, .016))
            x = band(r.standard_normal(len(t)), lo, hi) * e * np.sin(np.pi * np.clip(t / dur, 0, 1)) ** .6
            write("%s_%d" % (name, i), x, -10)
    print(sorted(os.listdir(OUT)))


main()
