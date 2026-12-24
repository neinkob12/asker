#!/usr/bin/env python3
"""Klänge des Systems hausleben (Auftrag 69, docs/hausleben.md) nach assets/hausleben/audio/: alles selbst synthetisiert, feste Samen.

  markise_motor, markise_kurbel      Schleifen: Rohrmotor mit Getriebe; Kurbel mit Kegelrad, Knarren des Gestells
  markise_halt                       Gelenkarme rasten, Rohr klappert
  markise_guss                       Regenwasser schwappt vom Tuch aufs Pflaster
  tuch_riss_0..2                     Schuss durchs Tuch
  gitter_motor, gitter_hand          Schleifen: Rollgitter mit Motor; von Hand geschoben (Lamelle für Lamelle)
  gitter_schlag, gitter_halt         schlägt unten auf; ruckt in den Kasten
  fenster_auf, fenster_zu, vorhang   Fenster der Wohnungen; rollladen (Schleife)
  decke_0..2, klopfen                ausgeschlagener Stoff; Faust an der Haustür
  haustuer_auf, haustuer_zu          mit Hall des Treppenhauses
  neon, klimageraet                  Schleifen; neon_zucken_0..1 dazu
  gitter_scheppern_0..2              Stoß, Schuss oder Böe gegen das Blech

Aufruf `python3 godot/tools/build_hausleben_audio.py`, danach `godot --headless --path godot --import`.
"""
import os
import sys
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


def slat(r, g=1.0):
    """Eine Lamelle schlägt an die nächste: dünnes Blech, viele dichte, kurz klingende Töne."""
    return ring(r, [(r.uniform(420, 620), 0.6), (r.uniform(900, 1300), 0.6), (r.uniform(1700, 2600), 0.5), (r.uniform(3000, 4600), 0.35), (r.uniform(5000, 7500), 0.2)], 0.12, 0.022) * g


@job
def gitter_motor():
    r = np.random.default_rng(6920)
    n = SR * 3
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f, g in ((50, 0.5), (100, 0.7), (150, 0.35), (200, 0.3), (440, 0.12), (881, 0.08)):
        x += g * np.sin(2 * np.pi * round(f * 3) / 3 * t + r.uniform(0, 6))
    x = x * 0.55 + band(r, n, 150, 1500, -0.4) * 0.08
    for k in range(3 * 4):                                   # Lamellen laufen über die Umlenkung
        add(x, k / 4 + r.uniform(0, 0.03), slat(r, r.uniform(0.35, 0.8)), True)
        add(x, k / 4 + r.uniform(0.08, 0.16), slat(r, r.uniform(0.1, 0.3)), True)
    return norm(x, 0.55)


@job
def gitter_hand():
    r = np.random.default_rng(6921)
    n = SR * 2
    x = band(r, n, 500, 5000, -0.3) * 0.05
    for k in range(2 * 17):
        add(x, k / 17 + r.uniform(0, 0.02), slat(r, r.uniform(0.4, 1.0)), True)
    return norm(x, 0.65)


@job
def gitter_schlag():
    r = np.random.default_rng(6922)
    x = np.zeros(int(1.3 * SR))
    n = int(0.35 * SR)
    add(x, 0, fade(band(r, n, 60, 500)) * np.exp(-np.arange(n) / (0.05 * SR)) * 1.1)
    for at, g in ((0.0, 1.6), (0.012, 1.0), (0.05, 0.9), (0.09, 0.7), (0.15, 0.6), (0.22, 0.4), (0.31, 0.3), (0.42, 0.2), (0.56, 0.12)):
        add(x, at, slat(r, g))
    return norm(fade(x), 0.85)


@job
def gitter_halt():
    r = np.random.default_rng(6923)
    x = np.zeros(int(0.6 * SR))
    n = int(0.2 * SR)
    add(x, 0, fade(band(r, n, 80, 700)) * np.exp(-np.arange(n) / (0.03 * SR)) * 0.8)
    for at, g in ((0.0, 0.8), (0.04, 0.5), (0.11, 0.25)):
        add(x, at, slat(r, g))
    return norm(fade(x), 0.6)


@job
def gitter_scheppern():
    out = []
    for s in range(3):
        r = np.random.default_rng(6930 + s)
        x = np.zeros(int(1.0 * SR))
        for k in range(16):
            at = abs(r.normal(0, 0.16))
            add(x, min(at, 0.85), slat(r, np.exp(-at / 0.14)))
        out.append(norm(fade(x), 0.75))
    return out


@job
def fegen():
    out = []
    for s in range(3):
        r = np.random.default_rng(6930 + s)
        n = int(0.62 * SR)
        t = np.arange(n) / n
        env = np.sin(np.pi * np.clip(t / 0.92, 0, 1)) ** 1.3
        x = band(r, n, 1400, 9000, -0.35) * env
        for _ in range(70):                                  # einzelne Borsten und Körnchen
            at = r.uniform(0.06, 0.50)
            add(x, at, band(r, int(0.006 * SR), 2500, 12000) * r.uniform(0.1, 0.6))
        out.append(norm(fade(x), 0.5))
    return out


