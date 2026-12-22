# Erzeugt die Daten eines Kiezes für das 3D-Spiel (src/game3d/world/data/<kiez>.ts, Format KiezData in
# src/game3d/world/types.ts): echte Gebäude-Grundrisse, Fahrbahnen, Wege und Schienen, Gehweg- und Platzflächen, Grün,
# Wasser und Bäume für ein Quadrat um einen Ursprung, in lokalen Metern.
#
# Aufruf (aus dem Repo-Root, braucht Python 3.10+ mit pyarrow und shapely; venv und Cache liegen außerhalb des Repos):
#   python3 -m venv /tmp/venv-kiez && /tmp/venv-kiez/bin/pip install pyarrow shapely
#   /tmp/venv-kiez/bin/python src/game3d/tools/build-kiez.py --kiez chlodwigplatz     lädt die Daten (ca. 1 Minute)
#   … build-kiez.py --kiez chlodwigplatz --release 2026-11-18.0    dieses Release statt des neuesten im Bucket
#   … build-kiez.py --kiez chlodwigplatz --cache /tmp/kiez-cache   merkt sich die geladenen Ausschnitte (Parquet); der
#                                                                   nächste Lauf mit demselben Release lädt nichts
#   … build-kiez.py --kiez chlodwigplatz --no-format               ruft Biome nicht auf (siehe Schritt 8)
#
# Quelle: Overture Maps Foundation (https://docs.overturemaps.org), Themen "buildings" (Typ building), "transportation"
# (Typ segment) und "base" (Typen land, land_use, water), abgeleitet von OpenStreetMap. Lizenz: ODbL 1.0
# (https://opendatacommons.org/licenses/odbl/), © OpenStreetMap-Mitwirkende, © Overture Maps Foundation. Welche
# Datensätze in einem Ausschnitt stecken (einzelne Grundrisse kommen z.B. aus Esri Community Maps), steht im Kopf der
# erzeugten Datei. Geladen wird nur der Ausschnitt um den Kiez per HTTP-Range-Anfragen direkt aus dem öffentlichen
# S3-Bucket, ohne Zugangsdaten (gleiche Technik wie src/modules/roads/tools/build-roads.py). Ohne --release nimmt das
# Skript das neueste Release im Bucket; ältere werden dort nach einigen Wochen gelöscht.
#
# Was das Skript macht:
#   1. Rechnet alles in lokale Meter um den Ursprung des Kiezes um (x Ost, y Nord, wie build-roads.py) und rundet auf
#      Dezimeter. Ringe: außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn, der erste Punkt steht nicht noch
#      einmal am Ende.
#   2. Gebäude: Außenring und Innenhöfe, Höhe, Geschosse, Art (class, sonst subtype), Dachform und, nur bei
#      Wahrzeichen (KIEZE 'landmarks'), der Name. Unterirdisches
#      fällt weg, ebenso Gebäude, deren Schwerpunkt außerhalb des Quadrats liegt; Gebäude am Rand bleiben ganz.
#      MultiPolygone werden einzelne Gebäude. Ringe leicht vereinfacht (BUILDING_TOLERANCE), Winziges fällt weg
#      (BUILDING_MIN_AREA).
#   3. Straßen: Segmente der Arten in ROAD_CLASSES (unclassified zählt als residential, path als footway), dazu die
#      Schienen von Straßenbahn und Stadtbahn (RAIL_CLASSES) als 'rail'. Overture fasst mehrere Straßen zu einem
#      Segment zusammen und sagt mit between, was auf welchem Abschnitt gilt; das Skript teilt das Segment dort, wo
#      Name (names.rules) oder Einbahn-Richtung (access_restrictions, Regel wie in build-roads.py) wechseln.
#      Abschnitte unter der Erde oder in Gebäuden fallen weg (HIDDEN_FLAGS in road_flags/rail_flags, Ebene unter 0 in
#      level_rules): der Tunnel der Nord-Süd-Stadtbahn und die Gänge der U-Bahn-Station, aber auch Durchgänge und
#      Durchfahrten durch Häuser, die Overture ebenfalls als Tunnel führt. Linien auf das Quadrat zugeschnitten,
#      Einbahnstraßen immer in Fahrtrichtung gezeichnet. Breite aus der Art geschätzt (WIDTHS, für Richtungsfahrbahnen
#      ONEWAY_WIDTHS); Fahrbahnen werden schmaler, wo die Häuser enger stehen (SIDEWALK, LANE_MIN), sonst lägen in
#      den Gassen der Altstadt Fahrbahn und Hauswand aufeinander.
#   4. Blöcke (Gehweg- und Platzflächen): das Quadrat ohne die Fahrbahnen der Autos (CAR_CLASSES, Puffer = halbe
#      Breite), vereinfacht (AREA_TOLERANCE), ohne Splitter (AREA_MIN_AREA).
#   5. Grün: Flächen aus land_use (GREEN_LAND_USE) und land (GREEN_LAND), zu einer Fläche vereinigt und auf das Quadrat
#      zugeschnitten. Wasser: alle Flächen aus water, ebenso.
#   6. Bäume: Punkte aus land mit class tree im Quadrat.
#   7. Schreibt alles als KiezData nach src/game3d/world/data/<kiez>.ts, mit Quelle, Release, Lizenz und Zählung im
#      Kopf. Felder ohne Wert fehlen.
#   8. Formatiert die Datei mit Biome (node_modules/.bin/biome check --write <Datei>, dasselbe wie
#      npx biome check --write <Datei>). Fehlt node_modules oder läuft das Skript mit --no-format, den Befehl selbst
#      nachholen, sonst meldet npm run lint die Formatierung.

import argparse
import bisect
import concurrent.futures as cf
import io
import json
import math
import os
import re
import ssl
import subprocess
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter

import pyarrow as pa
import pyarrow.parquet as pq
import shapely
from shapely.geometry.polygon import orient

BASE = 'https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/'

