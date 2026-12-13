"""Straßenmöbel, erster Teil: Tonnen, Behälter, Poller, Kübel, Hydrant, Briefkasten, Absperrungen und Bodenplatten.

Jede Funktion baut ein Modell in der Detailstufe g.lod (siehe furniture_geo.py). Vorderseiten wie in den alten Vorlagen:
Tonnen, Fahrräder und Roller zeigen nach +X, Bänke, Schilder, Wartehäuschen und Kästen nach +Z.
"""

import math
import random

from furniture_geo import V, Geo, Tm, arc_points, bez, quad_bez, rounded_path

# Farben
BLACK = 0x17181a
DARK = 0x26282b
IRON = 0x2e3236
STEEL = 0x8a8e94
ZINC = 0xa4a8ae
GREY = 0x6a6e74
WHITE = 0xe8e6de
RUBBER = 0x141414
CONCRETE = 0x9a968c


def seeded(name: str, lod: int = 0) -> random.Random:
    return random.Random(f"furniture:{name}")


# ------------------------------------------------------------------------------------------------ Mülltonne


def bin240(g: Geo):
    """Mülltonne (240 Liter) auf zwei Rädern; Vorderseite +X. Die Farbe kommt beim Aufstellen (Restmüll, Papier, Bio …)."""
    T = True
    W = 0xf0f0f0
    # Korpus, nach unten schmaler, Fase an allen Kanten
    g.taper(0.0, 0.06, 1.0, 0.0, 0.62, 0.50, 0.72, 0.58, "plastic", W, bevel=0.035, seg=2, tint=T)
    # Rand um die Öffnung (Wulst) und Deckel mit Überstand
    g.taper(0.0, 0.97, 1.03, 0.0, 0.76, 0.62, 0.78, 0.64, "plastic", 0xe4e4e4, bevel=0.012, seg=1, tint=T)
    g.taper(0.01, 1.03, 1.075, 0.0, 0.80, 0.64, 0.82, 0.66, "plastic", W, bevel=0.02, seg=2, tint=T)
    if g.L1:
        # Haltegriff an der Deckelvorderseite und Griffmulde
        g.box(0.415, 1.05, 0.0, 0.06, 0.035, 0.26, "plastic", 0xd0d0d0, bevel=0.012, seg=1, tint=T)
        g.box(0.36, 1.078, 0.0, 0.12, 0.012, 0.2, "plastic", 0x9a9a9a, tint=T)
        # hinterer Griff (Schiebebügel) quer über der Rückseite
        g.box(-0.405, 1.0, 0.0, 0.05, 0.05, 0.4, "plastic", 0x303030, bevel=0.015, seg=1)
    if g.L0:
        # Rippen an Vorderseite und Seiten, Standleisten
        for k in range(4):
            y = 0.34 + k * 0.17
            g.box(0.34 - k * 0.005, y, 0.0, 0.03, 0.045, 0.40, "plastic", 0xdadada, bevel=0.01, seg=1, tint=T)
            for side in (-1, 1):
                g.box(0.0, y, side * (0.265 + k * 0.004), 0.5 + k * 0.02, 0.045, 0.03, "plastic", 0xdadada, bevel=0.01, seg=1, tint=T)
        # Scharniere und Achse hinten
        for side in (-1, 1):
            g.cyl((-0.395, 1.03, side * 0.25), (-0.395, 1.03, side * 0.3), 0.022, 0.022, 8, "plastic", 0x303030)
        g.cyl((-0.33, 0.1, -0.33), (-0.33, 0.1, 0.33), 0.012, 0.012, 6, "metal", ZINC)
        # Prägung vorn: Platte
        g.box(0.356, 0.72, 0.0, 0.012, 0.18, 0.3, "plastic", 0xc8c8c8, tint=T)
        # Standfüße vorn
        for side in (-1, 1):
            g.box(0.2, 0.045, side * 0.19, 0.1, 0.05, 0.1, "plastic", 0x303030, bevel=0.01, seg=1)
    # Räder: Reifen, Felge, Nabe
    for side in (-1, 1):
        z = side * 0.30
        g.ring(-0.33, 0.1, z, 0.075, 0.028, g.n(14), g.n(6, 3), "rubber", RUBBER, axis="z")
        g.cyl((-0.33, 0.1, z - 0.02), (-0.33, 0.1, z + 0.02), 0.075, 0.075, g.n(12), "plastic", 0x4a4c50)
        if g.L1:
            g.cyl((-0.33, 0.1, z + side * 0.02), (-0.33, 0.1, z + side * 0.032), 0.028, 0.028, g.n(8), "metal", ZINC)


