#!/usr/bin/env python3
"""Klänge der losen Dinge (Auftrag 69, System `loses`) als WAV nach assets/audio/loses/. Alles synthetisiert, feste Samen.

  python3 godot/tools/build_loses_audio.py        danach einmal `godot --headless --path godot --import`

Namen und Anzahl = `LosesBalance.SOUNDS`. Aufschläge bestehen aus drei Lagen: Schlag (kurzes Rauschen), Körper (gedämpfte Eigentöne des Dings)
und Danach (Scheppern, Splitter, Tropfen). `roll_*` sind Schleifen ohne Naht.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "loses")


def T(sec):
    return np.arange(int(sec * SR)) / SR


def band(x, lo, hi):
    f = np.fft.rfft(x)
    q = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f / (1 + (lo / np.maximum(q, 1)) ** 4) / (1 + (q / hi) ** 4), len(x))


def env(t, at, attack, tau):
    d = np.clip(t - at, 0, None)
    return (t >= at) * (1 - np.exp(-d / attack)) * np.exp(-d / tau)


def ring(t, at, freqs, taus, amps, r):
    return sum(a * np.sin(2 * np.pi * f * np.clip(t - at, 0, None) + r.uniform(0, 6)) * env(t, at, .0005, tau) for f, tau, a in zip(freqs, taus, amps))


def noise(t, r, lo, hi):
    x = band(r.standard_normal(len(t)), lo, hi)
    return x / np.max(np.abs(x))


def crackle(t, r, count, lo, hi, tau, start, end, shape=1.0):
    """Viele kleine Knackse: Papier, Folie, Splitter, Laub."""
    x = np.zeros_like(t)
    src = noise(t, r, lo, hi)
    for _ in range(count):
        at = start + (end - start) * r.random() ** shape
        x += src * np.roll(np.ones_like(t), 0) * env(t, at, .0004, tau * r.uniform(.4, 1.8)) * r.uniform(.15, 1.0)
    return x


def write(name, x, peak_db, loop=False):
    x = x - x.mean()
    if not loop:
        n = int(.015 * SR)
        x[-n:] *= np.linspace(1, 0, n) ** 2
    x = np.tanh(x / np.max(np.abs(x)) * 1.2)
    x *= 10 ** (peak_db / 20) / np.max(np.abs(x))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def main():
    os.makedirs(OUT, exist_ok=True)

    def each(name, count, fn, db=-6):
        for i in range(count):
            write("%s_%d" % (name, i), fn(np.random.default_rng(abs(hash_(name)) + i), i), db)

    def hash_(s):
        h = 7
        for c in s:
            h = (h * 31 + ord(c)) % 100003
        return h

    # --- Papier, Folie, Laub
    def paper(r, i):
        t = T(.26 + .05 * i)
        return crackle(t, r, 16 + 4 * i, 1800, 9000, .008, .0, .16) + .35 * noise(t, r, 1200, 6000) * env(t, .01, .03, .06)

    def paper_big(r, i):
        t = T(.45 + .08 * i)
        return crackle(t, r, 26, 900, 6500, .012, .0, .32) + .6 * noise(t, r, 500, 3500) * env(t, .02, .05, .1)

    def foil(r, i):
        t = T(.3)
        return crackle(t, r, 34, 3500, 14000, .004, .0, .2, .8) + .2 * ring(t, .01, [5200 + 300 * i, 7400], [.02, .015], [1, .6], r)

    def card(r, i):
        t = T(.3)
        return noise(t, r, 150, 1800) * env(t, 0, .001, .03) + .5 * ring(t, 0, [190 + 20 * i, 330], [.03, .02], [1, .5], r) + .2 * crackle(t, r, 6, 800, 4000, .008, .03, .16)

    def leaf(r, i):
        t = T(.35)
        return crackle(t, r, 30, 2500, 11000, .006, .0, .25) + .25 * noise(t, r, 3000, 9000) * env(t, .02, .04, .07)

    def rip(r, i):
        t = T(.42 + .08 * i)
        ln = t[-1] - .08
        saw = .55 + .45 * np.sin(2 * np.pi * (70 + 60 * t / ln) * t)
        x = noise(t, r, 1100, 8500) * saw * np.clip(t / .03, 0, 1) * np.clip((ln - t) / .05, 0, 1)
        return x + .5 * crackle(t, r, 22, 1500, 8000, .006, .0, ln)

    def crumple(r, i):
        t = T(.6)
        return crackle(t, r, 60, 1000, 7500, .009, .0, .45) + .25 * noise(t, r, 600, 3000) * np.sin(np.pi * np.clip(t / .5, 0, 1)) ** 2

    each("paper", 4, paper)
    each("paper_big", 3, paper_big)
    each("foil", 3, foil)
    each("card", 3, card)
    each("leaf", 4, leaf)
    each("rip", 3, rip)
    each("crumple", 3, crumple)

    # --- Nasses und Weiches
    def drops(t, r, count, start, end):
        x = np.zeros_like(t)
        for _ in range(count):
            at, f = r.uniform(start, end), r.uniform(500, 1500)
            d = np.clip(t - at, 0, None)
            x += (t >= at) * np.sin(2 * np.pi * (f * d + 5200 * d * d)) * np.exp(-d / .014) * r.uniform(.2, 1)
        return x

    def egg(r, i):
        t = T(.4)
        return 1.0 * crackle(t, r, 9, 2200, 9000, .0035, .0, .035) + .8 * noise(t, r, 250, 1800) * env(t, .004, .004, .03) + .25 * drops(t, r, 4, .04, .22)

    def squash(r, i):
        t = T(.45)
        return noise(t, r, 90, 900) * env(t, 0, .002, .05) + .6 * noise(t, r, 700, 3200) * env(t, .008, .01, .045) + .4 * drops(t, r, 6, .04, .26) + .7 * ring(t, 0, [92 + 8 * i], [.05], [1], r)

    def splat(r, i):
        t = T(.6)
        return noise(t, r, 200, 2600) * env(t, 0, .002, .06) + .5 * noise(t, r, 1500, 6000) * env(t, .01, .02, .07) + .45 * drops(t, r, 14, .05, .45)

    def fizz(r, i):
        t = T(1.5)
        return noise(t, r, 3500, 13000) * (1 - np.exp(-t / .015)) * np.exp(-t / .5) + .5 * crackle(t, r, 60, 4000, 12000, .004, .05, 1.2) + .5 * noise(t, r, 500, 2500) * env(t, 0, .002, .03)

    def soft(r, i):
        t = T(.28)
        return noise(t, r, 60, 700) * env(t, 0, .003, .045) + .5 * ring(t, 0, [105 + 12 * i], [.04], [1], r)

    def bag(r, i):
        t = T(.8)
        return noise(t, r, 80, 800) * env(t, 0, .003, .07) + .7 * crackle(t, r, 45, 1500, 8000, .007, .02, .5) + .2 * ring(t, .1, [1700, 2600], [.03, .02], [1, .6], r)

    each("egg", 3, egg)
    each("squash", 3, squash)
    each("splat", 3, splat)
    each("fizz", 2, fizz)
    each("soft", 3, soft)
    each("bag", 2, bag)

    # --- Hartes
    def bounces(t, r, fn, n, gap, fall, shrink):
        x, at, a = np.zeros_like(t), 0.0, 1.0
        for _ in range(n):
            x += a * fn(at)
            at += gap * r.uniform(.85, 1.15)
            gap *= shrink
            a *= fall
        return x

    def can_hit(r, i):
        t = T(.45)
        b = r.uniform(.92, 1.1)
        nz = noise(t, r, 1500, 8000)
        return bounces(t, r, lambda at: ring(t, at, [940 * b, 1710 * b, 2630 * b, 4150 * b], [.03, .026, .018, .01], [1, .8, .6, .3], r) + .7 * nz * env(t, at, .0005, .008), 3, .11, .45, .6)

    def can_full(r, i):
        t = T(.35)
        return ring(t, 0, [240 + 25 * i, 520, 1300], [.035, .022, .012], [1, .6, .35], r) + .7 * noise(t, r, 300, 3000) * env(t, 0, .0008, .014) + .3 * drops(t, r, 3, .03, .12)

    def crush(r, i):
        t = T(.5)
        x = np.zeros_like(t)
        for k in range(9):
            at = .01 + .035 * k * r.uniform(.6, 1.3)
            x += r.uniform(.4, 1) * ring(t, at, [r.uniform(700, 1500), r.uniform(1800, 3600)], [.014, .009], [1, .7], r)
        return x + .8 * crackle(t, r, 26, 1500, 9000, .006, .0, .3)

    def glass_tap(r, i):
        t = T(.5)
        b = 1 + .07 * i
        return bounces(t, r, lambda at: ring(t, at, [1720 * b, 2890 * b, 4530 * b, 6800 * b], [.075, .05, .03, .015], [1, .7, .4, .2], r), 3, .13, .4, .55)

    def ceramic(r, i):
        t = T(.8)
        x = noise(t, r, 300, 6000) * env(t, 0, .0006, .02) + .8 * ring(t, 0, [410 + 30 * i, 910, 1730], [.03, .022, .015], [1, .7, .5], r)
        for _ in range(12):
            at, f = .03 + .4 * r.random() ** 1.6, r.uniform(1300, 4200)
            x += r.uniform(.1, .5) * ring(t, at, [f, f * 1.61], [.018, .011], [1, .6], r)
        return x

    def plastic(r, i):
        t = T(.35)
        b = 1 + .1 * i
        return bounces(t, r, lambda at: ring(t, at, [520 * b, 1080 * b, 1900 * b], [.014, .01, .007], [1, .7, .4], r) + .5 * noise(t, r, 800, 5000) * env(t, at, .0005, .006), 3, .09, .5, .6)

    def ball(r, i):
        t = T(.4)
        d = 150 + 14 * i + 90 * np.exp(-t / .02)
        return np.sin(2 * np.pi * np.cumsum(d) / SR) * env(t, 0, .0012, .07) + .3 * ring(t, 0, [690, 1130], [.03, .02], [1, .5], r) + .35 * noise(t, r, 400, 3500) * env(t, 0, .0006, .008)

    def rubber(r, i):
        t = T(.25)
        return ring(t, 0, [170 + 20 * i, 290], [.03, .02], [1, .5], r) + .5 * noise(t, r, 200, 1800) * env(t, 0, .001, .015)

    def wood(r, i):
        t = T(.35)
        b = 1 + .09 * i
        return bounces(t, r, lambda at: ring(t, at, [330 * b, 780 * b, 1390 * b], [.025, .016, .01], [1, .7, .4], r) + .4 * noise(t, r, 500, 4000) * env(t, at, .0005, .006), 2, .12, .45, .6)

    def stone(r, i):
        t = T(.35)
        b = 1 + .11 * i
        return bounces(t, r, lambda at: ring(t, at, [880 * b, 2150 * b, 3900 * b], [.009, .007, .004], [1, .8, .5], r) + 1.0 * noise(t, r, 600, 7000) * env(t, at, .0004, .008), 3, .1, .42, .6)

    def metal(r, i):
        t = T(.7)
        b = 1 + .08 * i
        return ring(t, 0, [480 * b, 1130 * b, 2010 * b, 3370 * b], [.16, .11, .07, .04], [1, .8, .5, .3], r) + .5 * noise(t, r, 800, 7000) * env(t, 0, .0005, .008)

    def pop(r, i):
        t = T(.3)
        return noise(t, r, 300, 9000) * env(t, 0, .0002, .012) + .9 * ring(t, 0, [230 + 40 * i, 560], [.02, .012], [1, .6], r)

    for name, count, fn in (("can_hit", 4, can_hit), ("can_full", 3, can_full), ("crush", 2, crush), ("glass_tap", 3, glass_tap), ("ceramic", 3, ceramic),
                            ("plastic", 3, plastic), ("ball", 3, ball), ("rubber", 3, rubber), ("wood", 3, wood), ("stone", 3, stone), ("metal", 3, metal), ("pop", 2, pop)):
        each(name, count, fn, -3 if name == "pop" else -6)

    # --- Rollen (Schleife von 1,6 s, Rauschen im Kreis gerechnet, also ohne Naht)
    def roll(name, seed, lo, hi, tones, bump, depth):
        r = np.random.default_rng(seed)
        t = T(1.6)
        x = noise(t, r, lo, hi) * (1 - depth + depth * (.5 + .5 * np.sin(2 * np.pi * bump / 1.6 * t)) ** 2)
        for f, a in tones:
            k = round(f * 1.6) / 1.6
            x += a * np.sin(2 * np.pi * k * t) * band(np.abs(r.standard_normal(len(t))), 1, 30)
        write(name + "_0", x, -8, True)

    roll("roll_can", 11, 700, 5500, [(980, .5), (1760, .3), (2700, .2)], 13, .75)
    roll("roll_glass", 12, 500, 3500, [(1500, .5), (2400, .35)], 10, .6)
    roll("roll_ball", 13, 80, 700, [], 7, .5)
    size = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".wav"))
    print(len([f for f in os.listdir(OUT) if f.endswith(".wav")]), "Klänge,", size // 1024, "KB")


main()
