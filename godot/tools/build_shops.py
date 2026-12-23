#!/usr/bin/env python3
"""Baut data/shops.json: die Läden an ihren echten Hausnummern, mit ERFUNDENEN Namen.

Ablauf (aus der Repo-Wurzel), wenn sich etwas ändert:
    python3 godot/tools/fetch_places.py         nur bei neuen Daten: echte Orte aus Overture Places (Recherche, wird nicht geladen)
    python3 godot/tools/build_shop_targets.py   Soll-Liste und Aussehen der Fronten (docs/recherche/laeden-soll.json, data/shop_fronts.json)
    python3 godot/tools/build_world.py          Häuser; legt mit shop_walls.py in placement.json ab, welcher Laden an welcher Wand steht
    python3 godot/tools/build_shops.py          schreibt shops.json und baut die Ladenfronten der Stadt (shop_city.py -> shop_fronts.bin)

Nur das Aussehen geändert? Dann reichen build_shop_targets.py und build_shops.py (unter einer Minute).

Regeln (HEIKEL, docs/recherche/README.md):
  - Im Spiel steht kein echter Name. Ein erfundener Name teilt mit keinem echten Namen aus den Rohdaten ein prägendes Wort,
    gleicht keinem (auch nicht als Teil) und enthält keine Kette oder Marke aus der Sperrliste (BLOCKLIST).
  - Läden ohne echte Entsprechung gibt es nicht.
Das Blatt docs/recherche/laeden-chlodwigplatz.md bekommt die Tabelle (zwischen den Marken TABELLE) mit den echten Namen.
"""
from __future__ import annotations

import hashlib
import json
import math
import random
import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "godot" / "data"
PLACES = ROOT / "docs" / "recherche" / "laeden-chlodwigplatz.json"
SHEET = ROOT / "docs" / "recherche" / "laeden-chlodwigplatz.md"
TARGETS = ROOT / "docs" / "recherche" / "laeden-soll.json"
KINDS_JSON = DATA / "shop_kinds.json"
OUT = DATA / "shops.json"

SEED = 54
ENTER_RADIUS = 230.0        # betretbar: Läden mit Innenraum so nah am Platz (Mittelpunkt 0, 0), am Platz selbst alle
ENTER_MAX_PER_KIND = 8      # je Art höchstens so viele (die am Platz und die nächsten zuerst)
# Ein anderer Raum als der der Art (ShopKinds.interior)
INTERIOR = {"chlodwigplatz-12-baeckerei": "baeckerei_cafe"}
# Läden bis 100 m, deren Art keinen eigenen Raum hat, zu denen aber einer passt (Auftrag 62): zusätzlich betretbar, zählen nicht in die Grenzen.
# Ohne passenden Raum bleiben Metzger (Kühltheke mit Fleisch), Reisebüro (Schreibtische) und die Bühne (Saal).
NEAR_ROOMS = {
    "severinstr-3-restaurant": "kneipe", "severinstr-10-restaurant": "kneipe", "kartaeuserwall-7-restaurant": "kneipe",
    "imferkulum-18-restaurant": "cafe", "kartaeuserwall-12-restaurant": "cafe", "severinstr-19-eis": "cafe",
    "severinstr-2-feinkost": "spaeti", "severinstr-16-reformhaus": "drogerie", "imferkulum-6-kosmetik": "friseur",
}
ENTER_TOTAL = 110           # insgesamt höchstens so viele