def litter_bin(g: Geo):
    """Papierkorb an einem Pfosten, Öffnung zur Straße (+X)."""
    g.post(0.0, 0.0, 1.12, 0.034, 0.034, g.n(10), "metal", GREY, z=-0.27, caps=True)
    g.box(0.0, 0.01, -0.27, 0.22, 0.02, 0.22, "metal", GREY, bevel=0.006, seg=1)
    # Behälter: Rohr mit Boden, Rippen
    g.lathe([(0.0, 0.5), (0.2, 0.5), (0.215, 0.56), (0.22, 0.9), (0.225, 0.93)], g.n(20), "metal", 0x4a4e52, y=0.0)
    if g.L1:
        g.lathe([(0.226, 0.93), (0.232, 0.93), (0.232, 0.97), (0.226, 0.97)], g.n(20), "plastic", 0xd2691e, caps=True)
        # Aschenbecher und Öffnung
        g.lathe([(0.206, 0.9), (0.206, 0.925), (0.0, 0.925)], g.n(20), "metal", 0x0c0c0c)
    if g.L0:
        for y in (0.58, 0.72, 0.86):
            g.ring(0.0, y, 0.0, 0.222, 0.006, 20, 4, "metal", 0x5a5e62, axis="y")
        # Lochreihe als dunkle Streifen
        for k in range(8):
            a = k / 8 * math.tau
            g.box(math.cos(a) * 0.218, 0.7, math.sin(a) * 0.218, 0.01, 0.14, 0.02, "plastic", 0x101010, ry=-a)
        # Halterung zum Pfosten
        g.box(-0.1, 0.78, -0.13, 0.04, 0.06, 0.3, "metal", GREY, bevel=0.008, seg=1, ry=0.5)
        g.box(0.0, 0.5, -0.12, 0.05, 0.05, 0.3, "metal", GREY, bevel=0.008, seg=1)
        # Deckelring mit Klappe zum Entleeren
        g.cyl((0.2, 0.78, -0.02), (0.2, 0.84, -0.02), 0.016, 0.016, 6, "metal", ZINC)


# -------------------------------------------------------------------------------------------- Altglascontainer


def glass_container(g: Geo):
    """Altglascontainer, rund und hoch, mit Einwurfglocke; Einwurf zeigt nach +X. Farbe beim Aufstellen."""
    T = True
    W = 0xf0f0f0
    # Sockel und Körper (Tonne mit leicht gewölbter Schulter)
    g.lathe([(0.0, 0.1), (0.66, 0.1), (0.68, 0.14), (0.68, 1.35), (0.64, 1.52), (0.5, 1.68), (0.0, 1.72)], g.n(28),
            "paint", W, tint=T)
    g.lathe([(0.7, 0.0), (0.7, 0.1), (0.68, 0.14), (0.0, 0.14)], g.n(28), "plastic", 0x303234)
    # Einwurfglocke: Trichter nach vorn
    g.lathe([(0.0, 1.66), (0.34, 1.62), (0.3, 1.8), (0.24, 1.9), (0.0, 1.92)], g.n(18), "paint", W, tint=T)
    if g.L1:
        g.lathe([(0.0, 1.9), (0.1, 1.9), (0.1, 1.93), (0.0, 1.93)], g.n(10), "plastic", 0x0a0a0a)
        # Einwurföffnung (Schlitz) vorn an der Glocke
        g.box(0.27, 1.76, 0.0, 0.05, 0.1, 0.22, "plastic", 0x080808, bevel=0.012, seg=1, rz=-0.4)
        # Hebeöse oben
        g.ring(0.0, 1.98, 0.0, 0.07, 0.018, 12, 5, "metal", STEEL, axis="x")
        g.cyl((0, 1.92, 0.0), (0, 1.97, 0.0), 0.04, 0.04, 8, "metal", STEEL)
    if g.L0:
        # Rillen am Körper, Entleerklappe, Aufkleberfläche
        for y in (0.5, 0.9, 1.3):
            g.ring(0.0, y, 0.0, 0.682, 0.01, 40, 4, "paint", W, axis="y", tint=T)
        g.box(0.68, 0.62, 0.0, 0.025, 0.4, 0.32, "plastic", 0xc8c8c8, bevel=0.01, seg=1, tint=T)
        g.box(0.698, 0.62, 0.0, 0.012, 0.3, 0.22, "plastic", 0xd8d8d8, tint=T)
        for side in (-1, 1):
            g.cyl((0.67, 0.5, side * 0.2), (0.7, 0.5, side * 0.2), 0.016, 0.016, 8, "metal", STEEL)
        # Standfüße
        for k in range(4):
            a = k / 4 * math.tau + math.pi / 4
            g.box(math.cos(a) * 0.55, 0.04, math.sin(a) * 0.55, 0.14, 0.08, 0.14, "rubber", RUBBER, bevel=0.012, seg=1, ry=-a)