# Kieze: Name, Ursprung der lokalen Koordinaten (lng, lat), halbe Kantenlänge des Quadrats in Metern und die
# Wahrzeichen ('landmarks'): Nur diese Gebäude behalten ihren Namen. Alle anderen Namen aus den Daten (Hotels, Firmen,
# Vereine, Heime) fallen weg, im Spiel heißen Läden und Häuser erfunden (Regel HEIKEL, docs/recherche/README.md).
SUEDSTADT_LANDMARKS = {
    'Severinstorburg', 'St. Severin', 'Lutherkirche Südstadt', 'St. Paul', 'Kartäuserkirche', 'Ulrepforte',
    'Bottmühle', 'Bayenturm', 'Sachsenturm', 'Bürgerhaus Stollwerck', 'Schornsteinstumpf Stollwerck-Fabrik',
}
KIEZE = {
    # Chlodwigplatz (Südstadt): Severinstorburg, die Enden von Severinstraße, Bonner Straße und Merowingerstraße,
    # Karolingerring und Ubierring. Quadrat 440 × 440 m.
    'chlodwigplatz': {
        'name': 'Chlodwigplatz',
        'origin': (6.9596, 50.9219),
        'half': 220,
        'landmarks': {'Severinstorburg', 'St. Severin'},
    },
    # Größerer Ausschnitt nur für das Godot-Spiel (Auftrag 56): gleicher Ursprung, Rechteck ('rect': Westen, Süden, Osten,
    # Norden in Metern) von der Ulrepforte bis an den Rhein, von St. Severin bis in die Bonner Straße. Ausgabe als JSON.
    'suedstadt': {
        'name': 'Südstadt',
        'origin': (6.9596, 50.9219),
        'rect': (-660, -330, 660, 440),
        'json': 'godot/tools/kiez/suedstadt.json',
        'landmarks': SUEDSTADT_LANDMARKS,
    },
}
# Rand beim Laden in Metern: Gebäude am Rand bleiben ganz, Fahrbahnen knapp außerhalb schneiden noch die Blöcke.
LOAD_MARGIN = 50

# Was geladen wird: Name -> (Thema, Typ, Spalten). 'names.primary' lädt vom Namen nur den Hauptnamen, 'names.rules'
# die Namen je Abschnitt.
SOURCES = {
    'building': (
        'buildings',
        'building',
        ['names.primary', 'subtype', 'class', 'height', 'num_floors', 'roof_shape', 'is_underground'],
    ),
    'segment': (
        'transportation',
        'segment',
        [
            'names.primary',
            'names.rules',
            'subtype',
            'class',
            'road_flags',
            'rail_flags',
            'level_rules',
            'access_restrictions',
        ],
    ),
    'land': ('base', 'land', ['subtype', 'class']),
    'land_use': ('base', 'land_use', ['subtype', 'class']),
    'water': ('base', 'water', ['subtype', 'class']),
}
COMMON_COLUMNS = ['id', 'geometry', 'bbox', 'sources']

# Alle Koordinaten liegen auf diesem Raster (Meter).
GRID = 0.1

# Gebäude: Toleranz beim Vereinfachen der Ringe und kleinste Grundfläche.
BUILDING_TOLERANCE = 0.15
BUILDING_MIN_AREA = 6

# Straßenarten: Art in Overture -> Art im Spiel (KiezRoadClass). Was hier fehlt (motorway, trunk, track, unknown …),
# kommt nicht mit; das Skript meldet, was es weggelassen hat.
ROAD_CLASSES = {
    'primary': 'primary',
    'secondary': 'secondary',
    'tertiary': 'tertiary',
    'residential': 'residential',
    'unclassified': 'residential',
    'living_street': 'living_street',
    'service': 'service',
    'pedestrian': 'pedestrian',
    'footway': 'footway',
    'path': 'footway',  # gemeinsame Fuß- und Radwege, am Chlodwigplatz die Wege über den Platz
    'cycleway': 'cycleway',
    'steps': 'steps',
}
# Schienen an der Oberfläche: Straßenbahn und Stadtbahn. Trägt eine Schiene keine Art, kommt sie mit (nicht erkennbar).
RAIL_CLASSES = ('tram', 'light_rail')
# Reihenfolge in der Datei.
CLASS_ORDER = [
    'primary',
    'secondary',
    'tertiary',
    'residential',
    'living_street',
    'service',
    'pedestrian',
    'footway',
    'cycleway',
    'steps',
    'rail',
]
# Breite in Metern, aus der Art geschätzt (Fahrbahn von Bordstein zu Bordstein).
WIDTHS = {
    'primary': 13,
    'secondary': 11,
    'tertiary': 9,
    'residential': 6.5,
    'living_street': 5.5,
    'service': 4,
    'pedestrian': 5,
    'footway': 2,
    'cycleway': 2,
    'steps': 2,
    'rail': 2.6,
}
# Hauptstraßen mit getrennten Richtungsfahrbahnen sind in den Daten zwei Einbahn-Segmente (die Ringe). Jede Fahrbahn
# bekommt die halbe Breite, sonst wäre die Straße doppelt so breit wie geschätzt und reichte bis in die Häuser.
ONEWAY_WIDTHS = {'primary': 6.5, 'secondary': 5.5}
# Auf diesen Arten fahren Autos: Ihre Fahrbahnen werden aus den Blöcken geschnitten.
CAR_CLASSES = ('primary', 'secondary', 'tertiary', 'residential', 'living_street', 'service')
# In den Gassen stehen die Häuser enger als die geschätzte Breite: Dort wird die Fahrbahn so schmal, dass auf beiden
# Seiten dieser Gehweg (Meter) bis zur Hauswand bleibt, aber nie schmaler als LANE_MIN. Gemessen wird alle SAMPLE_STEP
# Meter der Abstand der Mittellinie zum nächsten Haus. SIDEWALK = None schaltet das ab (Breite nur aus der Tabelle).
SIDEWALK = 2.0
LANE_MIN = 3.0
SAMPLE_STEP = 2.0
# Abschnitte mit diesen Merkmalen (road_flags, rail_flags) liegen unter der Erde oder in einem Gebäude und fallen weg.
HIDDEN_FLAGS = ('is_tunnel', 'is_indoor')
# Wo ein Abschnitt (Name, Einbahn, Tunnel) beginnt und endet, liegt in den Daten auf Stützpunkten; so dicht (Meter)
# rastet der Schnitt dort ein. Kürzere Stücke fallen weg.
SNAP = 0.3
# Segmente pro Viertelkreis an den runden Ecken der Fahrbahn-Puffer.
BUFFER_SEGMENTS = 2

