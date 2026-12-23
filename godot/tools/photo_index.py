"""Wo in Köln gibt es freie Straßenfotos? (Auftrag 66, docs/strassenfotos.md) Teilt jede Straße in Abschnitte, sucht zu jedem Abschnitt und
jeder Hausfront die Fotos, die sie wirklich zeigen (Abstand, Blickrichtung, freie Sicht), und schreibt Karte, Tabelle und Verzeichnis.
Lädt nur Metadaten, keine Bilder. Läuft für jeden Ausschnitt:

  python3 tools/photo_index.py                                       Südstadt (Kartenfläche des Spiels)
  python3 tools/photo_index.py --name=ehrenfeld --grad=6.905,50.945,6.925,50.955       Westen,Süden,Osten,Norden in Grad
  python3 tools/photo_index.py --strasse="Bonner Straße"             zeigt die Fotos einer Straße, Haus für Haus
  --stadtteile=Neustadt-Süd,Altstadt-Süd                             dazu Hausfotos von Wikimedia Commons aus diesen Stadtteilen (langsam: Wikimedia drosselt)
  --geduld=2                                                         so viele Versuche je Abfrage, wenn Wikimedia drosselt (sonst 6)
  Weiter: --cache=ordner  --neu (Zwischenspeicher übergehen)  --aus=ordner

Ausgabe: tools/kiez/<name>-fotos.json (Fotos, Abschnitte, Fronten), docs/bilder/fotos-<name>.png und docs/fotos-<name>.md
Braucht numpy, shapely und für die Karte matplotlib.
"""
from __future__ import annotations

import collections
import json
import math
import sys
from pathlib import Path

import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import linemerge, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import geo_sources as geo  # noqa: E402
from kiez_data import AREA  # noqa: E402

HERE = Path(__file__).resolve().parent
STREETS = ("primary", "secondary", "tertiary", "residential", "living_street", "unclassified", "pedestrian")
DISTRICTS = ("Neustadt-Süd", "Altstadt-Süd")      # Stadtteile der Kartenfläche des Spiels
STEP = 40.0             # Länge eines Abschnitts
FRONT_MIN = 3.0         # kürzere Wände zählen nicht als Front
FRONT_FAR = 27.0        # so weit darf die Straßenmitte von der Front entfernt sein
SEE_FAR = 45.0          # weiter weg erkennt man keine Fenster
SEE_FLAT = 0.26         # cos zwischen Blick und Wandnormale: darunter sieht man die Front nur von der Seite
EDGE = 4.0              # Spielraum am Bildrand (Grad), der Kompass im Telefon ist ungenau


def street_lines(osm):
    """Straßenname -> zusammengefügte Linien."""
    by = collections.defaultdict(list)
    for w in osm["ways"]:
        t = w["tags"]
        if t.get("highway") in STREETS and t.get("name") and t.get("area") != "yes":
            by[t["name"]].append(LineString(w["line"]))
    out = {}
    for name, lines in by.items():
        m = linemerge(unary_union(lines)) if len(lines) > 1 else lines[0]
        out[name] = [m] if m.geom_type == "LineString" else list(m.geoms)
    return out