# Ketten, Marken, Läden und Wörter, die nie in einem erfundenen Namen stehen (klein geschrieben, als Teil des Namens).
BLOCKLIST = """
rewe edeka aldi lidl netto penny kaufland real globus tegut denn's alnatura dm rossmann müller budni douglas tchibo
mcdonald kfc subway starbucks nordsee dunkin domino vapiano l'osteria block house hans im glück
kamps backwerk ihle merzenich sparkasse volksbank commerzbank deutsche bank postbank ing santander
hypovereinsbank targobank vodafone telekom o2 telefónica apple samsung saturn mediamarkt h&m zara c&a primark deichmann
thalia hugendubel fielmann apollo mister spex kik tedi action ikea obi hornbach bauhaus dhl hermes ups dpd amazon
google facebook meta microsoft nike adidas puma lacoste levi's jack wolfskin esprit s.oliver tom tailor marc o'polo
früh gaffel päffgen sion reissdorf kölsch-brauerei dom-brauerei sünner peters bräu küppers malzmühle heller
coca cola coke pepsi fanta sprite red bull monster bionade club-mate ritter sport haribo milka kinder nutella
ben jerry's häagen dazs langnese schöller eisdiele-kette ditsch ditsch's
shell aral esso total jet
nahkauf flaschenpost
""".replace("\n", " ").split()
BLOCK_PHRASES = ["bäckerei hubertus", "burger king", "pizza hut", "hans im glück", "mister spex", "jack wolfskin", "tom tailor", "red bull",
                 "block house", "coca cola", "coca-cola", "ben & jerry", "c&a", "h&m", "s.oliver"]