# ---------------------------------------------------------------------------------------------------- Poller


def bollard(g: Geo):
    """Poller: dunkles Rohr mit Kuppe, hellem Reflexband und Fußring."""
    g.lathe([(0.0, 0.0), (0.105, 0.0), (0.105, 0.03), (0.085, 0.04), (0.08, 0.7), (0.085, 0.8), (0.07, 0.86), (0.04, 0.89),
             (0.0, 0.9)], g.n(14), "metal", 0x2a2c2e)
    if g.L1:
        g.lathe([(0.0868, 0.62), (0.0868, 0.74)], g.n(14), "plastic", 0xe8e6dc, caps=False)
    if g.L0:
        # Schrauben am Fußring
        for k in range(4):
            a = k / 4 * math.tau + 0.4
            g.cyl((math.cos(a) * 0.094, 0.03, math.sin(a) * 0.094), (math.cos(a) * 0.094, 0.04, math.sin(a) * 0.094), 0.011, 0.011, 6, "metal", STEEL)
        g.ring(0.0, 0.8, 0.0, 0.0825, 0.006, 14, 4, "metal", 0x3a3c3e, axis="y")


# ---------------------------------------------------------------------------------------------- Pflanzkübel


def _bush(g: Geo, rng, cx, cy, cz, radius, height, count, colors, flowers=None):
    for _ in range(count):
        a = rng.uniform(0, math.tau)
        r = radius * math.sqrt(rng.uniform(0.0, 1.0))
        tilt = rng.uniform(0.35, 1.0)
        base = V(cx + math.cos(a) * r * 0.5, cy + rng.uniform(0, 0.05), cz + math.sin(a) * r * 0.5)
        d = V(math.cos(a) * tilt, rng.uniform(0.6, 1.2) * height / max(0.01, radius), math.sin(a) * tilt)
        g.leaf(base, d, rng.uniform(0.18, 0.3) * (1 if g.L0 else 1.4), rng.uniform(0.04, 0.07) * (1 if g.L0 else 1.5), rng.uniform(0.02, 0.1), "fabric", rng.choice(colors))
    if flowers and g.L0:
        for _ in range(flowers[1]):
            a = rng.uniform(0, math.tau)
            r = radius * math.sqrt(rng.uniform(0.0, 1.0)) * 0.9
            g.sphere(cx + math.cos(a) * r, cy + height * rng.uniform(0.8, 1.15), cz + math.sin(a) * r, 0.03, 0.025, 0.03, 6, 3, "fabric", rng.choice(flowers[0]))