# Blöcke, Grün und Wasser: Toleranz beim Vereinfachen und kleinste Fläche (Splitter fallen weg).
AREA_TOLERANCE = 0.2
AREA_MIN_AREA = 4
# Grünflächen: Arten (class) aus land_use und aus land. Spielplätze und der kleine Weinberg an der Stadtmauer zählen
# dazu, Sportplätze mit Kunstbelag (pitch) nicht.
GREEN_LAND_USE = {
    'park',
    'grass',
    'garden',
    'recreation_ground',
    'cemetery',
    'grave_yard',
    'village_green',
    'meadow',
    'allotments',
    'playground',
    'dog_park',
    'flowerbed',
    'orchard',
    'vineyard',
}
GREEN_LAND = {'grass', 'grassland', 'meadow', 'scrub', 'shrub', 'heath', 'forest', 'wood'}

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT_DIR = os.path.join(HERE, '..', 'world', 'data')
# Die Datei soll klein bleiben (sie wird mit dem Spiel ausgeliefert); darüber warnt das Skript.
MAX_BYTES = 300 * 1024


def log(text):
    print(text, file=sys.stderr)


# --- Laden (Technik aus build-roads.py) --------------------------------------------------------------------------

_ctx = ssl.create_default_context(cafile=os.environ.get('SSL_CERT_FILE'))
_opener = urllib.request.build_opener(urllib.request.ProxyHandler(), urllib.request.HTTPSHandler(context=_ctx))


def fetch(url, headers=None):
    """Holt eine Adresse aus dem Bucket; bei Fehlern bis zu fünf Versuche mit kurzer Pause."""
    for attempt in range(5):
        try:
            return _opener.open(urllib.request.Request(url, headers=headers or {}), timeout=60).read()
        except Exception:
            if attempt == 4:
                raise
            time.sleep(1 + attempt)


class RangeFile(io.RawIOBase):
    """Datei im Bucket, gelesen per HTTP-Range (Parquet braucht nur Fußzeile und passende Zeilengruppen)."""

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
        data = fetch(self.url, {'Range': f'bytes={self.pos}-{end}'})
        b[: len(data)] = data
        self.pos += len(data)
        return len(data)


def releases():
    """Alle Releases im Bucket, das neueste zuletzt."""
    xml = fetch(BASE + '?list-type=2&prefix=release/&delimiter=/').decode()
    found = re.findall(r'<Prefix>release/(\d{4}-\d{2}-\d{2}\.\d+)/</Prefix>', xml)
    return sorted(found, key=lambda name: [int(part) for part in re.split(r'[-.]', name)])


def list_keys(prefix):
    """Dateien unter einem Präfix als [(Schlüssel, Größe)]."""
    keys, token = [], None
    while True:
        url = BASE + '?list-type=2&prefix=' + urllib.parse.quote(prefix, safe='/=')
        if token:
            url += '&continuation-token=' + urllib.parse.quote(token, safe='')
        xml = fetch(url).decode()
        keys += zip(re.findall(r'<Key>(.*?)</Key>', xml), map(int, re.findall(r'<Size>(.*?)</Size>', xml)))
        more = re.search(r'<NextContinuationToken>(.*?)</NextContinuationToken>', xml)
        if not more:
            return keys
        token = more.group(1)


def _overlaps(rg, box):
    """Kann die Zeilengruppe etwas im Ausschnitt enthalten (nach der Statistik der bbox-Spalten)?"""
    stats = {}
    for i in range(rg.num_columns):
        c = rg.column(i)
        if c.path_in_schema.startswith('bbox.') and c.statistics is not None and c.statistics.has_min_max:
            stats[c.path_in_schema] = (c.statistics.min, c.statistics.max)
    if len(stats) < 4:
        return True
    return not (
        stats['bbox.xmin'][0] > box[1]
        or stats['bbox.xmax'][1] < box[0]
        or stats['bbox.ymin'][0] > box[3]
        or stats['bbox.ymax'][1] < box[2]
    )


def _scan(task):
    """Liest aus einer Datei die Zeilen, deren bbox den Ausschnitt berührt."""
    source, key, size, box = task
    pf = pq.ParquetFile(io.BufferedReader(RangeFile(BASE + key, size), buffer_size=1 << 20))
    known = set(pf.schema_arrow.names)
    columns = [c for c in COMMON_COLUMNS + SOURCES[source][2] if c.split('.')[0] in known]
    tables = []
    for i in range(pf.metadata.num_row_groups):
        if not _overlaps(pf.metadata.row_group(i), box):
            continue
        t = pf.read_row_group(i, columns=columns)
        b = t.column('bbox').combine_chunks()
        xmin, xmax = b.field('xmin').to_numpy(), b.field('xmax').to_numpy()
        ymin, ymax = b.field('ymin').to_numpy(), b.field('ymax').to_numpy()
        t = t.filter(pa.array((xmax >= box[0]) & (xmin <= box[1]) & (ymax >= box[2]) & (ymin <= box[3])))
        if t.num_rows:
            tables.append(t)
    return source, tables


