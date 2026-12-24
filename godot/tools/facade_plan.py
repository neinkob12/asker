"""Hausplaner der neuen Fassaden (Auftrag 61, docs/haeuser.md): Was für ein Haus ist das und welche Teile trägt es?

Aus Stil, Geschossen und Lage (houses.py) macht `design` ein Haus mit eigenen Geschosshöhen, Fensterform, Rahmung, Farben, Gesims, Erker,
Balkonen und Dachaufbau. Alles würfelt fest aus der Lage des Hauses. Gleicht ein Haus seinem Nachbarn, wird neu gewürfelt.
Einheiten: Meter. Farben: linear (wie im Rest der Welt).
"""
from __future__ import annotations

import math
import random
from types import SimpleNamespace

import numpy as np

from houses import BANDS, BANDS_BLUE, BANDS_RUST, BRICK, STONE, STUCCO

GZ, NK, BS, NS, AB = range(5)          # Gründerzeit, Nachkrieg, Backstein, Naturstein, schlichter Altbau
NAMES = ["Gründerzeit", "Nachkrieg", "Backstein", "Naturstein", "Altbau"]

# Fensterteilung (Zahl steht in der Wandtafel, shaders/fassade.gdshader): 0 zwei Flügel mit Oberlicht, 1 zwei Flügel, 2 ein breiter und ein
# schmaler Flügel, 3 eine Scheibe, 4 Sprossen, 5 Fensterband. Sturz: 0 gerade, 1 flacher Bogen, 2 Rundbogen.