def planter_round(g: Geo):
    """Pflanzkübel aus Beton mit Strauch."""
    rng = seeded("planter_round")
    g.lathe([(0.0, 0.0), (0.42, 0.0), (0.46, 0.04), (0.5, 0.52), (0.52, 0.56), (0.5, 0.6), (0.43, 0.6), (0.43, 0.54), (0.0, 0.54)],
            g.n(20), "stone", CONCRETE)
    if g.L1:
        # Erde
        g.lathe([(0.0, 0.5), (0.42, 0.5), (0.42, 0.5)], g.n(16), "stone", 0x3a2e24, caps=False)
        g.lathe([(0.0, 0.57), (0.43, 0.57)], g.n(16), "stone", 0x3a2e24, caps=False)
    if g.L0:
        g.ring(0.0, 0.58, 0.0, 0.47, 0.014, 28, 4, "stone", 0x8c887e, axis="y")
        g.ring(0.0, 0.2, 0.0, 0.46, 0.012, 28, 4, "stone", 0x8a867c, axis="y")
    greens = [0x3a5a30, 0x456a36, 0x2e4a28, 0x558040]
    if g.L0:
        _bush(g, rng, 0.0, 0.56, 0.0, 0.34, 0.5, 46, greens)
    elif g.L1:
        _bush(g, rng, 0.0, 0.56, 0.0, 0.34, 0.5, 14, greens)
    else:
        g.sphere(0.0, 0.8, 0.0, 0.42, 0.3, 0.42, g.n(10, 5), 3, "fabric", 0x3a5a30, cut=(-10, 90))


def planter_flowers(g: Geo):
    """Zweiter Kübel (rund, flacher) mit Blumen."""
    rng = seeded("planter_flowers")
    g.lathe([(0.0, 0.0), (0.38, 0.0), (0.44, 0.45), (0.46, 0.5), (0.4, 0.5), (0.0, 0.46)], g.n(18), "stone", 0xa8a49a)
    if g.L0:
        g.ring(0.0, 0.49, 0.0, 0.43, 0.014, 26, 4, "stone", 0x9a968c, axis="y")
    greens = [0x3e6a34, 0x4a7a3a, 0x356030]
    if g.L1:
        _bush(g, rng, 0.0, 0.5, 0.0, 0.3, 0.28, 30 if g.L0 else 10, greens, flowers=([0xe6c230, 0xd8443a, 0xeeeeee, 0xd070b0], 24))
    else:
        g.sphere(0.0, 0.62, 0.0, 0.4, 0.14, 0.4, g.n(10, 5), 3, "fabric", 0x4a7a3a, cut=(0, 90))


def planter_box(g: Geo):
    """Pflanzkasten aus Holz mit Gräsern (Fußgängerzone); lang in X."""
    rng = seeded("planter_box")
    w, d, h = 1.4, 0.55, 0.55
    wood = 0x7a5a38
    for side in (-1, 1):
        g.box(0.0, h / 2, side * (d / 2 - 0.02), w, h, 0.04, "wood", wood, bevel=0.008, seg=1)
        g.box(side * (w / 2 - 0.02), h / 2, 0.0, 0.04, h, d - 0.08, "wood", wood, bevel=0.008, seg=1)
    g.box(0.0, 0.03, 0.0, w - 0.06, 0.04, d - 0.06, "wood", 0x5a4028)
    if g.L1:
        g.box(0.0, h - 0.07, 0.0, w - 0.08, 0.02, d - 0.08, "stone", 0x3a2e24)
        for x in (-w / 2 + 0.1, w / 2 - 0.1):
            g.box(x, 0.2, 0.0, 0.05, 0.4, d + 0.02, "metal", IRON, bevel=0.006, seg=1)
        for x in (-0.5, 0.5):
            g.box(x, 0.02, 0.0, 0.12, 0.04, d + 0.08, "wood", 0x5a4028, bevel=0.006, seg=1)
    greens = [0x7a8a44, 0x8a9a50, 0x6a7a3a, 0xa0a058]
    if g.L0:
        for _ in range(70):
            a = rng.uniform(0, math.tau)
            x = rng.uniform(-w / 2 + 0.12, w / 2 - 0.12)
            z = rng.uniform(-d / 2 + 0.1, d / 2 - 0.1)
            g.leaf(V(x, h - 0.06, z), V(math.cos(a) * 0.5, 1.6, math.sin(a) * 0.5), rng.uniform(0.35, 0.6), 0.018, rng.uniform(0.05, 0.2), "fabric", rng.choice(greens))
    elif g.L1:
        for _ in range(16):
            a = rng.uniform(0, math.tau)
            x = rng.uniform(-w / 2 + 0.12, w / 2 - 0.12)
            z = rng.uniform(-d / 2 + 0.1, d / 2 - 0.1)
            g.leaf(V(x, h - 0.06, z), V(math.cos(a) * 0.5, 1.6, math.sin(a) * 0.5), rng.uniform(0.35, 0.6), 0.04, rng.uniform(0.05, 0.2), "fabric", rng.choice(greens))
    else:
        g.box(0.0, h + 0.1, 0.0, w - 0.1, 0.25, d - 0.1, "fabric", 0x7a8a44)


