"""Offene Geodaten für einen beliebigen Ausschnitt von Köln laden (Auftrag 66, docs/strassenfotos.md).

  photos(...)     Panoramax: Straßenfotos, nur Metadaten (Ort, Blickrichtung, Bildwinkel, Datum), CC BY-SA 4.0
  mapillary(...)  Mapillary: Straßenfotos, nur Metadaten samt berechneter Lage und Drehung der Kamera, CC BY-SA 4.0 (braucht einen Schlüssel, siehe dort)
  buildings(...)  Geobasis NRW, 3D-Gebäude LoD2 über ogc-api.nrw.de: echte Grundrisse, Höhen, Dachflächen, Datenlizenz Deutschland Zero 2.0
  addresses(...)  Geobasis NRW, Gebäudereferenzen: amtliche Hausnummern mit Lage, Datenlizenz Deutschland Zero 2.0
  commons(...)    Wikimedia Commons: Hausfotos, deren Dateiname die Adresse nennt („Elsaßstraße 9, 1, Neustadt-Süd, Köln“), Lizenz je Bild
  osm(...)        OpenStreetMap: Straßen mit Parken und Radweg, Bäume, Laternen, Bügel, Hausangaben, ODbL 1.0

Alles landet in einem Zwischenspeicher außerhalb des Repos (`--cache`, sonst ~/.cache/koeln-geo); ein zweiter Lauf lädt nichts.
Koordinaten: Meter um einen Ursprung (x Osten, y Norden), dieselbe Umrechnung wie src/game3d/tools/build-kiez.py.
Google Street View und Google Maps werden nicht benutzt: Ihre Bedingungen erlauben kein Nachbauen aus den Inhalten.
"""
from __future__ import annotations

import concurrent.futures as cf
import hashlib
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ORIGIN = (6.9596, 50.9219)          # Chlodwigplatz
M_LAT = 111_320.0
CACHE = Path.home() / ".cache" / "koeln-geo"
AGENT = "geodata-fetch/1.0"
PANORAMAX = "https://api.panoramax.xyz/api/search"
LOD2 = "https://ogc-api.nrw.de/3dg/v1/collections/building/items"
ADDR = "https://ogc-api.nrw.de/gebref/v1/collections/gebref/items"
COMMONS = "https://commons.wikimedia.org/w/api.php"
OSM = "https://api.openstreetmap.org/api/0.6/map.json"
MAPILLARY = "https://graph.mapillary.com"
PAUSE = 10.0                         # Sekunden zwischen zwei Abfragen an Wikimedia
PAGE = 1000                          # mehr liefert die Fotosuche nie auf einmal

ROOF = {"1000": "flat", "2100": "skillion", "2200": "skillion", "3100": "gabled", "3200": "hipped", "3300": "half-hipped", "3400": "mansard",
        "3500": "pyramidal", "3600": "cone", "3700": "dome", "3800": "sawtooth", "3900": "round", "4000": "tower", "5000": "mixed"}


class Frame:
    """Umrechnung zwischen Grad und Metern um den Ursprung."""

    def __init__(self, origin=ORIGIN):
        self.lng0, self.lat0 = origin
        self.m_lng = M_LAT * math.cos(math.radians(self.lat0))

    def to_m(self, lng, lat):
        return (lng - self.lng0) * self.m_lng, (lat - self.lat0) * M_LAT

    def to_deg(self, x, y):
        return self.lng0 + x / self.m_lng, self.lat0 + y / M_LAT

    def bbox(self, area):
        return (*self.to_deg(area[0], area[1]), *self.to_deg(area[2], area[3]))


def _headers(url):
    token = os.environ.get("MAPILLARY_TOKEN") if url.startswith(MAPILLARY) else None
    return {"User-Agent": AGENT, **({"Authorization": f"OAuth {token}"} if token else {})}


