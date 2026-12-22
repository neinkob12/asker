#!/usr/bin/env python3
"""Erzeugt die Klänge des Spielgefühls als WAV (Auftrag 56, Strang `gefuehl`; Ergebnis liegt in assets/audio/feel/).

  python3 godot/tools/build_feel_audio.py            # alles
  python3 godot/tools/build_feel_audio.py chase      # nur Namen, die so beginnen

Alles ist selbst gerechnet (numpy), nichts stammt aus dem Netz, keine Aufnahmen, keine Wörter in den Stimmen. Danach einmal
`godot --headless --path godot --import`. Jeder Klang hat eine feste Zufallsfolge, also bei jedem Lauf dieselben Dateien.

  bed_voices, bed_pub, bed_birds, bed_river, bed_night   Klangbett je Ort (Schleifen, periodisch)
  bell                                                    Kirchenglocke zur vollen Stunde
  chase_0..2                                              Musik bei Fahndung: Schlagzeug, Bass, Fläche (gleich lang, liegen übereinander)
  voice_m_0..3, voice_f_0..3                              jemand sagt etwas (Gemurmel mit Satzmelodie, keine Wörter)
  Rest                                                    kurze Geräusche: Autotür, Handschellen, Herzschlag, Flasche, Feuerzeug …
"""
import os
import sys

import numpy as np

import build_life_audio as life
from build_life_audio import SR, fft_filter, hat, kick, midi, normalize, rng_for, snare

life.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "feel")
BPM = 124.0


def tone(f, n, phase=0.0):
    return np.sin(2 * np.pi * f * np.arange(n) / SR + phase)


def decay(n, tau):
    return np.exp(-np.arange(n) / SR / tau)


def add(x, at, y, loop=False):
    """y ab Probe `at` dazumischen; mit `loop` läuft das Ende vorn weiter."""
    if loop:
        idx = (at + np.arange(len(y))) % len(x)
        np.add.at(x, idx, y)
        return
    e = min(len(x), at + len(y))
    if e > at:
        x[at:e] += y[:e - at]


# ---------------------------------------------------------------------------------------------- Stimmen

VOWELS = [(730, 1090), (530, 1840), (390, 1990), (570, 840), (440, 1020), (300, 870), (640, 1190)]


def syllable(r, f0a, f0b, dur, scale):
    n = int(SR * dur)
    f0 = np.linspace(f0a, f0b, n) * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * np.arange(n) / SR))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    src = sum(np.sin(k * ph) / k for k in range(1, 16))
    a, b = VOWELS[r.integers(len(VOWELS))]
    y = np.zeros(n)
    for f, w, g in [(a * scale, 110, 1.0), (b * scale, 150, 0.55), (2600 * scale, 260, 0.2)]:
        spec = np.fft.rfft(src)
        fr = np.fft.rfftfreq(n, 1.0 / SR)
        y += g * np.fft.irfft(spec / (1.0 + ((fr - f) / w) ** 2), n)
    env = np.minimum(1.0, np.arange(n) / (0.018 * SR)) * np.minimum(1.0, (n - np.arange(n)) / (0.05 * SR))
    y = y * env
    if r.random() < 0.55:                                             # Konsonant davor: kurzes Zischen oder ein Knacken
        c = fft_filter(r.standard_normal(int(SR * 0.05)), lo=1800, hi=6500) * decay(int(SR * 0.05), 0.02)
        y[:len(c)] += c * 0.5 * np.max(np.abs(y))
    return y


def sentence(r, base, scale, count, loud=1.0):
    parts = []
    for i in range(count):
        t = i / max(count - 1, 1)
        f = base * (1.16 - 0.26 * t + 0.10 * r.uniform(-1, 1))
        parts.append(syllable(r, f, f * r.uniform(0.9, 1.08), r.uniform(0.09, 0.19), scale))
        parts.append(np.zeros(int(SR * r.choice([0.01, 0.02, 0.03, 0.09]))))
    return np.concatenate(parts) * loud


def voice(kind, i):
    name = "voice_%s_%d" % (kind, i)
    r = rng_for(name + "satz")
    base, scale = (112, 1.0) if kind == "m" else (198, 1.14)
    x = sentence(r, base * r.uniform(0.92, 1.1), scale, [4, 6, 8, 5][i])
    life.write_wav(name, normalize(np.concatenate([x, np.zeros(400)]), -6))