# ------------------------------------------------------------------------------------------------ Hydrant


def hydrant(g: Geo):
    """Überflurhydrant, rot lackiert, mit Storz-Anschlüssen und Ketten; große Düse nach +X."""
    red = 0xb42c20
    g.lathe([(0.0, 0.0), (0.16, 0.0), (0.16, 0.025), (0.12, 0.05), (0.095, 0.08), (0.088, 0.55), (0.1, 0.6), (0.105, 0.7),
             (0.085, 0.74), (0.0, 0.76)], g.n(16), "paint", red)
    # Seitenstutzen nach ±Z und vorn +X
    for (dx, dz, r) in ((1, 0, 0.065), (0, 1, 0.048), (0, -1, 0.048)):
        e = 0.2 if r > 0.06 else 0.17
        g.cyl((dx * 0.07, 0.45, dz * 0.07), (dx * e, 0.45, dz * e), r, r, g.n(12), "paint", red)
        g.cyl((dx * e, 0.45, dz * e), (dx * (e + 0.035), 0.45, dz * (e + 0.035)), r + 0.012, r + 0.012, g.n(12), "metal", 0xc9a640)
        if g.L1:
            g.cyl((dx * (e + 0.035), 0.45, dz * (e + 0.035)), (dx * (e + 0.045), 0.45, dz * (e + 0.045)), r * 0.8, r * 0.8, g.n(10), "metal", 0xa88a30)
    if g.L1:
        # Kappe oben mit Bedienmutter
        g.cyl((0, 0.74, 0), (0, 0.82, 0), 0.05, 0.04, g.n(8), "metal", 0xc9a640)
        g.cyl((0, 0.82, 0), (0, 0.86, 0), 0.03, 0.03, 5, "metal", 0xb09030)
    if g.L0:
        for k in range(6):
            a = k / 6 * math.tau
            g.cyl((math.cos(a) * 0.135, 0.025, math.sin(a) * 0.135), (math.cos(a) * 0.135, 0.04, math.sin(a) * 0.135), 0.012, 0.012, 6, "metal", STEEL)
        g.ring(0.0, 0.6, 0.0, 0.101, 0.01, 18, 4, "metal", 0xc9a640, axis="y")
        # Kette von der Kappe
        pts = [V(0.1, 0.45, 0.1), V(0.14, 0.38, 0.14), V(0.08, 0.34, 0.1)]
        g.tube(pts, 0.004, 4, "metal", STEEL, caps=False)


# --------------------------------------------------------------------------------------------- Briefkasten


