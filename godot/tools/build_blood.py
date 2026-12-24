#!/usr/bin/env python3
"""Bilder für Blut (Auftrag 66, docs/blut.md „Bilder und Material“). Alles gerechnet, kein Foto.

    python3 godot/tools/build_blood.py          # rund 30 s, danach einmal `godot --headless --path godot --import`

Jedes Bild ist eine Flüssigkeit mit Dicke: R, G = Normale (x, y), B = Dicke, A = Deckung. Das Material in `gore.gd` macht daraus Farbe
(dünn = hellrot, dick = fast schwarz), Glanz und Trocknen. Für die Kleidung (Decals, kein eigenes Material möglich) entstehen fertige
Farbbilder in Stufen: `lauf_<variante>_<stufe>` zeigt denselben Fleck immer voller und die Läufe immer länger.
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "blood")
SS = 2                      # Überabtastung

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/blood/%s"

[params]

compress/mode=0
mipmaps/generate=true
process/fix_alpha_border=true
detect_3d/compress_to=0
"""


def noise(shape, scale, rng, octaves=4):
    out = np.zeros(shape)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        n = rng.standard_normal(shape)
        s = scale / 2 ** o
        n = ndi.gaussian_filter(n, s, mode="wrap")
        out += amp * n / (n.std() + 1e-9)
        total += amp
        amp *= 0.5
    return out / total


def grid(w, h):
    x = (np.arange(w) + 0.5) / w * 2 - 1
    y = (np.arange(h) + 0.5) / h * 2 - 1
    return np.meshgrid(x, y)


def save(name, arr):
    img = Image.fromarray(np.clip(arr * 255 + 0.5, 0, 255).astype(np.uint8), "RGBA")
    f = name + ".webp"
    img.save(os.path.join(OUT, f), lossless=True, exact=True)
    p = os.path.join(OUT, f + ".import")
    if not os.path.exists(p):
        open(p, "w").write(IMPORT % f)


def down(a, k=SS):
    h, w = a.shape[:2]
    return a.reshape(h // k, k, w // k, k, *a.shape[2:]).mean(axis=(1, 3))


def liquid(name, mask, rim, detail=None, bump=1.0):
    """Maske (bool, überabgetastet) zu einer Flüssigkeit: am Rand gewölbt (`rim` px), innen eben; kleine Tropfen bleiben dünner."""
    dist = ndi.distance_transform_edt(mask)
    t = np.clip(dist / rim, 0, 1)
    thick = np.sqrt(1 - (1 - t) ** 2)
    if detail is not None:
        thick = thick * np.clip(1 + detail, 0.35, 1.2)
    thick = ndi.gaussian_filter(thick, SS * 0.8)
    gy, gx = np.gradient(thick)
    k = rim * 0.55 * bump
    nx, ny = -gx * k, -gy * k
    ln = np.sqrt(nx ** 2 + ny ** 2 + 1)
    a = down(np.dstack([nx / ln * 0.5 + 0.5, -ny / ln * 0.5 + 0.5, np.clip(thick, 0, 1), ndi.gaussian_filter(mask.astype(float), SS * 0.5)]))
    a[..., 3] *= frame(a.shape[1], a.shape[0])
    save(name, a)


def frame(w, h, e=0.03):
    x, y = grid(w, h)
    return np.clip((1 - np.maximum(abs(x), abs(y))) / e, 0, 1)


def disc(f, X, Y, x, y, r, stretch=1.0, ang=0.0):
    """Tropfen in ein Feld f malen (f = Vereinigung weicher Kugeln, Schwelle 0,5)."""
    c, s = np.cos(ang), np.sin(ang)
    dx, dy = X - x, Y - y
    u, v = (dx * c + dy * s) / stretch, -dx * s + dy * c
    np.maximum(f, 1 - np.sqrt(u * u + v * v) / r * 0.5, out=f)


def spread_disc(f, X, Y, x, y, r, stretch=1.0, ang=0.0, pad=0.0):
    """Wie `disc`, rechnet nur im Ausschnitt um den Tropfen."""
    h, w = X.shape
    R = r * stretch * 1.2 + 4.0 / w + pad       # `pad`: X und Y sind verzogen, der Ausschnitt muss weiter reichen
    x0, x1 = int(max(0, (x - R + 1) / 2 * w)), int(min(w, (x + R + 1) / 2 * w + 1))
    y0, y1 = int(max(0, (y - R + 1) / 2 * h)), int(min(h, (y + R + 1) / 2 * h + 1))
    if x1 > x0 and y1 > y0:
        disc(f[y0:y1, x0:x1], X[y0:y1, x0:x1], Y[y0:y1, x0:x1], x, y, r, stretch, ang)


def blob(X, Y, rng, r, lobes=0.12, teeth=0.0, count=0):
    """Fleck mit unruhigem Rand; `teeth` Zacken wie bei einem aufgeschlagenen Tropfen."""
    d = np.sqrt(X * X + Y * Y)
    a = np.arctan2(Y, X)
    e = np.zeros_like(a)
    for k in range(2, 9):
        e += lobes / k ** 0.8 * np.sin(k * a + rng.uniform(0, 2 * np.pi)) * rng.uniform(0.4, 1)
    if count:
        for i in range(count):
            at = rng.uniform(-np.pi, np.pi)
            w = rng.uniform(0.03, 0.08)
            da = np.abs((a - at + np.pi) % (2 * np.pi) - np.pi)
            e += teeth * rng.uniform(0.3, 1.0) * np.exp(-(da / w) ** 2)
    return d < r * (1 + e)


def make_drop(i):
    n = 160 * SS
    rng = np.random.default_rng(10 + i)
    X, Y = grid(n, n)
    m = blob(X, Y, rng, 0.56, 0.05, 0.22, 9 + 3 * i)
    f = np.zeros((n, n))
    for _ in range(3 + 2 * i):
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.72, 0.9)
        spread_disc(f, X, Y, r * np.cos(a), r * np.sin(a), rng.uniform(0.015, 0.045), rng.uniform(1, 2), a)
    liquid("tropfen_%d" % i, m | (f > 0.5), 0.16 * n / 2)


