#!/usr/bin/env python3
"""Baut data/shops.json: welche Art Laden in Wirklichkeit wo liegt, mit ERFUNDENEN Namen.

Ablauf (aus der Repo-Wurzel):
    python3 godot/tools/fetch_places.py        einmalig: echte Orte aus Overture Places holen (Recherche, wird nicht geladen)
    python3 godot/tools/build_world.py         legt in placement.json die Türen ("shop_slots") der Häuser ab
    python3 godot/tools/build_shops.py         ordnet die echten Orte den Türen zu, erfindet die Namen, schreibt shops.json
    python3 godot/tools/build_world.py         bringt Schilder und Auslage vor den Läden nach shops.json

Der Weltbau ist deterministisch: Ändern sich Häuser oder Türen, läuft die Kette neu (schlägt sich in shops.json nieder).
Der zweite Lauf von build_world.py ändert die Türen nicht, so bleibt shops.json gültig.

Regeln (HEIKEL, docs/recherche/README.md):
  - Im Spiel steht kein echter Name. Ein erfundener Name teilt mit keinem echten Namen aus den Rohdaten ein prägendes Wort,
    gleicht keinem (auch nicht als Teil) und enthält keine Kette oder Marke aus der Sperrliste (BLOCKLIST).
  - Namen sind fest aus Art, Tür und Samen gewürfelt (gleiche Daten, gleiche Namen).
  - Läden ohne echte Entsprechung gibt es nicht: Häuser ohne echten Laden bekommen kein Schild.
Das Blatt docs/recherche/laeden-chlodwigplatz.md bekommt die Tabelle (zwischen den Marken TABELLE) mit den echten Namen.
"""
from __future__ import annotations

import hashlib
import json
import math
import random
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "godot" / "data"
PLACES = ROOT / "docs" / "recherche" / "laeden-chlodwigplatz.json"
SHEET = ROOT / "docs" / "recherche" / "laeden-chlodwigplatz.md"
KINDS_JSON = DATA / "shop_kinds.json"
OUT = DATA / "shops.json"

SEED = 54
HALF = 218.0                # Orte außerhalb (Karte ±220 m) zählen nicht
MAX_COST = 40.0
WRONG_WALL_PENALTY = 20.0
MIN_CONFIDENCE = 0.2
ENTER_RADIUS = 175.0        # betretbar nur nahe am Platz (Mittelpunkt 0, 0)
ENTER_RADIUS_FAR = 215.0    # Pflicht-Arten, die es im inneren Ring nicht gibt (Waschsalon)
ENTER_KINDS_PRIORITY = ["doener", "kiosk", "baeckerei", "kneipe", "nudel", "supermarkt", "waschsalon"]  # Pflicht
ENTER_MAX_PER_KIND = 4      # je Art höchstens so viele betretbare Läden (Auftrag 55: mehr Arten, mehr Läden)
ENTER_TOTAL = 66            # insgesamt höchstens so viele (vorher 24)
# Hier steht, wer eine Tür vor die andere bekommt: Läden und Essen vor Praxen und Studios (Reihenfolge der Zuordnung).
OFFICE_LIKE = {"arzt", "studio", "hotel", "bank", "buero"}

# Ketten, Marken, Läden und Wörter, die nie in einem erfundenen Namen stehen (klein geschrieben, als Teil des Namens).
BLOCKLIST = """
rewe edeka aldi lidl netto penny kaufland real globus tegut denn's alnatura dm rossmann müller budni douglas tchibo
mcdonald burger king kfc subway starbucks nordsee dunkin domino pizza hut vapiano l'osteria block house hans im glück
kamps backwerk ihle merzenich bäckerei hubertus sparkasse volksbank commerzbank deutsche bank postbank ing santander
hypovereinsbank targobank vodafone telekom o2 telefónica apple samsung saturn mediamarkt h&m zara c&a primark deichmann
thalia hugendubel fielmann apollo mister spex kik tedi action ikea obi hornbach bauhaus dhl hermes ups dpd amazon
google facebook meta microsoft nike adidas puma lacoste levi's jack wolfskin esprit s.oliver tom tailor marc o'polo
früh gaffel päffgen sion reissdorf kölsch-brauerei dom-brauerei sünner peters bräu küppers malzmühle heller
coca cola coke pepsi fanta sprite red bull monster bionade club-mate ritter sport haribo milka kinder nutella
ben jerry's häagen dazs langnese schöller eisdiele-kette ditsch ditsch's
shell aral esso total jet
nahkauf flaschenpost
""".replace("\n", " ").split()
BLOCK_PHRASES = ["burger king", "pizza hut", "hans im glück", "mister spex", "jack wolfskin", "tom tailor", "red bull",
                 "block house", "coca cola", "coca-cola", "ben & jerry", "c&a", "h&m", "s.oliver"]
