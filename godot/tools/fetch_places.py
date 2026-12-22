#!/usr/bin/env python3
"""Holt die echten Orte (Läden, Gastronomie, Praxen …) rund um den Chlodwigplatz aus Overture Places.

Das ist RECHERCHE: Die Ausgabe (docs/recherche/laeden-chlodwigplatz.json) enthält echte Namen und wird vom Spiel NICHT
geladen. Sie dient `build_shops.py` nur dazu, die Art und die Lage der Läden zu bestimmen und zu prüfen, dass kein erfundener
Name einem echten gleicht (Regel HEIKEL, docs/recherche/README.md).

Quelle: Overture Maps Foundation, Thema "places" (Typ place), Lizenz CDLA Permissive 2.0 (Datensätze aus Meta, Microsoft u. a.;
je Ort steht die Quelle in `sources`). Google Maps ist keine Datenquelle (Lizenz, und von hier nicht erreichbar).
Geladen wird nur der Ausschnitt um den Mittelpunkt per HTTP-Bereichsabfragen direkt aus dem öffentlichen S3-Eimer, ohne
Zugangsdaten (Technik wie src/game3d/tools/build-kiez.py).

Aufruf (braucht Python 3.10+ und `pip install pyarrow`):
    python3 godot/tools/fetch_places.py                       neuestes Release, ±260 m
    python3 godot/tools/fetch_places.py --release 2026-12-16.0
    python3 godot/tools/fetch_places.py --radius 300

Ausgabe je Ort: id, name (echt! leer bei Praxen, Büros und Privatpersonen, place_privacy.py), kategorie (taxonomy.primary), kategorien (alle), x, y (lokale Meter um den Mittelpunkt, x Ost,
y Nord, wie die Daten des Weltbaus), adresse, vertrauen (0..1), status, quellen. Ganz oben: Release, Quelle, Lizenz, Zeit.
"""
from __future__ import annotations

import argparse
import concurrent.futures as cf
import io
import json
import math
import os
import re
import ssl
import struct
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq

BASE = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/"
ORIGIN = (6.9596, 50.9219)          # Länge, Breite des Mittelpunkts (wie src/game3d/tools/build-kiez.py)
M_LAT = 111_320.0
OUT = Path(__file__).resolve().parents[2] / "docs" / "recherche" / "laeden-chlodwigplatz.json"
COLUMNS = ["id", "geometry", "bbox", "confidence", "names.primary", "taxonomy", "basic_category", "addresses",
           "operating_status", "sources", "brand"]

_ctx = ssl.create_default_context(cafile=os.environ.get("SSL_CERT_FILE"))
_opener = urllib.request.build_opener(urllib.request.ProxyHandler(), urllib.request.HTTPSHandler(context=_ctx))


def fetch(url, headers=None):
    for attempt in range(5):
        try:
            return _opener.open(urllib.request.Request(url, headers=headers or {}), timeout=90).read()
        except Exception:
            if attempt == 4:
                raise
            time.sleep(1 + attempt)


class RangeFile(io.RawIOBase):
    """Datei im Eimer, gelesen per HTTP-Range."""

    def __init__(self, url, size):
        self.url, self.size, self.pos = url, size, 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else self.pos + off if whence == 1 else self.size + off
        return self.pos

    def readinto(self, b):
        if self.pos >= self.size:
            return 0
        end = min(self.size, self.pos + len(b)) - 1
        data = fetch(self.url, {"Range": f"bytes={self.pos}-{end}"})
        b[: len(data)] = data
        self.pos += len(data)
        return len(data)


def releases():
    xml = fetch(BASE + "?list-type=2&prefix=release/&delimiter=/").decode()
    found = re.findall(r"<Prefix>release/(\d{4}-\d{2}-\d{2}\.\d+)/</Prefix>", xml)
    return sorted(found, key=lambda n: [int(p) for p in re.split(r"[-.]", n)])


def list_keys(prefix):
    keys, token = [], None
    while True:
        url = BASE + "?list-type=2&prefix=" + urllib.parse.quote(prefix, safe="/=")
        if token:
            url += "&continuation-token=" + urllib.parse.quote(token, safe="")
        xml = fetch(url).decode()
        keys += zip(re.findall(r"<Key>(.*?)</Key>", xml), map(int, re.findall(r"<Size>(.*?)</Size>", xml)))
        more = re.search(r"<NextContinuationToken>(.*?)</NextContinuationToken>", xml)
        if not more:
            return keys
        token = more.group(1)


def overlaps(rg, box):
    stats = {}
    for i in range(rg.num_columns):
        c = rg.column(i)
        if c.path_in_schema.startswith("bbox.") and c.statistics is not None and c.statistics.has_min_max:
            stats[c.path_in_schema] = (c.statistics.min, c.statistics.max)
    if len(stats) < 4:
        return True
    return not (stats["bbox.xmin"][0] > box[1] or stats["bbox.xmax"][1] < box[0]
                or stats["bbox.ymin"][0] > box[3] or stats["bbox.ymax"][1] < box[2])