def make_dash(i):
    """Schräg aufgetroffen: längliche Träne, Spitze nach −V (Flugrichtung), dahinter ein, zwei Spritzer."""
    w, h = 96 * SS, 224 * SS
    rng = np.random.default_rng(40 + i)
    X, Y = grid(w, h)
    u = (Y + 0.75) / 1.45                         # 0 Spitze, 1 rundes Ende
    wide = np.where((u > 0) & (u < 1), np.clip(u, 0, 1) ** (1.5 + 0.3 * i) * np.sqrt(np.clip(1 - np.clip((u - 0.72) / 0.28, 0, 1) ** 2, 0, 1)), 0)
    m = np.abs(X + 0.05 * np.sin(u * 5 + i)) < wide * (0.62 + 0.05 * noise((h, w), 20, rng, 2))
    f = np.zeros((h, w))
    spread_disc(f, X, Y * h / w, rng.uniform(-0.1, 0.1), -0.9 * h / w, 0.07)
    m |= f > 0.5
    liquid("strich_%d" % i, m, 0.3 * w / 2)


def make_stain(i):
    """Aufgeklatschtes Blut: unruhige Mitte, Finger nach außen, viele kleine Spritzer (viele kleine, wenige große)."""
    n = 448 * SS
    rng = np.random.default_rng(70 + i)
    X, Y = grid(n, n)
    wx, wy = noise((n, n), 34 * SS, rng) * 0.05, noise((n, n), 34 * SS, rng) * 0.05
    U, V = X + wx, Y + wy
    m = blob(U, V, rng, 0.34, 0.26, 0.38, 9)
    f = np.zeros((n, n))
    for _ in range(4):
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.22, 0.42)
        spread_disc(f, U, V, r * np.cos(a), r * np.sin(a), rng.uniform(0.09, 0.17))
    for _ in range(170):
        a, r = rng.uniform(0, 2 * np.pi), 0.34 + 0.6 * rng.beta(1.3, 2.6)
        s = min(0.0045 * (1 + rng.pareto(1.7)), 0.05) * (1.2 - 0.6 * r)
        spread_disc(f, X, Y, r * np.cos(a), r * np.sin(a), s, 1 + 1.8 * rng.random() * r, a)
    liquid("fleck_%d" % i, m | (f > 0.5), 0.075 * n / 2, noise((n, n), 26 * SS, rng) * 0.14)