# Wörter, die zu jedem Namen passen und kein „prägendes Wort“ sind.
GENERIC = set("""
der die das den dem des ein eine einer eines und & am im an in auf zum zur zu bei von vor hinter unter beim vom und
köln cologne koeln kölner südstadt stadt veedel nord süd ost west gmbh kg ug mbh e.v. ev ohg co
cafe café restaurant bar kneipe pub bistro grill imbiss bäckerei backstube kiosk büdchen apotheke praxis salon studio
shop store laden markt supermarkt getränke friseur hair mode boutique hotel haus stube eck bank
""".split())
TOKEN = re.compile(r"[a-zäöüß0-9&'\.\-]+", re.I)
UMLAUT = str.maketrans({"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss"})


def fold(text: str) -> str:
    return text.lower().translate(UMLAUT)


def tokens(text: str) -> list[str]:
    return [t.strip(".-'") for t in TOKEN.findall(fold(text)) if t.strip(".-'")]


def distinctive(text: str, generic: set[str]) -> set[str]:
    return {t for t in tokens(text) if t not in generic and len(t) >= 3 and not t.isdigit()}


def keyed(*parts) -> random.Random:
    h = hashlib.sha256("|".join(str(p) for p in parts).encode()).digest()
    return random.Random(int.from_bytes(h[:8], "big"))


# --- Arten -----------------------------------------------------------------------------------------------------------

def load_kinds():
    d = json.loads(KINDS_JSON.read_text(encoding="utf-8"))
    return d["kinds"], d["name_words"]


def classify(place: dict, kinds: list[dict]) -> str | None:
    """Art im Spiel für einen echten Ort (nach Kategorie, bei Mehrdeutigem nach Namenshinweisen). None = nicht dargestellt."""
    cat = place["kategorie"]
    name = place["name"].lower()
    for k in kinds:
        if k["hints"] and cat in k["hint_categories"] and any(h in name for h in k["hints"]):
            return k["id"]
    for k in kinds:
        if cat in k["overture"]:
            return k["id"]
    for alt in place.get("kategorien", [])[1:]:
        for k in kinds:
            if alt in k["overture"]:
                return k["id"]
    return None


# --- Zuordnung an Türen -------------------------------------------------------------------------------------------------

def assign(places: list[dict], slots: list[dict], kinds_by_id: dict) -> list[tuple[dict, dict, float]]:
    """Ordnet Orte Türen zu: erst die billigsten Paare (Abstand + Zuschlag), jede Tür und jeder Ort höchstens einmal."""
    pairs = []
    for pi, p in enumerate(places):
        office = p["kind"] in OFFICE_LIKE
        for si, s in enumerate(slots):
            dx, dy = s["x"] - p["x"], s["y"] - p["y"]
            if abs(dx) > MAX_COST or abs(dy) > MAX_COST:
                continue
            d = math.hypot(dx, dy)
            # Läden gehören an Schaufenster-Wände, Praxen und Büros an gewöhnliche Haustüren.
            cost = d + (WRONG_WALL_PENALTY if (s["shop"] == office) else 0.0)
            # Kleine Hütten (Kioskhäuschen) nur für Kioske.
            if s["kiosk"] and p["kind"] != "kiosk":
                cost += 40.0
            if cost <= MAX_COST:
                pairs.append((cost, -p["vertrauen"], p["id"], pi, si, d))
    pairs.sort()
    used_p, used_s, out = set(), set(), []
    count = Counter()
    # Zwei Durchgänge: erst Läden und Gastronomie, dann Praxen, Studios, Banken und Hotels auf den übrigen Türen.
    for office_pass in (False, True):
        for cost, _, _, pi, si, d in pairs:
            p = places[pi]
            if (p["kind"] in OFFICE_LIKE) != office_pass or pi in used_p or si in used_s:
                continue
            cap = kinds_by_id[p["kind"]].get("max_count", 0)
            if cap and count[p["kind"]] >= cap:
                continue
            count[p["kind"]] += 1
            used_p.add(pi)
            used_s.add(si)
            out.append((p, slots[si], d))
    return out


