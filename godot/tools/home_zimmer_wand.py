"""Fenster in der Schräge (Auftrag 67): Vorhänge an Ringen, Heizkörper, Dinge auf der Fensterbank. Wandnahe Stücke: Ursprung an der Wand (z = 0), vorn +z."""
import math

import numpy as np

from home_zimmer_stoff import bogen, gitter, normals
from shopkit import Shop, mix, rot, rrect

STOFF, WEISS = "#ddd9ce", "#e6e5de"


def vorhang():
    """Beide Bahnen samt Stange. y = 0 ist die Mitte der Stange, sie liegt 8 cm vor der Wand; die Bahnen hängen 2,86 m tief."""
    p = Shop("wz_vorhang", ground=False, ao=0.10)
    p.wear = 0.0
    z0 = 0.080
    p.rod("eisen", (-0.955, 0, z0), (0.955, 0, z0), 0.012, "#2b2b2d", sides=14)
    for s in (-1, 1):
        p.lathe("eisen", [(0, -0.006), (0.014, -0.006), (0.015, 0.0), (0.011, 0.004), (0.019, 0.016), (0.021, 0.026), (0.015, 0.038), (0, 0.042)] if s > 0 else [(0, -0.042), (0.015, -0.038), (0.021, -0.026), (0.019, -0.016), (0.011, -0.004), (0.015, 0.0), (0.014, 0.006), (0, 0.006)],
                "#2b2b2d", seg=16, axis="x", center=(s * 0.955, 0, z0))
        x = s * 0.93                                                        # Halter
        p.lathe("eisen", [(0.022, 0), (0.022, 0.004), (0.008, 0.006), (0.006, 0.010), (0.006, z0)], "#2b2b2d", seg=12, axis="z", center=(x, -0.016, 0))
        p.box("eisen", (x, -0.014, z0), (0.012, 0.012, 0.032), "#2b2b2d", bevel=0.003)
        falten, nu, nv = 7, 50, 7
        g, tri = gitter(nu, nv)
        u, v = g[:, 0], g[:, 1]
        a = u * falten * math.tau
        breit = 0.33 + 0.02 * np.sin(v * 2.4)
        x = s * (0.618 + u * breit + 0.007 * np.sin(a * 2 + 1) * (0.3 + v))
        z = z0 + 0.004 + np.cos(a) * (0.016 + 0.010 * v) * (1 + 0.25 * np.sin(u * 11 + 1.2)) + 0.004 * np.sin(v * 7 + u * 5)
        y = -0.031 - v * 2.829 - 0.006 * (1 - np.cos(a)) * (1 - v) ** 6
        q = np.column_stack([x, y, z])
        n = normals(q, tri)
        if n[:, 2].sum() < 0:
            tri = tri[:, [0, 2, 1]]
            n = -n
        hell = 1 - 0.09 * (1 - np.cos(a)) / 2                                # Tiefe der Falten etwas dunkler
        from shopkit import srgb
        c = np.array(srgb(STOFF)) * hell[:, None]
        p.add("stoff_fein", q + n * 0.001, n, tri, c)
        p.add("stoff_fein", q - n * 0.001, -n, tri[:, [0, 2, 1]], c * 0.94)
        for k in range(falten + 1):                                         # ein Ring je Falte, die vorn liegt
            xx = s * (0.618 + k / falten * 0.33)
            ring = [(xx, -0.0045 + 0.0195 * math.cos(b), z0 + 0.0195 * math.sin(b)) for b in np.linspace(0, math.tau, 11)]
            p.tube("eisen", ring, 0.0022, "#3a3a3d", sides=4, cap=False)
            p.rod("eisen", (xx, -0.024, z0 + 0.0005), (xx, -0.040, z0 + 0.014), 0.0016, "#3a3a3d", sides=5)
    return p


