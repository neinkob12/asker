"""Schreibt die Fahrstrecken für tools/check_drive.gd nach tools/drive_routes.json (Godot-Koordinaten).
Aufruf: python3 tools/export_routes.py   (nur nötig, wenn sich die Straßen ändern)."""
import json
import math
from pathlib import Path

from kiez_data import AREA, load_kiez

VEHICLE = ("primary", "secondary", "tertiary", "residential", "living_street", "service")
MIN_LENGTH = 40.0


def length(pts):
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def main() -> None:
    data = load_kiez()
    routes = []
    for r in data["roads"]:
        if r["class"] not in VEHICLE:
            continue
        pts = [(r["line"][i], -r["line"][i + 1]) for i in range(0, len(r["line"]), 2)]
        pts = [p for p in pts if AREA[0] - 10 < p[0] < AREA[2] + 10 and AREA[1] - 10 < -p[1] < AREA[3] + 10]
        if len(pts) < 2 or length(pts) < MIN_LENGTH:
            continue
        routes.append({"name": r.get("name", ""), "class": r["class"], "width": r["width"],
                       "pts": [[round(x, 2), round(z, 2)] for x, z in pts]})
    out = Path(__file__).with_name("drive_routes.json")
    out.write_text(json.dumps(routes, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(len(routes), "Strecken,", out.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