class Town:
    """Häuser (Grundriss aus LoD2) und Straßen zum Nachfragen."""

    def __init__(self, buildings, osm):
        by = collections.defaultdict(list)
        for b in buildings:
            for r in b["ground"]:
                if len(r) >= 3:
                    p = Polygon(r).buffer(0)
                    if p.area > 4.0:
                        by[b["id"]].append(p)
        self.ids = sorted(by)
        self.shapes = [unary_union(by[i]) for i in self.ids]
        self.tree = STRtree(self.shapes)
        self.streets = street_lines(osm)
        self.lines, self.names = [], []
        for n, ls in self.streets.items():
            for ln in ls:
                self.lines.append(ln)
                self.names.append(n)
        self.line_tree = STRtree(self.lines)

    def free(self, ax, ay, bx, by, own=None):
        ray = LineString([(ax, ay), (bx, by)])
        for k in self.tree.query(ray):
            if k != own and self.shapes[k].intersection(ray).length > 0.6:
                return False
        return True

    def fronts(self):
        """Hausfronten an einer Straße: gleich gerichtete Wände eines Hauses an derselben Straße zusammengefasst."""
        out = []
        for k, shape in enumerate(self.shapes):
            found = {}
            for poly in getattr(shape, "geoms", [shape]):
                ring = list(shapely.geometry.polygon.orient(poly).exterior.coords)
                for a, b in zip(ring, ring[1:]):
                    ln = math.hypot(b[0] - a[0], b[1] - a[1])
                    if ln < 1.2:
                        continue
                    nx, ny = (b[1] - a[1]) / ln, -(b[0] - a[0]) / ln           # gegen den Uhrzeigersinn: außen liegt rechts
                    mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                    ray = LineString([(mx + nx * 0.4, my + ny * 0.4), (mx + nx * FRONT_FAR, my + ny * FRONT_FAR)])
                    best = None
                    for j in self.line_tree.query(ray):
                        hit = self.lines[j].intersection(ray)
                        if hit.is_empty:
                            continue
                        d = Point(mx, my).distance(hit)
                        if best is None or d < best[0]:
                            best = (d, self.names[j])
                    if best is None or not self.free(mx + nx * 0.4, my + ny * 0.4, mx + nx * best[0], my + ny * best[0], k):
                        continue
                    key = (best[1], round(math.atan2(ny, nx) / (math.pi / 6)) % 12)
                    f = found.setdefault(key, {"len": 0.0, "mx": 0.0, "my": 0.0, "nx": 0.0, "ny": 0.0, "d": best[0]})
                    f["len"] += ln
                    for c, v in (("mx", mx), ("my", my), ("nx", nx), ("ny", ny)):
                        f[c] += v * ln
            for (name, _), f in found.items():
                if f["len"] < FRONT_MIN:
                    continue
                q = math.hypot(f["nx"], f["ny"])
                out.append({"house": self.ids[k], "k": k, "street": name, "x": round(f["mx"] / f["len"], 1), "y": round(f["my"] / f["len"], 1),
                            "nx": round(f["nx"] / q, 3), "ny": round(f["ny"] / q, 3), "len": round(f["len"], 1), "d": round(f["d"], 1)})
        return out


def sees(p, x, y, nx, ny):
    """Wie gut zeigt das Foto die Front bei (x, y)? 0 = gar nicht, sonst höher ist besser."""
    dx, dy = x - p["x"], y - p["y"]
    d = math.hypot(dx, dy)
    if not 4.0 < d < SEE_FAR:
        return 0.0
    flat = -(dx * nx + dy * ny) / d
    if flat < SEE_FLAT:
        return 0.0
    if p["az"] is None:
        return 0.0
    off = abs((math.degrees(math.atan2(dx, dy)) - p["az"] + 180.0) % 360.0 - 180.0)
    if p["fov"] < 350 and off > p["fov"] / 2 + EDGE:
        return 0.0
    year = int(p["date"][:4])
    return round(flat * min(1.0, 14.0 / d) ** 0.5 * (1.0 if off < p["fov"] / 2 - 6 else 0.6) * (0.75 + 0.05 * min(5, max(0, year - 2019))), 3)


def house_photos(town, fronts, frame, area, cache, fresh, districts, tries=6):
    """Hausfotos von Wikimedia Commons an die Fronten hängen (über die amtliche Hausnummer). Nur Metadaten."""
    files = geo.commons(districts, geo.addresses(frame, area, cache, fresh), cache, fresh, tries=tries)
    by = collections.defaultdict(list)
    for f in fronts:
        by[f["house"]].append(f)
    for p in files:
        at = Point(p["x"], p["y"])
        near = sorted((town.shapes[k].distance(at), k) for k in town.tree.query(at.buffer(8.0)))
        own = [f for _, k in near[:1] for f in by[town.ids[k]]]
        same = [f for f in own if geo.plain_street(f["street"]) == geo.plain_street(p["street"])] or own[:1]
        for f in same[:1]:
            f.setdefault("commons", []).append(p["url"].rsplit("/", 1)[-1])
        p["house"] = town.ids[near[0][1]] if near else None
    return files