def srgb(c):
    c = np.asarray(c, np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


PUTZ = [(226, 214, 190), (212, 194, 158), (205, 196, 176), (208, 188, 174), (180, 188, 174), (196, 198, 194), (224, 208, 176), (184, 162, 138),
        (180, 192, 198), (222, 222, 214), (188, 154, 132), (168, 160, 146), (202, 204, 182), (176, 134, 118), (214, 204, 186), (158, 172, 178)]
KLINKER = [(140, 88, 72), (126, 82, 70), (152, 104, 80), (112, 82, 72), (178, 150, 108), (132, 96, 82)]
SCHMUCK = [(236, 230, 214), (222, 210, 186), (206, 196, 178), (242, 240, 232)]          # Stuck, Sandstein
RAHMEN = {"weiss": (226, 224, 216), "gruen": (44, 66, 54), "braun": (72, 48, 34), "grau": (92, 98, 102), "rot": (96, 34, 30), "anthrazit": (52, 56, 60)}
TUER = [(46, 70, 58), (84, 36, 30), (74, 50, 34), (38, 52, 74), (58, 60, 62), (102, 76, 48)]


def _far(a, b):
    return float(np.abs(np.sqrt(np.clip(a, 0, 1)) - np.sqrt(np.clip(b, 0, 1))).sum())


def kind_of(h, rng) -> int:
    if h.style == STUCCO:
        return GZ
    if h.style == BRICK:
        return BS
    if h.style == STONE:
        return NS
    if h.style in (BANDS, BANDS_RUST, BANDS_BLUE):
        return NK
    if h.mansard is not None:
        return AB if rng.random() < 0.5 else GZ
    if h.use_gable:
        return AB if rng.random() < 0.62 else NK
    return NK if rng.random() < 0.75 else AB


def _roll(h, rng, own_color):
    f = SimpleNamespace()
    known = _known_kind(h, rng) if hasattr(h, "known") else None
    f.kind = k = kind_of(h, rng) if known is None else known
    f.ziegel = known is not None and h.known.get("material") == "klinker"       # sichtbarer Ziegel, auch am Nachkriegsbau und unter Stuck
    f.achsen, f.front_ln, f.unten, f.gauben_da, f.gaube_rgb = None, 0.0, None, None, None
    f.floors = h.floors
    bands = h.style in (BANDS, BANDS_RUST, BANDS_BLUE)
    f.bands = bands and rng.random() < 0.6 and k == NK or getattr(h, "known", {}).get("fenster") == "band" and k == NK       # Fensterbänder gibt es nur am Nachkriegsbau, auch wenn das alte Modell dort welche hatte
    # Höhen: Altbauten haben hohe Geschosse, der Nachkrieg niedrige. Das Erdgeschoss trägt die Ladenfront (3,72 m).
    f.gh = {GZ: rng.uniform(4.05, 4.45), NS: rng.uniform(4.05, 4.4), AB: rng.uniform(3.9, 4.15), BS: rng.uniform(3.9, 4.3), NK: rng.uniform(3.82, 3.95)}[k]
    f.fh = {GZ: rng.uniform(3.3, 3.62), NS: rng.uniform(3.25, 3.5), AB: rng.uniform(3.0, 3.25), BS: rng.uniform(3.0, 3.35), NK: rng.uniform(2.78, 2.95)}[k]
    f.drempel = {GZ: rng.uniform(0.35, 0.9), NS: rng.uniform(0.3, 0.6), AB: rng.uniform(0.1, 0.4), BS: rng.uniform(0.2, 0.6), NK: rng.uniform(0.05, 0.25)}[k]
    f.eave = f.gh + (f.floors - 1) * f.fh + f.drempel if f.floors > 1 else h.eave
    f.vor = {GZ: 0.09, NS: 0.07, AB: 0.05, BS: 0.06, NK: rng.choice([0.0, 0.12, 0.2])}[k]
    # Fenster
    if k == GZ:
        f.hw, f.y0, f.y1 = rng.uniform(0.52, 0.62), rng.uniform(0.62, 0.8), rng.uniform(2.7, 2.86)
        f.teilung = rng.choice([0, 0, 0, 4, 1])
        f.sturz = rng.choice([0, 0, 0, 0, 0, 0, 1])
        f.teil = rng.choice(["f_gz_gerade", "f_gz_dreieck", "f_gz_bogen", "f_gz_rahmen"])
        f.teil_oben = "f_gz_rahmen" if rng.random() < 0.7 else f.teil
        if f.sturz:
            f.teil = f.teil_oben = "f_bogen"
    elif k == NS:
        f.hw, f.y0, f.y1, f.teilung, f.sturz = rng.uniform(0.55, 0.65), 0.75, rng.uniform(2.55, 2.75), rng.choice([0, 4]), 0
        f.teil = f.teil_oben = "f_ns"
    elif k == BS:
        f.hw, f.y0, f.y1, f.teilung, f.sturz = rng.uniform(0.5, 0.6), 0.8, rng.uniform(2.4, 2.6), rng.choice([0, 0, 1, 4]), rng.choice([1, 1, 0])
        f.teil = f.teil_oben = "f_bs_bogen" if f.sturz else "f_bs_gerade"
    elif k == AB:
        f.hw, f.y0, f.y1, f.teilung, f.sturz = rng.uniform(0.48, 0.58), 0.8, rng.uniform(2.3, 2.5), rng.choice([0, 1, 4]), 0
        f.teil = f.teil_oben = rng.choice(["f_einfach", "f_einfach", "f_bank"])
    else:
        f.hw, f.y0, f.y1, f.teilung, f.sturz = rng.uniform(0.62, 0.84), rng.uniform(0.85, 0.95), rng.uniform(2.28, 2.36), rng.choice([2, 2, 3, 1]), 0
        f.teil = f.teil_oben = "f_bank"
        if f.bands:
            f.teilung = 5
    f.y1 = min(f.y1, f.fh - 0.34)
    f.tief = {GZ: 0.2, NS: 0.26, AB: 0.16, BS: 0.2, NK: 0.13}[k] + rng.uniform(-0.02, 0.03)
    f.laden = {NK: 0.85, AB: 0.35, BS: 0.3}.get(k, 0.0)      # Anteil der Fenster mit Rollladenkasten
    f.rollladen = rng.random() < f.laden
    # Erdgeschoss
    f.g_y0, f.g_y1 = (1.15, 3.05) if k in (GZ, NS) else (1.1, 2.75 if k != NK else 2.45)
    f.g_hw = min(f.hw + 0.04, 0.66)
    f.g_sturz = rng.choice([0, 1, 2]) if k == GZ else (f.sturz if k == BS else 0)
    f.bossen = (k == GZ and rng.random() < 0.7) or k == NS
    f.tuer_h = {GZ: 3.05, NS: 3.0, BS: 2.8, AB: 2.7, NK: 2.42}[k]
    f.tuer = {GZ: "t_gz", NS: "t_gz", BS: "t_bs", AB: "t_ab", NK: "t_nk"}[k]
    f.tuer_nr = rng.randrange(len(TUER))
    f.tuer_rgb = srgb(TUER[f.tuer_nr])
    # Farben
    if own_color is not None:
        f.wall = np.asarray(own_color, np.float64)
        if hasattr(h, "known"):
            f.wall = _brick(f.wall) if k == BS or f.ziegel else _calm(f.wall)
            if f.ziegel:
                f.mat = 1 if float(f.wall.mean()) > 0.2 else 0 if rng.random() < 0.5 else 2        # gelbe Steine bekommen die helle Ziegelkarte
    elif k == BS:
        f.wall = srgb(rng.choice(KLINKER)) * rng.uniform(0.92, 1.08)
    elif k == NS:
        f.wall = srgb((188, 176, 152)) * rng.uniform(0.9, 1.08)
    else:
        f.wall = srgb(rng.choice(PUTZ)) * rng.uniform(0.92, 1.06)
    hell = float(f.wall.mean())
    if k in (GZ, BS):
        f.schmuck = srgb(rng.choice(SCHMUCK if hell < 0.55 else SCHMUCK[1:3])) * rng.uniform(0.92, 1.0)
        if k == GZ and rng.random() < 0.35:
            f.schmuck = np.clip(f.wall * 1.22 + 0.02, 0, 0.86)
    elif k == NK:
        f.schmuck = srgb((172, 172, 168)) if rng.random() < 0.6 else f.wall * 0.8
    else:
        f.schmuck = np.clip(f.wall * rng.choice([0.72, 1.2, 1.25]) + 0.015, 0, 0.84)
    f.rahmen = srgb(RAHMEN[rng.choice(["weiss", "weiss", "weiss", "gruen", "braun", "anthrazit"] if k != NK else ["weiss", "weiss", "grau", "braun"])])
    f.sockel = srgb(rng.choice([(96, 92, 88), (120, 112, 100), (84, 82, 84), (112, 88, 76)]))
    f.metall = srgb(rng.choice([(120, 128, 128), (96, 116, 104), (108, 88, 74)]))        # Zink, Kupfer mit Patina, gestrichen
    f.gurt = rng.choice([0, 1, 2]) if k in (GZ, NS) else (rng.choice([0, 0, 2]) if k == BS else 0)      # Gurtgesims: 1 über dem 1. OG, 2 je Geschoss
    f.ecke = {GZ: rng.choice(["quader", "lisene", "lisene", ""]), NS: "quader", BS: rng.choice(["lisene", ""]), AB: rng.choice(["lisene", "", ""]), NK: ""}[k]
    f.erker = f.balkon = f.loggia = f.zwerch = False
    if f.floors >= 3:
        r = rng.random()
        if k in (GZ, NS):
            f.erker, f.zwerch = r < 0.42, rng.random() < 0.42
            f.balkon = not f.erker and rng.random() < 0.5
        elif k == BS:
            f.erker, f.zwerch, f.balkon = r < 0.15, rng.random() < 0.4, r > 0.7
        elif k == AB:
            f.erker, f.zwerch, f.balkon = r < 0.1, rng.random() < 0.28, r > 0.72
        else:
            f.loggia, f.balkon = r < 0.3, r > 0.5
    f.balkon_art = {GZ: rng.choice(["b_eisen", "b_eisen", "b_stein"]), NS: "b_stein", BS: "b_eisen", AB: "b_eisen", NK: "b_beton"}[k]
    f.gaube = {GZ: rng.choice(["g_giebel", "g_rund"]), NS: "g_rund", BS: "g_giebel", AB: rng.choice(["g_giebel", "g_schlepp"]), NK: "g_schlepp"}[k]
    f.seed = (math.floor(rng.random() * 1024.0) + 0.5) / 1024.0
    f.rng = rng
    f.mat = getattr(f, "mat", int(f.seed * 97) % 3)
    if hasattr(h, "known"):
        _apply_known(f, h)
    return f


FENSTER = {"oberlicht": 0, "zwei": 1, "ungleich": 2, "eine": 3, "sprossen": 4, "band": 5}
BAU = {"altbau": GZ, "nachkrieg": NK, "klinker": BS, "naturstein": NS, "schlicht": AB}
STURZ = {"gerade": 0, "bogen": 1, "rund": 2}
GAUBE = {"rund": "g_rund", "giebel": "g_giebel", "schlepp": "g_schlepp"}


def _known_kind(h, rng):
    """Haustyp aus dem, was bekannt ist: Material vom Foto, sonst die gemessene Geschosshöhe (hoch = Altbau, niedrig = Nachkrieg)."""
    v = h.known
    if v.get("bau") in BAU:                                       # auf dem Foto erkannt
        if v["bau"] == "klinker" and v.get("sturz") == "gerade" and v.get("gurt") == 2 and "schmuck" in v and h.floors >= 3:
            return GZ                                             # Ziegelwand mit Rahmungen und Gesimsen aus Stuck: Gründerzeit, die Wand bleibt Ziegel
        return BAU[v["bau"]]
    if v.get("material") == "klinker":
        return BS
    if v.get("material") == "stuck":
        return GZ
    if "denkmal" in v and v.get("material") != "putz":            # Baujahr aus der Denkmalliste; 0 = eingetragen ohne Jahr, dann Altbau
        year = v["denkmal"]
        if year > 1945:
            return NK
        if year > 1918:
            return BS if h.style == BRICK else AB
        return BS if h.style == BRICK and "farbe" not in v else GZ
    if h.floors < 3 or not hasattr(h, "known_eave"):
        return None
    fh = (h.known_eave - 4.4) / (h.floors - 1)
    if v.get("material") == "putz" or ("farbe" in v and h.style not in (BRICK, STUCCO, STONE)):
        return AB if fh > 3.0 else NK
    if "farbe" in v:
        return kind_of(h, rng)                          # Stil von den Fotos des Spielers
    if fh > 3.3:
        return GZ if h.style == STUCCO else BS if h.style == BRICK else rng.choice([GZ, GZ, AB, BS])
    if fh < 2.98:
        return NK
    return None


def _apply_known(f, h):
    """Gemessene Höhen und gesehene Einzelheiten ersetzen die gewürfelten."""
    v = h.known
    if hasattr(h, "known_eave"):
        f.eave = h.known_eave
        if f.floors > 1:
            f.drempel = min(f.drempel, 0.6)
            f.fh = (f.eave - f.gh - f.drempel) / (f.floors - 1)
            if not 2.62 <= f.fh <= 4.0:
                f.drempel = 0.1 if f.fh < 2.62 else 0.7
                f.gh = (3.86 if f.kind == NK else 3.98) if f.fh < 2.62 else 4.45      # Balkone des Altbaus hängen tiefer und brauchen Platz über dem Laden
                f.fh = (f.eave - f.gh - f.drempel) / (f.floors - 1)
            f.y1 = min(f.y1 + max(0.0, f.fh - 3.4) * 0.5, f.fh - 0.34)
    if "schmuck" in v:
        f.schmuck = _calm(srgb(_hex(v["schmuck"])))
    if "rahmen" in v:
        f.rahmen = srgb(RAHMEN[v["rahmen"]])
    if "fenster" in v:
        f.teilung = FENSTER[v["fenster"]] if v["fenster"] != "band" or f.bands else 3
    if "sturz" in v:
        f.sturz = STURZ[v["sturz"]]
        if f.kind == BS:
            f.teil = f.teil_oben = "f_bs_bogen" if f.sturz else "f_bs_gerade"
        elif f.kind == GZ and f.sturz:
            f.teil = f.teil_oben = "f_bogen"
    if "rahmung" in v:
        f.teil, f.teil_oben, f.sturz = v["rahmung"], v.get("rahmung_oben", v["rahmung"]), 0
    if "gurt" in v:
        f.gurt = v["gurt"]
    if "ecke" in v:
        f.ecke = v["ecke"]
    if "gaube" in v:
        f.gaube = GAUBE.get(v["gaube"], f.gaube)
        f.gauben_da = v["gaube"] != "keine"
    if v.get("teil") or v.get("geraten"):                                   # nur ein Teil der Front war zu sehen: übernehmen, was dasteht, den Rest weiter würfeln
        for k in ("erker", "balkon", "loggia", "zwerch"):
            if k in v:
                setattr(f, k, bool(v[k]))
        if v.get("erker"):
            f.balkon = bool(v.get("balkon"))
    elif any(k in v for k in ("erker", "balkon", "zwerch", "loggia")) or "material" in v:      # auf dem Foto: was nicht genannt ist, gibt es nicht
        f.erker, f.balkon, f.loggia, f.zwerch = (bool(v.get(k)) for k in ("erker", "balkon", "loggia", "zwerch"))
    f.achsen = v.get("achsen")
    if "unten" in v:
        eg, floors, *up = v["unten"]
        f.unten = (_calm(srgb(_hex(eg))), floors, _calm(srgb(_hex(up[0] if up else eg))))
        f.vor = max(f.vor, 0.06)                          # nur mit einem Absatz über dem Erdgeschoss gibt es zwei Wandflächen
    if "dachfarbe" in v:
        f.gaube_rgb = _calm(srgb(_hex(v["dachfarbe"])), 0.6, 1.5)       # Gauben sind verschiefert wie das Dach
    if "sockel" in v:
        f.sockel = srgb(_hex(v["sockel"]))
    if "bossen" in v:
        f.bossen = bool(v["bossen"])


def _calm(c, keep=0.7, light=0.92):
    """Farbe vom Foto, etwas gedämpft: Sonne und Farbstimmung im Spiel machen sie wieder satter."""
    c = np.asarray(c, np.float64)
    red = min(max((float(c[0] - max(c[1], c[2])) / max(float(c[0]), 1e-3) - 0.5) / 0.35, 0.0), 1.0)      # Rot und Rosa kippen am stärksten
    keep, light = keep - 0.34 * red, light * (1.0 + 0.22 * red)
    return (c * keep + float(c @ (0.2126, 0.7152, 0.0722)) * (1.0 - keep)) * light


def _brick(c):
    """Eine auf dem Foto gesehene Ziegelfarbe als Grundfarbe der Wand: Helle Steine macht die Ziegelkarte heller und satter, dunkle rote dunkler."""
    dark = min(max((0.3 - float(np.mean(c))) / 0.2, 0.0), 1.0)
    return _calm(c, 0.68, 0.72 + 0.42 * dark)


def _hex(c):
    return tuple(int(c[k:k + 2], 16) for k in (1, 3, 5))


def design(h, own_color, neighbours):
    """`own_color`: Wandfarbe aus den Fotos oder der Soll-Liste (bleibt), sonst None. `neighbours`: schon fertige Nachbarhäuser."""
    base = f"haus61|{int(h.cx * 10)}|{int(h.cy * 10)}"
    f = None
    for attempt in range(8):
        f = _roll(h, random.Random(f"{base}|{attempt}"), own_color)
        same = False
        seen = hasattr(h, "known") and "material" in h.known
        for o in neighbours:
            shape = f.kind == o.kind and f.teil == o.teil and f.teilung == o.teilung
            tone = own_color is None and _far(f.wall, o.wall) < 0.22
            level = abs(f.eave - o.eave) < 0.12 and not hasattr(h, "known_eave")
            shape = shape and not seen
            same = same or shape or tone or level
        if not same:
            break
    return f