def download(release, box):
    """Lädt alle Quellen für den Ausschnitt (xmin, xmax, ymin, ymax). Gibt {Name: Tabelle} zurück."""
    tasks = []
    for source, (theme, kind, _) in SOURCES.items():
        keys = list_keys(f'release/{release}/theme={theme}/type={kind}/')
        if not keys:
            known = ', '.join(releases())
            raise SystemExit(f'Im Release {release} fehlt theme={theme}/type={kind}. Vorhanden: {known}')
        tasks += [(source, key, size, box) for key, size in keys]
    log(f'{len(tasks)} Dateien im Release {release}, suche den Ausschnitt …')
    found = {source: [] for source in SOURCES}
    with cf.ThreadPoolExecutor(16) as ex:
        for source, tables in ex.map(_scan, tasks):
            found[source] += tables
    # Eine Quelle ohne Treffer (z.B. kein Wasser im Kiez) ist eine leere Tabelle.
    return {s: pa.concat_tables(t, promote_options='default') if t else pa.table({}) for s, t in found.items()}


def load(release, kiez_id, box, cache):
    """Zeilen je Quelle. Mit cache (Ordner) werden die geladenen Ausschnitte dort als Parquet abgelegt und beim
    nächsten Lauf genommen, solange Release, Ausschnitt und Spalten gleich sind."""
    stamps = {s: json.dumps([[round(v, 7) for v in box], SOURCES[s][2]]).encode() for s in SOURCES}
    paths = {s: os.path.join(cache, f'{kiez_id}-{release}-{s}.parquet') for s in SOURCES} if cache else {}
    cached = bool(paths) and all(
        os.path.exists(p) and (pq.read_schema(p).metadata or {}).get(b'kiez_extract') == stamps[s]
        for s, p in paths.items()
    )
    if cached:
        log(f'Nehme die geladenen Ausschnitte aus {cache}.')
        tables = {s: pq.read_table(p) for s, p in paths.items()}
    else:
        tables = download(release, box)
        if cache:
            os.makedirs(cache, exist_ok=True)
            for s, p in paths.items():
                meta = {**(tables[s].schema.metadata or {}), b'kiez_extract': stamps[s]}
                pq.write_table(tables[s].replace_schema_metadata(meta), p)
    return {s: t.to_pylist() for s, t in tables.items()}


# --- Aufbereiten -------------------------------------------------------------------------------------------------

M_LAT = 111_320.0


def rect_of(half):
    """Ausschnitt als (Westen, Süden, Osten, Norden): `half` ist die halbe Kante eines Quadrats oder schon ein Rechteck."""
    return half if isinstance(half, tuple) else (-half, -half, half, half)


def projection(origin):
    """Lokale Projektion in Meter um den Ursprung (x Ost, y Nord), wie in build-roads.py; für einen Kiez genau genug.
    Gibt die Funktion für Geometrien und die Meter pro Längengrad zurück."""
    lng0, lat0 = origin
    m_lng = M_LAT * math.cos(math.radians(lat0))

    def to_m(geom):
        return shapely.transform(geom, lambda c: (c - (lng0, lat0)) * (m_lng, M_LAT))

    return to_m, m_lng


def primary_name(row):
    name = ((row.get('names') or {}).get('primary') or '').strip()
    return name or None


def polygons(geom):
    """Alle Polygone einer Geometrie (Polygon, MultiPolygon oder Sammlung)."""
    if geom.geom_type == 'Polygon':
        return [] if geom.is_empty else [geom]
    if geom.geom_type in ('MultiPolygon', 'GeometryCollection'):
        return [p for g in geom.geoms for p in polygons(g)]
    return []


def area_of(row, to_m):
    """Fläche einer Zeile in lokalen Metern, repariert, falls sie sich selbst schneidet."""
    geom = to_m(shapely.from_wkb(row['geometry']))
    return geom if geom.is_valid else shapely.make_valid(geom)


def tidy(geom, tolerance, min_area):
    """Vereinfacht die Fläche, rundet auf das Raster (sie bleibt dabei gültig) und gibt die Polygone ab min_area
    zurück: außen gegen den Uhrzeigersinn, Löcher im Uhrzeigersinn, sortiert nach Lage (so bleibt die Datei stabil)."""
    geom = shapely.set_precision(geom.simplify(tolerance), GRID)
    found = [orient(p, 1.0) for p in polygons(geom) if p.area >= min_area]
    return sorted(found, key=lambda p: (round(p.centroid.y, 1), round(p.centroid.x, 1)))


def flat(points):
    """Punkte als flache Zahlenfolge [x0, y0, x1, y1, …] auf Dezimeter, ohne doppelte Punkte hintereinander."""
    out = []
    for x, y in points:
        p = [round(x, 1) + 0.0, round(y, 1) + 0.0]  # + 0.0 macht aus -0.0 eine 0.0
        if out[-2:] != p:
            out += p
    return out


def area_entry(poly):
    """Polygon als KiezArea: Außenring und Löcher, der erste Punkt wird am Ende nicht wiederholt."""
    entry = {'ring': flat(poly.exterior.coords[:-1])}
    holes = [flat(ring.coords[:-1]) for ring in poly.interiors]
    if holes:
        entry['holes'] = holes
    return entry


def note_sources(row, used):
    """Zählt die Datensätze (mit Lizenz), aus denen eine verwendete Zeile stammt."""
    for name in sorted({f"{s.get('dataset')} ({s.get('license')})" for s in row.get('sources') or []}):
        used[name] += 1


def build_buildings(rows, to_m, half, used, landmarks):
    square = shapely.box(*rect_of(half))
    skipped = Counter()
    found = []
    for row in rows:
        if row.get('is_underground'):
            skipped['unter der Erde'] += 1
            continue
        for part in polygons(area_of(row, to_m)):
            if not square.intersects(part.centroid):
                continue
            shapes = tidy(part, BUILDING_TOLERANCE, BUILDING_MIN_AREA)
            if not shapes:
                skipped[f'kleiner als {BUILDING_MIN_AREA} m²'] += 1
                continue
            note_sources(row, used)
            for shape in shapes:
                entry = area_entry(shape)
                if (row.get('height') or 0) > 0:
                    entry['height'] = round(row['height'], 1)
                if (row.get('num_floors') or 0) > 0:
                    entry['floors'] = int(row['num_floors'])
                kind = row.get('class') or row.get('subtype')
                if kind:
                    entry['kind'] = kind
                if row.get('roof_shape'):
                    entry['roof'] = row['roof_shape']
                if primary_name(row) in landmarks:
                    entry['name'] = primary_name(row)
                found.append((round(shape.centroid.y, 1), round(shape.centroid.x, 1), entry))
    found.sort(key=lambda item: item[:2])
    return [entry for _, _, entry in found], skipped