def build(frame, area, cache, fresh, districts=(), tries=6):
    photos = geo.photos(frame, area, cache, fresh)
    osm = geo.osm(frame, area, cache, fresh)
    town = Town(geo.buildings(frame, area, cache, fresh), osm)
    tree = STRtree([Point(p["x"], p["y"]) for p in photos]) if photos else None
    fronts = [f for f in town.fronts() if area[0] <= f["x"] <= area[2] and area[1] <= f["y"] <= area[3]]
    for f in fronts:
        hits = []
        for i in (tree.query(Point(f["x"], f["y"]).buffer(SEE_FAR)) if tree else ()):
            p = photos[i]
            s = sees(p, f["x"], f["y"], f["nx"], f["ny"])
            if s and town.free(p["x"], p["y"], f["x"] + f["nx"] * 0.3, f["y"] + f["ny"] * 0.3):
                hits.append((s, p["id"]))
        hits.sort(reverse=True)
        f["n"] = len(hits)
        f["photos"] = [i for _, i in hits[:6]]
        f["best"] = hits[0][0] if hits else 0.0
        del f["k"]
    files = house_photos(town, fronts, frame, area, cache, fresh, districts, tries) if districts else []
    when = {p["id"]: p["date"] for p in photos}
    box = shapely.box(*area)
    sections = []
    front_tree = STRtree([Point(f["x"] + f["nx"] * f["d"], f["y"] + f["ny"] * f["d"]) for f in fronts])
    for name in sorted(town.streets):
        num = 0
        for line in town.streets[name]:
            part = line.intersection(box)
            for ln in getattr(part, "geoms", [part]):
                if ln.geom_type != "LineString" or ln.length < 8:
                    continue
                n = max(1, round(ln.length / STEP))
                for k in range(n):
                    piece = shapely.ops.substring(ln, ln.length * k / n, ln.length * (k + 1) / n)
                    num += 1
                    zone = piece.buffer(12.0, cap_style="flat")
                    on = [photos[i] for i in tree.query(zone, "intersects")] if tree else []
                    near = [fronts[i] for i in front_tree.query(piece.buffer(5.0), "intersects") if fronts[i]["street"] == name]
                    seen = [f for f in near if f["n"] or f.get("commons")]
                    dates = [p["date"] for p in on] + [when[f["photos"][0]] for f in seen if f["photos"]]
                    a, b = piece.coords[0], piece.coords[-1]
                    sections.append({"street": name, "nr": num, "a": [round(v, 1) for v in a], "b": [round(v, 1) for v in b],
                                     "len": round(piece.length, 1), "photos": len(on), "ids": [p["id"] for p in on],
                                     "fronts": len(near), "seen": len(seen), "last": max(dates) if dates else None,
                                     "state": "foto" if seen or on else ("geodaten" if near else "leer")})
    return photos, fronts, sections, town, files