# --- Namen -------------------------------------------------------------------------------------------------------------

class Namer:
    def __init__(self, words: dict, kinds_by_id: dict, real_names: list[str]):
        self.w = words
        self.kinds = kinds_by_id
        self.real_names = real_names
        self.real_fold = [fold(n) for n in real_names]
        generic_all = set(GENERIC)
        for k in kinds_by_id.values():
            generic_all |= {fold(g) for g in k["generic"]}
        self.generic = generic_all
        self.banned_tokens: set[str] = set()
        for n in real_names:
            self.banned_tokens |= distinctive(n, self.generic)
        # Teile der Sperrliste: ein ganzes Wort bzw. eine Wortfolge
        self.block = {fold(b) for b in BLOCKLIST}
        self.used: set[str] = set()

    def _fill(self, template: str, rng: random.Random) -> str:
        w = self.w

        def sym() -> str:
            return rng.choice(w["sym_f"] + w["sym_m"] + w["sym"])

        def zum() -> str:
            adj = rng.choice(w["adj_stems"]) + "en"
            if rng.random() < 0.5:
                return f"Zur {adj} {rng.choice(w['sym_f'])}"
            return f"Zum {adj} {rng.choice(w['sym_m'])}"

        out = template
        while "{" in out:
            m = re.search(r"\{(\w+)\}", out)
            key = m.group(1)
            if key == "sym":
                val = sym()
            elif key == "zum":
                val = zum()
            else:
                val = rng.choice(w[key])
            out = out[:m.start()] + val + out[m.end():]
        return out

    def problem(self, name: str) -> str | None:
        """Warum der Name nicht geht (oder None)."""
        f = fold(name)
        if f in self.used:
            return "doppelt"
        toks = tokens(name)
        for b in BLOCK_PHRASES:
            if fold(b) in f:
                return f"Sperrliste {b}"
        if any(t in self.block for t in toks):
            return "Sperrliste"
        for rf in self.real_fold:
            if len(rf) >= 5 and (rf == f or rf in f or f in rf):
                return "gleicht einem echten Namen"
        shared = distinctive(name, self.generic) & self.banned_tokens
        if shared:
            return "prägendes Wort echt: " + ", ".join(sorted(shared))
        return None

    def make(self, kind_id: str, key: str) -> str:
        kind = self.kinds[kind_id]
        for attempt in range(400):
            rng = keyed("name", SEED, kind_id, key, attempt)
            name = self._fill(rng.choice(kind["templates"]), rng)
            if self.problem(name) is None:
                self.used.add(fold(name))
                return name
        raise SystemExit(f"Kein freier Name für {kind_id} ({key}) gefunden.")


# --- Sicherheit der Recherche -------------------------------------------------------------------------------------------------

def certainty(place: dict, dist: float) -> str:
    """gut: Overture ist sicher (≥ 0,85), der Ort offen oder ohne Vermerk und die Tür ≤ 15 m daneben.
    mittel: Vertrauen ≥ 0,6 und Tür ≤ 25 m. sonst: ungeprüft (nur eine Quelle, Lage oder Art unsicher)."""
    if place["status"] == "permanently_closed":
        return "ungeprüft"
    if place["vertrauen"] >= 0.85 and dist <= 15:
        return "gut"
    if place["vertrauen"] >= 0.6 and dist <= 25:
        return "mittel"
    return "ungeprüft"


