#!/usr/bin/env python3
"""Bilder und Klänge für „Gegenfahren“ (Auftrag 69, docs/anprall.md): Spuren an Wänden, Lackabrieb, Rinde, Alarm, Laub, Mauerwerk.

  python3 godot/tools/build_anprall.py [--nur=bilder|klaenge]     danach einmal `godot --headless --path godot --import`

Alles selbst gerechnet (numpy, Pillow), feste Samen. Bilder nach assets/anprall/ (Farbe mit Deckkraft, dazu Normale), Klänge nach assets/audio/anprall/.
"""
import os
import sys

import numpy as np
from PIL import Image

import build_wreck_audio as wreck
from build_impact_audio import env, fade_out, highpass, lowpass, normalize, rng_for, thump, tvec, write_wav

HERE = os.path.dirname(os.path.abspath(__file__))
PIC = os.path.join(HERE, "..", "assets", "anprall")
SND = os.path.join(HERE, "..", "assets", "audio", "anprall")
N = 512
SR = wreck.base.SR


# ---------------------------------------------------------------------------------------------------------------- Bilder

def cloud(seed, base, octaves=5, sx=1.0, sy=1.0):
    """Kachelbares Rauschen 0..1 aus wenigen Fourier-Bändern."""
    r = np.random.default_rng(seed)
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")
    f = np.hypot(fx * sx, fy * sy)
    spec = np.zeros_like(f)
    for o in range(octaves):
        c = base * 2 ** o
        spec += np.exp(-((f - c) / (c * 0.45)) ** 2) * 0.55 ** o / c
    x = np.real(np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * spec))
    return (x - x.min()) / (x.max() - x.min())


V, U = np.meshgrid(np.linspace(-1, 1, N), np.linspace(-1, 1, N), indexing="ij")


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def normal(h, strength):
    gy, gx = np.gradient(h * strength)
    n = np.dstack([-gx, gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(name, rgb, alpha, h=None, strength=60.0):
    rgb = np.clip(rgb, 0, 1)
    edge = np.minimum(1 - np.abs(U), 1 - np.abs(V))
    alpha = np.clip(alpha, 0, 1) * step(0.0, 0.06, edge)          # am Bildrand nie abgeschnitten
    Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8), "RGBA").save(os.path.join(PIC, name + ".png"), optimize=True)
    if h is not None:
        Image.fromarray(normal(h, strength), "RGB").save(os.path.join(PIC, name + "_n.png"), optimize=True)


def tint(c, k):
    return np.array(c)[None, None, :] * k[..., None]


def bricks(seed):
    """Ziegel im Läuferverband: Farbe, Höhe. Bildbreite = 1,2 m."""
    r = np.random.default_rng(seed)
    rows, cols = 15, 5
    y = (V + 1) / 2 * rows
    row = np.floor(y).astype(int)
    x = (U + 1) / 2 * cols + (row % 2) * 0.5
    col = np.floor(x).astype(int)
    fx, fy = x - col, y - row
    joint = np.minimum(np.minimum(fx, 1 - fx) * 24 / 7.1, np.minimum(fy, 1 - fy))
    solid = step(0.05, 0.16, joint + (cloud(seed + 1, 30) - 0.5) * 0.08)
    shade = r.uniform(0.72, 1.15, (rows + 1, cols + 2))[np.clip(row, 0, rows), np.clip(col, 0, cols + 1)]
    warm = r.uniform(0, 1, (rows + 1, cols + 2))[np.clip(row, 0, rows), np.clip(col, 0, cols + 1)]
    grain = 0.8 + 0.4 * cloud(seed + 2, 40)
    stone = tint([0.46, 0.20, 0.13], shade * grain) * (1 - warm[..., None] * 0.35) + tint([0.40, 0.24, 0.15], shade * grain) * (warm[..., None] * 0.35)
    mortar = tint([0.52, 0.49, 0.44], 0.75 + 0.4 * cloud(seed + 3, 50))
    return stone * solid[..., None] + mortar * (1 - solid[..., None]), solid * 0.35


def crater(seed, size, rough):
    """Unregelmäßiger Fleck: > 0 innen. Kanten eckig wie abgeplatzter Putz."""
    a = np.arctan2(V, U)
    r = np.random.default_rng(seed)
    d = np.hypot(U, V)
    lim = size + sum(rough / k * np.sin(k * a + r.uniform(0, 6.28)) for k in (2, 3, 5, 7, 11))
    return lim - d + (cloud(seed + 5, 7) - 0.5) * rough * 1.6 + (cloud(seed + 6, 26) - 0.5) * rough * 0.5