def make_puddle(i):
    """Lache: glatte, gelappte Kante, einige Ausläufer, innen fast eben."""
    n = 512 * SS
    rng = np.random.default_rng(120 + i)
    X, Y = grid(n, n)
    U, V = X + noise((n, n), 60 * SS, rng, 3) * 0.10, Y + noise((n, n), 60 * SS, rng, 3) * 0.10
    m = blob(U, V, rng, 0.63, 0.13)
    f = np.zeros((n, n))
    for _ in range(3):                            # Ausläufer in den Fugen
        a = rng.uniform(0, 2 * np.pi)
        for k in range(24):
            r = 0.5 + 0.38 * k / 24
            spread_disc(f, U, V, r * np.cos(a + 0.006 * k), r * np.sin(a + 0.006 * k), 0.10 * (1 - k / 34))
    m = ndi.gaussian_filter((m | (f > 0.5)).astype(float), 5 * SS) > 0.5
    f = np.zeros((n, n))
    for _ in range(14):
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.74, 0.94)
        spread_disc(f, X, Y, r * np.cos(a), r * np.sin(a), rng.uniform(0.004, 0.018))
    liquid("lache_%d" % i, m | (f > 0.5), 0.13 * n / 2, noise((n, n), 50 * SS, rng, 2) * 0.05, 0.8)


def rivulet(f, X, Y, rng, x, y, length, width, h_w):
    """Ein Lauf nach unten: schlängelt, wird unregelmäßig schmaler, unten sammelt sich ein Tropfen."""
    steps = int(length * 160) + 2
    vx = 0.0
    phase = rng.uniform(0, 6)
    for k in range(steps):
        u = k / steps
        vx = vx * 0.86 + rng.normal(0, 0.0011)
        x += vx
        r = width * (1 - 0.42 * u) * (1 + 0.18 * np.sin(9 * u + phase) + 0.08 * np.sin(23 * u + phase))
        spread_disc(f, X, Y, x, y + length * u, r)
    spread_disc(f, X, Y, x, y + length, width * 1.05)
    return x


def make_spray(i):
    """Spritzer an einer Wand: feiner Fächer aus der Mitte, größere Tropfen laufen herunter (+V unten)."""
    n = 512 * SS
    rng = np.random.default_rng(170 + i)
    X, Y = grid(n, n)
    f = np.zeros((n, n))
    cy = -0.28
    m = np.zeros((n, n), bool)
    U, V = X + noise((n, n), 22 * SS, rng) * 0.035, Y - cy + noise((n, n), 22 * SS, rng) * 0.035
    m |= blob(U, V, rng, 0.115, 0.3, 0.9, 13)
    for _ in range(420):
        a, r = rng.uniform(0, 2 * np.pi), 0.08 + 0.62 * rng.beta(1.2, 3.0)
        s = min(0.0032 * (1 + rng.pareto(1.6)), 0.028) * (1.25 - r)
        spread_disc(f, X, Y, r * np.cos(a), cy + r * np.sin(a), s, 1 + 3.0 * rng.random() * r, a)
    for _ in range(5):
        x = rng.normal(0, 0.10)
        rivulet(f, X, Y, rng, x, cy + rng.uniform(0, 0.08), rng.uniform(0.25, 1.05), rng.uniform(0.010, 0.02), 1)
    for _ in range(4):
        a, r = rng.uniform(0, np.pi), rng.uniform(0.15, 0.36)
        x, y = r * np.cos(a), cy + r * np.sin(a) * 0.6
        spread_disc(f, X, Y, x, y, 0.02)
        rivulet(f, X, Y, rng, x, y, rng.uniform(0.08, 0.4), 0.008, 1)
    liquid("wand_%d" % i, m | (f > 0.5), 0.035 * n / 2)


def make_print(side, wear):
    """Schuhsohle mit Profil (Ballen oben). `side` −1 links, 1 rechts; `wear` 0 satt und verschmiert, 1 klar, 2 fast leer (nur noch Kanten)."""
    w, h = 128 * SS, 288 * SS
    rng = np.random.default_rng(210 + wear * 10 + side)
    X, Y = grid(w, h)
    X = X * side
    V = (Y + 1) / 2
    bend = 0.10 * np.sin(V * 3.0)
    front = ((X - bend) / 0.86) ** 2 + ((V - 0.30) / 0.285) ** 2 < 1
    waist = (np.abs(X - bend) < 0.46) & (V > 0.4) & (V < 0.75) & (X > -0.25)
    heel = ((X - bend) / 0.62) ** 4 + ((V - 0.83) / 0.145) ** 4 < 1
    sole = front | waist | heel
    tread = np.abs(((V * 21 + 0.5 * np.abs(X - bend)) % 1) - 0.5) < (0.40, 0.31, 0.24)[wear]
    edge = ndi.distance_transform_edt(sole) < (9, 5, 3)[wear] * SS
    big, small = noise((h, w), 16 * SS, rng), noise((h, w), 3 * SS, rng)
    m = sole & (tread | edge) & (big > (-1.5, -0.75, -0.25)[wear]) & (small > (-2.0, -1.25, -0.5)[wear])
    if wear == 0:                                 # satt: Pfützchen in der Sohle, seitlich herausgedrückt
        m |= sole & (big > 0.5)
        f = np.zeros((h, w))
        for _ in range(26):
            a = rng.uniform(0, 2 * np.pi)
            spread_disc(f, X, Y, 0.9 * np.cos(a) * rng.uniform(0.8, 1.0), 0.93 * np.sin(a), rng.uniform(0.02, 0.06))
        m |= f > 0.5
    liquid("sohle_%s_%d" % ("l" if side < 0 else "r", wear), ndi.gaussian_filter(m.astype(float), 1.2 * SS) > 0.5, 7 * SS, noise((h, w), 20 * SS, rng) * 0.3)