def house_tree(rows, to_m):
    """Suchbaum über alle oberirdischen Gebäude im geladenen Ausschnitt (auch außerhalb des Quadrats), für den Abstand
    der Fahrbahnen zu den Häusern. None, wenn es keine gibt."""
    shapes = [p for row in rows if not row.get('is_underground') for p in polygons(area_of(row, to_m))]
    return shapely.STRtree(shapes) if shapes else None


def road_class(row):
    """Art im Spiel oder None (kommt nicht mit)."""
    if row.get('subtype') == 'road':
        return ROAD_CLASSES.get(row.get('class'))
    if row.get('subtype') == 'rail' and row.get('class') in (*RAIL_CLASSES, None, 'unknown'):
        return 'rail'
    return None


# Overture fasst mehrere Straßen zu einem Segment zusammen und sagt mit between (von, bis als Anteil der Länge), was
# wo gilt: Name, Einbahn, Tunnel. Die folgenden Funktionen lesen diese Abschnitte, split() teilt das Segment danach.


def hidden_ranges(row):
    """Abschnitte unter der Erde oder im Gebäude als (von, bis)."""
    ranges = []
    for rule in (row.get('road_flags') or []) + (row.get('rail_flags') or []):
        if any(flag in HIDDEN_FLAGS for flag in rule.get('values') or []):
            ranges.append(tuple(rule.get('between') or (0.0, 1.0)))
    for rule in row.get('level_rules') or []:
        if (rule.get('value') or 0) < 0:
            ranges.append(tuple(rule.get('between') or (0.0, 1.0)))
    return ranges


def name_ranges(row):
    """Namen entlang der Linie als (von, bis, Name). names.primary allein reicht nicht: Das Segment vom Kartäuserwall
    trägt auf den ersten 120 m den Namen Severinstraße."""
    ranges = []
    for rule in (row.get('names') or {}).get('rules') or []:
        value = (rule.get('value') or '').strip()
        if rule.get('variant') == 'common' and not rule.get('language') and value:
            ranges.append((*(rule.get('between') or (0.0, 1.0)), value))
    if not ranges and primary_name(row):
        ranges.append((0.0, 1.0, primary_name(row)))
    return ranges


def oneway_ranges(row):
    """Einbahn-Abschnitte als (von, bis, Richtung): 1 = nur in Zeichenrichtung, -1 = nur dagegen. Dieselbe Regel wie
    in build-roads.py (access_restrictions: für Autos gesperrt in einer Richtung), hier auch für Teilstücke."""
    ranges = []
    for r in row.get('access_restrictions') or []:
        when = r.get('when') or {}
        if r.get('access_type') != 'denied':
            continue
        if when.get('during') or when.get('vehicle') or when.get('using') or when.get('recognized'):
            continue
        mode = when.get('mode')
        if mode and not any(m in ('motor_vehicle', 'vehicle', 'car') for m in mode):
            continue
        direction = {'backward': 1, 'forward': -1}.get(when.get('heading'))
        if direction:
            ranges.append((*(r.get('between') or (0.0, 1.0)), direction))
    return ranges


def split(row):
    """Teilt ein Segment dort, wo Name oder Einbahn-Richtung wechseln, und lässt versteckte Abschnitte weg.
    Gibt [(von, bis, Name, Richtung)] in Anteilen der Länge zurück."""
    hidden, names, ways = hidden_ranges(row), name_ranges(row), oneway_ranges(row)
    cuts = sorted({0.0, 1.0, *(min(max(v, 0.0), 1.0) for r in hidden + names + ways for v in r[:2])})
    parts = []
    for a, b in zip(cuts, cuts[1:]):
        mid = (a + b) / 2
        if any(x <= mid <= y for x, y in hidden):
            continue
        name = next((n for x, y, n in names if x <= mid <= y), None)
        direction = next((d for x, y, d in ways if x <= mid <= y), 0)
        if parts and parts[-1][1] == a and parts[-1][2:] == (name, direction):
            parts[-1] = (parts[-1][0], b, name, direction)
        else:
            parts.append((a, b, name, direction))
    return parts


def cut_line(pts, ranges):
    """Stücke der Linie für die Abschnitte (von, bis) in Anteilen der Länge, in Zeichenrichtung. Die Grenzen liegen in
    den Daten auf Stützpunkten; ein Schnitt rastet dort ein (SNAP). Zu kurze Stücke sind None."""
    cum = [0.0]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        cum.append(cum[-1] + math.hypot(x1 - x0, y1 - y0))
    total = cum[-1]

    def snap(d):
        nearest = min(cum, key=lambda c: abs(c - d))
        return nearest if abs(nearest - d) <= SNAP else d

    def at(d):
        i = min(max(bisect.bisect_right(cum, d) - 1, 0), len(pts) - 2)
        t = (d - cum[i]) / ((cum[i + 1] - cum[i]) or 1.0)
        return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t)

    lines = []
    for a, b in ranges:
        a, b = snap(a * total), snap(b * total)
        lines.append([at(a), *(p for p, c in zip(pts, cum) if a < c < b), at(b)] if b - a > SNAP else None)
    return lines


def clip_line(pts, half):
    """Schneidet die Linie auf das Quadrat zu (Liang-Barsky je Abschnitt). Gibt die Stücke im Quadrat zurück, die
    Richtung bleibt."""
    pieces, current = [], []
    west, south, east, north = rect_of(half)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        dx, dy = x1 - x0, y1 - y0
        t0, t1 = 0.0, 1.0
        for p, q in ((-dx, x0 - west), (dx, east - x0), (-dy, y0 - south), (dy, north - y0)):
            if p == 0:
                if q < 0:
                    t0, t1 = 1.0, 0.0
            elif p < 0:
                t0 = max(t0, q / p)
            else:
                t1 = min(t1, q / p)
        if t0 > t1:
            # Abschnitt ganz außerhalb: Das laufende Stück endet.
            if len(current) > 1:
                pieces.append(current)
            current = []
            continue
        if t0 > 0 or not current:
            # Die Linie kommt hier (wieder) ins Quadrat.
            if len(current) > 1:
                pieces.append(current)
            current = [(x0 + dx * t0, y0 + dy * t0)]
        current.append((x0 + dx * t1, y0 + dy * t1))
        if t1 < 1:
            pieces.append(current)
            current = []
    if len(current) > 1:
        pieces.append(current)
    return pieces