def crowd(name, seconds, voices, extra):
    r = rng_for(name)
    n = int(SR * seconds)
    x = np.zeros(n)
    for v in range(voices):
        male = r.random() < 0.55
        base, scale = (r.uniform(95, 130), 1.0) if male else (r.uniform(180, 220), 1.13)
        far = r.uniform(0.25, 1.0)
        at = r.integers(0, n)
        for k in range(int(seconds / 2.2)):
            s = sentence(r, base, scale, r.integers(4, 11))
            s = fft_filter(s, hi=900 + 2200 * far) * far
            add(x, int(at), s / (np.max(np.abs(s)) + 1e-9) * far, loop=True)
            at += len(s) + r.integers(int(0.3 * SR), int(1.8 * SR))
    room = np.zeros(n)                                                 # Nachhall aus versetzten Kopien, periodisch
    for d, g in [(0.031, 0.5), (0.057, 0.4), (0.093, 0.3), (0.151, 0.22), (0.23, 0.15)]:
        room += g * np.roll(x, int(d * SR))
    x = fft_filter(0.6 * x + room, lo=160, hi=3000)
    if extra:
        for _ in range(9):                                             # Gläser
            m = int(SR * 0.35)
            f = r.uniform(2300, 4100)
            add(x, int(r.integers(0, n)), 0.22 * np.max(np.abs(x)) * (tone(f, m) + 0.5 * tone(f * 1.51, m)) * decay(m, 0.05), loop=True)
    life.write_wav(name, normalize(x, -9))


# ---------------------------------------------------------------------------------------------- Klangbett

def birds():
    r = rng_for("bed_birds")
    n = SR * 14
    x = fft_filter(r.standard_normal(n), lo=200, hi=900) * 0.012
    for _ in range(26):
        far = r.uniform(0.2, 1.0)
        at = r.integers(0, n)
        f0 = r.uniform(2400, 4600)
        for k in range(r.integers(2, 8)):
            m = int(SR * r.uniform(0.05, 0.13))
            f = f0 * (1 + r.uniform(-0.18, 0.18)) * (1 + r.uniform(-0.25, 0.25) * np.linspace(0, 1, m))
            y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * np.arange(m) / m) ** 1.5
            add(x, int(at), 0.3 * far * y, loop=True)
            at += m + r.integers(300, 2200)
    x += 0.35 * np.roll(x, int(0.12 * SR)) + 0.2 * np.roll(x, int(0.27 * SR))
    life.write_wav("bed_birds", normalize(x, -10))


def river():
    r = rng_for("bed_river")
    n = SR * 12
    t = np.arange(n) / n
    x = fft_filter(r.standard_normal(n), lo=60, hi=500) * (0.7 + 0.3 * np.sin(2 * np.pi * 2 * t))
    for _ in range(60):                                                # Plätschern am Ufer
        m = int(SR * r.uniform(0.15, 0.5))
        y = fft_filter(r.standard_normal(m), lo=500, hi=2600) * np.sin(np.pi * np.arange(m) / m) ** 2
        add(x, int(r.integers(0, n)), y * r.uniform(0.1, 0.4) * np.std(x) * 3, loop=True)
    life.write_wav("bed_river", normalize(x, -10))


def night():
    r = rng_for("bed_night")
    n = SR * 16
    t = np.arange(n) / n
    x = fft_filter(r.standard_normal(n), lo=35, hi=170) * (1 + 0.35 * np.sin(2 * np.pi * 3 * t))
    x /= np.std(x)
    for at, g in [(2.1, 0.5), (2.45, 0.42), (9.7, 0.3)]:               # ein Hund, zwei Straßen weiter
        m = int(SR * 0.16)
        f = np.linspace(520, 330, m)
        y = sum(np.sin(k * 2 * np.pi * np.cumsum(f) / SR) / k for k in range(1, 6)) * np.sin(np.pi * np.arange(m) / m)
        for d, h in [(0, 1.0), (0.09, 0.5), (0.21, 0.3), (0.38, 0.16)]:
            add(x, int((at + d) * SR), fft_filter(y, lo=200, hi=1300) * g * h * 2.4, loop=True)
    m = SR * 5                                                         # ein Auto fährt weit weg vorbei
    y = fft_filter(r.standard_normal(m), lo=120, hi=600)
    add(x, SR * 5, y / np.std(y) * 0.8 * np.sin(np.pi * np.arange(m) / m) ** 3, loop=True)
    life.write_wav("bed_night", normalize(x, -10))


def bell():
    n = int(SR * 5.5)
    x = np.zeros(n)
    f = 233.0
    for ratio, g, tau in [(0.5, 0.7, 2.6), (1.0, 1.0, 1.7), (1.19, 0.6, 1.3), (1.5, 0.35, 0.9), (2.0, 0.6, 0.8), (2.52, 0.25, 0.5), (3.01, 0.2, 0.35), (4.1, 0.14, 0.2)]:
        x += g * tone(f * ratio, n, ratio) * decay(n, tau) * (1 + 0.12 * tone(1.3 * ratio, n))
    x = x + 0.4 * np.roll(x, int(0.19 * SR)) * (np.arange(n) > 0.19 * SR)
    life.write_wav("bell", normalize(fft_filter(x, hi=2400) * np.minimum(1, (n - np.arange(n)) / (0.6 * SR)), -6))