def get(url, cache, fresh=False, tries=4):
    path = Path(cache) / (hashlib.sha1(url.encode()).hexdigest() + ".bin")
    if path.exists() and not fresh:
        return path.read_bytes()
    for k in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=_headers(url)), timeout=90) as r:
                body = r.read()
            break
        except urllib.error.HTTPError as e:
            if e.code in (400, 404):
                raise
            err = e
            if e.code == 429:                            # gedrosselt: so lange warten, wie der Server es sagt
                time.sleep(min(max(int(e.headers.get("retry-after") or 5), 20), 90))
        except (urllib.error.URLError, ConnectionError, TimeoutError) as e:
            err = e
        if k == tries - 1:
            raise err
        time.sleep(2 ** (k + 1))
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp%d" % (id(body) % 100000))
    tmp.write_bytes(body)
    tmp.replace(path)
    return body


def split(b):
    mx, my = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    return [(b[0], b[1], mx, my), (mx, b[1], b[2], my), (b[0], my, mx, b[3]), (mx, my, b[2], b[3])]


def tiles(b, dx, dy):
    nx, ny = max(1, math.ceil((b[2] - b[0]) / dx)), max(1, math.ceil((b[3] - b[1]) / dy))
    sx, sy = (b[2] - b[0]) / nx, (b[3] - b[1]) / ny
    return [(b[0] + i * sx, b[1] + j * sy, b[0] + (i + 1) * sx, b[1] + (j + 1) * sy) for i in range(nx) for j in range(ny)]


def fmt(b):
    return ",".join("%.6f" % v for v in b)


def each(fn, items, threads=4):
    with cf.ThreadPoolExecutor(threads) as pool:
        return list(pool.map(fn, items))


# ------------------------------------------------------------------------------------------------------------------------ Fotos

def _photo_tile(b, cache, fresh):
    d = json.loads(get(f"{PANORAMAX}?bbox={fmt(b)}&limit={PAGE}", cache, fresh))
    if len(d["features"]) < PAGE:
        return d["features"]
    return [f for q in split(b) for f in _photo_tile(q, cache, fresh)]


def _fov(p):
    """Waagerechter Bildwinkel: aus den Metadaten, sonst aus der Kleinbild-Brennweite, sonst ein vorsichtiger Wert."""
    io = p.get("pers:interior_orientation") or {}
    ex = p.get("exif") or {}
    if io.get("field_of_view"):
        return float(io["field_of_view"]), True
    try:
        f35 = float(ex.get("Exif.Photo.FocalLengthIn35mmFilm") or 0)
    except ValueError:
        f35 = 0
    if f35 > 0:
        return round(math.degrees(2 * math.atan(18.0 / f35)), 1), True
    return 60.0, False


def photos(frame, area, cache=CACHE, fresh=False):
    """Alle Fotos im Ausschnitt, nach Aufnahmezeit sortiert. Es wird kein Bild geladen."""
    raw = [f for part in each(lambda b: _photo_tile(b, cache, fresh), tiles(frame.bbox(area), 0.006, 0.004)) for f in part]
    out = {}
    for f in raw:
        p = f["properties"]
        x, y = frame.to_m(*f["geometry"]["coordinates"][:2])
        fov, known = _fov(p)
        out[f["id"]] = {"id": f["id"], "x": round(x, 1), "y": round(y, 1), "az": p.get("view:azimuth"), "fov": fov, "fov_known": known,
                        "date": p["datetime"][:10], "seq": f["collection"], "by": p.get("geovisio:producer") or "", "license": p.get("license"),
                        "acc": p.get("quality:horizontal_accuracy"), "url": f["assets"]["sd"]["href"], "hd": f["assets"]["hd"]["href"]}
    return sorted(out.values(), key=lambda p: (p["date"], p["seq"], p["id"]))