@job
def wischen():
    out = []
    for s in range(3):
        r = np.random.default_rng(6940 + s)
        n = int(0.8 * SR)
        t = np.arange(n) / n
        x = band(r, n, 500, 3800, -0.5) * (0.4 + 0.6 * np.sin(2 * np.pi * t) ** 2) * np.sin(np.pi * t)
        add(x, 0.18 + 0.2 * r.random(), creak(r, 0.16, 520, 760) * 0.22)
        out.append(norm(fade(x, 0.01, 0.1), 0.4))
    return out


@job
def spruehen():
    r = np.random.default_rng(6950)
    x = np.zeros(int(0.9 * SR))
    for k in range(2):
        n = int(0.20 * SR)
        add(x, 0.05 + 0.38 * k, fade(band(r, n, 2500, 14000, -0.1), 0.01, 0.12) * 0.8)
        add(x, 0.03 + 0.38 * k, ring(r, [(1400, 0.5), (2900, 0.3)], 0.04, 0.008) * 0.3)
    return norm(fade(x), 0.45)


@job
def giessen():
    r = np.random.default_rng(6951)
    n = SR * 2
    x = band(r, n, 700, 6500, -0.3) * 0.25
    for _ in range(420):
        f = r.uniform(900, 3200)
        k = np.arange(int(0.03 * SR))
        add(x, r.uniform(0, 1.97), np.sin(2 * np.pi * f * (1 + k / len(k) * 0.35) * k / SR) * np.exp(-k / (0.006 * SR)) * r.uniform(0.1, 0.5), True)
    return norm(x, 0.45)


@job
def auslage_rollen():
    r = np.random.default_rng(6952)
    n = SR * 2
    x = band(r, n, 90, 900, -0.4) * 0.4
    for k in range(14):                                     # Fugen der Platten unter kleinen Rollen
        add(x, k / 7 + r.uniform(0, 0.03), ring(r, [(230, 0.8), (640, 0.6), (1750, 0.4), (3300, 0.25)], 0.12, 0.018) * r.uniform(0.3, 0.7), True)
    for _ in range(50):                                      # Bügel und Kisten klappern mit
        add(x, r.uniform(0, 1.99), ring(r, [(r.uniform(1800, 4200), 0.5), (r.uniform(4500, 7000), 0.3)], 0.05, 0.010) * r.uniform(0.05, 0.25), True)
    return norm(x, 0.5)


@job
def auslage_ab():
    out = []
    for s in range(3):
        r = np.random.default_rng(6960 + s)
        x = np.zeros(int(0.6 * SR))
        for at, g in ((0.0, 1.0), (0.07 + 0.03 * r.random(), 0.6), (0.17, 0.25)):
            add(x, at, ring(r, [(145, 1.0), (330, 0.8), (760, 0.4), (1650, 0.2)], 0.3, 0.035, r.uniform(0.9, 1.1)) * g)
            add(x, at, band(r, int(0.03 * SR), 400, 5000) * g * 0.3)
        out.append(norm(fade(x), 0.6))
    return out