# ---------------------------------------------------------------------------------------------- Musik bei Fahndung

def chase():
    beat = 60.0 / BPM
    n = int(SR * beat * 32)                                            # acht Takte
    q = lambda b: int(b * beat * SR)
    r = rng_for("chase")
    drums = np.zeros(n)
    for b in range(32):
        add(drums, q(b), kick(int(SR * 0.3)) * 1.0, loop=True)
        if b % 2 == 1:
            add(drums, q(b), snare(int(SR * 0.2), r) * 0.55, loop=True)
        for s in range(4):
            add(drums, q(b + s * 0.25), hat(int(SR * 0.05), r) * (0.32 if s == 2 else 0.14), loop=True)
    for b in [7.75, 15.5, 15.75, 23.75, 30.5, 31.0, 31.25, 31.5, 31.75]:
        add(drums, q(b), snare(int(SR * 0.12), r) * 0.4, loop=True)
    life.write_wav("chase_0", normalize(drums, -5))
    bass = np.zeros(n)
    roots = [38, 38, 41, 36, 38, 38, 34, 33]                           # d d f c d d b a
    for bar in range(8):
        for s in range(16):
            if s % 4 == 0 and s != 0 or (bar * 5 + s) % 11 == 3:
                continue
            m = int(SR * beat * 0.23)
            f = midi(roots[bar] + (12 if s in (6, 14) else 0))
            y = sum(np.sin(2 * np.pi * f * k * np.arange(m) / SR) / k for k in range(1, 12))
            y = fft_filter(np.concatenate([y, np.zeros(200)]), hi=420 + 500 * (s % 8 == 2))[:m]
            add(bass, q(bar * 4 + s * 0.25), y * np.minimum(1, np.arange(m) / 60) * np.minimum(1, (m - np.arange(m)) / 300), loop=True)
    life.write_wav("chase_1", normalize(bass, -7))
    pad = np.zeros(n)
    chords = [[62, 65, 69], [62, 65, 69], [60, 65, 69], [60, 64, 67], [62, 65, 69], [62, 65, 70], [58, 62, 65], [57, 61, 64]]
    for bar in range(8):
        m = q(4) + int(0.4 * SR)
        env = np.minimum(1, np.arange(m) / (0.3 * SR)) * np.minimum(1, (m - np.arange(m)) / (0.4 * SR))
        for note in chords[bar]:
            for det in (-0.06, 0.07):
                f = midi(note + det)
                add(pad, q(bar * 4), sum(tone(f * k, m) / k for k in range(1, 7)) * env * 0.3, loop=True)
        for s in range(8):                                             # kurze, helle Stiche auf den Achteln
            m2 = int(SR * 0.16)
            f = midi(chords[bar][s % 3] + 12)
            add(pad, q(bar * 4 + s * 0.5 + 0.25), sum(tone(f * k, m2) / k for k in (1, 2, 3, 4)) * decay(m2, 0.05) * 0.8, loop=True)
    life.write_wav("chase_2", normalize(fft_filter(pad, hi=2800), -8))


# ---------------------------------------------------------------------------------------------- Kurze Geräusche

def noise(name, dur, lo, hi, tau, at=0.0):
    r = rng_for(name)
    n = int(SR * dur)
    y = fft_filter(r.standard_normal(n), lo=lo, hi=hi) * decay(n, tau)
    y = y / (np.max(np.abs(y)) + 1e-9)
    return np.concatenate([np.zeros(int(at * SR)), y])


def mix(*parts):
    n = max(len(p) for p in parts)
    x = np.zeros(n)
    for p in parts:
        x[:len(p)] += p
    return x


def ping(f, dur, tau, at=0.0, g=1.0):
    n = int(SR * dur)
    return np.concatenate([np.zeros(int(at * SR)), g * (tone(f, n) + 0.4 * tone(f * 2.76, n)) * decay(n, tau)])