# Wörter, die zu jedem Namen passen und kein „prägendes Wort“ sind.
GENERIC = set("""platz ecke
der die das den dem des ein eine einer eines und & am im an in auf zum zur zu bei von vor hinter unter beim vom und
köln cologne koeln kölner südstadt stadt veedel nord süd ost west gmbh kg ug mbh e.v. ev ohg co
cafe café restaurant bar kneipe pub bistro grill imbiss bäckerei backstube kiosk büdchen apotheke praxis salon studio
shop store laden markt supermarkt getränke friseur hair mode boutique hotel haus stube eck bank
caffe eiscafe kaffeebar espressobar kaffeehaus ristorante trattoria pizza brauhaus gaststätte wirtschaft irish cantina taqueria sushi
falafel tantuni sushi-bar shisha-lounge shisha lounge tapasbar post lotto käse eier tabakwaren schuhhaus drogerie parfümerie reformhaus
sanitätshaus buchhandlung antiquariat spielwaren kaufhaus pfandhaus kosmetik nagelstudio sonnenstudio hörakustik augenoptik optik
schlüsseldienst reisebüro uhren schmuck juwelier strumpfwaren haushaltswaren metzgerei natur-metzgerei kindermode grüne
""".split())            # Berufs- und Gattungswörter (Auftrag 56): kein prägendes Wort, auch wenn echte Läden sie im Namen tragen
TOKEN = re.compile(r"[a-zäöüß0-9&'\.\-]+", re.I)
UMLAUT = str.maketrans({"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "é": "e", "è": "e", "ı": "i", "ş": "s"})   # é: sonst wird „Café“ zu „caf“ (prägend)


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
    if "art" in place:                      # Name entfernt (place_privacy.py), die Art steht fest
        return place["art"]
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


# --- Namen -------------------------------------------------------------------------------------------------------------

class Namer:
    def __init__(self, words: dict, kinds_by_id: dict, real_names: list[str]):
        self.w = words
        self.kinds = kinds_by_id
        self.real_names = real_names
        self.real_fold = [fold(n) for n in real_names]
        generic_all = {fold(g) for g in GENERIC}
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


def hours_of(target: dict, kind: dict) -> dict | None:
    """Eigene Öffnungszeiten eines Ladens (Recherche), wenn sie von denen der Art abweichen."""
    z = target.get("zeiten")
    if not z:
        return None
    h = {"mon_fri": z["mo_fr"], "sat": z["sa"], "sun": z["so"]}
    return None if h == kind["hours"] else h


def main() -> None:
    kinds, words = load_kinds()
    kinds_by_id = {k["id"]: k for k in kinds}
    raw = json.loads(PLACES.read_text(encoding="utf-8"))
    placement = json.loads((DATA / "placement.json").read_text())
    targets = {t["schluessel"]: t for t in json.loads(TARGETS.read_text(encoding="utf-8"))["laeden"] if t.get("schluessel")}
    fronts = {f["key"]: f for f in json.loads((DATA / "shop_fronts.json").read_text(encoding="utf-8"))["fronts"]}
    slots = [s for s in placement["shop_slots"] if not s["side"]]
    if not slots:
        raise SystemExit("placement.json hat keine shop_slots: erst build_world.py laufen lassen.")
    namer = Namer(words, kinds_by_id, [p["name"] for p in raw["orte"] if p["name"]])
    shops = []
    for s in sorted(slots, key=lambda s: s["key"]):
        t, k = targets[s["key"]], kinds_by_id[targets[s["key"]]["art"]]
        problem = namer.problem(t["spielname"])
        if problem:
            raise SystemExit(f"{s['key']}: Name „{t['spielname']}“ geht nicht ({problem})")
        namer.used.add(fold(t["spielname"]))
        sg = fronts[s["key"]]["sign"]
        shop = {"id": s["key"], "kind": t["art"], "name": t["spielname"], "door": [s["x"], s["y"]], "facing": s["n"],
                "sign": {"bg": sg[1], "text": sg[2]} if sg else k["sign"], "enterable": False, "street": t["strasse"], "nr": t["nr"], "sure": t["sicherheit"]}
        h = hours_of(t, k)
        if h:
            shop["hours"] = h
        if s["key"] in INTERIOR:
            shop["interior"] = INTERIOR[s["key"]]
        shops.append(shop)

    def near(s):
        return (s["street"] != "Chlodwigplatz", math.hypot(*s["door"]))
    taken = Counter()
    for s in sorted(shops, key=near):
        far, dist = near(s)
        if (kinds_by_id[s["kind"]]["interior"] or "interior" in s) and (not far or dist <= ENTER_RADIUS and taken[s["kind"]] < ENTER_MAX_PER_KIND) \
                and sum(taken.values()) < ENTER_TOTAL:
            s["enterable"] = True
            taken[s["kind"]] += 1
    for s in shops:
        if s["id"] in NEAR_ROOMS:
            s["interior"] = NEAR_ROOMS[s["id"]]
            s["enterable"] = True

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
    print(f"{len(shops)} Läden → {OUT.relative_to(ROOT)}, betretbar {sum(taken.values())}: " + ", ".join(f"{k} {v}" for k, v in sorted(taken.items())))
    write_sheet(shops, slots, targets, kinds_by_id)
    import shop_city
    shop_city.main(placement)


def write_sheet(shops, slots, targets, kinds_by_id):
    """Schreibt die Tabelle in das Recherche-Blatt (zwischen <!-- TABELLE --> und <!-- /TABELLE -->)."""
    by_key = {s["key"]: s for s in slots}
    lines = ["| Adresse | echter Ort | Art im Spiel | erfundener Name | betretbar | Tür zum Adresspunkt | Sicherheit |", "| --- | --- | --- | --- | --- | --- | --- |"]
    for s in sorted(shops, key=lambda s: (s["street"], int(re.match(r"\d+", s["nr"])[0]), s["id"])):
        slot = by_key[s["id"]]
        lines.append("| %s %s | %s | %s | %s | %s | %.0f m%s | %s |" % (
            s["street"], s["nr"], (targets[s["id"]].get("echt") or "").replace("|", "/"), kinds_by_id[s["kind"]]["label"], s["name"],
            "ja" if s["enterable"] else "", slot["dist"], "" if slot["home"] else " (Nachbarhaus)", s["sure"]))
    home = sum(s["home"] and s["right"] for s in slots)
    summary = (f"Stand der Zuordnung (von `build_shops.py` geschrieben): {len(shops)} Läden an Straßenfronten, {home} davon im Haus und an der Straße "
               f"ihrer Adresse, {sum(not s['home'] for s in slots)} an der nächsten Front daneben.")
    if not SHEET.exists():
        return
    text = SHEET.read_text(encoding="utf-8")
    new = "<!-- TABELLE -->\n" + summary + "\n\n" + "\n".join(lines) + "\n<!-- /TABELLE -->"
    SHEET.write_text(re.sub(r"<!-- TABELLE -->.*?<!-- /TABELLE -->", lambda m: new, text, flags=re.S), encoding="utf-8")


if __name__ == "__main__":
    main()
