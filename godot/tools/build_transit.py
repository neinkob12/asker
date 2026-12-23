"""Baut Stadtbahn und Bus: gewölbte Fronten, Fenster und Türen in Gummi, Dachgeräte, innen begehbar mit Sitzen und Haltestangen.

    python3 godot/tools/build_transit.py [--ziel=ORDNER]     (mit --ziel landet alles dort, auch transit_layout.json)

Schreibt nach `assets/vehicles/`:
  tram_nf_cab.glb, tram_nf_mid.glb, bus_solo.glb   Knoten `Body` (nah, innen und außen), `ShutL`/`ShutR` (geschlossene Türblätter
                                                   links und rechts), `Far` (grob, Türen zu, Fenster undurchsichtig)
  transit_leaf_tram.glb, transit_leaf_bus.glb      ein Türblatt (für die offenen Türen, bewegt `transit_vehicle.gd`)
  transit_bellows.glb                              Faltenbalg (knickt im Shader)
  transit_wheel.glb                                Rad des Busses (sichtbare Seite +x)
und nach `data/transit_layout.json` dieselben Maße für die Begehbarkeit: Boden, Türen, Sitze, Stehplätze, Hindernisse. So passt
das Bild immer zu dem, was man betreten kann.

Koordinaten je Teil: vorn ist −z, rechts +x, y hoch, Mitte des Teils im Ursprung. Im Layout: `x` rechts, `d` Meter hinter der Nase.
Die Bausteine (Wand, Front, Sitz, Türblatt …) und die Farben mit ihrer Leuchtkennung stehen in `transit_kit.py`. Keine Logos; Linie und
Ziel schreibt das Spiel auf die schwarzen Anzeigen: Wo `transit_vehicle.gd` Schrift hinsetzt, muss die Fläche knapp dahinter liegen.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import Polygon, box as rect

from bike_kit import turned
from car_kit import loft, revolve, rounded, tube, unit
from glb import Node, Writer
from transit_kit import (BELLOW_D, BELLOW_L, BLACK, BODY, BRAKE, DARK, G, GLASS, HEAD, I_CUSH, I_CUSH2, I_DARK, I_FLOOR, I_POLE,
                         I_FLOOR2, I_SHELL, I_WALL, I_YEL, A_IN, A_LAMP, FAR_FRONT, MIRROR, ORANGE, REAR, RED, RED_D, ROOF, RUBBER, RUST, SEAM, STEEL,
                         UNIT, UNIT2, WHITE, Fit, Front, Skin, Spec, bus_wheel, col, door_frame, pole, rail, rail_wheel, roof_unit, row, screen,
                         seat, shell, shut_doors, side_wall, single_leaf)

import shopkit
import transit_bilder
import transit_inside

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "assets" / "vehicles"
LAYOUT = HERE.parent / "data" / "transit_layout.json"
for arg in sys.argv[1:]:
    if arg.startswith("--ziel="):
        OUT = Path(arg.split("=", 1)[1])
        LAYOUT = OUT / "transit_layout.json"

TRAM = Spec(hw=1.44, inner=1.35, floor=0.30, ceil=2.46, skirt=0.20, belt=1.02, wtop=2.18, shoulder=2.62, roof=2.98, roof_x=1.16,
            door_w=1.30, door_top=2.26, wall_top=2.56, tuck=0.03, apron=True, win_lo=0.0, win_hi=0.0, win_r=0.10, win_seg=2)
BUS = Spec(hw=1.275, inner=1.19, floor=0.33, ceil=2.52, skirt=0.24, belt=1.02, wtop=2.24, shoulder=2.66, roof=2.98, roof_x=1.06,
           door_w=1.24, door_top=2.30, wall_top=2.60, tuck=0.05, apron=False, win_lo=0.035, win_hi=0.05, win_r=0.06, win_seg=1)


# Der Bahnsteig liegt 0,60 m über der Fahrbahn (tools/stops.py, PLATFORM_TOP), also sitzt der ganze Aufbau der Bahn LIFT höher, als er
# gezeichnet ist (Auftrag 63). Schürze und Bug werden dafür nach unten länger, Fahrwerke und Fahrdraht bleiben, wo sie sind.
LIFT = 0.30
LIFT_FROM, WIRE_TOP = 3.5, 5.46      # ab hier steht nur noch der Stromabnehmer: er wird flacher, bis er am Draht wieder passt


def raised(m, under=None):
    """Hebt ein fertiges Netz der Bahn um LIFT an; `under` (Fahrwerke) kommt unverändert dazu."""
    for s in m.mats.values():
        for k, p in enumerate(s["pos"]):
            up = np.interp(p[..., 1], (TRAM.skirt, TRAM.floor, LIFT_FROM, WIRE_TOP), (0.0, LIFT, LIFT, 0.0))
            s["pos"][k] = np.stack([p[..., 0], p[..., 1] + up, p[..., 2]], axis=-1)      # neue Felder: manche teilen sich mehrere Netze
    if m.room is not None:
        raised(m.room)
    for s in under.mats.values() if under is not None else ():
        for p, n, c in zip(s["pos"], s["nrm"], s["col"]):
            m.raw(s["m"], p, n, c)
    return m


def poly(*pts, r=0.0):
    return rounded(pts, r) if r else Polygon(pts)


def paint(front, fields, base):
    """Felder der Front der Reihe nach vergeben: jedes nimmt sich seinen Platz, der Rest bekommt `base`."""
    rest = front.domain()
    for region, color in fields:
        r = region.intersection(rest)
        rest = rest.difference(r)
        if color is not None and not r.is_empty:
            front.patch.fill(BODY, r, color)
    front.patch.fill(BODY, rest, base)


# ----------------------------------------------------------------------------------------------- Bahn

CAB_LEN, MID_LEN = 12.6, 3.8            # zwei lange Endteile, kurzes Mittelteil (Fotos): 29,0 m je Wagen
BELLOW = 0.38                           # so weit endet der Kasten vor dem Gelenk
TRAM_PLAN = [(0.0, 0.0), (0.34, 0.025), (0.62, 0.10), (0.84, 0.28), (0.96, 0.62), (1.0, 1.10), (1.0, 1.95)]
TRAM_BACK = [(0.12, 0.20), (0.22, 0.06), (0.62, 0.0), (0.98, 0.02), (2.12, 0.34), (2.50, 0.46), (2.74, 0.62), (2.90, 0.92), (2.98, 1.30)]
TRAM_NOSE = 1.95
TRAM_DOORS = (5.35, 9.62)               # je Endteil zwei Doppeltüren


def bogie(m, z, far=False):
    """Drehgestell: Rahmen, zwei Achsen, vier Räder, Federn, Magnetschiene."""
    for dz in (-0.9, 0.9):
        for side in (-1, 1):
            rail_wheel(m, side * 0.80, 0.33, z + dz, 0.31, 0.13, side, 8 if far else 10)
            if not far:
                m.box(side * 0.90, side * 1.06, 0.24, 0.42, z + dz - 0.11, z + dz + 0.11, STEEL)
        if not far:
            m.tube([(-0.8, 0.33, z + dz), (0.8, 0.33, z + dz)], 0.06, DARK, 6, False)
    for side in (-1, 1):
        m.box(side * 0.92, side * 1.04, 0.26, 0.42, z - 1.2, z + 1.2, DARK)
        if not far:
            m.box(side * 0.94, side * 1.02, 0.10, 0.20, z - 0.42, z + 0.42, RUST)
            m.tube([(side * 0.98, 0.40, z), (side * 0.98, 0.54, z)], 0.09, STEEL, 8)


def tram_front(m, z0, far):
    sp = TRAM
    us = (0, 1, 2, 3, 4, 5, 6) if far else (0, 1, 1.5, 2, 2.5, 3, 3.5, 4, 5, 6)
    arc = [sp.shoulder + 0.5 * k / 4 for k in range(1, 5)]
    vs = [0.12, 0.22, 0.62, 0.98, 2.12, 2.50, sp.shoulder] + ([2.87, 3.12] if far else arc)
    if not far:
        vs = sorted(vs + [0.30, 1.55])
    fr = Front(m, sp, TRAM_PLAN, TRAM_BACK, z0, -1, us, vs)
    # Weiße Maske mit rotem Mittelteil, das nach unten spitz zuläuft; hohe Scheibe und Anzeige in einem schwarzen Feld
    lamps = poly((1.45, 0.665), (3.05, 0.665), (3.15, 0.835), (1.30, 0.835), r=0.07)
    screen_ = poly((-3, 1.05), (2.92, 1.05), (3.0, 2.08), (-3, 2.08), r=0.09)
    shield = poly((-3.1, 0.975), (3.10, 0.975), (3.18, 2.53), (-3.1, 2.53), r=0.10)
    quarter = poly((4.10, 1.06), (4.92, 1.06), (4.92, 2.04), (4.10, 2.04), r=0.08)
    dwin = poly((5.24, 1.16), (5.78, 1.16), (5.78, 2.04), (5.24, 2.04), r=0.07)
    mask = poly((0.40, 0.60), (4.0, 0.60), (4.0, 0.975), (1.30, 0.975), (0.62, 0.70))
    tail = poly((2.22, 0.475), (2.86, 0.475), (2.86, 0.565), (2.22, 0.565), r=0.03)
    stop = poly((3.00, 0.475), (3.44, 0.475), (3.44, 0.565), (3.00, 0.565), r=0.03)
    win = screen_.union(quarter).union(dwin)
    if far:
        paint(fr, [(rect(0, 0.12, 6, 0.22), DARK), (rect(-1, 0.98, 3, 2.12), FAR_FRONT), (rect(4, 0.98, 5, 2.06), FAR_FRONT), (rect(-1, 2.12, 3, 2.50), BLACK),
                   (rect(1, 0.62, 4, 0.98), WHITE), (rect(5.2, 1.12, 5.8, 2.06), BLACK)], RED)
        for a in (1.6, 2.3, 2.8):
            fr.lamp(a, 0.74, 0.055, HEAD, DARK, 6)
        fr.patch.fill(BODY, tail, REAR, 0.012)
        fr.patch.fill(BODY, stop, BRAKE, 0.012)
        fr.roof(ROOF)
        m.box(-0.28, 0.28, 0.16, 0.36, z0 - 0.02, z0 + 0.12, DARK)
        return fr
    paint(fr, [(win, None), (lamps, BLACK), (tail, None), (stop, None), (poly((2.12, 0.455), (3.54, 0.455), (3.54, 0.585), (2.12, 0.585), r=0.04), BLACK),
               (rect(0, 0.12, 6, 0.21), DARK), (rect(0, 0.425, 5.2, 0.440), RED_D),
               (quarter.buffer(0.045), BLACK), (dwin.buffer(0.04), BLACK),
               (rect(5.094, 0.32, 5.108, 2.42), RED_D), (rect(5.888, 0.32, 5.902, 2.42), RED_D), (rect(5.108, 2.406, 5.888, 2.42), RED_D),
               (shield, BLACK), (mask, WHITE)], RED)
    fr.glass(win)
    fr.patch.walls(BODY, win, 0.03, RUBBER, lambda a, b: abs(a[0]) + abs(b[0]) < 1e-6)
    fr.inside(rect(0, 0.30, 6, sp.shoulder).difference(win), (0, 2, 3, 4, 6), (0.12, 0.98, 2.12, 2.62))
    fr.patch.fill(BODY, tail, REAR, 0.004)
    fr.patch.fill(BODY, stop, BRAKE, 0.004)
    for a in (1.66, 2.22, 2.74):                               # je drei runde Scheinwerfer in einer Linie
        fr.lamp(a, 0.75, 0.050, HEAD)
    fr.patch.ribbon(BODY, [(a, 0.31) for a in (0, 1, 1.5, 2, 2.5, 3)], 0.05, DARK, 0.012, thick=0.012)       # Rammleiste
    fr.roof(ROOF)
    # großer Wischer mit Doppelarm, Sockel, Blatt an der Scheibe
    p0, p1 = fr.on(0.35, 0.99, 0.02), fr.on(1.10, 1.62, 0.035)
    m.tube([p0, p1], [0.016, 0.010], BLACK, 5)
    m.tube([fr.on(0.62, 0.99, 0.02), fr.on(1.16, 1.60, 0.035)], 0.007, BLACK, 4)
    m.tube([fr.on(1.05, 1.16, 0.012), fr.on(1.11, 1.62, 0.018), fr.on(1.22, 2.05, 0.012)], 0.011, BLACK, 4)
    m.add(turned([(0, 0.035), (0.03, 0.028), (0.03, 0.0)], fr.on(0.35, 0.99, 0.0), (0, 0.1, -1), 8), BLACK, 40)
    # Kupplungsklappe, Griffstangen, Typfeld bleibt leer
    m.soft(-0.28, 0.28, 0.16, 0.36, z0 - 0.02, z0 + 0.12, DARK, 0.03)
    m.box(-0.24, 0.24, 0.255, 0.265, z0 - 0.024, z0 - 0.018, STEEL, ("+z", "-x", "+x"))
    for sx in (-1, 1):
        zc = z0 + 0.92
        m.tube([(sx * 1.38, 2.38, zc + 0.10), (sx * 1.50, 2.385, zc + 0.02), (sx * 1.60, 2.33, zc - 0.02)], 0.022, BLACK, 6, True, 2)
        m.soft(sx * 1.545, sx * 1.66, 1.82, 2.35, zc - 0.075, zc + 0.02, BLACK, 0.030, 1)
        m.panel(rect(min(sx * 1.565, sx * 1.645), 1.86, max(sx * 1.565, sx * 1.645), 2.31), lambda u, v: (u, v, zc + 0.0215), (0, 0, 1), MIRROR)
        # Fahrertür: Griff und Trittstufe
        m.soft(sx * sp.hw, sx * (sp.hw + 0.026), 0.98, 1.02, z0 + 1.25, z0 + 1.40, BLACK, 0.010, 2)
        m.tube([(sx * sp.hw, 0.62, z0 + 1.10), (sx * (sp.hw + 0.05), 0.66, z0 + 1.10), (sx * (sp.hw + 0.05), 1.38, z0 + 1.10), (sx * sp.hw, 1.42, z0 + 1.10)], 0.013, STEEL, 5, False)
    return fr


def seams(m, sp, side, z0, z1, ys, zs, color=SEAM):
    """Fugen der Schürzenklappen und kleine Seitenleuchten (nur Striche auf der Außenhaut)."""
    x = side * (sp.hw + 0.002)
    for y in ys:
        m.panel(rect(z0, y, z1, y + 0.009), lambda z, v: (x, v, z), (side, 0, 0), color)
    for z in zs:
        m.panel(rect(z, sp.floor, z + 0.009, ys[0]), lambda u, v: (x, v, u), (side, 0, 0), color)


def cush(z, behind, reach=0.75):
    """Polsterfarbe einer Reihe: rot für die Vorrangplätze gleich hinter einer Tür (`behind` = hintere Türkanten), sonst petrol."""
    return I_CUSH if any(0.1 < z - e < reach for e in behind) else I_CUSH2


def tram_cab(far=False):
    m, fit = Skin(not far), Fit()
    sp = TRAM
    z0 = -CAB_LEN / 2
    ze = CAB_LEN / 2 - BELLOW
    tram_front(m, z0, far)
    zn = z0 + TRAM_NOSE
    w = sp.door_w / 2
    d1, d2 = z0 + TRAM_DOORS[0], z0 + TRAM_DOORS[1]
    walls = ((zn, d1 - w, [(z0 + 2.20, z0 + 3.28), (z0 + 3.44, z0 + 4.52)]), (d1 + w, d2 - w, [(z0 + 6.18, z0 + 7.38), (z0 + 7.58, z0 + 8.78)]),
             (d2 + w, ze, [(z0 + 10.46, z0 + 11.70)]))
    for side in (-1, 1):
        for a, b, wins in walls:
            side_wall(m, sp, side, a, b, wins, far=far)
            if not far:
                n = max(1, round((b - a) / 1.0))
                seams(m, sp, side, a + 0.04, b - 0.04, (0.55,), [a + (b - a) * k / n for k in range(1, n)])
                m.panel(rect((a + b) / 2 + 0.2, 0.42, (a + b) / 2 + 0.30, 0.46), lambda u, v: (side * (sp.hw + 0.005), v, u), (side, 0, 0), ORANGE)
        for d in (d1, d2):
            door_frame(m, sp, side, d - w, d + w, WHITE, far)
        # Zielanzeige als dunkles Feld oben im ersten Fenster
        m.box(side * (sp.hw - 0.012), side * (sp.hw + 0.0065), 1.90, 2.14, z0 + 2.24, z0 + 3.24, BLACK)
    fit.doors += [d1, d2]
    shell(m, sp, zn, ze, far, gaps=((zn, z0 + 3.0), (z0 + 5.4, z0 + 6.4), (z0 + 8.2, z0 + 9.2), (z0 + 11.2, ze)))
    under = Skin()
    bogie(under, z0 + 3.25, far)
    # Dachgeräte: Klima mit Lüftern, Umrichter, Kabelkanal
    roof_unit(m, sp, 0.80, z0 + 3.0, z0 + 5.4, 0.32, UNIT, 3, True, far)
    roof_unit(m, sp, 0.66, z0 + 6.4, z0 + 8.2, 0.24, UNIT2, 0, True, far)
    roof_unit(m, sp, 0.80, z0 + 9.2, z0 + 11.2, 0.30, UNIT, 2, True, far)
    if far:
        end_ring(m, sp, ze, 1)
        return raised(m, under), fit
    m.box(-0.86, -0.70, sp.roof - 0.02, sp.roof + 0.10, z0 + 5.4, z0 + 9.2, STEEL, ("-y",))
    m.tube([(0.5, sp.roof + 0.06, z0 + 8.1), (0.62, sp.roof + 0.07, z0 + 8.7), (0.5, sp.roof + 0.06, z0 + 9.3)], 0.03, DARK, 6, False, 3)
    m.add(turned([(0, 0.05), (0.05, 0.04), (0.16, 0.022), (0.17, 0.0)], (0.35, sp.roof, z0 + 2.45), (0, 1, 0), 8), DARK, 50)     # Antenne
    end_ring(m, sp, ze, 1)
    cabin(m, fit, sp, z0 + 2.12, z0 + 0.95, z0)
    for side in (-1, 1):
        for k, z in enumerate((2.85, 3.68)):
            row(m, fit, sp, side, z0 + z, 1, cush(z0 + z, (d1 + w, d2 + w)))
        screen(m, fit, sp, side, d1 - w - 0.10)
        screen(m, fit, sp, side, d1 + w + 0.10)
        for k, z in enumerate((6.70, 7.52, 8.34)):
            row(m, fit, sp, side, z0 + z, 1, cush(z0 + z, (d1 + w, d2 + w)))
        screen(m, fit, sp, side, d2 - w - 0.10)
        rail(m, sp, side * 0.52, z0 + 2.4, ze - 0.2)
        pole(m, sp, side * 0.66, d2 + w + 0.05, True)
    for k, z in enumerate((10.98, 11.78)):
        row(m, fit, sp, 1, z0 + z, 1, cush(z0 + z, (d1 + w, d2 + w)))
    # Mehrzweckfläche: Lehne und Stange
    m.note("lean", -1, z0 + 10.5, z0 + 12.0)
    m.soft(-sp.inner - 0.01, -sp.inner + 0.10, sp.floor + 0.72, sp.floor + 0.92, z0 + 10.55, z0 + 11.95, I_CUSH2, 0.03, 2)
    m.tube([(-sp.inner, sp.floor + 1.05, z0 + 10.5), (-sp.inner + 0.07, sp.floor + 1.05, z0 + 10.55), (-sp.inner + 0.07, sp.floor + 1.05, z0 + 11.95),
            (-sp.inner, sp.floor + 1.05, z0 + 12.0)], 0.018, I_POLE, 6, False)
    # Entwerter an der Stange der zweiten Tür
    m.note("validator", 0.66, d2 + w + 0.05, -1)
    m.soft(0.60, 0.72, sp.floor + 0.95, sp.floor + 1.17, d2 + w - 0.02, d2 + w + 0.03, I_YEL, 0.02, 2)
    for x, d in ((-0.95, 10.8), (-0.95, 11.5), (0.0, 11.2), (0.0, 7.1), (0.0, 8.6), (-0.4, 5.3), (0.5, 5.6), (0.0, 3.4), (-0.5, 9.6), (0.4, 9.9)):
        fit.stands.append((x, z0 + d))
    return raised(m, under), fit


def end_ring(m, sp, z, side):
    """Stirnfläche des Kastens am Gelenk (Rahmen um den Durchgang)."""
    arc = [sp.arc(k / 4)[:2] for k in range(5)]
    outer = [(sp.hw, sp.skirt)] + arc + [(-x, y) for x, y in arc[::-1]] + [(-sp.hw, sp.skirt)]
    hole = rounded([(-0.98, 0.0), (0.98, 0.0), (0.98, 2.30), (-0.98, 2.30)], 0.12)
    m.note("ring", z, side)
    m.panel(Polygon(outer).difference(hole), lambda x, y: (x, y, z), (0, 0, side), RUBBER, BODY, I_WALL)


def cabin(m, fit, sp, zp, zseat, z0):
    """Fahrerraum der Bahn: Trennwand bei zp mit Tür, Pult mit drei Bildschirmen vor zseat, Sitz, Fahrhebel."""
    m.note("cabin", zp, zseat, z0)
    m.indoor = True
    x, f = sp.inner, sp.floor
    k = lambda u, v: (u, v, zp)                                # noqa: E731
    door = rounded([(-0.33, f + 0.98), (0.37, f + 0.98), (0.37, f + 1.72), (-0.33, f + 1.72)], 0.05)
    left = rounded([(-x + 0.06, f + 0.98), (-0.42, f + 0.98), (-0.42, f + 1.72), (-x + 0.06, f + 1.72)], 0.05)
    right = rounded([(0.46, f + 0.98), (x - 0.06, f + 0.98), (x - 0.06, f + 1.72), (0.46, f + 1.72)], 0.05)
    m.panel(rect(-x, f, x, sp.wall_top).difference(door).difference(left).difference(right), k, (0, 0, 1), I_DARK, BODY, I_DARK)
    for g in (door, left, right):
        m.panel(g, k, (0, 0, 1), G, GLASS, G)
    for xx in (-0.375, 0.415):
        m.box(xx - 0.015, xx + 0.015, f, f + 1.78, zp, zp + 0.022, I_SHELL, ("-y", "-z"))
    m.soft(0.27, 0.31, f + 0.90, f + 1.04, zp + 0.01, zp + 0.06, I_POLE, 0.012, 1)
    m.soft(-0.65, 0.65, f + 1.79, f + 2.07, zp - 0.005, zp + 0.05, BLACK, 0.012, 0)      # Anzeige innen (nächster Halt)
    zn = z0 + 0.35
    m.face([(-x * 0.9, f, zn), (x * 0.9, f, zn), (x, f, zp), (-x, f, zp)], (0, 1, 0), I_DARK)
    prof = [(0.36, 0.0), (0.62, 0.0), (0.66, 0.55), (0.88, 0.62), (0.88, 0.68), (0.62, 0.74), (0.55, 0.90), (0.46, 0.92), (0.36, 0.80)]
    pts = [[(sx, f + b, z0 + a) for a, b in prof] for sx in (-0.95, 0.95)]
    m.add(loft(pts), I_DARK, 25)
    for i in range(3):
        c = -0.42 + i * 0.30
        m.face([(c, f + 0.755, z0 + 0.624), (c + 0.24, f + 0.755, z0 + 0.624), (c + 0.24, f + 0.885, z0 + 0.567), (c, f + 0.885, z0 + 0.567)], (0, 0.4, 1),
               col(60, 110, 120, A_LAMP) if i == 1 else col(26, 40, 46, A_LAMP))
    m.tube([(0.62, f + 0.68, z0 + 0.80), (0.62, f + 0.80, z0 + 0.76)], 0.016, STEEL, 6)
    m.soft(0.585, 0.655, f + 0.78, f + 0.82, z0 + 0.73, z0 + 0.79, BLACK, 0.014, 0)
    m.soft(-0.25, 0.25, f + 0.37, f + 0.48, zseat - 0.05, zseat + 0.40, I_DARK, 0.04, 0)
    m.soft(-0.24, 0.24, f + 0.46, f + 1.15, zseat + 0.385, zseat + 0.47, I_DARK, 0.035, 0)
    m.tube([(0, f, zseat + 0.18), (0, f + 0.38, zseat + 0.18)], 0.06, STEEL, 8, False)
    m.indoor = False
    fit.solids.append((-x, x, z0 - 1.0, zp + 0.05))


def tram_mid(far=False):
    """Kurzes Mittelteil zwischen den Faltenbälgen: ein schmales hohes Fenster je Seite, Drehgestell, Stromabnehmer."""
    m, fit = Skin(not far), Fit()
    sp = TRAM
    ze = MID_LEN / 2 - BELLOW
    for side in (-1, 1):
        side_wall(m, sp, side, -ze, ze, [(-0.34, 0.34)], far=far)
        if not far:
            seams(m, sp, side, -ze + 0.04, ze - 0.04, (0.55,), (-0.5, 0.5))
    shell(m, sp, -ze, ze, far)
    under = Skin()
    bogie(under, 0.0, far)
    yb, ytop = sp.roof + 0.26, 5.46
    for sx in (-1, 1):
        m.box(sx * 0.46, sx * 0.54, yb - 0.03, yb + 0.03, -1.4, 1.2, DARK)
        if not far:
            for z in (-1.3, 1.1):                             # Isolatoren mit Rippen
                m.add(turned([(0, 0.075), (0.08, 0.045), (0.09, 0.075), (0.17, 0.045), (0.18, 0.07), (0.24, 0.04)], (sx * 0.5, sp.roof, z), (0, 1, 0), 6),
                      col(120, 60, 40), 30)
    # Einholm: Unterarm nach hinten, Oberarm nach vorn zur Wippe
    n = 5 if far else 8
    knee = (0.0, yb + 1.05, 1.75)
    m.tube([(-0.46, yb, -0.95), (0.46, yb, -0.95)], 0.045, DARK, n)
    m.tube([(0, yb, -0.95), knee], [0.058, 0.045], DARK, n)
    for sx in (-1, 1):
        m.tube([(sx * 0.05, knee[1], knee[2]), (sx * 0.30, ytop - 0.08, -0.25)], 0.028, DARK, 5 if far else 6)
        if not far:
            m.tube([(sx * 0.30, yb + 0.02, -0.86), (sx * 0.30, yb + 0.02, 0.10)], 0.035, STEEL, 8)          # Hubfedern
            m.tube([(sx * 0.30, yb + 0.02, 0.10), (sx * 0.30, yb + 0.02, 0.75)], 0.015, STEEL, 5)
    if not far:
        m.tube([(0.12, yb, -0.45), (0.02, knee[1] - 0.12, knee[2] + 0.1)], 0.022, STEEL, 6)
        m.tube([(-0.09, knee[1], knee[2]), (0.09, knee[1], knee[2])], 0.055, STEEL, 8)
        m.tube([(-0.32, ytop - 0.09, -0.25), (0.32, ytop - 0.09, -0.25)], 0.022, STEEL, 6)
        for sx in (-1, 1):
            m.box(sx * 0.30 - 0.015, sx * 0.30 + 0.015, ytop - 0.09, ytop - 0.045, -0.42, -0.08, STEEL)
        m.soft(0.15, 0.60, sp.roof - 0.01, sp.roof + 0.16, 0.30, 0.95, UNIT, 0.03)
        m.tube([(0.35, sp.roof + 0.15, 0.6), (0.42, yb, 0.4)], 0.018, DARK, 5, False)
    for z in (-0.40, -0.10):
        m.box(-0.72, 0.72, ytop - 0.05, ytop, z - 0.03, z + 0.03, DARK)
        for sx in (-1, 1):
            m.tube([(sx * 0.72, ytop - 0.03, z), (sx * 0.84, ytop - 0.07, z), (sx * 0.92, ytop - 0.20, z)], 0.022, DARK, 4 if far else 6)
    end_ring(m, sp, ze, 1)
    end_ring(m, sp, -ze, -1)
    if far:
        return raised(m, under), fit
    for side in (-1, 1):
        row(m, fit, sp, side, -0.72, -1, I_CUSH2)
        row(m, fit, sp, side, 0.72, 1, I_CUSH2)
        rail(m, sp, side * 0.52, -ze + 0.1, ze - 0.1, straps=False)
    fit.stands.append((0.0, 0.0))
    return raised(m, under), fit


def bellows():
    """Faltenbalg, 2 × BELLOW lang, um den Ursprung; `transit_vehicle.gd` knickt ihn im Shader (z = Anteil −1..1 mal halbe Länge)."""
    m = Skin()
    sp = TRAM
    n = 9
    L = BELLOW + 0.01

    def ring(k):
        z = -L + 2 * L * k / n
        i = 0.03 if k % 2 == 0 else 0.11
        half = [(sp.hw - i, sp.skirt - 0.05 + 0.06 + i * 0.5)] + [(x - i * (1 - 0.6 * t), y - i * t) for t in (0.0, 0.35, 0.7, 1.0) for x, y in [sp.arc(t)[:2]]]
        return [np.array([x, y, z]) for x, y in half] + [np.array([-x, y, z]) for x, y in half[::-1]]

    for k in range(n):
        a, b = ring(k), ring(k + 1)
        t = []
        for i in range(len(a) - 1):
            c = (a[i] + a[i + 1]) / 2 - np.array([0, 1.5, 0])
            c[2] = 0
            q = [a[i], a[i + 1], b[i + 1], b[i]]
            nn = np.cross(q[1] - q[0], q[2] - q[0])
            q = q if float(nn @ c) > 0 else q[::-1]
            t += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
        m.add(t, BELLOW_L if k % 2 else BELLOW_D, 40)
        m.add([p[::-1] for p in t], col(120, 122, 126, A_IN) if k % 2 else col(92, 94, 98, A_IN), 40)
    # Drehscheibe im Boden mit Riffelkante
    f = sp.floor
    r = 0.98
    seg = 16
    pts = [(math.cos(2 * math.pi * k / seg) * r, math.sin(2 * math.pi * k / seg) * min(r, L)) for k in range(seg)]
    disc = Polygon(pts)
    m.panel(disc.difference(disc.buffer(-0.03)), lambda u, v: (u, f + 0.003, v), (0, 1, 0), I_YEL)
    m.panel(disc.buffer(-0.03), lambda u, v: (u, f + 0.002, v), (0, 1, 0), I_FLOOR2)
    m.face([(-1.36, f - 0.012, -L), (1.36, f - 0.012, -L), (1.36, f - 0.012, L), (-1.36, f - 0.012, L)], (0, 1, 0), I_DARK, BLACK)
    return raised(m)


# ----------------------------------------------------------------------------------------------- Bus

BUS_LEN = 12.0
BUS_PLAN = [(0.0, 0.0), (0.40, 0.02), (0.74, 0.07), (0.91, 0.17), (0.98, 0.34), (1.0, 0.62)]
BUS_BACK = [(0.24, 0.10), (0.40, 0.02), (0.86, 0.0), (0.98, 0.01), (2.22, 0.13), (2.62, 0.18), (2.84, 0.30), (2.98, 0.55)]
BUS_NOSE = 0.62
TAIL_PLAN = [(0.0, 0.0), (0.50, 0.0), (0.80, 0.012), (0.93, 0.055), (0.985, 0.14), (1.0, 0.30)]
TAIL_BACK = [(0.24, 0.05), (0.42, 0.0), (1.4, 0.0), (2.24, 0.0), (2.62, 0.02), (2.86, 0.07), (2.98, 0.16)]
BUS_AXLES = (2.72, 8.60)
BUS_DOORS = (1.36, 5.90, 9.98)
WHEEL_R = 0.48


def bus_front(m, z0, far):
    sp = BUS
    us = range(6) if far else (0, 1, 2, 2.6, 3.2, 4, 5)
    arc = [sp.shoulder + 0.5 * k / 4 for k in range(1, 5)]
    vs = [0.24, 0.33, 0.40, 0.98, 2.22, *([0.86, 2.62, 2.91, 3.16] if far else [sp.shoulder] + arc)]
    fr = Front(m, sp, BUS_PLAN, BUS_BACK, z0, -1, us, sorted(vs))
    wind = poly((-3, 0.99), (3.05, 0.99), (3.20, 2.14), (-3, 2.14), r=0.09)
    quarter = poly((3.98, 1.02), (4.80, 1.02), (4.80, 2.16), (3.98, 2.16), r=0.07)
    pod = poly((1.42, 0.50), (3.35, 0.47), (3.50, 0.74), (1.30, 0.70), r=0.06)
    fog = poly((2.05, 0.285), (2.75, 0.285), (2.75, 0.375), (2.05, 0.375), r=0.03)
    if far:
        paint(fr, [(rect(0, 0.24, 5, 0.40), DARK), (rect(0, 0.98, 5, 2.22), FAR_FRONT), (rect(0, 0.86, 5, 0.98), BLACK), (rect(0, 2.22, 5, 2.62), BLACK),
                   (pod, BLACK), (rect(0, 2.62, 5, 2.91), WHITE), (rect(0, 2.91, 5, fr.top + 1), ROOF)], RED)
        fr.patch.fill(BODY, poly((1.7, 0.55), (3.1, 0.55), (3.1, 0.68), (1.7, 0.68)), HEAD, 0.012)
        fr.roof(ROOF)
        return
    win = wind.union(quarter)
    paint(fr, [(win, None), (pod, BLACK), (fog, BLACK), (rect(0, 0.24, 5, 0.385), DARK), (rect(0, 0.84, 4, 2.63).union(rect(4, 0.84, 5, 2.24)), BLACK),
               (rect(0, 0.775, 1.6, 0.787), RED_D), (rect(1.588, 0.787, 1.612, 0.84), RED_D), (rect(0, 2.24, 5, 2.91), WHITE), (rect(0, 2.91, 5, fr.top + 1), ROOF)], RED)
    fr.glass(win)
    fr.patch.walls(BODY, win, 0.03, RUBBER, lambda a, b: abs(a[0]) + abs(b[0]) < 1e-6)
    fr.inside(rect(0, 0.33, 5, sp.shoulder).difference(win), (0, 2, 3, 5), (0.24, 0.98, 2.22, 2.66))
    # Scheinwerfer: zwei runde, Tagfahrlicht als Band darüber, Blinker außen; Nebellampe unten
    fr.lamp(1.78, 0.585, 0.070, HEAD, STEEL, 10)
    fr.lamp(2.42, 0.585, 0.058, HEAD, STEEL, 10)
    fr.patch.ribbon(BODY, [(1.50, 0.682), (2.0, 0.690), (2.5, 0.696), (3.0, 0.700), (3.30, 0.702)], 0.018, HEAD, 0.006)
    fr.patch.fill(BODY, poly((2.86, 0.53), (3.28, 0.525), (3.32, 0.645), (2.86, 0.64)), ORANGE, 0.005)
    fr.lamp(2.40, 0.33, 0.032, HEAD, STEEL, 8)
    # Grill: Lamellen unter der Klappe, leeres Schild
    for k in range(3):
        fr.patch.ribbon(BODY, [(0, 0.43 + k * 0.045), (0.6, 0.43 + k * 0.045), (1.12, 0.43 + k * 0.045)], 0.022, BLACK, 0.004)
    m.soft(-0.26, 0.26, 0.60, 0.71, z0 - 0.010, z0 + 0.02, WHITE, 0.008, 2)
    fr.roof(ROOF)
    for sx in (-1, 1):
        # zwei Wischer, gegenläufig
        f = np.array([sx, 1, 1])
        p0, p1 = fr.on(0.45, 0.93, 0.014) * f, fr.on(1.55, 1.42, 0.030) * f
        m.tube([p0, p1], [0.014, 0.009], BLACK, 5)
        m.tube([fr.on(0.70, 1.18, 0.012) * f, p1, fr.on(2.45, 1.62, 0.014) * f], 0.010, BLACK, 4)
        m.add(turned([(0, 0.03), (0.022, 0.024), (0.022, 0.0)], fr.on(0.45, 0.93, 0.0) * f, (0, 0.1, -1), 8), BLACK, 40)
        # Spiegel an Bügeln von oben
        zz = z0 - 0.02
        m.tube([(sx * 1.10, 2.60, zz + 0.22), (sx * 1.24, 2.60, zz + 0.05), (sx * 1.40, 2.57, zz - 0.01), (sx * 1.43, 2.48, zz - 0.01)], 0.022, BLACK, 6, True, 2)
        m.soft(sx * 1.36, sx * 1.50, 2.02, 2.50, zz - 0.05, zz + 0.04, BLACK, 0.030, 1)
        for y0, y1 in ((2.20, 2.46), (2.06, 2.17)):
            m.panel(rect(min(sx * 1.375, sx * 1.485), y0, max(sx * 1.375, sx * 1.485), y1), lambda u, v: (u, v, zz + 0.0415), (0, 0, 1), MIRROR)
        m.soft(sx * 0.93, sx * 1.05, 2.80, 2.83, z0 + 0.30, z0 + 0.34, ORANGE, 0.008, 0)      # Umrissleuchten


def bus_rear(m, ze, far):
    """Heck: runde Ecken, Motorklappe mit Lamellen, dunkle Scheibe, je drei runde Leuchten übereinander."""
    sp = BUS
    us = (0, 1, 2, 3, 5) if far else (0, 2, 3, 3.5, 4, 5)
    arc = [sp.shoulder + 0.5 * k / (2 if far else 4) for k in range(1, 3 if far else 5)]
    fr = Front(m, sp, TAIL_PLAN, TAIL_BACK, ze, 1, us, [0.24, 0.33, 0.42, 1.02, 1.42, 2.24, sp.shoulder] + arc)
    glass = poly((-2, 1.50), (1.72, 1.50), (1.72, 2.20), (-2, 2.20), r=0.09)
    pod = poly((1.93, 0.56), (2.48, 0.56), (2.48, 1.38), (1.93, 1.38), r=0.06)
    paint(fr, [(rect(0, 0.24, 5, 0.42), DARK), (glass, FAR_FRONT if far else col(20, 26, 32, 0.12)), (pod, BLACK), (rect(0, 1.42, 2.0, 2.24), BLACK),
               (rect(2.0, 1.02, 5, 2.24), BLACK), (rect(0, 2.24, 5, 2.91), WHITE), (rect(0, 2.91, 5, fr.top + 1), ROOF)], RED)
    fr.roof(ROOF)
    if far:
        for y0, y1, c in ((0.62, 0.88, REAR), (0.90, 1.10, BRAKE), (1.14, 1.30, ORANGE)):
            fr.patch.fill(BODY, rect(2.0, y0, 2.4, y1), c, 0.012)
        return
    # Dichtung der Scheibe
    ring = list(glass.intersection(rect(0, 0, 5, 3)).exterior.coords)
    ring = [p for p in ring if p[0] > 1e-6]
    path = sorted([p for p in ring if p[1] < 1.85], key=lambda p: p[0] + (p[1] - 1.5) * 0.5) + sorted([p for p in ring if p[1] >= 1.85], key=lambda p: -p[0] + (p[1] - 2.2) * -0.5)
    path = [(0, 1.50)] + path + [(0, 2.20)]
    fr.patch.ribbon(BODY, path, 0.03, RUBBER, 0.006)
    # Motorklappe: Fuge und Lamellen
    fr.patch.ribbon(BODY, [(0, 1.395), (0.8, 1.395), (1.60, 1.395), (1.66, 1.35), (1.66, 0.95), (1.66, 0.52), (1.60, 0.475), (0.8, 0.475), (0, 0.475)], 0.010, RED_D, 0.002)
    for k in range(7):
        y = 0.60 + k * 0.085
        m.add([[np.array(q, float) for q in t] for t in _louvre(-0.62, 0.62, y, ze)], DARK, 20)
    m.soft(-0.26, 0.26, 1.24, 1.355, ze - 0.004, ze + 0.012, WHITE, 0.008, 2)
    # Leuchten: Schluss-, Brems- und Blinklicht rund, darunter Rückstrahler
    fr.lamp(2.20, 0.77, 0.066, REAR, STEEL, 10)
    fr.lamp(2.20, 0.98, 0.066, BRAKE, STEEL, 10)
    fr.lamp(2.20, 1.19, 0.060, ORANGE, STEEL, 10)
    fr.patch.fill(BODY, rect(2.06, 0.60, 2.34, 0.64), REAR, 0.005)
    fr.patch.fill(BODY, rect(1.0, 2.44, 1.5, 2.475), BRAKE, 0.006)
    m.box(-0.45, 0.45, 0.30, 0.345, ze - 0.03, ze + 0.008, RUBBER, ("-z",))
    m.box(0.50, 0.92, 1.86, 2.18, ze - 0.02, ze + 0.009, BLACK)      # Linienanzeige


def _louvre(x0, x1, y, z):
    a, b, c = (y, z + 0.001), (y + 0.012, z + 0.014), (y + 0.055, z + 0.001)
    out = []
    for (y0, za), (y1, zb) in ((a, b), (b, c)):
        q = [(x0, y0, za), (x1, y0, za), (x1, y1, zb), (x0, y1, zb)]
        out += [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
    return out


def bus(far=False):
    m, fit = Skin(not far), Fit()
    sp = BUS
    z0, ze = -BUS_LEN / 2, BUS_LEN / 2
    bus_front(m, z0, far)
    bus_rear(m, ze, far)
    w = sp.door_w / 2
    zn = z0 + BUS_NOSE
    zr = ze - 0.30                       # Beginn der Heckrundung
    ax0, ax1 = z0 + BUS_AXLES[0], z0 + BUS_AXLES[1]
    d1, d2, d3 = (z0 + d for d in BUS_DOORS)
    arch0, arch1 = (ax0, 0.60, 1.0), (ax1, 0.60, 1.0)

    def part(side, a, b, cuts, arch=None):
        """Wandstück mit durchgehendem dunklem Fensterband; `cuts` = Lage der Pfosten."""
        edges = [a, *cuts, b]
        wins = [(p + (0.035 if k else 0.05), q - (0.035 if k < len(edges) - 2 else 0.05)) for k, (p, q) in enumerate(zip(edges, edges[1:]))]
        wins = [v for v in wins if v[1] - v[0] > 0.25]
        side_wall(m, sp, side, a, b, wins, RED, BLACK, DARK, arch, far)
        if far:
            return
        x = side * (sp.hw + 0.004)
        m.panel(rect(a, sp.belt - 0.13, b, sp.belt - 0.05), lambda z, y: (x, y, z), (side, 0, 0), WHITE)
        spans = [(a, b)] if arch is None else [(a, arch[0] - arch[1] * 1.08), (arch[0] + arch[1] * 1.08, b)]
        for p, q in spans:
            if q - p > 0.35:
                seams(m, sp, side, p + 0.03, q - 0.03, (0.80,), [p + 0.03, q - 0.04], RED_D)
        for zp in cuts:                                       # Säulen innen
            m.box(side * (sp.inner - 0.03), side * sp.inner, sp.belt, sp.wtop, zp - 0.03, zp + 0.03, I_DARK, ("+x" if side > 0 else "-x",))

    part(1, zn, d1 - w, ())
    part(1, d1 + w, d2 - w, (z0 + 3.55,), arch0)
    part(1, d2 + w, d3 - w, (z0 + 7.95,), arch1)
    part(1, d3 + w, zr, ())
    for d in (d1, d2, d3):
        door_frame(m, sp, 1, d - w, d + w, DARK, far)
    part(-1, zn, z0 + 1.85, ())
    part(-1, z0 + 1.85, z0 + 5.2, (z0 + 3.55,), arch0)
    part(-1, z0 + 5.2, z0 + 7.3, (z0 + 6.70,))
    part(-1, z0 + 7.3, z0 + 10.0, (z0 + 8.30,), arch1)
    part(-1, z0 + 10.0, zr, (z0 + 11.05,))
    fit.doors += [d1, d2, d3]
    shell(m, sp, zn, zr, far, gaps=((zn, z0 + 3.2), (z0 + 5.6, z0 + 7.4), (z0 + 10.6, zr)))
    roof_unit(m, sp, 0.78, z0 + 3.2, z0 + 5.6, 0.22, UNIT, 3, True, far)
    roof_unit(m, sp, 0.70, z0 + 7.4, z0 + 10.6, 0.26, UNIT2, 2, True, far)
    if far:
        for a in (ax0, ax1):
            for side in (-1, 1):
                far_wheel(m, side * (sp.hw - 0.17), a, side)
        return m, fit
    for z in (1.6, 6.5):                                      # Dachluken
        m.soft(-0.34, 0.34, sp.roof - 0.01, sp.roof + 0.055, z0 + z, z0 + z + 0.72, STEEL, 0.025)
    for side, a, b in ((1, d1 + w, d2 - w), (-1, z0 + 5.2, z0 + 7.3), (1, d2 + w, d3 - w), (-1, z0 + 1.85, z0 + 5.2)):
        for z in (a + 0.16, b - 0.24):                        # Seitenmarkierung
            m.panel(rect(z, 0.44, z + 0.08, 0.48), lambda u, v: (side * (sp.hw + 0.005), v, u), (side, 0, 0), ORANGE)
    # Tankklappe links, seitliche Anzeige über dem Fenster hinter der ersten Tür
    m.panel(rounded([(z0 + 5.6, 0.48), (z0 + 6.0, 0.48), (z0 + 6.0, 0.76), (z0 + 5.6, 0.76)], 0.03).exterior.buffer(0.005), lambda z, y: (-sp.hw - 0.002, y, z), (-1, 0, 0), RED_D)
    m.soft(sp.hw - 0.01, sp.hw + 0.012, 2.30, 2.58, z0 + 2.75, z0 + 4.35, BLACK, 0.008, 2)
    bus_inside(m, fit, sp, z0, ze, zn, (d1, d2, d3), (ax0, ax1))
    return m, fit


def far_wheel(m, x, z, side):
    """Grobes Rad der fernen Stufe."""
    r, w = WHEEL_R, 0.14
    m.add(revolve([(-w, r * 0.6), (-w, r), (w, r), (w, r * 0.64)], 10, "x", (x, r, z), side), RUBBER, 20)
    m.add(revolve([(w, r * 0.64), (w - 0.07, r * 0.3), (w - 0.02, 0.0)], 10, "x", (x, r, z), side), STEEL, 20)


def bus_inside(m, fit, sp, z0, ze, zn, doors, axles):
    d1, d2, d3 = doors
    w = sp.door_w / 2
    m.note("bus", z0, ze, zn, doors, axles)
    m.indoor = True
    # Heckwand mit hoher Rückbank, Motorpodest
    pz, pb, zi = z0 + 10.75, 0.42, ze - 0.34
    fl = sp.floor
    m.panel(rect(-sp.inner, pz, sp.inner, zi), lambda u, v: (u, fl + pb, v), (0, 1, 0), I_FLOOR)
    m.panel(rect(-sp.inner, fl, sp.inner, fl + pb), lambda u, v: (u, v, pz), (0, 0, -1), I_SHELL)
    m.soft(-sp.inner, sp.inner, fl + pb - 0.045, fl + pb + 0.004, pz - 0.006, pz + 0.05, I_YEL, 0.01, 0)
    m.panel(rect(-sp.inner, fl, sp.inner, sp.wall_top), lambda u, v: (u, v, zi), (0, 0, -1), I_WALL)
    m.panel(rounded([(-0.9, 1.45), (0.9, 1.45), (0.9, 2.2), (-0.9, 2.2)], 0.08), lambda u, v: (u, v, zi - 0.01), (0, 0, -1), I_DARK)
    for k in range(5):
        seat(m, fit, sp, -0.92 + 0.46 * k, zi - 0.32, 1, I_CUSH2, pb)
    fit.solids.append((-sp.inner, sp.inner, pz - 0.02, ze))
    # Radkästen innen
    for a in axles:
        for side in (-1, 1):
            # außen offen (dort dreht das Rad), etwas größer als der Ausschnitt in der Wand
            xi, xk, h, l = side * sp.inner, side * (sp.inner - 0.44), fl + 0.70, 0.62
            prof = [(xi, h), (xk + side * 0.06, h), (xk, h - 0.06), (xk, fl)]
            m.strip([[((x, y, z), n) for z in (a - l, a + l)] for (x, y), n in zip(prof, ((0, 1, 0), unit((-side * 0.3, 1, 0)), unit((-side, 0.3, 0)), (-side, 0, 0)))], I_SHELL)
            for d in (-1, 1):
                m.panel(Polygon([*prof, (xi, fl)]), lambda x, y: (x, y, a + d * l), (0, 0, d), I_SHELL)
            fit.solids.append((min(side * (sp.inner - 0.44), side * sp.inner), max(side * (sp.inner - 0.44), side * sp.inner), a - 0.58, a + 0.58))
    # Fahrerplatz: Trennwand hinter dem Sitz links, Kassentisch, Pult mit Hutze
    zp, xd = z0 + 2.02, -0.30
    m.panel(rect(-sp.inner, fl, xd, fl + 1.25), lambda u, v: (u, v, zp), (0, 0, 1), I_DARK, BODY, I_DARK)
    m.panel(rounded([(-sp.inner, fl + 1.25), (xd, fl + 1.25), (xd, fl + 1.9), (-sp.inner, fl + 1.9)], 0.05), lambda u, v: (u, v, zp), (0, 0, 1), G, GLASS, G)
    pole(m, sp, xd, zp)
    m.box(xd - 0.05, xd, fl, fl + 0.95, z0 + 0.95, zp, I_DARK, ("-y", "+z"))
    m.soft(-1.12, xd + 0.05, fl + 0.94, fl + 1.0, z0 + 0.62, z0 + 0.98, I_DARK, 0.02, 0)
    m.soft(-0.62, -0.36, fl + 1.0, fl + 1.16, z0 + 0.66, z0 + 0.84, col(120, 126, 132, A_IN), 0.02, 0)      # Kasse
    prof = [(0.25, 0.0), (0.46, 0.0), (0.50, 0.62), (0.62, 0.70), (0.60, 0.76), (0.46, 0.80), (0.42, 0.93), (0.33, 0.93), (0.25, 0.76)]
    m.add(loft([[(x, fl + b, z0 + a) for a, b in prof] for x in (-1.12, -0.32)]), I_DARK, 25)
    m.add(loft([[(x, fl + b, z0 + a) for a, b in ((0.25, 0.0), (0.46, 0.0), (0.48, 0.68), (0.25, 0.72))] for x in (-0.32, 0.2)]), I_DARK, 25)
    for x0, x1, c in ((-0.90, -0.74, col(60, 110, 120, A_LAMP)), (-0.70, -0.54, col(120, 90, 40, A_LAMP))):
        m.face([(x0, fl + 0.82, z0 + 0.457), (x1, fl + 0.82, z0 + 0.457), (x1, fl + 0.91, z0 + 0.429), (x0, fl + 0.91, z0 + 0.429)], (0, 0.2, 1), c)
    # Lenkrad mit Nabe, Speichen und Säule
    c = np.array([-0.72, fl + 0.88, z0 + 0.72])
    u, v = np.array([1.0, 0, 0]), np.array([0, 0.35, 0.93])
    seg = 10
    ring = [c + 0.23 * (math.cos(2 * math.pi * k / seg) * u + math.sin(2 * math.pi * k / seg) * v) for k in range(seg)]
    m.add(tube(ring + [ring[0]], 0.017, 4, False), BLACK, 75)
    for a in (0.0, 2.1, 4.2):
        m.tube([c, c + 0.225 * (math.cos(a) * u + math.sin(a) * v)], 0.014, BLACK, 4, False)
    m.add(turned([(-0.03, 0.05), (0.02, 0.045), (0.025, 0.0)], c, (0, 0.93, 0.35), 8), BLACK, 50)
    m.tube([c, (-0.72, fl + 0.45, z0 + 0.50)], 0.035, I_DARK, 6, False)
    cx = -0.72
    m.soft(cx - 0.24, cx + 0.24, fl + 0.39, fl + 0.50, z0 + 1.10, z0 + 1.55, I_DARK, 0.04, 0)
    m.soft(cx - 0.23, cx + 0.23, fl + 0.48, fl + 1.2, z0 + 1.535, z0 + 1.62, I_DARK, 0.035, 0)
    m.tube([(cx, fl, z0 + 1.35), (cx, fl + 0.40, z0 + 1.35)], 0.07, STEEL, 8, False)
    m.face([(-1.1, fl, z0 + 0.2), (1.1, fl, z0 + 0.2), (sp.inner, fl, zn), (-sp.inner, fl, zn)], (0, 1, 0), I_FLOOR)
    fit.solids.append((-sp.inner, xd + 0.02, z0 - 0.5, zp + 0.04))
    fit.solids.append((-sp.inner, sp.inner, z0 - 0.5, z0 + 0.52))
    m.soft(-0.52, 0.52, sp.ceil - 0.27, sp.ceil + 0.01, z0 + 2.09, z0 + 2.16, BLACK, 0.01, 0)      # Anzeige innen
    for k, z in enumerate((3.95, 4.77)):
        row(m, fit, sp, -1, z0 + z, 1, cush(z0 + z, (d1 + w, d2 + w), 2.0))
    row(m, fit, sp, 1, z0 + 3.95, 1, cush(z0 + 3.95, (d1 + w, d2 + w), 2.0))
    row(m, fit, sp, 1, z0 + 4.77, 1, cush(z0 + 4.77, (d1 + w, d2 + w), 2.0))
    # Mehrzweckfläche gegenüber der Mitteltür: Lehne und Stange
    m.note("lean", -1, z0 + 5.3, z0 + 6.8)
    m.soft(-sp.inner - 0.01, -sp.inner + 0.10, fl + 0.72, fl + 0.92, z0 + 5.35, z0 + 6.65, I_CUSH2, 0.03, 2)
    m.tube([(-sp.inner, fl + 1.05, z0 + 5.3), (-sp.inner + 0.07, fl + 1.05, z0 + 5.35), (-sp.inner + 0.07, fl + 1.05, z0 + 6.75), (-sp.inner, fl + 1.05, z0 + 6.8)],
           0.018, I_POLE, 6, False)
    for k, z in enumerate((7.45, 9.72)):
        row(m, fit, sp, -1, z0 + z, 1, cush(z0 + z, (d1 + w, d2 + w), 2.0))
    row(m, fit, sp, 1, z0 + 7.45, 1, cush(z0 + 7.45, (d1 + w, d2 + w), 2.0))
    screen(m, fit, sp, 1, d2 - w - 0.10, 0.55)
    screen(m, fit, sp, 1, d2 + w + 0.10, 0.55)
    screen(m, fit, sp, 1, d3 - w - 0.06, 0.55)
    screen(m, fit, sp, 1, d1 + w + 0.06, 0.45)
    for side in (-1, 1):
        rail(m, sp, side * 0.40, z0 + 2.6, z0 + 10.6)
    for x, z in ((0.55, d1 + 0.75), (-0.34, d2 - 0.4), (0.62, d2), (-0.34, d3), (0.62, d3 + 0.5)):
        pole(m, sp, x, z, True)
    for x, d in ((0.0, 2.6), (0.25, 3.4), (-0.85, 5.6), (-0.85, 6.3), (0.0, 6.9), (0.2, 7.9), (0.0, 9.0), (-0.1, 10.3)):
        fit.stands.append((x, z0 + d))
    m.indoor = False


# ----------------------------------------------------------------------------------------------- Ausgabe

def layout_part(fit, sp, front, length, flip):
    """Teil-Koordinaten → Fahrzeug (x, d)."""
    k = -1.0 if flip else 1.0

    def m(x, z):
        return round(k * x, 3), round(front + length / 2 + k * z, 3)

    out = {"doors": [], "seats": [], "stands": [], "solids": []}
    for z in fit.doors:
        out["doors"].append(m(0, z)[1])
    for x, z, f, base in fit.seats:
        xx, d = m(x, z)
        out["seats"].append([xx, d, int(f * k), round(base, 2)])
    for x, z in fit.stands:
        out["stands"].append(list(m(x, z)))
    for x0, x1, a, b in fit.solids:
        p, q = m(x0, a), m(x1, b)
        out["solids"].append([min(p[0], q[0]), max(p[0], q[0]), min(p[1], q[1]), max(p[1], q[1])])
    return out


def merge(parts):
    out = {"doors": [], "seats": [], "stands": [], "solids": []}
    for p in parts:
        for k in out:
            out[k] += p[k]
    out["doors"].sort()
    return out


def base(sp, up=0.0):
    return {"hw": sp.hw, "inner": sp.inner, "floor": round(sp.floor + up, 3), "ceil": round(sp.ceil + up, 3), "door_w": sp.door_w,
            "door_top": round(sp.door_top + up, 3)}


def write(name, near, far=None, shut=None, node="Body"):
    root = Node(name)
    root.add(Node(node, near.primitives()))
    if near.room is not None:
        root.add(Node("Mitte", near.room.primitives()))
    if shut is not None:
        root.add(Node("ShutL", shut[0].primitives()) if shut[0].mats else Node("ShutL"))
        root.add(Node("ShutR", shut[1].primitives()))
    if far is not None:
        root.add(Node("Far", far.primitives()))
    path = OUT / f"{name}.glb"
    size = Writer().write(path, [root], separate=False)
    tris = [sum(len(p.index) // 3 for p in n.mesh) if n.mesh else 0 for n in root.children]
    print(f"{path.name}: {size / 1024:.0f} KB, Dreiecke {dict(zip([n.name for n in root.children], tris))}")


def write_inside(models):
    """transit_innen.glb: je Teil ein Knoten mit dem genauen Innenraum, dazu das Sammelbild. Eigene Datei, weil sie Bilder und Verdeckung trägt."""
    nodes = []
    for name, p in models:
        n = Node(name, transit_inside.primitives(p))
        n.layered = True
        nodes.append(n)
        print(f"  innen {name}: {len(n.mesh[0].index) // 3} Dreiecke")
    w = Writer()
    w.compact = True
    size = w.write(OUT / "transit_innen.glb", nodes)
    rows = shopkit.SHEET.save(str(OUT / "transit_innen.jpg"))
    imp = OUT / "transit_innen.glb.import"
    if not imp.exists():                                      # ohne Verdichten: UV2.x trägt eine gepackte Zahl
        imp.write_text("[remap]\n\nimporter=\"scene\"\ntype=\"PackedScene\"\n\n[params]\n\nmeshes/ensure_tangents=false\nmeshes/generate_lods=false\n"
                       "meshes/create_shadow_meshes=false\nmeshes/light_baking=0\nmeshes/force_disable_compression=true\nanimation/import=false\n")
    print(f"transit_innen.glb: {size / 1024:.0f} KB, Sammelbild {rows} Reihe(n)")


def main():
    shopkit.use_sheet(transit_bilder.sheet())
    shopkit.SHEET.pack()
    cab, cab_fit = tram_cab()
    mid, mid_fit = tram_mid()
    b, bus_fit = bus()
    write("tram_nf_cab", cab, tram_cab(True)[0], (raised(shut_doors(TRAM, -1, cab_fit.doors)), raised(shut_doors(TRAM, 1, cab_fit.doors))))
    write("tram_nf_mid", mid, tram_mid(True)[0], (raised(shut_doors(TRAM, -1, mid_fit.doors)), raised(shut_doors(TRAM, 1, mid_fit.doors))))
    write("bus_solo", b, bus(True)[0], (Skin(), shut_doors(BUS, 1, bus_fit.doors)))
    write("transit_leaf_tram", raised(single_leaf(TRAM)))
    write("transit_leaf_bus", single_leaf(BUS))
    write("transit_bellows", bellows())
    write("transit_wheel", bus_wheel(WHEEL_R))
    write_inside([("tram_nf_cab", transit_inside.build("tram_nf_cab", TRAM, cab.log, LIFT)), ("tram_nf_mid", transit_inside.build("tram_nf_mid", TRAM, mid.log, LIFT)),
                  ("bus_solo", transit_inside.build("bus_solo", BUS, b.log, 0.0, True)), ("transit_bellows", transit_inside.bellows(TRAM, LIFT, BELLOW + 0.01))])
    t = base(TRAM, LIFT)
    t["len"] = round(2 * CAB_LEN + MID_LEN, 3)
    t["parts"] = [{"model": "tram_nf_cab", "front": 0.0, "len": CAB_LEN, "flip": False},
                  {"model": "tram_nf_mid", "front": CAB_LEN, "len": MID_LEN, "flip": False},
                  {"model": "tram_nf_cab", "front": round(CAB_LEN + MID_LEN, 3), "len": CAB_LEN, "flip": True}]
    t["joints"] = [CAB_LEN, round(CAB_LEN + MID_LEN, 3)]
    t["bellow"] = BELLOW
    t["door_sides"] = [-1, 1]
    t.update(merge([layout_part(cab_fit, TRAM, 0.0, CAB_LEN, False), layout_part(mid_fit, TRAM, CAB_LEN, MID_LEN, False),
                    layout_part(cab_fit, TRAM, CAB_LEN + MID_LEN, CAB_LEN, True)]))
    # Durchgang am Gelenk schmaler als der Wagen
    for j in t["joints"]:
        for side in (-1, 1):
            t["solids"].append([min(side * 0.96, side * 1.4), max(side * 0.96, side * 1.4), round(j - BELLOW - 0.02, 3), round(j + BELLOW + 0.02, 3)])
    t["driver"] = [0.0, 1.12]
    t["side_sign"] = [2.74, round(2.02 + LIFT, 2)]
    bb = base(BUS)
    bb["len"] = BUS_LEN
    bb["parts"] = [{"model": "bus_solo", "front": 0.0, "len": BUS_LEN, "flip": False}]
    bb["joints"] = []
    bb["door_sides"] = [1]
    bb["axles"] = list(BUS_AXLES)
    bb["wheel_r"] = WHEEL_R
    bb["driver"] = [-0.72, 1.32]
    bb["side_sign"] = [3.55, 2.44]
    bb.update(merge([layout_part(bus_fit, BUS, 0.0, BUS_LEN, False)]))
    LAYOUT.write_text(json.dumps({"tram": t, "bus": bb}, ensure_ascii=False, separators=(",", ":")) + "\n")
    print("Türen Bahn", t["doors"], "Sitze", len(t["seats"]), "· Türen Bus", bb["doors"], "Sitze", len(bb["seats"]))


if __name__ == "__main__":
    main()