def scan(task):
    key, size, box = task
    pf = pq.ParquetFile(io.BufferedReader(RangeFile(BASE + key, size), buffer_size=1 << 20))
    known = set(pf.schema_arrow.names)
    columns = [c for c in COLUMNS if c.split(".")[0] in known]
    out = []
    for i in range(pf.metadata.num_row_groups):
        if not overlaps(pf.metadata.row_group(i), box):
            continue
        t = pf.read_row_group(i, columns=columns)
        b = t.column("bbox").combine_chunks()
        xmin, xmax = b.field("xmin").to_numpy(), b.field("xmax").to_numpy()
        ymin, ymax = b.field("ymin").to_numpy(), b.field("ymax").to_numpy()
        t = t.filter(pa.array((xmax >= box[0]) & (xmin <= box[1]) & (ymax >= box[2]) & (ymin <= box[3])))
        out += t.to_pylist()
    return out


def point(wkb: bytes):
    """Länge, Breite aus einem WKB-Punkt."""
    order = "<" if wkb[0] == 1 else ">"
    kind = struct.unpack(order + "I", wkb[1:5])[0] & 0xFF
    if kind != 1:
        return None
    return struct.unpack(order + "dd", wkb[5:21])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--release", default=None)
    ap.add_argument("--radius", type=float, default=260.0, help="halbe Kantenlänge des Ausschnitts in Metern")
    ap.add_argument("--out", default=str(OUT))
    args = ap.parse_args()
    release = args.release or releases()[-1]
    lng0, lat0 = ORIGIN
    m_lng = M_LAT * math.cos(math.radians(lat0))
    dlng, dlat = args.radius / m_lng, args.radius / M_LAT
    box = (lng0 - dlng, lng0 + dlng, lat0 - dlat, lat0 + dlat)
    keys = list_keys(f"release/{release}/theme=places/type=place/")
    if not keys:
        raise SystemExit(f"Im Release {release} gibt es keine Orte. Vorhanden: {', '.join(releases())}")
    print(f"{len(keys)} Dateien im Release {release}, suche den Ausschnitt …", file=sys.stderr)
    rows = []
    with cf.ThreadPoolExecutor(8) as ex:
        for found in ex.map(scan, [(k, s, box) for k, s in keys]):
            rows += found
    places = []
    for r in rows:
        pt = point(r["geometry"])
        if pt is None:
            continue
        x, y = (pt[0] - lng0) * m_lng, (pt[1] - lat0) * M_LAT
        if abs(x) > args.radius or abs(y) > args.radius:
            continue
        tax = r.get("taxonomy") or {}
        adr = (r.get("addresses") or [{}])[0] or {}
        places.append({
            "id": r["id"],
            "name": ((r.get("names") or {}).get("primary") or "").strip(),
            "kategorie": tax.get("primary") or r.get("basic_category") or "",
            "kategorien": list(dict.fromkeys(([tax.get("primary")] if tax.get("primary") else [])
                                             + list(tax.get("alternates") or []))),
            "x": round(x, 1), "y": round(y, 1),
            "adresse": ", ".join(p for p in (adr.get("freeform"), adr.get("postcode"), adr.get("locality")) if p),
            "vertrauen": round(r.get("confidence") or 0.0, 2),
            "status": r.get("operating_status") or "",
            "marke": ((r.get("brand") or {}).get("names") or {}).get("primary") or "",
            "quellen": sorted({s.get("dataset") for s in (r.get("sources") or []) if s.get("dataset")}),
        })
    places.sort(key=lambda p: (p["y"], p["x"], p["id"]))
    from place_privacy import scrub
    print(f"{scrub(places)} Praxis- und Privatnamen entfernt", file=sys.stderr)
    doc = {
        "hinweis": "RECHERCHE mit echten Namen von Läden und öffentlichen Orten (Praxis- und Privatnamen entfernt, siehe "
                   "godot/tools/place_privacy.py). Wird vom Spiel nicht geladen. Nicht ins Spiel kopieren (Regel HEIKEL).",
        "quelle": "Overture Maps Foundation, Thema places (Typ place)",
        "lizenz": "CDLA Permissive 2.0 (https://cdla.dev/permissive-2-0/), Daten aus Meta, Microsoft u. a.",
        "release": release,
        "mittelpunkt": {"lng": lng0, "lat": lat0},
        "halbe_kante_m": args.radius,
        "anzahl": len(places),
        "orte": places,
    }
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(places)} Orte nach {args.out}", file=sys.stderr)


if __name__ == "__main__":
    main()
