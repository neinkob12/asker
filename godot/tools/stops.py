"""Haltestelle der Stadtbahn, Oberleitung und Masten (Regeln wie im Browser-Spiel: life/tramView.ts).

Die zwei langen Gleise (Linien über 200 m) bekommen am Halt (Daten: places.stop = (62, -73)) je einen Bahnsteig rechts vom
Gleis in Fahrtrichtung: 1,45 bis 3,25 m von der Achse, so lang wie der Zug (zwei gekuppelte Wagen) plus Auslauf, mit einer
Rampe an jedem Ende, weißer Kante am Gleis, einem Wartehäuschen in der Mitte mit dem Rücken vom Gleis weg, Haltestellenschild,
Abfahrtstafel und Fahrkartenautomat. Dazu Fahrdraht in 5,5 m und Masten alle 34 m rechts vom Gleis.

Koordinaten hier: Daten (x nach Osten, y nach Norden); die Geometrie wird direkt in Godot-Koordinaten (x, hoch, z = -y) gebaut.
"""
from __future__ import annotations

import math

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from glb import Material, Node
from meshkit import Soup, quad_facing

TRAM_HALF = 1.535            # halbe Breite der breitesten Stelle der Bahn (Führerstand, assets/vehicles/tram_nf_cab.glb)
GAP = 0.085                  # Spalt zwischen Bahn und Bahnsteigkante (Soll 5 bis 10 cm)
PLATFORM_FROM = round(TRAM_HALF + GAP, 3)   # Kante des Bahnsteigs von der Gleisachse: 1,62 m
PLATFORM_TO = PLATFORM_FROM + 1.8           # Breite 1,8 m
STRAIGHT_HALF = 46.0         # das Gleis wird 46 m vor und hinter dem Haltepunkt gerade gezogen (Zug 29 m, Bahnsteig 60 m)
PLATFORM_TOP = 0.28          # Oberkante des Bahnsteigs über der Fahrbahn (Gehweg liegt bei 0,14)
RAMP = 1.9
WIRE_H = 5.5
MAST_STEP = 34.0
TRAIN_LENGTH = 9.4 + 0.55 + 8.6 + 0.55 + 9.4 + 0.5 + 9.4 + 0.55 + 8.6 + 0.55 + 9.4   # zwei gekuppelte Wagen, transit.ts
STOP = (62.0, -73.0)
TRAM_FRONT = 4.905           # Spitze der Bahn vor dem Ursprung des vorderen Wagens (Modell tram_nf_cab, vorn bei -Z)
TRAM_REAR = 24.1             # Heck der Bahn hinter dem Ursprung (Führerstand, Mittelteil, Führerstand; 29 m lang)
CURB = 0.14

M = {
    "concrete": Material("concrete", (0.46, 0.45, 0.43, 1), roughness=0.92),
    "edge": Material("edge", (0.78, 0.76, 0.68, 1), roughness=0.8),
    "steel": Material("steel", (0.2, 0.22, 0.24, 1), metallic=0.5, roughness=0.5),
    "glass": Material("glass", (0.6, 0.72, 0.8, 0.22), roughness=0.08, blend=True),
    "wood": Material("wood", (0.34, 0.24, 0.15, 1), roughness=0.8),
    "yellow": Material("yellow", (0.95, 0.74, 0.14, 1), roughness=0.5),
    "green": Material("green", (0.06, 0.4, 0.2, 1), roughness=0.6),
    "ad": Material("ad", (0.80, 0.72, 0.58, 1), roughness=0.5, emissive=(0.5, 0.45, 0.36)),
    "screen": Material("screen", (0.03, 0.03, 0.03, 1), roughness=0.4, emissive=(0.22, 0.14, 0.03)),
    "ticket": Material("ticket", (0.14, 0.32, 0.55, 1), roughness=0.5),
}


def g(x, y, h):
    return (x, h, -y)


