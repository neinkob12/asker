"""Liest die Kiez-Daten aus den TypeScript-Dateien des Browser-Spiels (src/game3d/world/data/)."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "src/game3d/world/data"


KIEZ_JSON = Path(__file__).resolve().parent / "kiez"
KIEZ = "suedstadt"          # der Ausschnitt des Godot-Spiels (Auftrag 56)
# Kartenfläche in Daten-Koordinaten (Westen, Süden, Osten, Norden) in Metern um den Ursprung. Alle Werkzeuge nehmen sie von
# hier; zur Laufzeit steht sie in scripts/world_area.gd (tools/check_map.gd prüft, dass beide übereinstimmen).
AREA = (-660.0, -330.0, 660.0, 440.0)
RAIL_JOIN = 0.05            # Gleisstücke mit gemeinsamem Endpunkt werden ein Gleis


def in_area(x, y, margin=0.0):
    """Liegt der Punkt in der Karte, mindestens `margin` Meter vom Rand?"""
    return AREA[0] + margin <= x <= AREA[2] - margin and AREA[1] + margin <= y <= AREA[3] - margin


def load_kiez(name=KIEZ):
    """Kiez-Daten: aus godot/tools/kiez/<name>.json (Auftrag 56) oder aus der TypeScript-Datei des Browser-Spiels."""
    path = KIEZ_JSON / f"{name}.json"
    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
        _old_first(data)
        _join_rails(data)
        return data
    return _load_ts(name)


def _old_first(data):
    """Häuser des ersten Ausschnitts (Chlodwigplatz) zuerst und in alter Reihenfolge: Farbe, Dach und Geschosse eines Hauses
    hängen an seiner Nummer, der Platz soll nach dem Ausbau aussehen wie vorher."""
    order = {tuple(b["ring"]): k for k, b in enumerate(_load_ts("chlodwigplatz")["buildings"])}
    data["buildings"].sort(key=lambda b: order.get(tuple(b["ring"]), len(order)))
    data["first_buildings"] = sum(1 for b in data["buildings"] if tuple(b["ring"]) in order)


def _join_rails(data):
    """Die Gleise liegen in Stücken vor (Weichen teilen sie). Die zwei Durchgangsgleise werden je eine Linie und stehen vorn
    (stops.long_rails nimmt die ersten zwei): Gleis 0 von Osten nach Westen, Gleis 1 von Westen nach Osten."""
    rails = [r for r in data["roads"] if r["class"] == "rail"]
    others = [r for r in data["roads"] if r["class"] != "rail"]
    west, _, east, _ = AREA

    def ends(r):
        return r["line"][:2], r["line"][-2:]

    def near(p, q):
        return abs(p[0] - q[0]) < RAIL_JOIN and abs(p[1] - q[1]) < RAIL_JOIN

    joined, used = [], set()
    for start_x, end_x in ((east, west), (west, east)):
        first = next(k for k, r in enumerate(rails) if abs(ends(r)[0][0] - start_x) < 0.5)
        chain, line = [first], list(rails[first]["line"])
        while abs(line[-2] - end_x) > 0.5:
            # An einer Weiche geht es dorthin weiter, wo das Stück den Rand erreicht (nicht in die Wendeschleife).
            step = next(k for k, r in enumerate(rails) if k not in chain and near(ends(r)[0], line[-2:])
                        and abs(ends(r)[1][0] - end_x) < 0.5)
            chain.append(step)
            line += rails[step]["line"][2:]
        used.update(chain)
        joined.append({**rails[first], "line": line})
    data["roads"] = joined + [r for k, r in enumerate(rails) if k not in used] + others


def _load_ts(name):
    """Die Datei ist ein TypeScript-Objekt aus Zahlen und Zeichenketten; wir machen daraus JSON."""
    text = (DATA / f"{name}.ts").read_text(encoding="utf-8")
    body = text[text.index("= {") + 2: text.rindex("};") + 1]
    body = re.sub(r"//.*", "", body)
    body = re.sub(r"'([^']*)'", r'"\1"', body)
    body = re.sub(r'(?<=[{,\s])([A-Za-z_]\w*)\s*:', r'"\1":', body)
    body = re.sub(r",(\s*[}\]])", r"\1", body)
    return json.loads(body)


def _nums(text):
    return [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?", text)]


def _section(text, key):
    """Der Text zwischen 'key: [' und der passenden ']'."""
    m = re.search(rf"\b{key}:\s*\[", text)
    if not m:
        return ""
    depth, i = 1, m.end()
    while depth:
        c = text[i]
        depth += (c == "[") - (c == "]")
        i += 1
    return text[m.end(): i - 1]


def load_plaza(name="chlodwigplatz-plaza"):
    """Der Platz vor der Severinstorburg: Achse, Einlagen, Bänke, Laternen ... in Achsenkoordinaten (s, t)."""
    text = re.sub(r"//.*", "", (DATA / f"{name}.ts").read_text(encoding="utf-8"))
    ax = re.search(r"axis:\s*\{\s*x:\s*(-?[\d.]+),\s*y:\s*(-?[\d.]+),\s*angle:\s*\(([\d.]+)", text)
    plan = {"axis": {"x": float(ax.group(1)), "y": float(ax.group(2)), "angle_deg": float(ax.group(3))}}
    inlays = []
    for m in re.finditer(r"\{\s*shape:\s*'rect',\s*s:\s*\[([^\]]*)\],\s*t:\s*\[([^\]]*)\]", text):
        inlays.append({"shape": "rect", "s": _nums(m.group(1)), "t": _nums(m.group(2))})
    for m in re.finditer(r"\{\s*shape:\s*'disc',\s*at:\s*\[([^\]]*)\],\s*radius:\s*([\d.]+)", text):
        inlays.append({"shape": "disc", "at": _nums(m.group(1)), "radius": float(m.group(2))})
    plan["inlays"] = inlays
    fm = re.search(r"fountain:\s*\{\s*at:\s*\[([^\]]*)\],\s*radius:\s*([\d.]+)", text)
    plan["fountain"] = {"at": _nums(fm.group(1)), "radius": float(fm.group(2))}
    benches = []
    for m in re.finditer(r"\{\s*at:\s*\[([^\]]*)\],\s*face:\s*\[([^\]]*)\]", _section(text, "benches")):
        benches.append({"at": _nums(m.group(1)), "face": _nums(m.group(2))})
    plan["benches"] = benches
    plan["bins"] = [_nums(m.group(1)) for m in re.finditer(r"at:\s*\[([^\]]*)\]", _section(text, "bins"))]
    plan["planters"] = [{"at": _nums(m.group(1)), "model": m.group(2)} for m in
                        re.finditer(r"at:\s*\[([^\]]*)\],\s*model:\s*'(\w+)'", _section(text, "planters"))]
    plan["bike_rows"] = [{"from": _nums(m.group(1)), "to": _nums(m.group(2)), "step": float(m.group(3))} for m in
                         re.finditer(r"from:\s*\[([^\]]*)\],\s*to:\s*\[([^\]]*)\],\s*step:\s*([\d.]+)",
                                     _section(text, "bikeRows"))]
    plan["bollard_rows"] = [{"from": _nums(m.group(1)), "to": _nums(m.group(2)), "step": float(m.group(3))} for m in
                            re.finditer(r"from:\s*\[([^\]]*)\],\s*to:\s*\[([^\]]*)\],\s*step:\s*([\d.]+)",
                                        _section(text, "bollards"))]
    lamps = []
    for m in re.finditer(r"\[\s*(-?[\d.]+),\s*(-?[\d.]+)\s*\]", _section(text, "lamps")):
        lamps.append([float(m.group(1)), float(m.group(2))])
    plan["lamps"] = lamps
    return plan
