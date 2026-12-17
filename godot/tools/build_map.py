#!/usr/bin/env python3
"""Baut das Kartenbild für Minikarte und große Karte (Auftrag 54, Teil Gerüst).

    pip install pillow
    python3 godot/tools/build_map.py            # schreibt godot/assets/ui/kiez_map.png

Das Bild zeigt den ganzen Kiez (440 x 440 m) von oben, Norden oben, im dunklen Glas-Look: Grün, Häuser, Straßen nach Breite,
Fußwege, Gleise, der Brunnen. Die Umrechnung Welt -> Bildpunkt steht als Konstanten in scripts/game/map_math.gd und muss mit
SIZE und HALF hier übereinstimmen:  px = (x + 220) / 440 * 1024,  py = (z + 220) / 440 * 1024  (Godot-z = -Daten-y).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from kiez_data import load_kiez  # noqa: E402

SIZE = 1024
HALF = 220.0
SS = 2                      # Zeichnen in doppelter Größe, dann verkleinern (glatte Kanten)
OUT = HERE.parent / "assets" / "ui" / "kiez_map.png"

BG = (12, 14, 19)
GREEN = (26, 48, 36)
BLOCK = (17, 20, 27)
BUILDING = (36, 41, 53)
BUILDING_EDGE = (58, 65, 80)
ROAD = {
    "primary": ((132, 140, 156), 1.0),
    "secondary": ((122, 130, 146), 1.0),
    "residential": ((102, 110, 126), 1.0),
    "living_street": ((96, 104, 120), 1.0),
    "service": ((70, 76, 90), 1.0),
    "pedestrian": ((90, 98, 114), 1.0),
    "cycleway": ((62, 68, 82), 1.0),
    "footway": ((64, 70, 84), 1.0),
    "steps": ((64, 70, 84), 1.0),
}
ORDER = ["service", "footway", "steps", "cycleway", "pedestrian", "living_street", "residential", "secondary", "primary"]
MIN_WIDTH = {"footway": 1.6, "steps": 1.6, "cycleway": 1.8, "service": 3.0, "pedestrian": 3.0}
RAIL = (196, 202, 214)


def to_px(x: float, y: float) -> tuple[float, float]:
    """Daten (x Osten, y Norden) -> Bildpunkt im vergrößerten Bild."""
    k = SIZE * SS / (2 * HALF)
    return ((x + HALF) * k, (HALF - y) * k)


def pairs(flat):
    return [to_px(flat[i], flat[i + 1]) for i in range(0, len(flat) - 1, 2)]


def main() -> None:
    kiez = load_kiez()
    placement = json.loads((HERE.parent / "data" / "placement.json").read_text(encoding="utf-8"))
    k = SIZE * SS / (2 * HALF)                       # Pixel je Meter
    img = Image.new("RGB", (SIZE * SS, SIZE * SS), BG)
    d = ImageDraw.Draw(img)

    for b in kiez.get("blocks", []):
        pts = pairs(b["ring"]) if "ring" in b else []
        if len(pts) >= 3:
            d.polygon(pts, fill=BLOCK)
    for g in kiez.get("green", []):
        pts = pairs(g["ring"])
        if len(pts) >= 3:
            d.polygon(pts, fill=GREEN)

    roads = kiez["roads"]
    for cls in ORDER:
        col, _ = ROAD[cls]
        for r in roads:
            if r["class"] != cls:
                continue
            pts = pairs(r["line"])
            w = max(r.get("width", 4.0), MIN_WIDTH.get(cls, 3.0)) * k
            if len(pts) >= 2:
                d.line(pts, fill=col, width=max(2, int(w)), joint="curve")
                for p in (pts[0], pts[-1]):
                    d.ellipse([p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2], fill=col)

    # Gleise: dünne helle Linie mit dunklem Rand
    for r in roads:
        if r["class"] != "rail":
            continue
        pts = pairs(r["line"])
        if len(pts) >= 2:
            d.line(pts, fill=(34, 38, 48), width=int(3.4 * k), joint="curve")
            d.line(pts, fill=RAIL, width=max(2, int(0.9 * k)), joint="curve")
    for wire in placement.get("stops", {}).get("wires", []):
        # Fahrdraht-Linien liegen in Godot-Koordinaten (x, Höhe, z)
        pts = [((wire[i] + HALF) * k, (wire[i + 2] + HALF) * k) for i in range(0, len(wire) - 2, 3)]
        if len(pts) >= 2:
            d.line(pts, fill=RAIL, width=max(2, int(0.9 * k)))

    # Häuser
    for fp in placement["footprints"]:
        pts = pairs(fp)
        if len(pts) >= 3:
            d.polygon(pts, fill=BUILDING, outline=BUILDING_EDGE)
    gate = placement.get("gate", {})
    for ring in gate.get("fill", []):
        pts = pairs(ring)
        if len(pts) >= 3:
            d.polygon(pts, fill=(48, 54, 68), outline=BUILDING_EDGE)

    # Brunnen
    fx, fy = placement["plaza"]["fountain"]["at"]
    fr = placement["plaza"]["fountain"]["radius"]
    cx, cy = placement["plaza"]["fountain_world"]
    px, py = to_px(cx, cy)                          # fountain_world: Daten-Koordinaten (x Osten, y Norden)
    d.ellipse([px - fr * k, py - fr * k, px + fr * k, py + fr * k], fill=(52, 82, 112), outline=(120, 160, 200), width=2)

    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    img = img.filter(ImageFilter.GaussianBlur(0.35))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print("Karte geschrieben:", OUT, img.size)


if __name__ == "__main__":
    main()
