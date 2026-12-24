#!/usr/bin/env python3
"""Klänge des Stadtbetriebs (Auftrag 69) als WAV nach assets/audio/betrieb/. Alles synthetisiert, feste Samen.

  python3 godot/tools/build_betrieb_audio.py [name …]      danach einmal `godot --headless --path godot --import`

Schleifen (endlos): hydraulik, tonne_rollt, container_rollt, kehren, bagger, bass_auto, bass_kneipe, sirene_fern, hubschrauber, flugzeug, summen_gleis
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "betrieb")
LOOPS = {"hydraulik", "tonne_rollt", "container_rollt", "kehren", "bagger", "bass_auto", "bass_kneipe", "sirene_fern", "hubschrauber", "flugzeug", "summen_gleis"}


def T(s):
    return np.arange(int(s * SR)) / SR


def noise(n, seed):
    return np.random.default_rng(seed).standard_normal(n)


def band(x, lo, hi, order=4):
    f = np.fft.rfft(x)
    q = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f / (1 + (lo / np.maximum(q, 1)) ** order) / (1 + (q / hi) ** order), len(x))


def ring(t, at, freqs, taus, amps):
    tt = np.clip(t - at, 0, None)
    out = np.zeros_like(t)
    for i, (f, tau, a) in enumerate(zip(freqs, taus, amps)):
        out += (t >= at) * a * np.sin(2 * np.pi * f * tt + i * 1.7) * np.exp(-tt / tau) * (1 - np.exp(-tt / .0008))
    return out


def thump(t, at, f=70, tau=.09, a=1.0):
    tt = np.clip(t - at, 0, None)
    return (t >= at) * a * np.sin(2 * np.pi * (f * tt + f * .5 * .03 * (1 - np.exp(-tt / .03)))) * np.exp(-tt / tau)


def env(t, points):
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def bumps(n, rate, seed, tau=.02, lo=200, hi=2000):
    r = np.random.default_rng(seed)
    x = np.zeros(n)
    x[r.integers(0, n, int(rate * n / SR))] = r.uniform(.3, 1, int(rate * n / SR))
    k = np.exp(-np.arange(int(tau * 6 * SR)) / (tau * SR)) * noise(int(tau * 6 * SR), seed + 1)
    return band(np.real(np.fft.ifft(np.fft.fft(x) * np.fft.fft(k, n))), lo, hi)          # Kreisfaltung: läuft nahtlos


def tones(t, f0, amps, wob=0.0, wf=1.0):
    ph = 2 * np.pi * f0 * t + wob * np.sin(2 * np.pi * wf * t)
    return sum(a * np.sin((i + 1) * ph + i * i) for i, a in enumerate(amps))


def write(name, x, peak_db):
    x = x - x.mean()
    if name not in LOOPS:
        n = int(.015 * SR)
        x[-n:] *= np.linspace(1, 0, n) ** 2
    x = x * 10 ** (peak_db / 20) / np.max(np.abs(x))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


# ---------------------------------------------------------------------------------------------------- Müll und Lieferung

def hydraulik():
    t = T(2.0)
    return tones(t, 98, [1, .6, .5, .3, .25, .15], .4, 1.5) + .35 * band(noise(len(t), 1), 600, 2600) + .5 * tones(t, 612, [.4, .2], .8, 3)


def luftbremse():
    t = T(.9)
    return band(noise(len(t), 2), 1500, 9000) * env(t, [(0, 0), (.02, 1), (.18, .5), (.5, .1), (.9, 0)]) + thump(t, 0, 60, .05, 1.5)


def tonne_griff():
    t = T(.35)
    return band(noise(len(t), 3), 300, 2400) * np.exp(-t / .05) + thump(t, .02, 130, .05, 1.2) + thump(t, .16, 105, .05, .8)


def tonne_rollt():
    t = T(2.0)
    return bumps(len(t), 26, 4, .03, 90, 900) * 1.6 + .5 * band(noise(len(t), 5), 80, 500) + .12 * bumps(len(t), 40, 6, .008, 900, 4000)


def tonne_haken():
    t = T(.6)
    return ring(t, .0, [310, 742, 1290, 2210], [.12, .09, .05, .03], [1, .7, .5, .3]) + thump(t, 0, 90, .07, 1.4) + .6 * ring(t, .13, [350, 810, 1480], [.08, .06, .03], [1, .6, .4])


def schuettung():
    """Passt zu LIFT_TIME 6,2 s: hoch bis 36 %, Rütteln 40 bis 60 %, unten bei 100 %."""
    t = T(6.4)
    k = t / 6.2
    up = env(k, [(0, 0), (.03, 1), (.34, 1), (.38, .15), (.6, .15), (.64, .8), (.96, .8), (1.0, 0), (1.04, 0)])
    pitch = env(k, [(0, .8), (.1, 1), (.36, 1.12), (.62, .9), (1, .78), (1.04, .78)])
    ph = 2 * np.pi * np.cumsum(92 * pitch) / SR
    x = sum(a * np.sin((i + 1) * ph + i) for i, a in enumerate([1, .7, .5, .4, .25])) * up * .5 + band(noise(len(t), 7), 500, 2400) * up * .25
    for i in range(10):
        at = (.41 + i * .0185) * 6.2
        x += thump(t, at, 78, .05, 1.5) + ring(t, at, [265, 590, 1180], [.05, .04, .02], [.9, .6, .4])
    return x + thump(t, 6.1, 60, .09, 1.6)


def muell_faellt():
    t = T(1.5)
    x = band(noise(len(t), 8), 120, 1800) * env(t, [(0, 0), (.08, 1), (.35, .6), (.9, .1), (1.5, 0)])
    r = np.random.default_rng(9)
    for i in range(14):
        at = r.uniform(.03, .8)
        x += thump(t, at, r.uniform(70, 150), .05, r.uniform(.5, 1.6)) + ring(t, at, [r.uniform(1800, 4200)], [.03], [r.uniform(0, .5)])
    return x


def tonne_steht():
    t = T(.4)
    return thump(t, 0, 95, .06, 1.6) + band(noise(len(t), 10), 200, 1500) * np.exp(-t / .04) + thump(t, .09, 120, .04, .7)


def knopf():
    t = T(.12)
    return ring(t, 0, [1900, 3100], [.008, .006], [1, .6]) + ring(t, .06, [1500, 2600], [.008, .005], [.6, .4])


def paket():
    t = T(.35)
    return band(noise(len(t), 11), 150, 1100) * np.exp(-t / .045) + thump(t, .0, 85, .06, 1.1) + .3 * band(noise(len(t), 12), 1200, 5000) * env(t, [(0, 0), (.05, 1), (.2, .2), (.35, 0)])


def scanner():
    t = T(.22)
    return np.sin(2 * np.pi * 2640 * t) * env(t, [(0, 0), (.004, 1), (.1, 1), (.12, 0), (.22, 0)])


def container_rollt():
    t = T(2.0)
    return bumps(len(t), 60, 13, .012, 500, 5000) + .6 * bumps(len(t), 24, 14, .05, 150, 900) + .25 * tones(t, 1240, [1, .4], .7, 4) * (.5 + .5 * np.sin(2 * np.pi * 3 * t))


def kehren():
    t = T(2.0)
    return band(noise(len(t), 15), 900, 7000) * (1 + .5 * np.sin(2 * np.pi * 7 * t)) + .8 * tones(t, 142, [1, .7, .5, .3], .5, 2) + .5 * band(noise(len(t), 16), 100, 600)


# ---------------------------------------------------------------------------------------------------- Baustelle, Amt

def bagger():
    t = T(2.0)
    fire = np.maximum(0, np.sin(2 * np.pi * 23 * t)) ** 5
    return tones(t, 46, [1, .8, .5, .4, .2], .1, 1) + fire * band(noise(len(t), 17), 80, 900) * 1.4


def schaufel():
    t = T(1.1)
    return band(noise(len(t), 18), 400, 3500) * env(t, [(0, 0), (.1, .9), (.45, .7), (.8, .15), (1.1, 0)]) * (1 + .6 * band(noise(len(t), 19), 5, 40) * 12) + thump(t, .05, 65, .08, .8)


def drucker():
    t = T(.9)
    return (np.sign(np.sin(2 * np.pi * 95 * t)) * .5 + band(noise(len(t), 20), 1200, 5000)) * (np.floor(t * 14) % 2 * .5 + .5) * env(t, [(0, 0), (.02, 1), (.8, 1), (.9, 0)])


# ---------------------------------------------------------------------------------------------------- Autos und Bahn

def anlasser():
    t = T(2.6)
    x = np.zeros_like(t)
    for at, ln in ((0, .8), (1.15, 1.1)):
        k = (t > at) & (t < at + ln)
        x += k * (np.sin(2 * np.pi * (145 + 20 * np.sin(2 * np.pi * 8 * t)) * t) + .7 * band(noise(len(t), 21), 300, 2500)) * (.55 + .45 * np.sin(2 * np.pi * 8.2 * t))
    return x


def fehlzuendung():
    t = T(.7)
    return band(noise(len(t), 22), 60, 1500) * np.exp(-t / .05) * 2 + thump(t, 0, 55, .1, 2.2)


def beat(t, bpm, notes, seed, lp):
    s = 60 / bpm
    x = np.zeros_like(t)
    for i in range(int(round(t[-1] / s))):
        x += thump(t, i * s, 48, .13, 1.5)
        f = notes[i % len(notes)]
        for h in (0, .5):
            tt = np.clip(t - (i + h) * s, 0, None)
            x += (t >= (i + h) * s) * .8 * np.sin(2 * np.pi * f * tt) * np.exp(-tt / .16) * (1 - np.exp(-tt / .006))
    return band(x + .15 * noise(len(t), seed), 30, lp, 6)


def bass_auto():
    return beat(T(8 * 60 / 92), 92, [55, 55, 65.4, 49], 23, 170)


def bass_kneipe():
    t = T(8 * 60 / 118)
    x = beat(t, 118, [49, 61.7, 73.4, 61.7], 24, 330)
    for i, ch in enumerate(([196, 247, 294], [220, 262, 330], [196, 247, 294], [147, 185, 220])):
        k = (t >= i * 2 * 60 / 118) & (t < (i * 2 + 1.8) * 60 / 118)
        x += k * .16 * sum(np.sin(2 * np.pi * f * t) for f in ch)
    return x


def summen_gleis():
    t = T(2.0)
    return tones(t, 61, [1, .5, .3], .6, .5) + .5 * tones(t, 1870, [.3, .1], 1.2, 1.5) + .25 * band(noise(len(t), 25), 1500, 4200)


def funken():
    t = T(.5)
    r = np.random.default_rng(26)
    x = np.zeros_like(t)
    for i in range(16):
        x += (t >= (a := r.uniform(0, .32))) * np.exp(-np.clip(t - a, 0, None) / .006) * r.uniform(.4, 1) * noise(len(t), 27 + i)
    return band(x, 1200, 12000)


# ---------------------------------------------------------------------------------------------------- Himmel und Stadt

def flugzeug():
    t = T(6.0)
    return band(noise(len(t), 45), 50, 420) + .3 * band(noise(len(t), 46), 400, 1100)


def hubschrauber():
    t = T(2.0)
    blade = np.maximum(0, np.sin(2 * np.pi * 11 * t)) ** 8
    return blade * (band(noise(len(t), 47), 40, 500) * 2 + np.sin(2 * np.pi * 44 * t)) + .25 * band(noise(len(t), 48), 100, 700)


def schiffshorn():
    t = T(4.2)
    e = env(t, [(0, 0), (.25, .8), (.5, 1), (3.2, 1), (4.2, 0)])
    return band((tones(t, 98, [1, .7, .5, .35, .2, .12], .15, 4) + .7 * tones(t, 123.5, [1, .6, .4, .2], .15, 4)) * e, 60, 900)


def sirene_fern():
    t = T(3.0)
    f = np.where((t / .75).astype(int) % 2 == 0, 440.0, 586.667)
    return band(sum(a * np.sin(2 * np.pi * np.cumsum(f * (i + 1)) / SR) for i, a in enumerate([1, .5, .3])), 200, 1100)


def hupe_fern():
    t = T(.7)
    return band(tones(t, 392, [1, .6, .4]) + tones(t, 494, [1, .6, .4]), 200, 900) * env(t, [(0, 0), (.03, 1), (.4, 1), (.7, 0)])


def moewe():
    t = T(1.5)
    x = np.zeros_like(t)
    for at in (0, .42, .78):
        tt = np.clip(t - at, 0, .32)
        x += ((t >= at) & (t < at + .32)) * np.sin(2 * np.pi * (1700 * tt - 1400 * tt ** 2 + 700 * tt ** 1.5)) * np.sin(np.pi * tt / .32) ** .7
    return x + .4 * np.roll(x, 800)


def jubel():
    t = T(3.2)
    x = band(noise(len(t), 49), 350, 2600)
    for i in range(9):
        f = 210 + 37 * i
        x += .5 * tones(t, f, [1, .8, .6, .3], 1.5, 3 + i * .3)
    return band(x, 250, 2200) * env(t, [(0, 0), (.25, 1), (1.4, .8), (3.2, 0)])


def pfuetze():
    t = T(.4)
    return band(noise(len(t), 50), 700, 6000) * np.exp(-t / .07) + .5 * np.sin(2 * np.pi * (600 + 900 * t / .4) * t) * np.exp(-((t - .12) / .03) ** 2)


def klavier():
    """Jemand übt „Für Elise“ (gemeinfrei) hinter dem Fenster, verspielt sich, setzt neu an und kommt wieder nur bis zur selben Stelle."""
    e5, ds5, b4, d5, c5, a4, c4, e4, gs4 = 659.3, 622.3, 493.9, 587.3, 523.3, 440.0, 261.6, 329.6, 415.3
    lauf = [(e5, 1), (ds5, 1), (e5, 1), (ds5, 1), (e5, 1), (b4, 1), (d5, 1), (c5, 1), (a4, 3), (c4, 1), (e4, 1), (a4, 1), (b4, 3)]
    noten = lauf + [(e4, 1), (gs4, 1), (b4, 1), (466.2, 2), (0, 5)] + lauf[:8] + [(a4, 3), (c4, 1), (e4, 1), (a4, 1), (b4, 3), (e4, 1), (gs4, 1), (466.2, 1), (466.2, 1), (b4, 4), (0, 3)]
    rng = np.random.default_rng(61)
    at, plan = 0.1, []
    for f, n in noten:
        if f:
            plan.append((at, f, rng.uniform(.7, 1)))
        at += n * .235 * rng.uniform(.94, 1.1)
    t = T(at + 1.5)
    x = np.zeros_like(t)
    for s, f, a in plan:
        i = int(s * SR)
        tt = t[:min(len(t) - i, int(1.6 * SR))]
        x[i:i + len(tt)] += a * sum(np.sin(2 * np.pi * f * k * (1 + .0004 * k * k) * tt) * np.exp(-tt * (2.0 + 1.1 * k)) / k ** 1.3 for k in range(1, 7)) * (1 - np.exp(-tt / .003))
    return x + .25 * np.roll(x, int(.045 * SR))


PEAK = {"knopf": -14, "scanner": -14, "funken": -8, "flugzeug": -8, "drucker": -14}


def main():
    os.makedirs(OUT, exist_ok=True)
    skip = {"T", "noise", "band", "ring", "thump", "env", "bumps", "tones", "write", "beat", "main"}
    for n, f in list(globals().items()):
        if callable(f) and n not in skip and getattr(f, "__module__", "") == "__main__" and (len(sys.argv) < 2 or n in sys.argv[1:]):
            x = f()
            write(n, x, PEAK.get(n, -5))
            print("%-16s %.2f s" % (n, len(x) / SR))


main()