def main() -> None:
    kinds, words = load_kinds()
    kinds_by_id = {k["id"]: k for k in kinds}
    raw = json.loads(PLACES.read_text(encoding="utf-8"))
    placement = json.loads((DATA / "placement.json").read_text())
    slots = [t for t in placement["shop_slots"] if abs(t["x"]) <= HALF and abs(t["y"]) <= HALF]   # Türen auf der Karte
    if not slots:
        raise SystemExit("placement.json hat keine shop_slots: erst build_world.py laufen lassen.")
    all_real = [p["name"] for p in raw["orte"] if p["name"]]

    # Orte → Arten
    cand = []
    skipped = Counter()
    for p in raw["orte"]:
        if abs(p["x"]) > HALF or abs(p["y"]) > HALF:
            continue
        if p["status"] == "permanently_closed":
            skipped["dauerhaft geschlossen"] += 1
            continue
        if p["vertrauen"] < MIN_CONFIDENCE:
            skipped["Vertrauen zu klein"] += 1
            continue
        kind = classify(p, kinds)
        if kind is None:
            kind = "buero"
        if not kinds_by_id[kind]["has_sign"]:
            skipped["Büro oder Dienstleister (kein Schild)"] += 1
            continue
        cand.append({**p, "kind": kind})
    print(f"{len(raw['orte'])} Orte in den Rohdaten, {len(cand)} davon als Laden mit Schild geeignet")

    pairs = assign(cand, slots, kinds_by_id)
    print(f"{len(pairs)} Läden an Türen gelegt, {len(cand) - len(pairs)} Orte ohne passende Tür")

    namer = Namer(words, kinds_by_id, all_real)
    pairs.sort(key=lambda t: (t[1]["x"], t[1]["y"]))
    shops, rows = [], []
    per_kind = Counter()
    for place, slot, dist in pairs:
        kid = place["kind"]
        per_kind[kid] += 1
        sid = "%s-%s" % (kid, hashlib.sha1(f"{slot['x']},{slot['y']}".encode()).hexdigest()[:5])
        name = namer.make(kid, sid)
        k = kinds_by_id[kid]
        shops.append({
            "id": sid, "kind": kid, "name": name,
            "door": [slot["x"], slot["y"]], "facing": slot["n"], "wall_shop": slot["shop"],
            "sign": k["sign"], "enterable": False, "ref": place["id"][:8], "sure": certainty(place, dist),
        })
        rows.append((place, shops[-1], dist))

    # Betretbar: die Läden rund um den Platz; erst die Pflicht-Arten (je Art bis zu ENTER_MAX_PER_KIND, die nächsten zuerst),
    # dann weitere Arten mit Innenraum.
    def near(s):
        return math.hypot(s["door"][0], s["door"][1])
    with_interior = sorted((s for s in shops if kinds_by_id[s["kind"]]["interior"]), key=near)
    taken = Counter()
    for kid in ENTER_KINDS_PRIORITY:
        # Pflicht-Arten: die nächsten innerhalb ENTER_RADIUS; gibt es dort keine, gilt der weitere Ring (ENTER_RADIUS_FAR).
        for limit in (ENTER_RADIUS, ENTER_RADIUS_FAR):
            for s in with_interior:
                if s["kind"] == kid and near(s) <= limit and taken[kid] < ENTER_MAX_PER_KIND and not s["enterable"]:
                    s["enterable"] = True
                    taken[kid] += 1
            if taken[kid]:
                break
    for s in with_interior:
        if not s["enterable"] and near(s) <= ENTER_RADIUS and taken[s["kind"]] < ENTER_MAX_PER_KIND and sum(taken.values()) < ENTER_TOTAL:
            s["enterable"] = True
            taken[s["kind"]] += 1
    # Arten, die im inneren Ring gar nicht vorkommen (Optiker), nehmen die nächsten im weiteren Ring (Auftrag 55).
    for s in with_interior:
        if not s["enterable"] and taken[s["kind"]] == 0 and near(s) <= ENTER_RADIUS_FAR and sum(taken.values()) < ENTER_TOTAL + 4:
            s["enterable"] = True
            taken[s["kind"]] += 1

    doc = {
        "hinweis": "Von tools/build_shops.py erzeugt. Alle Namen sind erfunden; die echten stehen nur in docs/recherche/.",
        "quelle": "Overture Places, Release " + raw["release"],
        "release": raw["release"],
        "tueren": "Daten-Koordinaten (x Ost, y Nord, Meter um den Mittelpunkt); Godot: x, z = -y",
        # Für die Prüfung im Spiel (check_shops.gd): dieselben Listen, mit denen die Namen geprüft wurden.
        "generic": sorted(namer.generic),
        "blocklist": sorted(namer.block | {fold(b) for b in BLOCK_PHRASES}),
        "shops": shops,
    }
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(shops)} Läden → {OUT.relative_to(ROOT)}")
    print("je Art: " + ", ".join(f"{k} {v}" for k, v in sorted(per_kind.items())))
    print("betretbar: " + ", ".join(f"{k} {v}" for k, v in sorted(taken.items())) + f"  (insgesamt {sum(taken.values())})")
    write_sheet(raw, cand, rows, kinds_by_id, skipped, len(slots), per_kind, taken)