def length_inside(pts, half):
    return sum(shapely.LineString(piece).length for piece in clip_line(pts, half))


def fit_widths(pieces, houses):
    """Setzt die Breite jedes Stücks aus seiner Art (WIDTHS, Richtungsfahrbahnen ONEWAY_WIDTHS). Fahrbahnen der Autos
    werden schmaler, wo die Häuser enger stehen: Die Straße (alle Stücke mit demselben Namen) ist höchstens so breit,
    dass am unteren Viertel der Abstände zwischen Mittellinie und nächster Hauswand auf beiden Seiten SIDEWALK frei
    bleibt. Gibt die angepassten Straßen als {Name: (Breite, Breite laut Tabelle)} zurück."""
    room = {}
    if SIDEWALK is not None and houses is not None:
        samples = {}
        for index, piece in enumerate(pieces):
            if piece['class'] not in CAR_CLASSES:
                continue
            line = shapely.LineString(piece['pts'])
            count = max(2, round(line.length / SAMPLE_STEP) + 1)
            points = shapely.line_interpolate_point(line, [line.length * i / (count - 1) for i in range(count)])
            _, distances = houses.query_nearest(points, return_distance=True, all_matches=False)
            key = (piece['class'], piece['name']) if piece['name'] else index
            piece['street'] = key
            samples.setdefault(key, []).extend(distances.tolist())
        room = {key: sorted(d)[len(d) // 4] for key, d in samples.items() if d}
    fitted = {}
    for piece in pieces:
        cls = piece['class']
        table = ONEWAY_WIDTHS.get(cls, WIDTHS[cls]) if piece['direction'] else WIDTHS[cls]
        width = table
        if piece.get('street') in room:
            width = min(table, max(LANE_MIN, round(2 * (room[piece['street']] - SIDEWALK), 1)))
            if width < table and piece['name']:
                fitted[f"{piece['name']} ({cls})"] = (width, table)
        piece['width'] = width
    return fitted


def build_roads(rows, to_m, half, houses, used):
    """Gibt die Straßen der Datei zurück, dazu die Fahrbahnen der Autos ungeschnitten als [(Punkte, Breite)] für die
    Blöcke und Anmerkungen für die Ausgabe."""
    skipped = Counter()
    hidden = Counter()
    pieces = []
    for row in rows:
        cls = road_class(row)
        if cls is None:
            skipped[f"{row.get('subtype')}/{row.get('class')}"] += 1
            continue
        line = to_m(shapely.from_wkb(row['geometry']))
        if line.geom_type != 'LineString' or line.is_empty:
            continue
        pts = [(x, y) for x, y, *_ in line.coords]
        parts = split(row)
        visible = 0.0
        for (_, _, name, direction), part in zip(parts, cut_line(pts, [part[:2] for part in parts])):
            if part is None:
                continue
            visible += length_inside(part, half)
            # Einbahnstraße gegen die Zeichenrichtung: umdrehen, damit die Linie immer in Fahrtrichtung läuft.
            part = part[:: direction or 1]
            pieces.append({'class': cls, 'name': name, 'direction': direction, 'pts': part, 'row': row})
        if hidden_ranges(row):
            hidden[cls] += length_inside(pts, half) - visible
    fitted = fit_widths(pieces, houses)

    carriageways = []
    found = []
    for piece in pieces:
        cls, name = piece['class'], piece['name']
        if cls in CAR_CLASSES:
            carriageways.append((piece['pts'], piece['width']))
        for part in clip_line(piece['pts'], half):
            points = flat(part)
            if len(points) < 4:
                continue
            entry = {'class': cls, 'line': points, 'width': piece['width']}
            if name:
                entry['name'] = name
            if piece['direction']:
                entry['oneway'] = True
            note_sources(piece['row'], used)
            found.append(((CLASS_ORDER.index(cls), name or '', points[1], points[0], points), entry))
    found.sort(key=lambda item: item[0])

    notes = []
    if skipped:
        notes.append('Segmente nicht übernommen: ' + ', '.join(f'{k} ({n})' for k, n in sorted(skipped.items())))
    hidden_list = ', '.join(f'{c} {hidden[c]:.0f} m' for c in CLASS_ORDER if hidden[c] >= 0.5)
    if hidden_list:
        notes.append('Unter der Erde oder in Gebäuden, im Quadrat weggelassen: ' + hidden_list)
    if fitted:
        notes.append(
            f'Fahrbahn schmaler als die Tabelle, weil die Häuser eng stehen (Gehweg {SIDEWALK} m): '
            + ', '.join(f'{name} {width} statt {table} m' for name, (width, table) in sorted(fitted.items()))
        )
    return [entry for _, entry in found], carriageways, notes


def build_blocks(carriageways, half):
    """Gehweg- und Platzflächen: das Quadrat ohne die Fahrbahnen (runde Ecken mit wenigen Segmenten)."""
    square = shapely.box(*rect_of(half))
    roadway = shapely.unary_union(
        [shapely.LineString(pts).buffer(width / 2, quad_segs=BUFFER_SEGMENTS) for pts, width in carriageways]
    )
    return tidy(square.difference(roadway), AREA_TOLERANCE, AREA_MIN_AREA)


def build_areas(rows, classes, to_m, half, used):
    """Flächen der Arten in classes (None = alle), vereinigt und auf das Quadrat zugeschnitten. Gibt die Polygone und
    die Arten zurück, die im Quadrat liegen, aber nicht dabei sind."""
    square = shapely.box(*rect_of(half))
    shapes = []
    unused = Counter()
    for row in rows:
        inside = [p for p in polygons(area_of(row, to_m)) if p.intersects(square)]
        if not inside:
            continue
        if classes is not None and row.get('class') not in classes:
            unused[row.get('class') or row.get('subtype') or '?'] += 1
            continue
        note_sources(row, used)
        shapes += inside
    return shapes, unused


def clip_areas(shapes, half):
    square = shapely.box(*rect_of(half))
    return tidy(shapely.unary_union(shapes).intersection(square), AREA_TOLERANCE, AREA_MIN_AREA)


def build_trees(rows, to_m, half, used):
    """Einzelne Bäume im Quadrat als flache Zahlenfolge, sortiert nach Lage."""
    trees = set()
    west, south, east, north = rect_of(half)
    for row in rows:
        if row.get('class') != 'tree':
            continue
        point = to_m(shapely.from_wkb(row['geometry']))
        if point.geom_type == 'Point' and west <= point.x <= east and south <= point.y <= north:
            trees.add((round(point.y, 1) + 0.0, round(point.x, 1) + 0.0))
            note_sources(row, used)
    return [v for y, x in sorted(trees) for v in (x, y)]


def build(kiez_id, release, rows):
    """Baut die KiezData eines Kiezes aus den geladenen Zeilen. Gibt die Daten und die Zeilen für den Bericht zurück."""
    kiez = KIEZE[kiez_id]
    half = kiez.get('rect') or kiez['half']
    to_m, _ = projection(kiez['origin'])
    used = Counter()
    notes = []

    buildings, skipped = build_buildings(rows['building'], to_m, half, used, kiez.get('landmarks', set()))
    if skipped:
        notes.append('Gebäude weggelassen: ' + ', '.join(f'{n} {why}' for why, n in sorted(skipped.items())))

    roads, carriageways, road_notes = build_roads(rows['segment'], to_m, half, house_tree(rows['building'], to_m), used)
    notes += road_notes

    green_shapes, unused = build_areas(rows['land_use'], GREEN_LAND_USE, to_m, half, used)
    if unused:
        notes.append('land_use im Quadrat, kein Grün: ' + ', '.join(f'{k} ({n})' for k, n in sorted(unused.items())))
    land_shapes, unused = build_areas(rows['land'], GREEN_LAND, to_m, half, used)
    unused.pop('land', None)  # die Landmasse selbst
    if unused:
        notes.append('land im Quadrat, kein Grün: ' + ', '.join(f'{k} ({n})' for k, n in sorted(unused.items())))
    water_shapes, _ = build_areas(rows['water'], None, to_m, half, used)

    data = {
        'id': kiez_id,
        'name': kiez['name'],
        'origin': {'lng': kiez['origin'][0], 'lat': kiez['origin'][1]},
        'half': half,
        'release': release,
        'buildings': buildings,
        'roads': roads,
        'blocks': [area_entry(p) for p in build_blocks(carriageways, half)],
        'green': [area_entry(p) for p in clip_areas(green_shapes + land_shapes, half)],
        'water': [area_entry(p) for p in clip_areas(water_shapes, half)],
        'trees': build_trees(rows['land'], to_m, half, used),
    }
    return data, used, notes


# --- Schreiben ---------------------------------------------------------------------------------------------------


def count_lines(data):
    """Zählung für den Kopf der Datei und die Ausgabe."""
    buildings, roads = data['buildings'], data['roads']
    roofs = Counter(b['roof'] for b in buildings if 'roof' in b)
    classes = Counter(r['class'] for r in roads)
    roof_list = ', '.join(f'{k} {n}' for k, n in roofs.most_common())
    lines = [
        f'{len(buildings)} Gebäude ({sum("height" in b for b in buildings)} mit Höhe, '
        f'{sum("floors" in b for b in buildings)} mit Geschosszahl, {sum(roofs.values())} mit Dachform'
        + (f': {roof_list}' if roofs else '')
        + f', {sum("name" in b for b in buildings)} mit Namen)',
        f'{len(roads)} Straßen, Wege und Schienen ('
        + ', '.join(f'{c} {classes[c]}' for c in CLASS_ORDER if classes[c])
        + f'; {sum("oneway" in r for r in roads)} Einbahn)',
        f'{len(data["blocks"])} Blöcke, {len(data["green"])} Grünflächen, {len(data["water"])} Wasserflächen, '
        f'{len(data["trees"]) // 2} Bäume',
    ]
    return lines


def number(v):
    """Zahl für die Datei: ganze Zahlen ohne Komma, sonst so kurz wie möglich."""
    return str(int(v)) if float(v).is_integer() else repr(float(v))


def ts_string(text):
    """String-Literal in einfachen Anführungszeichen (wie Biome es will)."""
    return "'" + json.dumps(text, ensure_ascii=False)[1:-1].replace('\\"', '"').replace("'", "\\'") + "'"


def ts_value(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return number(v)
    if isinstance(v, str):
        return ts_string(v)
    if isinstance(v, dict):
        return '{ ' + ', '.join(f'{k}: {ts_value(x)}' for k, x in v.items()) + ' }'
    return '[' + ', '.join(ts_value(x) for x in v) + ']'


def wrap_comment(text, indent=''):
    """Kommentarzeilen mit höchstens 120 Zeichen; Folgezeilen eingerückt."""
    lines, line = [], '//'
    for word in text.split():
        if len(line) + 1 + len(word) > 120:
            lines.append(line)
            line = '//   ' + indent
        line += ' ' + word if not line.endswith(' ') else word
    return lines + [line]


def write(data, used, out_file):
    kiez = KIEZE[data['id']]
    lng, lat = kiez['origin']
    side = 2 * kiez['half']
    datasets = ', '.join(name for name, _ in used.most_common())
    header = [
        *wrap_comment(
            f'Automatisch erzeugt von src/game3d/tools/build-kiez.py --kiez {data["id"]}. Nicht von Hand ändern, '
            'sondern das Skript anpassen und neu laufen lassen.'
        ),
        '//',
        *wrap_comment(
            f'Quelle: Overture Maps, Release {data["release"]} (https://docs.overturemaps.org), Themen "buildings", '
            '"transportation" und "base", abgeleitet von OpenStreetMap.'
        ),
        *wrap_comment(
            'Lizenz: ODbL 1.0 (https://opendatacommons.org/licenses/odbl/). © OpenStreetMap-Mitwirkende, '
            '© Overture Maps Foundation.'
        ),
        *wrap_comment(f'Datensätze laut Overture: {datasets}.'),
        *wrap_comment(
            f'Ausschnitt: Quadrat {side} × {side} m um {lng} °O, {lat} °N ({kiez["name"]}), lokale Meter (x Ost, '
            'y Nord), auf Dezimeter gerundet. Gebäude am Rand sind nicht abgeschnitten.'
        ),
        *[line for text in count_lines(data) for line in wrap_comment(text)],
    ]
    const = 'KIEZ_' + re.sub(r'[^A-Z0-9]+', '_', data['id'].upper())
    body = [f"import type {{ KiezData }} from '../types';", '', f'export const {const}: KiezData = {{']
    for key, value in data.items():
        if isinstance(value, list) and value and isinstance(value[0], dict):
            body.append(f'  {key}: [')
            body += [f'    {ts_value(entry)},' for entry in value]
            body.append('  ],')
        else:
            body.append(f'  {key}: {ts_value(value)},')
    body.append('};')
    os.makedirs(os.path.dirname(out_file), exist_ok=True)
    with open(out_file, 'w', encoding='utf-8') as f:
        f.write('\n'.join(header + [''] + body) + '\n')


def write_json(data, used, out_file):
    """Dasselbe als JSON (eine Zeile je Gebäude, Straße oder Fläche), für Werkzeuge außerhalb des Browser-Spiels."""
    head = {
        'source': f'Overture Maps, Release {data["release"]}, ODbL 1.0, © OpenStreetMap-Mitwirkende, © Overture Maps Foundation. '
        f'Erzeugt von src/game3d/tools/build-kiez.py --kiez {data["id"]}. Datensätze: '
        + ', '.join(name for name, _ in used.most_common())
    }
    lines = []
    for key, value in {**head, **data}.items():
        if isinstance(value, list) and value and isinstance(value[0], dict):
            rows = ',\n'.join(json.dumps(v, ensure_ascii=False, separators=(',', ':')) for v in value)
            lines.append(f'"{key}":[\n{rows}\n]')
        else:
            lines.append(f'"{key}":' + json.dumps(value, ensure_ascii=False, separators=(',', ':')))
    os.makedirs(os.path.dirname(out_file), exist_ok=True)
    with open(out_file, 'w', encoding='utf-8') as f:
        f.write('{\n' + ',\n'.join(lines) + '\n}\n')


def format_file(out_file):
    """Formatiert die Datei mit Biome aus node_modules (dasselbe wie npx biome check --write <Datei>)."""
    biome = os.path.join(REPO, 'node_modules', '.bin', 'biome')
    relative = os.path.relpath(out_file, REPO)
    if not os.path.exists(biome):
        log(f'Biome fehlt (node_modules). Nach npm ci nachholen: npx biome check --write {relative}')
        return
    result = subprocess.run([biome, 'check', '--write', relative], cwd=REPO, capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit(f'Biome meldet Fehler in {relative}:\n{result.stdout}{result.stderr}')


def main():
    parser = argparse.ArgumentParser(description='Erzeugt die Daten eines Kiezes für das 3D-Spiel aus Overture Maps.')
    parser.add_argument('--kiez', choices=sorted(KIEZE), default=next(iter(KIEZE)), help='Kiez aus KIEZE')
    parser.add_argument('--release', help='Overture-Release, z.B. 2026-11-18.0 (Standard: das neueste im Bucket)')
    parser.add_argument('--cache', help='Ordner außerhalb des Repos für die geladenen Ausschnitte (Parquet)')
    parser.add_argument('--no-format', action='store_true', help='Biome nicht aufrufen')
    args = parser.parse_args()

    if args.cache and (os.path.abspath(args.cache) + os.sep).startswith(REPO + os.sep):
        raise SystemExit('--cache: Der Ordner muss außerhalb des Repos liegen (Parquet-Dateien gehören nicht hinein).')
    release = args.release
    if not release:
        found = releases()
        if not found:
            raise SystemExit('Kein Release im Bucket gefunden.')
        release = found[-1]
    kiez = KIEZE[args.kiez]
    lng, lat = kiez['origin']
    _, m_lng = projection(kiez['origin'])
    west, south, east, north = rect_of(kiez.get('rect') or kiez['half'])
    box = (
        lng + (west - LOAD_MARGIN) / m_lng,
        lng + (east + LOAD_MARGIN) / m_lng,
        lat + (south - LOAD_MARGIN) / M_LAT,
        lat + (north + LOAD_MARGIN) / M_LAT,
    )

    rows = load(release, args.kiez, box, args.cache)
    data, used, notes = build(args.kiez, release, rows)
    if 'json' in kiez:
        out_file = os.path.join(REPO, kiez['json'])
        write_json(data, used, out_file)
    else:
        out_file = os.path.normpath(os.path.join(OUT_DIR, f'{args.kiez}.ts'))
        write(data, used, out_file)
        if not args.no_format:
            format_file(out_file)

    size = os.path.getsize(out_file)
    log(f'{os.path.relpath(out_file, REPO)}: {size / 1024:.0f} KB, Release {release}')
    for line in count_lines(data) + notes:
        log('  ' + line)
    log('  Datensätze: ' + ', '.join(f'{name} {n}' for name, n in used.most_common()))
    if size > MAX_BYTES and 'json' not in kiez:
        log(f'  Achtung: größer als {MAX_BYTES // 1024} KB. Toleranzen erhöhen oder den Ausschnitt verkleinern.')


if __name__ == '__main__':
    main()