def pictures():
    # Putz abgeplatzt: heller Rand, grauer Unterputz, Haarrisse nach außen
    for i, (size, rough) in enumerate([(0.36, 0.16), (0.44, 0.20)]):
        s = 100 * i + 11
        c = crater(s, size, rough)
        inner = step(0.0, 0.025, c)
        rim = step(-0.05, 0.0, c) * (1 - inner)
        g = cloud(s + 1, 22)
        base = tint([0.47, 0.445, 0.40], 0.72 + 0.5 * g)
        deep = step(0.16, 0.34, c + (cloud(s + 2, 9) - 0.5) * 0.3)
        br, bh = bricks(s + 3)
        inside = base * (1 - deep[..., None]) + br * 0.85 * deep[..., None]
        shadow = 0.55 + 0.45 * step(0.0, 0.07, c)
        crack = np.zeros((N, N))
        r = np.random.default_rng(s + 9)
        a = np.arctan2(V, U)
        d = np.hypot(U, V)
        for _ in range(7):
            a0 = r.uniform(-3.14, 3.14)
            wob = a0 + 0.35 * (cloud(int(r.integers(1e6)), 5) - 0.5)
            far = r.uniform(0.65, 0.95)
            off = np.abs(np.angle(np.exp(1j * (a - wob)))) * d
            crack = np.maximum(crack, (1 - step(0.002, 0.007, off)) * (d < far) * (d > size * 0.6))
        rgb = inside * (shadow * inner)[..., None] + tint([0.86, 0.84, 0.79], np.ones((N, N))) * (rim[..., None]) + tint([0.10, 0.09, 0.08], np.ones((N, N))) * (1 - np.maximum(inner, rim))[..., None]
        alpha = np.maximum(np.maximum(inner, rim * 0.8), crack * 0.75 * (1 - inner))
        h = -inner * 0.6 - deep * 0.5 + inner * g * 0.25 + bh * deep - crack * 0.25
        save("putz%d" % i, rgb, alpha, h, 26)
    # Loch in der Wand: Ziegel liegen frei, in der Mitte fehlen ein paar
    c = crater(777, 0.66, 0.18)
    inner = step(0.0, 0.02, c)
    rim = step(-0.05, 0.0, c) * (1 - inner)
    br, bh = bricks(780)
    rows, cols = 15, 5
    r = np.random.default_rng(5)
    row = np.floor((V + 1) / 2 * rows).astype(int)
    col = np.floor((U + 1) / 2 * cols + (row % 2) * 0.5).astype(int)
    gone = np.zeros((rows + 1, cols + 2), bool)
    for y in range(rows + 1):
        for x in range(cols + 2):
            d = np.hypot((x + 0.5 - (y % 2) * 0.5) / cols * 2 - 1, (y + 0.5) / rows * 2 - 1)
            gone[y, x] = d < 0.30 + r.uniform(-0.12, 0.12)
    hole = gone[np.clip(row, 0, rows), np.clip(col, 0, cols + 1)].astype(float) * inner
    dark = tint([0.075, 0.062, 0.055], 0.6 + 0.8 * cloud(790, 12))
    rgb = (br * (1 - hole[..., None]) + dark * hole[..., None]) * (0.6 + 0.4 * step(0.0, 0.08, c))[..., None] * inner[..., None] + tint([0.84, 0.82, 0.77], np.ones((N, N))) * (1 - inner)[..., None]
    save("ziegel", rgb, np.maximum(inner, rim * 0.85), -inner * 0.5 + bh * inner - hole * 1.6, 26)
    # Kratzer längs (Bildbreite = Fahrtrichtung) und Lackabrieb zum Einfärben
    line = cloud(31, 60, 3, 18.0, 1.0)
    fade = step(1.0, 0.55, np.abs(U)) * step(0.85, 0.35, np.abs(V) + (cloud(33, 4) - 0.5) * 0.5)
    cut = step(0.60, 0.72, line) * fade
    save("kratzer", tint([0.30, 0.285, 0.27], 0.7 + 0.6 * cloud(34, 50)), cut * 0.9, -cut, 9)
    smear = step(0.42, 0.68, cloud(41, 26, 4, 16.0, 1.0)) * fade * (0.55 + 0.45 * cloud(42, 40))
    save("lack", np.ones((N, N, 3)), smear)
    # Rinde ab: helles Holz mit Fasern (Bildhöhe = Stamm)
    c = 0.55 - np.hypot(U * 1.5, V * 0.75) + (cloud(51, 6, 4, 1.0, 3.0) - 0.5) * 0.5
    inner = step(0.0, 0.03, c)
    fib = cloud(52, 50, 3, 1.0, 16.0)
    save("rinde", tint([0.66, 0.50, 0.32], 0.7 + 0.5 * fib) * (0.55 + 0.45 * step(0, 0.1, c))[..., None], inner, -inner * 0.6 + fib * inner * 0.4, 16)
    # Delle in Blech (Rolltor, Garagentor): nur Normale, dazu blanke Kratzer
    d = np.hypot(U * 0.9, V * 1.2) + (cloud(61, 3) - 0.5) * 0.35
    bowl = -np.exp(-(d / 0.42) ** 2)
    fold = np.exp(-((d - 0.62) / 0.05) ** 2) * 0.12
    bare = step(0.63, 0.74, cloud(62, 50, 3, 14.0, 1.0)) * step(0.5, 0.1, d)
    save("delle", tint([0.42, 0.42, 0.42], np.ones((N, N))), np.maximum(step(0.95, 0.7, d) * 0.12, bare * 0.8), bowl + fold, 70)
    # Frisch verputzt: etwas heller, Kellenstriche, keine harte Kante
    c = 0.72 - np.maximum(np.abs(U) * 0.95, np.abs(V)) + (cloud(71, 4) - 0.5) * 0.24
    save("flicken", tint([0.80, 0.785, 0.74], 0.94 + 0.10 * cloud(72, 14, 4, 0.4, 1.0)), step(0.0, 0.05, c) * 0.94, cloud(73, 16, 4, 0.3, 1.0) * 0.5 * step(0, 0.05, c), 8)
    # Blatt (vier Formen nebeneinander) für Laub, das fällt und liegt
    leaf = np.zeros((128, 512, 4))
    vv, uu = np.meshgrid(np.linspace(1, -1, 128), np.linspace(-1, 1, 128), indexing="ij")
    tones = [(0.27, 0.40, 0.13), (0.20, 0.33, 0.11), (0.36, 0.45, 0.15), (0.55, 0.48, 0.16)]       # grün wie die Kronen, eins von vieren gelb
    for i in range(4):
        ang = np.arctan2(uu, vv + 0.05)
        rad = np.hypot(uu, vv + 0.05)
        if i % 2 == 0:                                                # Platane, Ahorn: fünf Zacken
            lim = 0.52 + 0.30 * np.abs(np.cos(ang * 2.5)) ** 0.8 - 0.25 * step(2.2, 3.14, np.abs(ang))
        else:                                                         # Linde, Hainbuche: Ei mit Spitze
            lim = 0.56 + 0.34 * np.exp(-(ang / 0.55) ** 2) + 0.02 * np.sin(ang * 26)
        stem = (np.abs(uu) < 0.03) & (vv < -0.3)
        a = np.maximum(step(0.0, 0.04, lim - rad), stem)
        vein = 1 - 0.28 * (np.abs(np.sin(ang * 2.5)) < 0.10) - 0.15 * (np.abs(uu) < 0.02)
        noise = np.asarray(Image.fromarray((cloud(80 + i, 6) * 255).astype(np.uint8)).resize((128, 128)), float) / 255
        leaf[:, i * 128:(i + 1) * 128, :3] = np.array(tones[i])[None, None] * (0.7 + 0.6 * noise * vein)[..., None]
        leaf[:, i * 128:(i + 1) * 128, 3] = a
    Image.fromarray((np.clip(leaf, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(PIC, "laub.png"), optimize=True)
    # Absperrband: rot und weiß schräg gestreift
    y, x = np.mgrid[0:32, 0:128]
    red = ((x + y) // 32) % 2 == 0
    tape = np.where(red[..., None], np.array([196, 22, 24]), np.array([236, 236, 232])).astype(np.uint8)
    Image.fromarray(tape, "RGB").save(os.path.join(PIC, "band.png"), optimize=True)


# ---------------------------------------------------------------------------------------------------------------- Klänge

def rustle(i):
    r, t = rng_for("laub%d" % i), tvec(1.5)
    n = highpass(r.standard_normal(len(t)), 1500) * 0.5
    grain = np.zeros_like(t)
    for at in np.sort(r.exponential(0.32, 90)):
        grain += wreck.noise(t, at, r.uniform(0.004, 0.02), r.uniform(0.2, 1.0), r, 2200, 9000)
    return grain + n * env(t, 0.02, 0.35) * (0.6 + 0.4 * np.sin(2 * np.pi * (7 + 2 * i) * t))


def timber(i):
    r, t = rng_for("holz%d" % i), tvec(1.6)
    x = thump(t, 0.0, 190, 70, 0.07, 1.0) + wreck.noise(t, 0.0, 0.05, 1.8, r, 500, 6000)
    for at in np.cumsum(r.uniform(0.02, 0.11, 9)):
        x += wreck.noise(t, at, r.uniform(0.006, 0.02), r.uniform(0.5, 1.4), r, 900, 8000) + wreck.ring(t, at, [r.uniform(300, 700)], [0.03], [0.5], r)
    return x + thump(t, 0.95 + 0.1 * i, 90, 45, 0.16, 0.8)


def masonry(i):
    r, t = rng_for("mauer%d" % i), tvec(1.7)
    x = thump(t, 0.0, 120, 42, 0.13, 1.4) + wreck.noise(t, 0.0, 0.07, 1.4, r, 200, 4500)
    for at in 0.08 + r.exponential(0.28, 34):                 # Brocken und Sand rieseln
        x += wreck.noise(t, at, r.uniform(0.004, 0.016), r.uniform(0.15, 0.7), r, 700, 5500)
    return x


def coins(i):
    r, t = rng_for("muenzen%d" % i), tvec(1.6)
    x = np.zeros_like(t)
    for at in np.sort(r.exponential(0.3, 26)):
        f = r.uniform(3400, 6200)
        x += wreck.ring(t, at, [f, f * 1.61, f * 2.37], [0.10, 0.06, 0.03], [0.6, 0.4, 0.2], r)
    return x


def tone(t, f, soft=0.0):
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(f, t.shape)) / SR
    return np.tanh((np.sin(ph) + 0.55 * np.sin(2 * ph + 0.4) + 0.35 * np.sin(3 * ph)) * (2.0 - soft))


def alarm(i):
    """Autoalarm, eine Schleife ohne Naht: 0 Hupe im Takt, 1 auf- und abjaulende Sirene, 2 schneller Zweiton."""
    t = tvec([1.0, 1.2, 0.8][i])
    if i == 0:
        gate = lowpass(((t % 0.5) < 0.27).astype(float), 60)
        return (tone(t, 405.0) + tone(t, 508.0)) * gate * 0.5
    if i == 1:
        k = 0.5 - 0.5 * np.cos(2 * np.pi * t / 0.6)
        return tone(t, 700 + 900 * k, 0.6) * 0.7
    return tone(t, np.where((t % 0.4) < 0.2, 1180.0, 890.0), 0.6) * 0.7


def beep(_i):
    t = tvec(0.42)
    g = ((t < 0.07) | ((t > 0.17) & (t < 0.24))).astype(float)
    return tone(t, 2350.0, 1.2) * lowpass(g, 200) * 0.6


def grind(_i):
    """Blech schleift an Putz: Schleife."""
    r, t = rng_for("schleifen"), tvec(1.2)
    n = lowpass(highpass(r.standard_normal(len(t)), 500), 5200)
    x = n * (0.65 + 0.35 * lowpass(r.standard_normal(len(t)), 18) * 8).clip(0.2, 1.6) + 0.25 * tone(t, 640 + 60 * np.sin(2 * np.pi * t / 0.6), 1.0) * lowpass(np.abs(r.standard_normal(len(t))), 30)
    k = int(0.12 * SR)                                         # Ende in den Anfang blenden
    w = np.linspace(0, 1, k)
    x[:k] = x[:k] * w + x[-k:] * (1 - w)
    return x[:-k]


def sounds():
    wreck.base.OUT = SND
    for name, fn, count, loop in [("laub", rustle, 3, False), ("holz", timber, 2, False), ("mauer", masonry, 3, False), ("muenzen", coins, 2, False),
                                  ("alarm", alarm, 3, True), ("piep", beep, 1, False), ("schleifen", grind, 1, True)]:
        for i in range(count):
            x = normalize(fn(i))
            write_wav("%s_%d" % (name, i), x if loop else fade_out(x))


if __name__ == "__main__":
    only = next((a.split("=")[1] for a in sys.argv if a.startswith("--nur=")), "")
    os.makedirs(PIC, exist_ok=True)
    os.makedirs(SND, exist_ok=True)
    if only != "klaenge":
        pictures()
    if only != "bilder":
        sounds()
