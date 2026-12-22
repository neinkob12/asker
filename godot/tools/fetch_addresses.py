#!/usr/bin/env python3
"""Holt Straßen und Hausnummern rund um den Chlodwigplatz aus Overture (Thema addresses), damit eine Tür eine Hausnummer
bekommt und Läden über ihre Adresse statt nur über die Nähe zugeordnet werden (Auftrag 56).

Es sind Gebäudeadressen ohne Personen. Technik und Koordinaten wie fetch_places.py (x Ost, y Nord, Meter um den Mittelpunkt).
Aufruf: python3 godot/tools/fetch_addresses.py [--radius 480] [--release 2026-12-16.0]
Ausgabe: docs/recherche/adressen-suedstadt.json
"""
from __future__ import annotations

import argparse
import concurrent.futures as cf
import io
import json
import math
import sys
from collections import Counter
from pathlib import Path

import pyarrow.compute as pc
import pyarrow.parquet as pq

from fetch_places import BASE, M_LAT, ORIGIN, RangeFile, list_keys, overlaps, point, releases

OUT = Path(__file__).resolve().parents[2] / "docs" / "recherche" / "adressen-suedstadt.json"
COLUMNS = ["geometry", "bbox", "street", "number", "postcode", "sources"]


def scan(task):
    key, size, box = task
    pf = pq.ParquetFile(io.BufferedReader(RangeFile(BASE + key, size), buffer_size=1 << 20))
    out = []
    for i in range(pf.metadata.num_row_groups):
        if not overlaps(pf.metadata.row_group(i), box):
            continue
        t = pf.read_row_group(i, columns=COLUMNS)
        b = t.column("bbox")
        def f(name):
            return pc.struct_field(b, name)
        keep = pc.and_(pc.and_(pc.greater_equal(f("xmax"), box[0]), pc.less_equal(f("xmin"), box[1])),
                       pc.and_(pc.greater_equal(f("ymax"), box[2]), pc.less_equal(f("ymin"), box[3])))
        out += t.filter(keep).to_pylist()
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--release", default=None)
    ap.add_argument("--radius", type=float, default=480.0)
    ap.add_argument("--out", default=str(OUT))
    args = ap.parse_args()
    release = args.release or releases()[-1]
    lng0, lat0 = ORIGIN
    m_lng = M_LAT * math.cos(math.radians(lat0))
    dlng, dlat = args.radius / m_lng, args.radius / M_LAT
    box = (lng0 - dlng, lng0 + dlng, lat0 - dlat, lat0 + dlat)
    keys = list_keys(f"release/{release}/theme=addresses/type=address/")
    rows, sources = [], Counter()
    with cf.ThreadPoolExecutor(8) as ex:
        for found in ex.map(scan, [(k, s, box) for k, s in keys]):
            rows += found
    seen = {}
    for r in rows:
        pt = point(r["geometry"])
        if pt is None or not r["street"] or not r["number"]:
            continue
        for s in r["sources"] or []:
            sources[s.get("dataset")] += 1
        x, y = (pt[0] - lng0) * m_lng, (pt[1] - lat0) * M_LAT
        seen[(r["street"], r["number"])] = {"s": r["street"], "n": r["number"], "x": round(x, 1), "y": round(y, 1)}
    if not seen:
        raise SystemExit("Keine Adressen im Ausschnitt.")
    items = sorted(seen.values(), key=lambda a: (a["s"], int("".join(c for c in a["n"] if c.isdigit()) or 0), a["n"]))
    head = {"quelle": "Overture Maps Foundation, Thema addresses", "datensaetze": dict(sources), "release": release,
            "mittelpunkt": {"lng": lng0, "lat": lat0}, "halbe_kante_m": args.radius, "anzahl": len(items)}
    lines = ",\n".join("  " + json.dumps(a, ensure_ascii=False) for a in items)
    text = json.dumps(head, ensure_ascii=False, indent=1)[:-2] + ',\n "adressen": [\n' + lines + "\n ]\n}\n"
    Path(args.out).write_text(text, encoding="utf-8")
    print(f"{len(items)} Adressen, {len({a['s'] for a in items})} Straßen nach {args.out}", file=sys.stderr)


if __name__ == "__main__":
    main()