def mapillary(frame, area, cache=CACHE, fresh=False):
    """Alle Mapillary-Fotos im Ausschnitt, nur Metadaten. Der Schlüssel steht nie im Code: In der Cloud setzt ihn der Zugang der Umgebung ein
    (Netzwerk-Geheimnis für graph.mapillary.com), sonst kommt er aus der Umgebungsvariable MAPILLARY_TOKEN."""
    fields = "id,captured_at,computed_compass_angle,compass_angle,geometry,computed_geometry,computed_rotation,camera_type,camera_parameters,is_pano,sequence"

    def tile(b):
        d = json.loads(get(f"{MAPILLARY}/images?limit=2000&fields={fields}&bbox={fmt(b)}", cache, fresh))["data"]
        return d if len(d) < 2000 else [f for q in split(b) for f in tile(q)]

    out = {}
    for d in [d for part in each(tile, tiles(frame.bbox(area), 0.0016, 0.0009), 6) for d in part]:
        x, y = frame.to_m(*(d.get("computed_geometry") or d["geometry"])["coordinates"][:2])
        cam = d.get("camera_parameters") or []
        pano = bool(d.get("is_pano"))
        fov = 360.0 if pano else math.degrees(2 * math.atan(0.5 / cam[0])) if cam and cam[0] else 60.0
        out[d["id"]] = {"id": d["id"], "x": x, "y": y, "az": d.get("computed_compass_angle", d.get("compass_angle")), "fov": fov, "pano": pano,
                        "rot": d.get("computed_rotation"), "cam": cam, "type": d.get("camera_type"), "seq": d["sequence"], "t": d["captured_at"] / 1000,
                        "date": time.strftime("%Y-%m-%d", time.gmtime(d["captured_at"] / 1000))}
    return sorted(out.values(), key=lambda p: (p["seq"], p["t"], p["id"]))


# -------------------------------------------------------------------------------------------------------------- Gebäude (LoD2)

G = "{http://www.opengis.net/gml}"
B = "{http://www.opengis.net/citygml/building/1.0}"
GID = G + "id"


def _lod2_tile(b, cache, fresh, limit=400):
    root = ET.fromstring(get(f"{LOD2}?f=citygml&bbox={fmt(b)}&limit={limit}", cache, fresh))
    found = [e for e in root.iter(B + "Building")]
    if len(found) < limit:
        return found
    return [e for q in split(b) for e in _lod2_tile(q, cache, fresh, limit)]


def _rings(surface, frame):
    for poly in surface.iter(G + "Polygon"):
        ext = poly.find(f"{G}exterior/{G}LinearRing/{G}posList")
        if ext is None:
            continue
        v = [float(t) for t in ext.text.split()]
        pts = [(*frame.to_m(v[k], v[k + 1]), v[k + 2]) for k in range(0, len(v) - 3, 3)]
        yield [(round(x, 2), round(y, 2), round(z, 2)) for x, y, z in pts]


def buildings(frame, area, cache=CACHE, fresh=False):
    """Gebäudeteile mit Grundriss, Höhen über dem Boden und Dachflächen: {id, part, function, roof, height, z0, ground, roofs, walls}"""
    seen, out = set(), []
    for e in [e for part in each(lambda b: _lod2_tile(b, cache, fresh), tiles(frame.bbox(area), 0.003, 0.002)) for e in part]:
        bid = e.get(GID)
        if bid in seen:
            continue
        seen.add(bid)
        parts = list(e.iter(B + "BuildingPart")) or [e]
        fn = e.findtext(B + "function") or ""
        for part in parts:
            code = part.findtext(B + "roofType") or e.findtext(B + "roofType") or ""
            height = part.findtext(B + "measuredHeight") or e.findtext(B + "measuredHeight")
            ground = [r for s in part.iter(B + "GroundSurface") for r in _rings(s, frame)]
            roofs = [r for s in part.iter(B + "RoofSurface") for r in _rings(s, frame)]
            if not ground or not roofs:
                continue
            z0 = min(p[2] for r in ground for p in r)
            rel = [[(x, y, round(z - z0, 2)) for x, y, z in r] for r in roofs]
            storeys = part.findtext(B + "storeysAboveGround") or e.findtext(B + "storeysAboveGround")
            out.append({"id": bid, "part": part.get(GID), "function": fn, "roof": ROOF.get(code, "other"), "roof_code": code,
                        "height": round(float(height), 2) if height else round(max(p[2] for r in rel for p in r), 2), "z0": z0,
                        "storeys": int(storeys) if storeys else None, "ground": [[p[:2] for p in r] for r in ground], "roofs": rel})
    return out


# --------------------------------------------------------------------------------------------------------------- OpenStreetMap

def _osm_tile(b, cache, fresh):
    try:
        return json.loads(get(f"{OSM}?bbox={fmt(b)}", cache, fresh))["elements"]
    except urllib.error.HTTPError:                       # mehr als 50.000 Punkte in einem Stück
        return [e for q in split(b) for e in _osm_tile(q, cache, fresh)]