def write_sheet(raw, cand, rows, kinds_by_id, skipped, n_slots, per_kind, taken):
    """Schreibt die Tabelle in das Recherche-Blatt (zwischen <!-- TABELLE --> und <!-- /TABELLE -->)."""
    lines = ["| echter Ort (Kategorie) | Abstand | Art im Spiel | erfundener Name | betretbar | Sicherheit |", "| --- | --- | --- | --- | --- | --- |"]
    for place, shop, dist in sorted(rows, key=lambda r: (r[1]["kind"], r[1]["name"])):
        lines.append("| %s (%s) | %.0f m | %s | %s | %s | %s |" % (
            place["name"].replace("|", "/"), place["kategorie"], dist, kinds_by_id[shop["kind"]]["label"], shop["name"],
            "ja" if shop["enterable"] else "", shop["sure"]))
    block = "\n".join(lines)
    stats = {
        "orte": len(raw["orte"]), "kandidaten": len(cand), "tueren": n_slots, "laeden": len(rows),
        "ohne_tuer": len(cand) - len(rows), "gut": sum(1 for r in rows if r[1]["sure"] == "gut"),
        "mittel": sum(1 for r in rows if r[1]["sure"] == "mittel"), "ungeprueft": sum(1 for r in rows if r[1]["sure"] == "ungeprüft"),
    }
    per = ", ".join(f"{kinds_by_id[k]['label']} {v}" for k, v in sorted(per_kind.items(), key=lambda kv: -kv[1]))
    skip = ", ".join(f"{k}: {v}" for k, v in skipped.items())
    summary = (f"Stand der Zuordnung (von `build_shops.py` geschrieben): {stats['orte']} Orte in den Rohdaten (±260 m), "
               f"{stats['kandidaten']} davon als Laden mit Schild geeignet ({skip}), {stats['tueren']} Türen im Weltbau, "
               f"{stats['laeden']} Läden im Spiel, {stats['ohne_tuer']} Orte ohne passende Tür. Sicherheit: gut {stats['gut']}, "
               f"mittel {stats['mittel']}, ungeprüft {stats['ungeprueft']}.\n\nJe Art im Spiel: {per}.")
    if not SHEET.exists():
        return
    text = SHEET.read_text(encoding="utf-8")
    new = "<!-- TABELLE -->\n" + summary + "\n\n" + block + "\n<!-- /TABELLE -->"
    text = re.sub(r"<!-- TABELLE -->.*?<!-- /TABELLE -->", lambda m: new, text, flags=re.S)
    SHEET.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
