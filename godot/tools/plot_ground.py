#!/usr/bin/env python3
"""Zeichnet den Boden von oben (Fahrbahn, Gehweg, Wiese, Gleise, Häuser, Autos, Bahn, Bus, Dinge) in ein PNG, um Fehler an
Straßen- und Gehweg-Flächen zu sehen und zu messen.

  python3 godot/tools/plot_ground.py <ausgabe.png> [x0 y0 x1 y1]     (Koordinaten der Daten: x Osten, y Norden)
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib.patches import Polygon as MPoly  # noqa: E402
from shapely.geometry import box  # noqa: E402

sys.path.insert(0, str(Path(__file__).parent))
import build_world as bw  # noqa: E402
from kiez_data import load_kiez, load_plaza  # noqa: E402


def draw_geom(ax, geom, **kw):
    for g in (geom.geoms if hasattr(geom, "geoms") else [geom]):
        if g.is_empty or g.geom_type != "Polygon":
            continue
        ax.add_patch(MPoly(list(g.exterior.coords), closed=True, **kw))
        for ring in g.interiors:
            ax.add_patch(MPoly(list(ring.coords), closed=True, facecolor="#2a2a30", edgecolor="none"))


def main():
    out = sys.argv[1]
    view = [float(v) for v in sys.argv[2:6]] if len(sys.argv) >= 6 else [-80, -60, 80, 60]
    data = load_kiez()
    plaza = load_plaza()
    bounds = box(-bw.HALF, -bw.HALF, bw.HALF, bw.HALF)
    bw.straighten_stop(data["roads"])
    bw.OUT_ASSETS = Path("/tmp/plot_ground_assets")
    bw.OUT_ASSETS.mkdir(exist_ok=True)
    bw.build_ground(data, plaza, bounds)
    g = bw.DEBUG_GEOM
    pl = json.load(open(Path(__file__).resolve().parents[1] / "data/placement.json"))
    fig, ax = plt.subplots(figsize=(14, 14 * (view[3] - view[1]) / (view[2] - view[0])), dpi=110)
    ax.set_facecolor("#3a3a42")                       # Fahrbahn
    draw_geom(ax, g["paving"], facecolor="#9a8f86", edgecolor="#403020", lw=0.6)
    draw_geom(ax, g["lawn"], facecolor="#4f7a3c", edgecolor="#203010", lw=0.6)
    draw_geom(ax, g["track"], facecolor="#6a6258", edgecolor="#000000", lw=0.5)
    for b in data["buildings"]:
        p = bw.to_poly(b)
        draw_geom(ax, p, facecolor="#8a5a4a", edgecolor="black", lw=0.5, alpha=0.9)
    for c in pl["cars"]:
        ax.plot(c["x"], c["y"], "s", color="#33c", ms=3)
    for p in pl["props"]:
        ax.plot(p["x"], p["y"], ".", color={"lantern": "yellow", "litter": "red", "bench": "orange"}.get(p["model"], "white"), ms=3)
    for k in ("tram", "bus"):
        ax.plot(pl[k]["x"], pl[k]["y"], "*", color="cyan", ms=10)
    ax.plot(pl["spawn"]["x"], pl["spawn"]["y"], "^", color="lime", ms=10)
    ax.set_xlim(view[0], view[2])
    ax.set_ylim(view[1], view[3])
    ax.set_aspect("equal")
    ax.grid(True, color="#ffffff", alpha=0.15)
    fig.savefig(out, bbox_inches="tight")


if __name__ == "__main__":
    main()
