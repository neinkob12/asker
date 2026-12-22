#!/usr/bin/env python3
"""Nimmt Praxis- und Privatnamen aus der Orts-Recherche (docs/recherche/laeden-chlodwigplatz.json), Auftrag 56.

Fürs Spiel zählen nur Läden, Lokale und öffentliche Orte. Bei allem anderen (Praxen, Kanzleien, Büros, Freiberufler, Kurse)
und bei Läden, deren Eintrag nur aus einem Personennamen besteht, wird `name` geleert und `ohne_name` gesetzt; Art, Lage und
Kennung bleiben, damit Zählung und Zuordnung gleich bleiben (die Art im Spiel steht dann fest in `art`).
`fetch_places.py` ruft `scrub` vor dem Schreiben auf. Für eine vorhandene Datei: python3 godot/tools/place_privacy.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

HIDDEN_KINDS = {"arzt", "studio"}
# Orte ohne Art im Spiel, deren Name öffentlich ist (Wahrzeichen, Kinos, Schulen, Haltestellen, Ladengeschäfte)
PUBLIC = re.compile(r"_store$|_shop$|historic|museum|theat|worship|park|plaza|playground|post_office|library|sculpture|school|hospital|"
                    r"^atm$|charging|station|market|church|hotel|cafeteria|cannabis|landmark|monument|university")
TITLE = re.compile(r"\b(dr|prof|dipl|med|inh|inhaber(in)?|psych|heilpraktiker(in)?|praxis\w*|gemeinschaftspraxis|\w*praxis|kanzlei\w*|"
                   r"rechtsanw\w+|steuerberat\w+|therapeut\w*|zahnarzt\w*|facharzt\w*|hebamme\w*|coach\w*|notar\w*|herr|frau)\b", re.I)
FIRST = set("""achim adam agnes albert albrecht alexander alexandra alfred ali amos andrea andreas angela angelika anja anke anna anne annette
anton antonio arne arno axel barbara beate benjamin bernd bernhard bettina birgit björn britta carla carlos carmen carola carsten catharina
christa christian christiane christina christine christoph claudia claudio claus cornelia daniel daniela david detlef detlev dieter dietmar dirk
dominik doris dorothea eberhard edith elena elisabeth elke emil erich erik ernst eva evelyn fabian felix ferdinand florian frank franz
franziska friedrich fritz gabi gabriel gabriele georg gerald gerd gerhard gero gisela günter günther guido hannes hans harald hartmut heike
heiko heiner heinrich heinz helga helmer helmut henning herbert hermann holger horst hubert ingo ingrid iris isabel jan jana janina jens joachim
jochen johann johannes jonas jörg josef judith julia julian jürgen jutta karin karl katharina kathrin katja katrin kerstin klaus konrad kurt lars
laura lea lena leo lisa lothar louis lukas lutz manfred manuel manuela marc marcel marcell marco marcus margit maria marie mario marion marita
mark markus marlene martin martina mathias matthias max maria mehmet melanie michael michaela mirko monika moritz mustafa nadine nicole nils
nina nora norbert olaf oliver otto patricia patrick paul peter petra philipp pia rainer ralf ralph regina reiner renate richard robert roland
rolf roswita rudolf sabine sandra sascha sebastian silke silvia simon simone sofia sonja stefan stefanie steffen stephan susanne sven sylvia
tanja theo thomas ahmet marina anni han carlo cordula erika luitgard rica dagmar jakob ibrahim marika fernando annika ernie jenni thorsten tim timo tobias tom torsten udo ulrich ulrike ursula ute uwe valentin vera verena volker walter werner wilhelm
wolfgang yvonne""".split())


def is_private(name: str, kind: str | None, category: str, brand: str, generic: set[str]) -> bool:
    if kind in HIDDEN_KINDS or (kind is None and not PUBLIC.search(category)):
        return True
    if brand:
        return False
    if TITLE.search(name) or re.search(r"^stolperstein|^\S+ [A-ZÄÖÜ]\.$|^[A-Z]\. ?\w+$|fußpflege|eck$", name.lower() if "tein" in name else name):
        return True
    words = [w for w in re.findall(r"[a-zäöüßé]+", name.lower())]
    firsts = [w for w in words if w in FIRST]
    others = [w for w in words if w not in FIRST and w not in generic and len(w) > 2]
    # Vor- und Nachname (auch „Nachname Vorname“); „Hair by Lars“ oder „Salon Marie“ bleiben
    return bool(firsts) and bool(others) and len(words) <= 6


def scrub(places: list[dict]) -> int:
    from build_shops import GENERIC, classify, fold, load_kinds
    kinds, _ = load_kinds()
    generic = {g for g in GENERIC} | {fold(g) for g in GENERIC} | {"koln", "köln", "cologne", "südstadt", "am", "der", "die", "das", "by"}
    n = 0
    for p in places:
        if not p["name"]:
            continue
        kind = classify(p, kinds)
        if not is_private(p["name"], kind, p["kategorie"], p.get("marke") or "", generic):
            continue
        p["name"], p["ohne_name"] = "", True
        if classify(p, kinds) != kind:
            p["art"] = kind
        n += 1
    return n


def main():
    path = Path(__file__).resolve().parents[2] / "docs" / "recherche" / "laeden-chlodwigplatz.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    n = scrub(doc["orte"])
    doc["hinweis"] = "RECHERCHE mit echten Namen von Läden und öffentlichen Orten (Praxis- und Privatnamen entfernt, siehe " \
                     "godot/tools/place_privacy.py). Wird vom Spiel nicht geladen. Nicht ins Spiel kopieren (Regel HEIKEL)."
    path.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{n} Namen entfernt, {sum(bool(p['name']) for p in doc['orte'])} bleiben")


if __name__ == "__main__":
    main()