def mailbox(g: Geo):
    """Briefkasten (gelb, nur Form, ohne Zeichen) an Pfosten; Vorderseite +Z."""
    yel = 0xf1be00
    w, d = 0.34, 0.27
    # Körper: Seitenprofil (Z–Y) mit runder Kuppe, in X ausgezogen
    prof = [(d / 2, 0.0), (d / 2, 0.52)] + [(math.cos(a) * d / 2, 0.52 + math.sin(a) * 0.14) for a in [i / 6 * math.pi for i in range(1, 6)]] + [(-d / 2, 0.52), (-d / 2, 0.0)]
    g.prism(prof, "zy", -w / 2, w / 2, "paint", yel, bevel=0.012, seg=1, smooth=True, y=0.62)
    # Pfosten und Halteplatte
    g.post(0.0, 0.0, 0.64, 0.045, 0.045, g.n(10), "metal", GREY, z=-0.02)
    g.box(0.0, 0.64, 0.0, 0.2, 0.025, 0.2, "metal", GREY, bevel=0.006, seg=1)
    # Einwurfklappe, Entleerungstür, Plakettenrahmen
    g.box(0.0, 1.0, d / 2 + 0.006, 0.22, 0.05, 0.03, "metal", 0x3a3c3e, bevel=0.01, seg=1)
    g.box(0.0, 1.04, d / 2 + 0.01, 0.2, 0.012, 0.02, "plastic", 0x101010)
    g.box(0.0, 0.88, d / 2 + 0.004, 0.24, 0.1, 0.02, "plastic", 0xd8d8d0, bevel=0.006, seg=1)
    if g.L1:
        g.box(0.0, 0.76, d / 2 + 0.005, 0.28, 0.2, 0.012, "paint", 0xdfae00, bevel=0.008, seg=1)
        g.cyl((0.1, 0.74, d / 2 + 0.01), (0.1, 0.74, d / 2 + 0.03), 0.014, 0.014, 8, "metal", STEEL)
    if g.L0:
        g.box(0.0, 0.66, d / 2 + 0.005, 0.3, 0.012, 0.014, "metal", GREY)
        for sx in (-1, 1):
            g.cyl((sx * 0.1, 0.9, d / 2 + 0.014), (sx * 0.1, 0.9, d / 2 + 0.024), 0.008, 0.008, 6, "metal", STEEL)
        g.box(0.0, 1.1, 0.0, 0.2, 0.012, 0.2, "paint", 0xe4b400, bevel=0.005, seg=1)


# ------------------------------------------------------------------------------------- Abfallstation, Gitter


def litter_station(g: Geo):
    """Mülleimer-Station: zwei Behälter (Restmüll, Papier) im Stahlrahmen, Einwurf nach +Z."""
    for side, col in ((-1, 0x6a6e74), (1, 0x2a5a9a)):
        x = side * 0.3
        g.lathe([(0.0, 0.18), (0.22, 0.18), (0.24, 0.22), (0.25, 0.9), (0.0, 0.9)], g.n(16), "metal", col, x=x, z=0.0)
        g.lathe([(0.0, 0.88), (0.265, 0.88), (0.26, 0.98), (0.22, 1.02), (0.0, 1.03)], g.n(16), "metal", 0x3a3e44, x=x)
        g.box(x, 0.95, 0.2, 0.2, 0.12, 0.1, "plastic", 0x080808, bevel=0.02, seg=1)
        if g.L1:
            g.box(x, 0.96, 0.265, 0.24, 0.16, 0.02, "metal", 0x4a4e54, bevel=0.01, seg=1)
    # Rahmen aus Rohr, Boden
    for x in (-0.62, 0.62):
        g.post(x, 0.0, 1.1, 0.03, 0.03, g.n(8), "metal", IRON, z=-0.18)
        g.post(x, 0.0, 0.18, 0.03, 0.03, g.n(8), "metal", IRON, z=0.18)
        g.box(x, 0.1, 0.0, 0.05, 0.05, 0.4, "metal", IRON, bevel=0.01, seg=1)
    g.box(0.0, 0.1, 0.0, 1.3, 0.05, 0.05, "metal", IRON, bevel=0.01, seg=1)
    g.box(0.0, 1.08, -0.18, 1.3, 0.05, 0.05, "metal", IRON, bevel=0.01, seg=1)
    if g.L1:
        g.box(0.0, 0.5, -0.18, 1.3, 0.03, 0.03, "metal", IRON)
        g.box(0.0, 0.35, 0.2, 0.6, 0.12, 0.02, "plastic", 0xd8d8d0)
        # Ascher oben
        g.box(0.0, 1.14, -0.1, 0.4, 0.05, 0.14, "metal", 0x4a4e54, bevel=0.008, seg=1)
    if g.L0:
        for x in (-0.62, 0.62):
            for z in (-0.1, 0.1):
                g.cyl((x - 0.05, 0.126, z), (x - 0.05, 0.14, z), 0.012, 0.012, 6, "metal", STEEL)