def board(info, kind, x, y, h, dx, dy, half_thick):
    """Tafel mit Beschriftung: je eine Seite nach beiden Richtungen quer zu (dx, dy) (längs des Gleises). Godot baut daraus
    Label3D (scripts/world_builder.gd, _add_stops); Eintrag: [Art, x, Höhe, z, Normale x, Normale z] in Godot-Koordinaten."""
    nx, nz = dy, dx                       # quer zum Gleis nach rechts (Daten (dy, −dx)) in Godot-Koordinaten (x, −y)
    for sign in (1, -1):
        info["boards"].append([kind, round(x + nx * sign * (half_thick + 0.003), 3), round(h, 3),
                               round(-y + nz * sign * (half_thick + 0.003), 3), round(nx * sign, 4), round(nz * sign, 4)])


def at(line: LineString, s: float):
    s = min(max(s, 0.0), line.length)
    a = line.interpolate(s)
    b = line.interpolate(min(s + 0.5, line.length)) if s + 0.5 <= line.length else line.interpolate(max(s - 0.5, 0.0))
    dx, dy = (b.x - a.x, b.y - a.y) if s + 0.5 <= line.length else (a.x - b.x, a.y - b.y)
    ln = math.hypot(dx, dy) or 1.0
    return a.x, a.y, dx / ln, dy / ln


def long_rails(roads):
    lines = []
    for r in roads:
        if r["class"] == "rail":
            line = LineString(list(zip(r["line"][0::2], r["line"][1::2])))
            if line.length > 200:
                lines.append(line)
    return lines[:2]


def stop_span(line):
    """Bahnsteig am Gleis: (Anfang, Ende, Mitte) als Strecke s längs der Linie. Der Zug (zwei gekuppelte Wagen) passt hinein."""
    stop_s = min(line.length - 5, line.project(Point(*STOP)) + TRAIN_LENGTH / 2)
    frm = max(0.0, stop_s - TRAIN_LENGTH - 1.5)
    to = min(line.length, stop_s + 1.0)
    return frm, to, (frm + to) / 2


def straighten_stop(roads):
    """Zieht die Gleise am Haltepunkt gerade (beide Gleise parallel mit gleichem Richtungswinkel), damit Bahnsteig, Bahn und
    Gleisbett auf einer Geraden liegen. In den Kartendaten sind die Gleise Linienzüge mit Knicken von 1 bis 2 Grad alle
    17 m; ein 60 m langer Bahnsteig daneben wäre sichtbar schief, und die starre Bahn käme in die Kante.
    Ersetzt im Bereich +-STRAIGHT_HALF um den Haltepunkt die Stützpunkte durch eine Gerade. Gibt je Gleis (Mitte, Winkel in
    Grad) zurück."""
    rails = [r for r in roads if r["class"] == "rail"
             and LineString(list(zip(r["line"][0::2], r["line"][1::2]))).length > 200][:2]
    chords = []
    for r in rails:
        line = LineString(list(zip(r["line"][0::2], r["line"][1::2])))
        sc = line.project(Point(*STOP))
        a, b = line.interpolate(max(sc - STRAIGHT_HALF, 0.0)), line.interpolate(min(sc + STRAIGHT_HALF, line.length))
        chords.append((r, line, sc, a, b))
    # gemeinsame Richtung: Mittel der Sehnen (das zweite Gleis läuft gegenläufig, also gedreht um 180 Grad)
    angles = []
    for k, (r, line, sc, a, b) in enumerate(chords):
        ang = math.atan2(b.y - a.y, b.x - a.x)
        angles.append(ang if k == 0 else ang + math.pi)
    ref = angles[0]
    mean = ref + sum(math.atan2(math.sin(x - ref), math.cos(x - ref)) for x in angles) / len(angles)
    out = []
    for k, (r, line, sc, a, b) in enumerate(chords):
        theta = mean if k == 0 else mean + math.pi
        ux, uy = math.cos(theta), math.sin(theta)
        mx, my = (a.x + b.x) / 2, (a.y + b.y) / 2
        s0, s1 = max(sc - STRAIGHT_HALF, 0.0), min(sc + STRAIGHT_HALF, line.length)
        half = (s1 - s0) / 2
        coords = list(line.coords)
        before = [c for c in coords if line.project(Point(c)) < s0 - 0.5]
        after = [c for c in coords if line.project(Point(c)) > s1 + 0.5]
        new = before + [(mx - ux * half, my - uy * half), (mx + ux * half, my + uy * half)] + after
        r["line"] = [round(v, 3) for c in new for v in c]
        out.append((round(mx, 2), round(my, 2), round(math.degrees(theta), 3)))
    return out