PRIVATE = re.compile(r"^(contact|phone|email|website|fax|operator|name|inscription|memorial|addr:housename|note|fixme|description|source|opening)", re.I)


def osm(frame, area, cache=CACHE, fresh=False):
    """{"nodes": [...], "ways": [...]} mit Koordinaten in Metern. Namen behalten nur Straßen, alles Persönliche fällt weg."""
    raw = {}
    for e in [e for part in each(lambda b: _osm_tile(b, cache, fresh), tiles(frame.bbox(area), 0.006, 0.004), 2) for e in part]:
        raw[(e["type"], e["id"])] = e
    pos = {i: frame.to_m(e["lon"], e["lat"]) for (t, i), e in raw.items() if t == "node"}
    nodes, ways = [], []
    for (t, i), e in sorted(raw.items()):
        tags = e.get("tags") or {}
        if not tags or t == "relation" or "memorial" in tags:
            continue
        clean = {k: v for k, v in tags.items() if not PRIVATE.match(k) or (k == "name" and "highway" in tags)}
        if t == "node":
            nodes.append({"id": i, "x": round(pos[i][0], 1), "y": round(pos[i][1], 1), "tags": clean})
        else:
            pts = [pos[n] for n in e["nodes"] if n in pos]
            if len(pts) > 1:
                ways.append({"id": i, "line": [(round(x, 1), round(y, 1)) for x, y in pts], "tags": clean})
    return {"nodes": nodes, "ways": ways}


# ---------------------------------------------------------------------------------------------------- Hausnummern und Hausfotos

def plain_street(name):
    """Einheitliche Schreibweise: „Bonner Str.“ und „Bonner Straße“ sind dieselbe Straße."""
    return re.sub(r"[^a-zäöü0-9]", "", re.sub(r"str(asse|aße|\.|$)", "str", name.lower()).replace("ß", "ss"))


def addresses(frame, area, cache=CACHE, fresh=False):
    """[{street, key, nr, x, y}]: amtliche Hausnummern, ohne Personen."""
    def load(b):
        d = json.loads(get(f"{ADDR}?f=json&limit=1000&bbox={fmt(b)}", cache, fresh))["features"]
        return d if len(d) < 1000 else [e for q in split(b) for e in load(q)]
    out = {}
    for e in [e for part in each(load, tiles(frame.bbox(area), 0.006, 0.004)) for e in part]:
        p = e["properties"]
        x, y = frame.to_m(*e["geometry"]["coordinates"][:2])
        out[e["id"]] = {"street": p["str"], "key": plain_street(p["str"]), "nr": (p["hnr"] + (p.get("adz") or "")).lower(), "x": round(x, 1), "y": round(y, 1)}
    return sorted(out.values(), key=lambda a: (a["key"], a["nr"]))


def denkmaeler(districts, addr, cache=CACHE, fresh=False, tries=4):
    """Denkmallisten der Stadtteile aus der Wikipedia (CC BY-SA 4.0, nach der Denkmalliste der Stadt Köln): Bauzeit und Art je Adresse.
    Übernommen werden nur diese beiden Angaben, keine Texte. Ein Stadtteil, der nicht antwortet, fehlt eben (Meldung auf stderr)."""
    at = {(a["key"], a["nr"]): a for a in addr}
    out = []
    for part in districts:
        url = "https://de.wikipedia.org/w/index.php?" + urllib.parse.urlencode({"title": f"Liste der Baudenkmäler im Kölner Stadtteil {part}", "action": "raw"})
        try:
            text = get(url, cache, fresh, tries).decode("utf-8")
        except (urllib.error.URLError, OSError) as e:
            print(f"  Denkmalliste {part}: nicht erreichbar ({e}), später noch einmal starten", file=sys.stderr)
            continue
        for row in re.findall(r"\{\{Denkmalliste Köln Tabellenzeile(.*?)\}\}", text, re.S):
            d = {k.strip(): v.strip() for k, _, v in (c.partition("=") for c in row.split("|"))}
            m = re.match(r"(.+?) (\d.*)$", d.get("Adresse", ""))
            if not m:
                continue
            years = [int(y) for y in re.findall(r"\b1[0-9]\d\d\b|\b20\d\d\b", d.get("Bauzeit", ""))]
            # „24–26“ und „13/15“ gelten für jede Hausnummer dieser Straßenseite dazwischen
            nums = re.findall(r"(\d+)\s*([a-z]?)", m[2])
            span = [n + b for n, b in nums]
            if len(nums) == 2 and re.search(r"[–-]", m[2]):
                a, b = int(nums[0][0]), int(nums[1][0])
                span += [str(n) for n in range(a, b, 2)] if a < b < a + 30 else []
            for nr in sorted(set(span)):
                a = at.get((plain_street(m[1]), nr))
                if a:
                    out.append({"street": a["street"], "nr": a["nr"], "jahr": years[0] if years else None, "art": re.sub(r"[\[\]]", "", d.get("Bezeichnung", ""))})
    return out