def barrier_fence(g: Geo):
    """Absperrgitter (Fußgänger), 2 m lang in X; Füße quer."""
    L, H = 2.0, 1.05
    gal = 0x9ea2a8
    g.tube([V(-L / 2, 0.15, 0), V(-L / 2, H, 0), V(L / 2, H, 0), V(L / 2, 0.15, 0)], 0.013, g.n(8, 4), "metal", gal, caps=True)
    g.tube([V(-L / 2, 0.15, 0), V(L / 2, 0.15, 0)], 0.011, g.n(8, 4), "metal", gal)
    if g.L1:
        g.tube([V(-L / 2, 0.55, 0), V(L / 2, 0.55, 0)], 0.009, g.n(8, 4), "metal", gal)
    bars = {0: 15, 1: 8, 2: 4, 3: 2}[g.lod]
    for k in range(1, bars + 1):
        x = -L / 2 + k * L / (bars + 1)
        g.cyl((x, 0.15, 0), (x, H, 0), 0.007 if g.L0 else 0.011, 0.007 if g.L0 else 0.011, 4 if g.L1 else 4, "metal", gal)
    # Füße: Bügel am Boden
    for sx in (-1, 1):
        x = sx * (L / 2)
        g.tube([V(x, 0.0, -0.32), V(x, 0.0, 0.32)], 0.02, g.n(8, 4), "metal", gal)
        g.tube([V(x, 0.0, -0.28), V(x, 0.15, 0.0), V(x, 0.0, 0.28)], 0.014, g.n(8, 4), "metal", gal, caps=False)
        if g.L0:
            for z in (-0.32, 0.32):
                g.cyl((x, 0.0, z), (x, 0.0, z + (0.015 if z < 0 else -0.015)), 0.024, 0.024, 8, "rubber", RUBBER)
            g.box(x, 0.97, 0, 0.03, 0.012, 0.03, "metal", ZINC)
    if g.L0:
        # Haken zum Verbinden an den Seiten
        for sx in (-1, 1):
            g.ring(sx * (L / 2 + 0.01), 0.9, 0, 0.03, 0.006, 8, 4, "metal", gal, axis="x")


def barricade(g: Geo):
    """Baustellenbake: zwei rot-weiße Bohlen auf Füßen mit Warnleuchte; Front +Z."""
    L = 1.5
    for k, y in enumerate((0.62, 0.88)):
        g.box(0.0, y, 0.0, L, 0.2, 0.035, "plastic", 0xf2f2ee, bevel=0.008, seg=1)
        # rote Streifen als Parallelogramme auf beiden Seiten
        n = 6 if g.L1 else 4
        for i in range(n):
            x0 = -L / 2 + i * (L / n)
            if i % 2 == 0:
                continue
            w = L / n
            poly = [(x0, y - 0.1), (x0 + w, y - 0.1), (x0 + w + 0.1, y + 0.1), (x0 + 0.1, y + 0.1)]
            # Parallelogramm schräg, auf Bohlenbreite beschneiden
            poly = [(max(-L / 2, min(L / 2, px)), py) for px, py in poly]
            g.prism(poly, "xy", 0.0175, 0.0215, "plastic", 0xc8281c)
            g.prism(poly, "xy", -0.0215, -0.0175, "plastic", 0xc8281c)
    # Beine: zwei A-Rahmen aus Rohr
    for sx in (-1, 1):
        x = sx * 0.62
        g.tube([V(x, 0.0, 0.34), V(x, 0.95, 0.0), V(x, 0.0, -0.34)], 0.022, g.n(8, 4), "metal", 0xc8c8c8, caps=True)
        if g.L1:
            g.box(x, 0.012, 0.34, 0.05, 0.024, 0.14, "rubber", RUBBER, bevel=0.006, seg=1)
            g.box(x, 0.012, -0.34, 0.05, 0.024, 0.14, "rubber", RUBBER, bevel=0.006, seg=1)
            if g.L0:
                g.box(x, 0.4, 0.0, 0.03, 0.03, 0.2, "metal", 0xc8c8c8)
    # Warnleuchte oben auf einem Bügel
    if g.L1:
        g.box(0.0, 1.0, 0.0, 0.1, 0.1, 0.1, "plastic", 0x2a2a2a, bevel=0.01, seg=1)
        g.sphere(0.0, 1.08, 0.0, 0.07, 0.08, 0.07, g.n(12, 6), 5, "light", 0xffa818)
        g.cyl((0.0, 1.0, 0.0), (0.0, 0.95, 0.0), 0.02, 0.02, 6, "metal", GREY)
    else:
        g.sphere(0.0, 1.06, 0.0, 0.07, 0.08, 0.07, 6, 3, "light", 0xffa818)