def build_stops(roads, walk, bounds):
    """Gibt (Knoten, Info) zurück. Info: Bahnsteig-Flächen, belegte Punkte, Fahrdraht, Masten (alles Daten-Koordinaten)."""
    plat = Soup()
    furn = Soup()
    glass = Soup()
    info = {"platforms": [], "taken": [], "wires": [], "masts": [], "solids": [], "boards": []}
    lines = long_rails(roads)
    for li, line in enumerate(lines):
        frm, to, mid_s = stop_span(line)

        def side(s, off):
            x, y, dx, dy = at(line, s)
            return x + dy * off, y - dx * off          # rechts vom Gleis in Fahrtrichtung

        # --- Bahnsteig: Streifen von `frm` bis `to`, Rampen an den Enden
        steps = max(2, int((to - frm) / 1.0))
        ss = [frm + (to - frm) * k / steps for k in range(steps + 1)]
        inner = [side(s, PLATFORM_FROM) for s in ss]
        outer = [side(s, PLATFORM_TO) for s in ss]
        for k in range(len(ss) - 1):
            a0, a1, b0, b1 = inner[k], inner[k + 1], outer[k], outer[k + 1]
            up = (0, 1, 0)
            quad_facing(plat, M["concrete"], g(*a0, PLATFORM_TOP), g(*a1, PLATFORM_TOP), g(*b1, PLATFORM_TOP),
                        g(*b0, PLATFORM_TOP), up)
            # Wände: Gleisseite und Außenseite
            for (p0, p1, want) in ((a0, a1, (-1, 0, 0)), (b0, b1, (1, 0, 0))):
                x, y, dx, dy = at(line, ss[k])
                sign = -1 if p0 is a0 else 1
                nrm = (dy * sign, 0, dx * sign)        # Godot: (nx, 0, -ny) mit n = right*sign = (dy, -dx)*sign
                quad_facing(plat, M["concrete"], g(*p0, 0.0), g(*p1, 0.0), g(*p1, PLATFORM_TOP), g(*p0, PLATFORM_TOP), nrm)
        # weiße Kante am Gleis: Streifen 0,18 m breit, 1 cm über der Platte
        for k in range(len(ss) - 1):
            e0 = side(ss[k], PLATFORM_FROM + 0.02)
            e1 = side(ss[k + 1], PLATFORM_FROM + 0.02)
            f0 = side(ss[k], PLATFORM_FROM + 0.2)
            f1 = side(ss[k + 1], PLATFORM_FROM + 0.2)
            quad_facing(plat, M["edge"], g(*e0, PLATFORM_TOP + 0.008), g(*e1, PLATFORM_TOP + 0.008),
                        g(*f1, PLATFORM_TOP + 0.008), g(*f0, PLATFORM_TOP + 0.008), (0, 1, 0))
        # Rampen: Länge RAMP, von der Platte auf die Fahrbahn
        for end_s, direction in ((frm, -1), (to, 1)):
            n_r = 6
            for k in range(n_r):
                f0, f1 = k / n_r, (k + 1) / n_r
                h0 = PLATFORM_TOP * (1 - f0)
                h1 = PLATFORM_TOP * (1 - f1)
                s0 = end_s + direction * RAMP * f0
                s1 = end_s + direction * RAMP * f1
                a0, a1 = side(s0, PLATFORM_FROM), side(s1, PLATFORM_FROM)
                b0, b1 = side(s0, PLATFORM_TO), side(s1, PLATFORM_TO)
                quad_facing(plat, M["concrete"], g(*a0, h0), g(*a1, h1), g(*b1, h1), g(*b0, h0), (0, 1, 0))
                for p0, p1, sgn in ((a0, a1, -1), (b0, b1, 1)):
                    x, y, dx, dy = at(line, s0)
                    quad_facing(plat, M["concrete"], g(*p0, 0.0), g(*p1, 0.0), g(*p1, h1), g(*p0, h0),
                                (dy * sgn, 0, dx * sgn))
            # Stirnseite am Ende der Platte (nur bei Rampe sichtbar von unten: weglassen)
        s_lo, s_hi = frm - RAMP, to + RAMP
        poly_pts = [side(s, PLATFORM_FROM) for s in np.linspace(s_lo, s_hi, steps + 8)] + \
                   [side(s, PLATFORM_TO) for s in np.linspace(s_hi, s_lo, steps + 8)]
        poly = Polygon(poly_pts).buffer(0)
        info["platforms"].append([round(v, 2) for p in poly.exterior.coords for v in p])

        # --- Wartehäuschen in der Mitte, Rücken vom Gleis weg
        mx, my, dx, dy = at(line, mid_s)
        yaw = math.atan2(dy, dx)                    # Drehung um Godot-Y: x-Achse des Quaders längs zum Gleis (Godot-z = -y, also Drehsinn wie atan2(dy, dx))
        # lokale Achsen: längs (dx, dy) -> Godot (dx, 0, -dy); quer nach rechts (dy, -dx) -> Godot (dy, 0, dx)
        def put(off_along, off_across, h):
            x = mx + dx * off_along + dy * off_across
            y = my + dy * off_along - dx * off_across
            return g(x, y, h)
        top = PLATFORM_TOP
        wall_off = PLATFORM_TO - 0.25
        front_off = PLATFORM_FROM + 1.0
        centre_off = (wall_off + front_off) / 2
        furn.box(M["steel"], put(0, centre_off, top + 2.45), (4.2, 0.08, 1.9), yaw)             # Dach
        for k in (-1.9, 1.9):
            furn.tube(M["steel"], put(k, wall_off, top), put(k, wall_off, top + 2.45), 0.045, 6)  # Pfosten hinten
            furn.tube(M["steel"], put(k, front_off, top), put(k, front_off, top + 2.45), 0.035, 6)   # vorn
        furn.box(M["wood"], put(0, wall_off - 0.35, top + 0.45), (2.4, 0.06, 0.38), yaw)           # Sitz
        furn.box(M["steel"], put(0, wall_off - 0.3, top + 0.3), (2.2, 0.3, 0.06), yaw)             # Stütze unter dem Sitz
        glass.box(M["glass"], put(0, wall_off, top + 1.2), (3.9, 2.1, 0.04), yaw)                  # Rückwand
        furn.box(M["ad"], put(2.5, wall_off + 0.05, top + 1.25), (1.05, 1.7, 0.1), yaw)           # Werbetafel (leuchtet)
        board(info, "ad", mx + dx * 2.5 + dy * (wall_off + 0.05), my + dy * 2.5 - dx * (wall_off + 0.05), top + 1.25, dx, dy, 0.056)
        cx = mx + dy * centre_off
        cy = my - dx * centre_off
        info["taken"].append((round(cx, 2), round(-0 + cy, 2), 3.0))

        def rect(x, y, ddx, ddy, along, across):
            """Rechteck um (x, y), `along` längs (ddx, ddy), `across` quer, als flache Liste in Daten-Koordinaten."""
            pts = []
            for a_, c_ in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                pts += [round(x + ddx * a_ * along / 2 + ddy * c_ * across / 2, 3),
                        round(y + ddy * a_ * along / 2 - ddx * c_ * across / 2, 3)]
            return pts
        info["solids"].append(rect(cx, cy, dx, dy, 4.2, 1.9))      # Dach des Wartehäuschens (Glasrückwand und Pfosten darunter)

        # --- Haltestellenschild am Ende (gelbe Scheibe mit grünem H)
        sx, sy, sdx, sdy = at(line, min(line.length, to - 1.5))
        px, py = sx + sdy * (PLATFORM_TO - 0.4), sy - sdx * (PLATFORM_TO - 0.4)
        furn.tube(M["steel"], g(px, py, top), g(px, py, top + 3.1), 0.04, 6)
        syaw = math.atan2(sdy, sdx)
        furn.box(M["yellow"], g(px, py, top + 2.85), (0.03, 0.56, 0.56), syaw)
        furn.box(M["green"], g(px, py, top + 2.85), (0.035, 0.3, 0.07), syaw)
        furn.box(M["green"], g(px, py, top + 2.85), (0.035, 0.07, 0.16), syaw)
        board(info, "stopname", px, py, top + 2.64, -sdy, sdx, 0.02)        # Schild zeigt längs zum Gleis: Normale (−dy, dx)
        info["taken"].append((round(px, 2), round(py, 2), 0.5))

        # --- Abfahrtstafel: Mast mit Gehäuse und leuchtender Anzeige
        bx, by, bdx, bdy = at(line, mid_s + 3.9)
        qx, qy = bx + bdy * (PLATFORM_FROM + 1.35), by - bdx * (PLATFORM_FROM + 1.35)
        byaw = math.atan2(bdy, bdx)
        furn.tube(M["steel"], g(qx, qy, top), g(qx, qy, top + 2.55), 0.045, 6)
        furn.box(M["steel"], g(qx, qy, top + 2.3), (0.92, 0.42, 0.12), byaw)
        furn.box(M["screen"], g(qx, qy, top + 2.3), (0.84, 0.31, 0.135), byaw)
        board(info, "screen", qx, qy, top + 2.3, bdx, bdy, 0.0685)
        info["solids"].append(rect(qx, qy, bdx, bdy, 0.92, 0.42))
        info["taken"].append((round(qx, 2), round(qy, 2), 0.5))

        # --- Fahrkartenautomat
        tx_, ty_, tdx, tdy = at(line, mid_s - 3.6)
        ux, uy = tx_ + tdy * (PLATFORM_TO - 0.55), ty_ - tdx * (PLATFORM_TO - 0.55)
        furn.box(M["ticket"], g(ux, uy, top + 0.8), (0.5, 1.6, 0.4), math.atan2(tdy, tdx))
        info["solids"].append(rect(ux, uy, tdx, tdy, 0.5, 0.4))
        info["taken"].append((round(ux, 2), round(uy, 2), 0.6))

        # --- Fahrdraht und Masten
        wire = []
        s = 0.0
        while s <= line.length:
            x, y, _, _ = at(line, s)
            wire += [round(x, 2), WIRE_H, round(-y, 2)]
            s += 6.0
        info["wires"].append(wire)
        s = 12.0
        while s < line.length - 6:
            x, y, ddx, ddy = at(line, s)
            mx2, my2 = x + ddy * 2.2, y - ddx * 2.2
            on_platform = any(Polygon(list(zip(p[0::2], p[1::2]))).contains(Point(mx2, my2)) for p in info["platforms"])
            if (walk.contains(Point(mx2, my2)) or on_platform) and bounds.contains(Point(mx2, my2)):
                base = top if on_platform else CURB
                furn.tube(M["steel"], g(mx2, my2, base), g(mx2, my2, base + 6.3), 0.09, 8)
                arm_y = WIRE_H + 0.2
                furn.tube(M["steel"], g(mx2, my2, arm_y), g(x - ddy * 0.3, y + ddx * 0.3, arm_y), 0.035, 5)
                info["masts"].append((round(mx2, 2), round(my2, 2)))
                info["taken"].append((round(mx2, 2), round(my2, 2), 0.3))
            s += MAST_STEP
    nodes = [Node("Platform", plat.primitives()), Node("StopFurniture", furn.primitives()),
             Node("StopGlass", glass.primitives())]
    return nodes, info