def table(name, photos, fronts, sections, files=()):
    rows = collections.defaultdict(lambda: [0.0, 0, 0, 0, 0, ""])
    for s in sections:
        r = rows[s["street"]]
        r[0] += s["len"]
        r[1] += 1
        r[2] += s["state"] == "foto"
        r[3] += s["photos"]
        r[5] = max(r[5], s["last"] or "")
    houses = collections.Counter(f["street"] for f in fronts)
    good = collections.Counter(f["street"] for f in fronts if f["n"] or f.get("commons"))
    own = collections.Counter(f["street"] for f in fronts if f.get("commons"))
    total, seen = len({f["house"] for f in fronts}), len({f["house"] for f in fronts if f["n"] or f.get("commons")})
    years = collections.Counter(p["date"][:4] for p in photos)
    text = [f"# Straßenfotos: {name}", "", "Erzeugt mit `tools/photo_index.py`, nicht von Hand ändern. Quellen: Panoramax und Wikimedia Commons (nur Metadaten), "
            "Häuser: Geobasis NRW (LoD2), Straßen: © OpenStreetMap-Mitwirkende.", "",
            f"{len(files)} Hausfotos von Wikimedia Commons (zugeordnet über die Hausnummer) und {len(photos)} Straßenfotos von Panoramax ({', '.join('%s: %d' % kv for kv in sorted(years.items()))}). Von {total} Häusern an einer Straße zeigt mindestens ein Foto "
            f"die Front von {seen}. Für alle übrigen gibt es amtliche Höhe und Dachform, aber kein Bild.", "",
            f"Karte: `bilder/fotos-{name}.png`. „Zu sehen“ ist gerechnet (Abstand, Blickrichtung, freie Sicht), Bäume und Wagen zählen dabei nicht.", "",
            "| Straße | Länge (m) | Abschnitte mit Foto | Fotos auf der Straße | Fronten zu sehen | davon mit Hausfoto | neuestes Straßenfoto |", "| --- | --- | --- | --- | --- | --- | --- |"]
    for s, r in sorted(rows.items(), key=lambda kv: -kv[1][0]):
        text.append(f"| {s} | {r[0]:.0f} | {r[2]} von {r[1]} | {r[3]} | {good[s]} von {houses[s]} | {own[s]} | {r[5][:7] or '–'} |")
    return "\n".join(text) + "\n"


def draw(path, name, area, photos, fronts, sections, town):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.collections import LineCollection, PolyCollection
    w, h = area[2] - area[0], area[3] - area[1]
    fig, ax = plt.subplots(figsize=(16, 16 * h / w + 0.9), dpi=110)
    seen = {f["house"] for f in fronts if f["n"] or f.get("commons")}
    known = {f["house"] for f in fronts}
    polys, colors = [], []
    for i, s in zip(town.ids, town.shapes):
        for p in getattr(s, "geoms", [s]):
            polys.append(list(p.exterior.coords))
            colors.append("#2f7f79" if i in seen else "#e2c79a" if i in known else "#e6e6e3")
    ax.add_collection(PolyCollection(polys, facecolors=colors, edgecolors="white", linewidths=0.3))
    paint = {"foto": "#17504c", "geodaten": "#c98a2b", "leer": "#b8b8b4"}
    for state, c in paint.items():
        ax.add_collection(LineCollection([[s["a"], s["b"]] for s in sections if s["state"] == state], colors=c, linewidths=2.2))
    px, py = [p["x"] for p in photos], [p["y"] for p in photos]
    ax.quiver(px, py, [math.sin(math.radians(p["az"] or 0)) for p in photos], [math.cos(math.radians(p["az"] or 0)) for p in photos],
              color="#b3261e", scale=95, width=0.0011, headwidth=4, zorder=5)
    done = set()
    for s in sorted(sections, key=lambda s: -s["len"]):
        if s["street"] not in done and sum(t["len"] for t in sections if t["street"] == s["street"]) > 120:
            done.add(s["street"])
            same = [t for t in sections if t["street"] == s["street"]]
            t = same[len(same) // 2]
            turn = math.degrees(math.atan2(t["b"][1] - t["a"][1], t["b"][0] - t["a"][0]))
            turn = turn - 180 if turn > 90 else turn + 180 if turn < -90 else turn
            ax.text((t["a"][0] + t["b"][0]) / 2, (t["a"][1] + t["b"][1]) / 2, s["street"], rotation=turn, fontsize=7, ha="center", va="center",
                    bbox={"fc": "white", "ec": "none", "pad": 0.6, "alpha": 0.85}, zorder=6)
    for label, c in (("Haus auf einem Foto zu sehen", "#2f7f79"), ("Haus nur aus Geodaten (Höhe, Dach)", "#e2c79a"), ("Hinterhaus, nicht an der Straße", "#e6e6e3"),
                     ("Foto mit Blickrichtung", "#b3261e")):
        ax.plot([], [], "s", color=c, label=label)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.01), ncol=4, frameon=False, fontsize=11)
    ax.set(xlim=(area[0], area[2]), ylim=(area[1], area[3]), aspect="equal")
    ax.axis("off")
    ax.set_title(f"Freie Straßenfotos: {name}. Fotos: Panoramax, Wikimedia Commons (CC BY-SA). Häuser: Geobasis NRW. Straßen: © OpenStreetMap-Mitwirkende", fontsize=11)
    fig.savefig(path, bbox_inches="tight")


