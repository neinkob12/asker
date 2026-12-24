#!/usr/bin/env python3
"""Sucht für jeden Laden die beste Einrichtung und trägt sie in data/shop_rooms.json ein (`salt`, `nav`): python3 tools/plan_shops.py [--nur=kiosk] [--pruefen]

Rechnet in vier Teilen zugleich (tools/plan_shops.gd, eine gute Minute). Läuft nach build_shop_rooms.py und nach jeder Änderung an einem Raum
(scripts/shops/interiors/): Sonst passt der gemerkte Laufweg nicht mehr zur Theke. `--pruefen` zeigt nur, was nicht stimmt, und schreibt nichts."""
import json
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
FILE = HERE / "data/shop_rooms.json"


def main():
    only = [a for a in sys.argv[1:] if a.startswith("--nur=") or a.startswith("--wuerfe=")]
    with tempfile.TemporaryDirectory() as tmp:
        # erst schauen, ob alles übersetzt: Ein Skriptfehler ließe Godot sonst stumm stehen
        test = subprocess.run(["timeout", "60", "godot", "--headless", "--path", str(HERE), "--check-only", "--script", "tools/plan_shops.gd"], capture_output=True, text=True)
        if "Failed to compile" in test.stdout + test.stderr or "Parse Error" in test.stdout + test.stderr:
            sys.exit((test.stdout + test.stderr)[:3000])
        jobs = [subprocess.Popen(["timeout", "600", "godot", "--headless", "--path", str(HERE), "--script", "tools/plan_shops.gd", "--", f"--aus={tmp}/{i}.json", f"--teil={i}/4", *only],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for i in range(1, 5)]
        logs = [j.communicate()[0] for j in jobs]
        errors = Counter(line for log in logs for line in log.splitlines() if "ERROR" in line or "WARNING" in line or line.strip().startswith("at: "))
        for line, n in errors.most_common(20):
            print(f"{n:4} {line}")
        found = {}
        for i in range(1, 5):
            f = Path(tmp) / f"{i}.json"
            if f.exists():
                found.update(json.loads(f.read_text(encoding="utf-8")))
    for key, r in sorted(found.items(), key=lambda q: (q[1]["kind"], q[0])):
        if r["bad"] or r["missing"] or r["problems"]:
            print(f"{r['kind']:14} {key:36} voll {r['fill']:.2f}  {'; '.join(r['bad'])}{'  | fehlt: ' + ', '.join(r['missing']) if r['missing'] else ''}{'  | ' + ', '.join(sorted(set(r['problems']))) if r['problems'] else ''}")
    kinds = Counter(r["kind"] for r in found.values())
    print(f"{len(found)} Läden, {len(kinds)} Arten, {sum(1 for r in found.values() if r['bad'])} mit Mängeln, "
          f"{sum(1 for r in found.values() if r['missing'])} mit fehlenden Möbeln, Bauzeit im Mittel {sum(r['ms'] for r in found.values()) / max(len(found), 1):.0f} ms, höchstens {max((r['ms'] for r in found.values()), default=0):.0f} ms")
    if "--pruefen" in sys.argv:
        return
    data = json.loads(FILE.read_text(encoding="utf-8"))
    for room in data["rooms"]:
        if room["id"] in found:
            room["salt"], room["nav"] = found[room["id"]]["salt"], found[room["id"]]["nav"]
    write(data)


def write(data):
    """Eine Zeile je Laden, damit Änderungen lesbar bleiben."""
    head = {k: v for k, v in data.items() if k != "rooms"}
    text = json.dumps(head, ensure_ascii=False)[:-1] + (", " if head else "") + '"rooms": [\n' + ",\n".join(json.dumps(r, ensure_ascii=False) for r in data["rooms"]) + "\n]}\n"
    FILE.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