def heizkoerper():
    """Gliederheizkörper, elf Glieder; y = 0 ist der Boden, Rohre gehen hinein. Thermostat rechts oben."""
    p = Shop("wz_heizkoerper", ao=0.10)
    p.wear = 0.12
    unten, oben, z0, z1 = 0.145, 0.700, 0.046, 0.102
    for i in range(11):
        x = -0.40 + i * 0.08
        for z in (z0, z1):
            p.tube("lack", bogen([(x, unten + 0.030, z), (x, unten + 0.09, z), (x, oben - 0.09, z), (x, oben - 0.030, z)], 1), [0.021, 0.0165, 0.0165, 0.021], WEISS, sides=8, cap=False)
        for y in (unten, oben):                                             # Köpfe
            s = 1 if y == oben else -1
            p.box("lack", (x, y - s * 0.020, (z0 + z1) / 2), (0.050, 0.040, 0.100), WEISS, bevel=0.012, n=1)
    for y in (unten + 0.020, oben - 0.020):
        p.rod("lack", (-0.44, y, 0.074), (0.44, y, 0.074), 0.0175, WEISS, sides=12)
    for s in (-1, 1):                                                       # Halter an der Wand
        for y in (0.22, 0.62):
            p.box("lack", (s * 0.32, y, 0.032), (0.022, 0.030, 0.064), WEISS, bevel=0.003)
    # Ventil und Thermostat, Vorlauf; Rücklauf auf derselben Seite
    y = oben - 0.020
    p.rod("messing", (0.43, y, 0.074), (0.468, y, 0.074), 0.0125, "#b9bdc0", sides=12)
    p.lathe("chrom", [(0, -0.022), (0.014, -0.022), (0.016, -0.018), (0.016, 0.014), (0.013, 0.018), (0, 0.018)], "#b9bdc0", seg=14, center=(0.475, y, 0.074))
    p.lathe("plastik", [(0.012, 0.0), (0.019, 0.006), (0.0215, 0.012), (0.0215, 0.052), (0.019, 0.060), (0, 0.062)], "#e4e2da", seg=20, axis="z", center=(0.475, y, 0.086))
    for k in range(3):
        p.lathe("matt", [(0.0218, 0.024 + k * 0.008), (0.0218, 0.0262 + k * 0.008)], "#a7a59d", seg=20, axis="z", center=(0.475, y, 0.086))
    p.tube("lack", [(0.475, y - 0.020, 0.074), (0.475, 0.10, 0.074), (0.475, -0.02, 0.074)], 0.0095, WEISS, sides=10)
    yu = unten + 0.020
    p.tube("lack", bogen([(0.43, yu, 0.074), (0.446, yu, 0.0745), (0.452, yu - 0.010, 0.0745), (0.4525, 0.06, 0.0745), (0.4525, -0.02, 0.0745)], 2), 0.0085, WEISS, sides=8)
    for x, z in ((0.475, 0.074), (0.4525, 0.0745)):
        p.lathe("plastik", [(0.017, 0), (0.017, 0.003), (0.009, 0.008)], "#dcdad2", seg=14, center=(x, 0, z))
    p.rod("chrom", (-0.44, y, 0.074), (-0.452, y, 0.074), 0.0075, "#b9bdc0", sides=10)
    return p


def bank():
    """Auf der Fensterbank (y = 0): rote Schachtel, Zettelstapel, schwarze Box; Ursprung Mitte der Bank, vorn +z ins Zimmer."""
    p = Shop("wz_fensterbank", ao=0.04)
    p.wear = 0.1
    p.box("karton", (0.25, 0.028, 0), (0.198, 0.056, 0.138), "#a8322b", bevel=0.002)
    p.box("karton", (0.25, 0.058, 0), (0.203, 0.024, 0.143), "#b23a31", bevel=0.002)
    for k, a in enumerate((0, 2, -1.5, 1)):
        p.box("papier", (0.02 + 0.002 * k, 0.0016 + k * 0.003, 0), (0.235, 0.0028, 0.165), "#e2ded2", n=0, turn=rot(a))
    p.box("plastik", (-0.36, 0.150, 0), (0.13, 0.292, 0.13), "#212123", bevel=0.008, n=2)
    for x in (-0.05, 0.05):
        p.box("gummi", (-0.36 + x, 0.003, 0), (0.016, 0.006, 0.10), "#111112", n=0)
    p.box("matt", (-0.36, 0.150, 0.0655), (0.114, 0.272, 0.002), "#19191b", n=0)
    for y, r in ((0.105, 0.043), (0.215, 0.026)):
        p.lathe("gummi", [(r, 0), (r, 0.003), (r * 0.86, 0.004), (r * 0.72, 0.001)], "#2b2b2e", seg=20, axis="z", center=(-0.36, y, 0.066))
        p.lathe("matt", [(r * 0.72, 0.001), (r * 0.3, 0.0004), (r * 0.25, 0.004), (0, 0.0055)], "#404044", seg=20, axis="z", center=(-0.36, y, 0.066))
    return p


BUILD = [vorhang, heizkoerper, bank]