def make_fan(i):
    """Schwall einer Schrotladung am Boden: vom Körper (unten) weg in einem Fächer nach −V, erst Klumpen, dann lange Striche und feine Tropfen."""
    n = 512 * SS
    rng = np.random.default_rng(500 + i)
    X, Y = grid(n, n)
    Uy = Y - 0.86
    f = np.zeros((n, n))
    U, V = X + noise((n, n), 22 * SS, rng) * 0.05, Uy + noise((n, n), 22 * SS, rng) * 0.05
    for _ in range(26):                           # Klumpen nah am Ursprung
        r, a = 0.06 + 0.42 * rng.beta(1.1, 2.4), rng.normal(0, 0.33)
        spread_disc(f, U, V + 0.86, r * np.sin(a), 0.86 - r * np.cos(a), rng.uniform(0.03, 0.085), rng.uniform(1.2, 2.6), np.pi / 2 + a, 0.2)
    for _ in range(620):
        r, a = 0.12 + 1.62 * rng.beta(1.3, 2.3), rng.normal(0, 0.36)
        s = min(0.0034 * (1 + rng.pareto(1.45)), 0.026)
        spread_disc(f, X, Y, r * np.sin(a), 0.86 - r * np.cos(a), s, 1 + rng.uniform(1, 6) * min(r, 1.0), np.pi / 2 + a)
    liquid("faecher_%d" % i, f > 0.5, 0.04 * n / 2, noise((n, n), 26 * SS, rng) * 0.12)


def make_burst(i):
    """Schwall einer Schrotladung an der Wand: große, zerrissene Mitte, dichter Kranz, viele Läufe."""
    n = 640 * SS
    rng = np.random.default_rng(560 + i)
    X, Y = grid(n, n)
    cy = -0.25
    f = np.zeros((n, n))
    U, V = X + noise((n, n), 26 * SS, rng) * 0.06, Y - cy + noise((n, n), 26 * SS, rng) * 0.06
    m = blob(U, V, rng, 0.20, 0.34, 0.8, 22)
    for _ in range(9):                            # mehrere Kugeln, mehrere Zentren
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.12, 0.34)
        spread_disc(f, U, V + cy, r * np.cos(a), cy + r * np.sin(a), rng.uniform(0.03, 0.09), pad=0.25)
    for _ in range(900):
        a, r = rng.uniform(0, 2 * np.pi), 0.14 + 0.62 * rng.beta(1.2, 2.5)
        s = min(0.003 * (1 + rng.pareto(1.45)), 0.026) * (1.25 - 0.8 * r)
        spread_disc(f, X, Y, r * np.cos(a), cy + r * np.sin(a), s, 1 + 4.0 * rng.random() * r, a)
    for _ in range(12):
        a, r = rng.uniform(0, 2 * np.pi), rng.uniform(0.02, 0.32)
        x, y = r * np.cos(a), cy + r * np.sin(a) * 0.6
        rivulet(f, X, Y, rng, x, y, rng.uniform(0.2, 0.85), rng.uniform(0.007, 0.018), 1)
    liquid("schwall_%d" % i, m | (f > 0.5), 0.032 * n / 2, noise((n, n), 30 * SS, rng) * 0.12)