def main():
    opts = dict(a.lstrip("-").split("=", 1) if "=" in a else (a.lstrip("-"), "1") for a in sys.argv[1:])
    name = opts.get("name", "suedstadt")
    path = HERE / "kiez" / f"{name}-fotos.json"
    if "strasse" in opts:
        d = json.loads(path.read_text(encoding="utf-8"))
        by = {p["id"]: p for p in d["photos"]}
        for f in sorted((f for f in d["fronts"] if f["street"] == opts["strasse"]), key=lambda f: (f["y"], f["x"])):
            print("%-18s (%7.1f, %7.1f) %5.1f m  %2d Fotos  " % (f["house"], f["x"], f["y"], f["len"], f["n"])
                  + "  ".join("%s %s" % (by[i]["date"], by[i]["url"]) for i in f["photos"][:2]))
        return
    if "grad" in opts:
        g = [float(v) for v in opts["grad"].split(",")]
        frame = geo.Frame(((g[0] + g[2]) / 2, (g[1] + g[3]) / 2))
        area = (*frame.to_m(g[0], g[1]), *frame.to_m(g[2], g[3]))
    else:
        frame, area = geo.Frame(), AREA
    districts = [d for d in opts.get("stadtteile", "" if "grad" in opts else ",".join(DISTRICTS)).split(",") if d]
    photos, fronts, sections, town, files = build(frame, area, opts.get("cache", geo.CACHE), "neu" in opts, districts, int(opts.get("geduld", 6)))
    out = Path(opts["aus"]) if "aus" in opts else None
    if out:
        out.mkdir(parents=True, exist_ok=True)
    data = {"source": "Panoramax (CC BY-SA 4.0), Wikimedia Commons (Lizenz je Bild), Geobasis NRW LoD2 (dl-de/zero-2-0), OpenStreetMap (ODbL 1.0)", "origin": [frame.lng0, frame.lat0],
            "area": [round(v, 1) for v in area], "photos": photos, "hausfotos": files, "sections": sections, "fronts": fronts}
    lines = ["{"] + [f'"{k}":{json.dumps(v, ensure_ascii=False)},' for k, v in data.items() if not isinstance(v, list) or k in ("origin", "area")]
    for k in ("photos", "hausfotos", "sections", "fronts"):
        lines.append(f'"{k}":[\n' + ",\n".join(json.dumps(v, ensure_ascii=False, separators=(",", ":")) for v in data[k]) + ("\n]," if k != "fronts" else "\n]"))
    ((out or HERE / "kiez") / f"{name}-fotos.json").write_text("\n".join(lines) + "\n}\n", encoding="utf-8")
    docs = out or HERE.parent / "docs"
    text = table(name, photos, fronts, sections, files)
    (docs / f"fotos-{name}.md").write_text(text, encoding="utf-8")
    draw((out or docs / "bilder") / f"fotos-{name}.png", name, area, photos, fronts, sections, town)
    print(text)


if __name__ == "__main__":
    main()
