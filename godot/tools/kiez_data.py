"""Liest die Kiez-Daten aus den TypeScript-Dateien des Browser-Spiels (src/game3d/world/data/)."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "src/game3d/world/data"


def load_kiez(name="chlodwigplatz"):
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