def make_step(i):
    """Tritt in die Lache: ein Kranz aus Spritzern um die Sohle, in der Mitte leer."""
    n = 256 * SS
    rng = np.random.default_rng(620 + i)
    X, Y = grid(n, n)
    f = np.zeros((n, n))
    for _ in range(150):
        a = rng.uniform(0, 2 * np.pi)
        r = 0.36 + 0.55 * rng.beta(1.1, 2.6)
        s = min(0.008 * (1 + rng.pareto(1.7)), 0.05) * (1.2 - 0.6 * r)
        spread_disc(f, X, Y, 0.8 * r * np.cos(a), r * np.sin(a), s, 1 + 3 * rng.random() * r, a)
    liquid("tritt_%d" % i, f > 0.5, 0.06 * n / 2)


def make_track():
    w, h = 128 * SS, 256 * SS
    rng = np.random.default_rng(230)
    X, Y = grid(w, h)
    V = (Y + 1) / 2
    ribs = np.abs(((X * 2.5) % 1) - 0.5) < 0.38
    cuts = np.abs(((V * 12 + 0.6 * np.abs(X)) % 1) - 0.5) < 0.40
    m = (np.abs(X) < 0.9) & ribs & cuts & (noise((h, w), 15 * SS, rng) > -0.5) & (noise((h, w), 3 * SS, rng) > -1.1)
    liquid("reifen", ndi.gaussian_filter(m.astype(float), 1.2 * SS) > 0.5, 7 * SS)


def make_smear(i):
    """Schmierspur: gezogene Bahnen längs V, an den Enden zerfasert."""
    w, h = 160 * SS, 320 * SS
    rng = np.random.default_rng(250 + i)
    X, Y = grid(w, h)
    lines = ndi.gaussian_filter1d(noise((h, w), 3 * SS, rng, 3), 70 * SS, axis=0)
    lines /= lines.std()
    wide = noise((h, w), 45 * SS, rng, 2)
    body = 0.9 - np.abs(X) * 1.5 - np.clip(np.abs(Y) - 0.55, 0, 1) * 2.0
    m = body + lines * 0.17 + wide * 0.16 > 0.12
    liquid("schmier_%d" % i, ndi.gaussian_filter(m.astype(float), 1.0 * SS) > 0.5, 10 * SS, lines * 0.22)


STAGES = 12