def _commons(cache, fresh, tries=6, **q):
    """Eine Seite der Antwort nach der anderen; Geladenes bleibt im Zwischenspeicher, ein neuer Lauf macht dort weiter."""
    q = {**q, "action": "query", "format": "json", "formatversion": 2}
    cont = {}
    while True:
        d = json.loads(get(COMMONS + "?" + urllib.parse.urlencode(sorted({**q, **cont}.items())), cache, fresh, tries=tries))
        yield d.get("query", {})
        cont = d.get("continue")
        if not cont:
            return
        if not (Path(cache) / (hashlib.sha1((COMMONS + "?" + urllib.parse.urlencode(sorted({**q, **cont}.items()))).encode()).hexdigest() + ".bin")).exists():
            time.sleep(PAUSE)


ADDRESS = re.compile(r"^(?:Köln[- ,]+)?(?:Stolpersteine Köln, (?:Wohnhaus|Verlegestelle) )?(.+?) (\d+)(?:[-–]\d+)?\s?([a-z])?(?![a-z0-9])(.*)$", re.I)
NOT_A_HOUSE = re.compile(r"stolperstein|nubbel|umzug|portrait|porträt|gedenktafel|hausnummer|klingel|verlegestelle", re.I)


def commons(districts, addr, cache=CACHE, fresh=False, town="Köln", tries=6):
    """Hausfotos eines Stadtteils (Ortsname in Wikimedia Commons, z.B. „Neustadt-Süd“). Zugeordnet wird über Straße und Hausnummer im
    Dateinamen; der Name selbst kommt nicht in die Ausgabe. Wenige große Abfragen mit Pause dazwischen, wie Wikimedia es verlangt."""
    at = {(a["key"], a["nr"]): a for a in addr}
    files = {}
    for part in districts:
        try:
            for d in _commons(cache, fresh, tries, generator="search", gsrsearch=f'intitle:"{part}" intitle:"{town}"', gsrnamespace=6, gsrlimit=50, prop="imageinfo",
                              iiprop="url|size|user|extmetadata", iiextmetadatafilter="LicenseShortName|DateTimeOriginal"):
                for p in d.get("pages", []):
                    title = p["title"].split(":", 1)[-1].replace("_", " ").rsplit(".", 1)[0]
                    m = ADDRESS.match(re.sub(r"^.*Denkmal[- ]\d*[- ]?", "", title).replace("strasse-", "straße "))
                    info = (p.get("imageinfo") or [None])[0]
                    if not m or not info or (NOT_A_HOUSE.search(title) and "Wohnhaus" not in title):
                        continue
                    a = at.get((plain_street(m[1]), m[2] + (m[3] or "").lower())) or at.get((plain_street(m[1]), m[2]))
                    if a:
                        meta = info.get("extmetadata", {})
                        found = re.search(r"(?:19|20)\d\d-\d\d-\d\d", meta.get("DateTimeOriginal", {}).get("value", ""))
                        files[p["title"]] = {"street": a["street"], "nr": a["nr"], "x": a["x"], "y": a["y"], "url": info["url"].split("?")[0],
                                             "license": meta.get("LicenseShortName", {}).get("value"), "by": info.get("user") or "", "date": found[0] if found else None}
        except urllib.error.HTTPError as e:              # Wikimedia drosselt: mit dem weiterarbeiten, was da ist
            print(f"  Wikimedia Commons, {part}: unvollständig ({e.code}), später noch einmal starten", file=sys.stderr)
    return [f for _, f in sorted(files.items())]