def thud(r, f, dur, g=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    return g * (np.sin(2 * np.pi * f * t * (1 - 0.3 * t / dur)) * np.exp(-t / (dur * 0.22)) + 0.5 * band(r, n, 80, 900) * np.exp(-t / (dur * 0.12)))


def click(r, f, g=1.0):
    return g * ring(r, [(f, 1.0), (f * 1.63, 0.6), (f * 2.7, 0.35)], 0.06, 0.012)


@job
def fenster_auf():
    """Griff dreht, Dichtung löst sich, Flügel schwingt leise knarrend auf."""
    r = np.random.default_rng(6931)
    x = np.zeros(int(1.0 * SR))
    add(x, 0, click(r, 1500, 0.5))
    add(x, int(0.09 * SR), click(r, 980, 0.7))
    add(x, int(0.16 * SR), thud(r, 170, 0.12, 0.5))
    add(x, int(0.26 * SR), creak(r, 0.55, 260, 390) * 0.16)
    return norm(fade(x), 0.55)


@job
def fenster_zu():
    r = np.random.default_rng(6932)
    x = np.zeros(int(0.75 * SR))
    add(x, 0, creak(r, 0.25, 380, 270) * 0.10)
    add(x, int(0.24 * SR), thud(r, 135, 0.22, 1.0))
    add(x, int(0.27 * SR), band(r, int(0.12 * SR), 1800, 5200) * np.exp(-np.arange(int(0.12 * SR)) / (0.02 * SR)) * 0.12)
    add(x, int(0.45 * SR), click(r, 1100, 0.6))
    return norm(fade(x), 0.65)


@job
def rollladen():
    """Schleife: Der Panzer rasselt durch die Schienen, der Gurt schleift."""
    r = np.random.default_rng(6933)
    n = int(1.6 * SR)
    x = np.zeros(n)
    step = n // 16
    for k in range(16):
        add(x, k * step + r.integers(0, 260), thud(r, r.uniform(210, 300), 0.07, r.uniform(0.5, 1.0)), True)
        add(x, k * step + r.integers(300, 900), click(r, r.uniform(700, 1300), 0.25), True)
    hiss = band(r, n, 500, 2600)
    w = np.linspace(0, 1, int(0.1 * SR))
    hiss[: len(w)] = hiss[: len(w)] * w + hiss[-len(w):] * (1 - w)
    return norm(x + 0.10 * hiss, 0.6)


@job
def vorhang():
    r = np.random.default_rng(6934)
    n = int(0.9 * SR)
    t = np.arange(n) / n
    x = band(r, n, 1500, 6500) * np.sin(np.pi * t) ** 0.7 * 0.35
    for k in range(14):
        add(x, int(n * (0.05 + 0.06 * k)), click(r, r.uniform(2400, 3600), 0.10))
    return norm(fade(x), 0.35)


@job
def decke():
    """Schwerer Stoff schlägt aus."""
    out = []
    for k in range(3):
        r = np.random.default_rng(6940 + k)
        n = int(0.34 * SR)
        t = np.arange(n) / SR
        x = band(r, n, 90, 1400) * np.exp(-((t - 0.05) / 0.035) ** 2) + 0.4 * band(r, n, 300, 3500) * np.exp(-t / 0.09)
        out.append(norm(fade(x), 0.6))
    return out


@job
def klopfen():
    r = np.random.default_rng(6950)
    x = np.zeros(int(0.9 * SR))
    for at, g in ((0.0, 0.8), (0.19, 0.9), (0.38, 1.0)):
        add(x, int(at * SR), thud(r, 185, 0.13, g))
        add(x, int(at * SR), click(r, 620, 0.35 * g))
    return norm(fade(x), 0.75)


@job
def haustuer_auf():
    r = np.random.default_rng(6951)
    x = np.zeros(int(1.3 * SR))
    add(x, 0, click(r, 850, 0.9))
    add(x, int(0.05 * SR), thud(r, 120, 0.14, 0.5))
    add(x, int(0.18 * SR), creak(r, 0.95, 150, 230) * 0.28)
    return norm(fade(x), 0.6)


@job
def haustuer_zu():
    """Schwere Tür fällt ins Schloss, das Treppenhaus hallt nach."""
    r = np.random.default_rng(6952)
    n = int(1.5 * SR)
    x = np.zeros(n)
    add(x, 0, thud(r, 78, 0.35, 1.0))
    add(x, int(0.015 * SR), click(r, 720, 0.9))
    add(x, int(0.05 * SR), click(r, 540, 0.5))
    t = np.arange(n) / SR
    x += 0.10 * band(r, n, 120, 900) * np.exp(-t / 0.35)
    return norm(fade(x), 0.75)


@job
def neon():
    """Schleife: 100-Hz-Brummen einer alten Leuchtröhre."""
    r = np.random.default_rng(6953)
    n = SR
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * 100 * k * t + r.uniform(0, 6)) / k ** 0.8 for k in range(1, 14))
    return norm(x, 0.35)


@job
def neon_zucken():
    out = []
    for k in range(2):
        r = np.random.default_rng(6954 + k)
        x = np.zeros(int(0.22 * SR))
        for at in (0.0, 0.05 + 0.03 * k, 0.12):
            add(x, int(at * SR), band(r, int(0.03 * SR), 1500, 9000) * np.exp(-np.arange(int(0.03 * SR)) / (0.006 * SR)))
        out.append(norm(fade(x), 0.4))
    return out


@job
def klimageraet():
    """Schleife: Lüfter und Kompressor."""
    r = np.random.default_rng(6956)
    n = 2 * SR
    t = np.arange(n) / SR
    hiss = band(r, n, 150, 1800)
    w = np.linspace(0, 1, SR // 4)
    hiss[: len(w)] = hiss[: len(w)] * w + hiss[-len(w):] * (1 - w)
    x = 0.5 * np.sin(2 * np.pi * 50 * t) + 0.25 * np.sin(2 * np.pi * 100 * t + 1) + 0.12 * np.sin(2 * np.pi * 149 * t) + 0.7 * hiss * (1 + 0.15 * np.sin(2 * np.pi * 7 * t))
    return norm(x, 0.45)


def write(name, x):
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]                                      # nur diese Klänge
    for name, f in JOBS.items():
        if only and name not in only:
            continue
        x = f()
        if isinstance(x, list):
            for k, y in enumerate(x):
                write(f"{name}_{k}", y)
        else:
            write(name, x)
        print(name, "ok")