def traffic_cone(g: Geo):
    """Leitkegel mit zwei hellen Bändern auf quadratischem Fuß."""
    g.box(0.0, 0.02, 0.0, 0.36, 0.04, 0.36, "rubber", 0x1a1a1a, bevel=0.012, seg=1)
    g.lathe([(0.0, 0.04), (0.14, 0.04), (0.125, 0.4), (0.04, 0.72), (0.03, 0.74), (0.0, 0.745)], g.n(14), "plastic", 0xe05a1a)
    if g.L1:
        g.lathe([(0.0787, 0.45), (0.0757, 0.52)], g.n(14), "plastic", 0xf0f0ea, caps=False)
        g.lathe([(0.0911, 0.36), (0.0847, 0.45)], g.n(14), "plastic", 0xf0f0ea, caps=False)
        # Bänder etwas außerhalb des Kegels als eigene Ringe
        g.lathe([(0.1, 0.33), (0.1, 0.4), (0.098, 0.4), (0.098, 0.33)], g.n(14), "plastic", 0xf0f0ea, caps=False)


# ----------------------------------------------------------------------------------------- Bodenplatten


def manhole(g: Geo):
    """Gullydeckel, flach (hebt sich 1,5 cm vom Boden)."""
    g.lathe([(0.0, 0.0), (0.34, 0.0), (0.34, 0.01), (0.31, 0.012), (0.0, 0.012)], g.n(24), "metal", 0x3a3c3e)
    g.lathe([(0.31, 0.011), (0.305, 0.011), (0.305, 0.016), (0.31, 0.016)], g.n(24), "metal", 0x2a2c2e, caps=False)
    if g.L0:
        # Rippenmuster: Ringe und Rauten
        for r in (0.1, 0.2, 0.28):
            g.ring(0.0, 0.0125, 0.0, r, 0.0025, 36, 3, "metal", 0x4a4c50, axis="y")
        for k in range(12):
            a = k / 12 * math.tau
            g.box(math.cos(a) * 0.15, 0.0135, math.sin(a) * 0.15, 0.1, 0.003, 0.012, "metal", 0x4a4c50, ry=-a)
        for k in range(18):
            a = k / 18 * math.tau + 0.1
            g.box(math.cos(a) * 0.24, 0.0135, math.sin(a) * 0.24, 0.06, 0.003, 0.012, "metal", 0x44464a, ry=-a)
        g.box(0.0, 0.0135, 0.0, 0.1, 0.003, 0.1, "metal", 0x56585c, ry=0.7)
    elif g.L1:
        g.ring(0.0, 0.0125, 0.0, 0.2, 0.003, 18, 3, "metal", 0x4a4c50, axis="y")


def street_drain(g: Geo):
    """Straßenablauf (Gitterrost am Bordstein), flach; lang in X."""
    g.box(0.0, 0.006, 0.0, 0.62, 0.012, 0.42, "metal", 0x3a3c3e)
    n = 7 if g.L0 else 4 if g.L1 else 2
    for i in range(n):
        z = -0.17 + i * (0.34 / max(1, n - 1))
        g.box(0.0, 0.013, z, 0.5, 0.004, 0.022, "plastic", 0x0a0a0a)
    if g.L0:
        for sx in (-1, 1):
            g.box(sx * 0.28, 0.0135, 0.0, 0.03, 0.003, 0.4, "metal", 0x56585c)


MODELS = {
    "bin240": (bin240, 2),
    "litter": (litter_bin, 2),
    "glasscont": (glass_container, 3),
    "bollard": (bollard, 2),
    "planter": (planter_round, 2),
    "planter2": (planter_flowers, 2),
    "planterbox": (planter_box, 2),
    "hydrant": (hydrant, 2),
    "mailbox": (mailbox, 2),
    "litterstation": (litter_station, 2),
    "fence": (barrier_fence, 2),
    "barricade": (barricade, 2),
    "cone": (traffic_cone, 1),
    "manhole": (manhole, 1),
    "drain": (street_drain, 1),
}