def shorts():
    w = lambda name, x, db=-6: life.write_wav(name, normalize(np.concatenate([x, np.zeros(200)]), db))
    w("car_door_open", mix(0.5 * noise("cdo1", 0.05, 900, 5000, 0.008), 0.35 * noise("cdo2", 0.3, 300, 1600, 0.07, 0.05)), -9)
    w("car_door_shut", mix(noise("cds1", 0.3, 40, 260, 0.05), 0.5 * noise("cds2", 0.12, 500, 2600, 0.02), 0.2 * noise("cds3", 0.05, 2000, 6000, 0.01, 0.09)), -5)
    w("handcuffs", mix(*[0.6 * noise("hc%d" % i, 0.03, 2500, 8000, 0.006, 0.045 * i) for i in range(7)], ping(3100, 0.2, 0.05, 0.36), noise("hcx", 0.05, 1200, 6000, 0.01, 0.36)))
    beat = lambda at, g: np.concatenate([np.zeros(int(at * SR)), g * tone(52, int(SR * 0.22)) * np.sin(np.pi * np.arange(int(SR * 0.22)) / int(SR * 0.22)) ** 0.7 * decay(int(SR * 0.22), 0.08)])
    w("heartbeat", np.concatenate([mix(beat(0.0, 1.0), beat(0.24, 0.7)), np.zeros(int(0.55 * SR))]), -4)
    w("bottle_open", mix(noise("bo1", 0.03, 1500, 7000, 0.006), 0.5 * noise("bo2", 0.5, 2500, 8000, 0.12, 0.02), ping(2100, 0.15, 0.03, 0.0, 0.4)))
    gulp = []
    for i in range(3):
        n = int(SR * 0.13)
        gulp.append(np.concatenate([np.zeros(int(0.42 * i * SR)), np.sin(2 * np.pi * np.cumsum(np.linspace(190, 330, n)) / SR) * np.sin(np.pi * np.arange(n) / n) ** 2]))
    w("gulp", mix(*gulp), -9)
    w("lighter", mix(0.8 * noise("li1", 0.07, 2500, 8000, 0.02), 0.8 * noise("li2", 0.07, 2500, 8000, 0.02, 0.24), 0.35 * noise("li3", 0.7, 400, 2500, 0.3, 0.3)), -9)
    w("vending", mix(ping(1900, 0.1, 0.02), 0.5 * noise("ve1", 0.9, 90, 500, 0.6, 0.1), noise("ve2", 0.25, 80, 900, 0.05, 0.95), 0.4 * noise("ve3", 0.1, 800, 4000, 0.02, 1.0)))
    n = int(SR * 0.7)
    buzz = np.sign(tone(98, n)) * 0.6 + np.sign(tone(196, n)) * 0.2
    w("buzzer", fft_filter(buzz, lo=120, hi=2400) * np.minimum(1, (n - np.arange(n)) / 500), -8)
    w("doorbell", mix(ping(784, 0.9, 0.3), ping(622, 1.2, 0.4, 0.42)), -10)
    w("bin_lid", mix(noise("bl1", 0.18, 100, 900, 0.05), 0.4 * noise("bl2", 0.3, 300, 2400, 0.06, 0.12)), -7)
    w("phone_photo", mix(noise("pp1", 0.02, 2000, 9000, 0.004), noise("pp2", 0.03, 1500, 7000, 0.006, 0.07)), -8)
    w("pump", np.concatenate([fft_filter(rng_for("pu%d" % i).standard_normal(int(SR * 0.3)), lo=500, hi=3800) * np.sin(np.pi * np.arange(int(SR * 0.3)) / int(SR * 0.3)) for i in range(4)]), -10)
    w("spray_water", fft_filter(rng_for("sw").standard_normal(int(SR * 1.2)), lo=700, hi=5000) * np.sin(np.pi * np.arange(int(SR * 1.2)) / int(SR * 1.2)) ** 0.5, -12)
    jl = [(76, 0.0), (79, 0.14), (83, 0.28), (88, 0.42)]
    w("radio_jingle", mix(*[ping(midi(m), 0.9, 0.22, a) for m, a in jl], 0.3 * noise("rj", 0.5, 3000, 8000, 0.1, 0.42)), -9)
    w("horn_taxi", fft_filter(np.concatenate([np.sign(tone(415, int(SR * 0.16))) + np.sign(tone(523, int(SR * 0.16))), np.zeros(int(SR * 0.07)), np.sign(tone(415, int(SR * 0.22))) + np.sign(tone(523, int(SR * 0.22)))]), lo=200, hi=2600), -9)


JOBS = {
    "bed_voices": lambda: crowd("bed_voices", 14, 7, False), "bed_pub": lambda: crowd("bed_pub", 14, 12, True), "bed_birds": birds, "bed_river": river,
    "bed_night": night, "bell": bell, "chase": chase, "shorts": shorts,
    "voice": lambda: [voice(k, i) for k in "mf" for i in range(4)],
}

if __name__ == "__main__":
    want = sys.argv[1:]
    for job, fn in JOBS.items():
        if not want or any(job.startswith(x) for x in want):
            fn()
