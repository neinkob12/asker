#!/usr/bin/env python3
"""Vergleicht die Abschnitte von data/placement.json, die andere Teile des Spiels (Verkehr, Bahn, Überfälle …) voraussetzen,
mit einem früheren Stand. Aufruf:  python3 godot/tools/compare_placement.py [alt.json] [neu.json]
Ohne Angaben: alt = der Stand im letzten Commit (git show HEAD:godot/data/placement.json), neu = data/placement.json.
Endet mit Fehlercode 1, wenn sich einer der festen Abschnitte unterscheidet."""
import json
import subprocess
import sys
from pathlib import Path

FIXED = ["cars", "props", "trees", "tram", "bus", "stops", "plaza", "spawn", "gate", "bounds", "footprints", "doors", "tufts", "bushes"]
root = Path(__file__).resolve().parents[2]
new_path = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "godot/data/placement.json"
if len(sys.argv) > 1:
    old = json.loads(Path(sys.argv[1]).read_text())
else:
    old = json.loads(subprocess.check_output(["git", "show", "HEAD:godot/data/placement.json"], cwd=root))
new = json.loads(new_path.read_text())
bad = [k for k in FIXED if old.get(k) != new.get(k)]
for k in FIXED:
    print(f"  {k:10s} {'GLEICH' if k not in bad else 'ANDERS'}")
changed = [k for k in sorted(set(old) | set(new)) if k not in FIXED and old.get(k) != new.get(k)]
print("  geändert (erlaubt): " + ", ".join(changed))
print("Alle festen Abschnitte unverändert." if not bad else "FEHLER: verändert: " + ", ".join(bad))
sys.exit(1 if bad else 0)