def make_soak(i):
    """Blut in der Kleidung: Stufen desselben Flecks. Oben saugt sich der Stoff voll (weicher, dunkler Hof), darüber nasses Blut, das in Läufen
    nach unten wandert. Die Wunde sitzt in jeder Stufe an derselben Stelle (x = 0, y = −0,52)."""
    w, h = 144 * SS, 256 * SS
    asp = h / w
    rng = np.random.default_rng(300 + i)
    X, Y = grid(w, h)
    Y = (Y + 0.52) * asp                          # Einheit: halbe Bildbreite, 0 = Wunde
    fibre = noise((h, w), 2.2 * SS, rng, 2)
    warp = noise((h, w), 20 * SS, rng, 5)
    fine = noise((h, w), 9 * SS, rng, 3)
    seeds = rng.integers(1 << 30, size=8)
    runs = []
    for k in range(6):                            # Startlage, Beginn (Anteil der Zeit), Länge, Breite
        runs.append((rng.uniform(-0.24, 0.24), [0.0, 0.05, 0.16, 0.3, 0.45, 0.6][k], rng.uniform(0.55, 1.0) * [1.0, 0.9, 0.8, 0.7, 0.6, 0.5][k], rng.uniform(0.024, 0.066)))
    full = (2 - 0.48) * asp - 0.28
    for st in range(STAGES):
        t = (st + 1) / STAGES
        d = np.sqrt((X / 0.86) ** 2 + ((Y - 0.12 * t) / 1.05) ** 2)
        r_wet, r_damp = 0.10 + 0.30 * t ** 0.6, 0.13 + 0.50 * t ** 0.7
        damp = np.clip((r_damp - d + warp * 0.13 * (0.4 + t) + fibre * 0.012) / 0.13, 0, 1)
        wet = np.clip((r_wet - d + warp * 0.13 * (0.3 + t) + fine * 0.03 + fibre * 0.012) / 0.035, 0, 1)
        f = np.zeros((h, w))
        for (x0, t0, ln, wd), sd in zip(runs, seeds):
            if t <= t0:
                continue
            prog = min((t - t0) / (1.0 - t0), 1.0) ** 0.75
            rr = np.random.default_rng(int(sd))
            # derselbe Weg in jeder Stufe, nur länger
            x, vx = x0, 0.0
            steps = 220
            n_now = int(steps * prog * ln)
            ph = rr.uniform(0, 6)
            for k in range(steps):
                vx = vx * 0.9 + rr.normal(0, 0.0011)
                x += vx
                if k > n_now:
                    break
                y = 0.02 + full * k / steps
                taper = 1 - 0.35 * k / max(n_now, 1)
                rad = wd * taper * (1 + 0.2 * np.sin(k * 0.11 + ph) + 0.1 * np.sin(k * 0.31 + ph))
                _dab(f, X, Y, x, y, rad)
            _dab(f, X, Y, x, 0.02 + full * n_now / steps, wd * 0.82)
        run = np.clip((f + fine * 0.05 + fibre * 0.03 - 0.45) / 0.10, 0, 1)
        run_soft = np.clip(ndi.gaussian_filter(run, 3.0 * SS) * 1.6, 0, 1)
        thick = np.clip(ndi.gaussian_filter(np.maximum(wet, run), 5 * SS), 0, 1)
        cover = np.maximum(wet, run)
        a = np.maximum(np.maximum(damp * 0.55, run_soft * 0.5), cover * 0.95)
        dark = np.array([0.040, 0.002, 0.003])
        mid = np.array([0.150, 0.005, 0.007])
        cloth = np.array([0.085, 0.006, 0.007])
        c = mid + (dark - mid) * np.clip(thick * 1.15 - 0.12 + warp * 0.05, 0, 1)[..., None]
        c = cloth + (c - cloth) * cover[..., None]
        c = c * (1 + fibre * 0.07)[..., None]
        out = down(np.dstack([np.clip(c, 0, 1), a]))
        out[..., 3] *= frame(w // SS, h // SS)
        # Farben oben sind linear gedacht, das Decal liest sRGB
        out[..., :3] = np.where(out[..., :3] < 0.0031308, out[..., :3] * 12.92, 1.055 * out[..., :3] ** (1 / 2.4) - 0.055)
        save("lauf_%d_%02d" % (i, st), out)


def _dab(f, X, Y, x, y, r):
    h, w = X.shape
    asp = h / w
    px, py = (x + 1) / 2 * w, (y / asp - 0.52 + 1) / 2 * h
    R = r * w / 2 * 1.2 + 3
    x0, x1, y0, y1 = int(max(0, px - R)), int(min(w, px + R + 1)), int(max(0, py - R)), int(min(h, py + R + 1))
    if x1 > x0 and y1 > y0:
        s = np.s_[y0:y1, x0:x1]
        np.maximum(f[s], 1 - np.sqrt((X[s] - x) ** 2 + (Y[s] - y) ** 2) / r * 0.5, out=f[s])


def make_mist():
    """Feiner Nebel für den Augenblick des Treffers."""
    n = 128 * SS
    rng = np.random.default_rng(400)
    X, Y = grid(n, n)
    d = np.sqrt(X * X + Y * Y)
    f = np.zeros((n, n))
    for _ in range(260):
        a, r = rng.uniform(0, 2 * np.pi), 0.95 * rng.beta(1.2, 2.2)
        spread_disc(f, X, Y, r * np.cos(a), r * np.sin(a), 0.006 * (1 + rng.pareto(2.0)), 1 + 2.5 * r, a)
    soft = np.clip(1 - d, 0, 1) ** 2.2 * np.clip(0.4 + noise((n, n), 10 * SS, rng) * 0.4, 0, 1) * 0.5
    a = np.maximum(np.clip((f - 0.4) * 5, 0, 1) * 0.95, soft)
    one = np.ones_like(a)
    save("nebel", down(np.dstack([one, one, one, a])))


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    os.makedirs(OUT, exist_ok=True)
    jobs = [(make_drop, i) for i in range(3)] + [(make_dash, i) for i in range(2)] + [(make_stain, i) for i in range(4)] + [(make_puddle, i) for i in range(3)]
    jobs += [(make_spray, i) for i in range(3)] + [(make_smear, i) for i in range(2)] + [(make_soak, i) for i in range(3)] + [(make_print, s, k) for s in (-1, 1) for k in range(3)]
    jobs += [(make_fan, i) for i in range(2)] + [(make_burst, i) for i in range(2)] + [(make_step, i) for i in range(2)] + [(make_track,), (make_mist,)]
    with ProcessPoolExecutor(3) as ex:
        for f in [ex.submit(*j) for j in jobs]:
            f.result()
    print(len(os.listdir(OUT)) // 2, "Bilder")
