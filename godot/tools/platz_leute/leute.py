"""Vorzeige-Platz: wer am Platz herumläuft. Alle Menschen sind erfunden; Gesichter sind Zahlen (Formen von MakeHuman), keine echten Personen.

BODIES: ein Mensch (Körper, Gesicht, Haut, Brauen, Haar). OUTFITS je Mensch: Kleidung als Liste von Stücken. PEOPLE: `<mensch>_<nummer>`.
Kleidung: Name des Stücks -> {tex: Bildname, dreiecke: Obergrenze, …} steht in `CLOTHES`.
"""

CAU, AFR, ASI = {"caucasian": 1.0}, {"african": 1.0}, {"asian": 1.0}

BODIES = {
    "m1": dict(sex="m", age=0.60, muscle=0.55, weight=0.52, height=0.5, race=CAU, skin="m_mittel", front=0.020, hair="seite", beard=0.0,
               brow="eyebrow001", lash="eyelashes01", eye=0,
               face={"nose/nose-hump-incr": 0.35, "nose/nose-scale-vert-incr": 0.2, "chin/chin-width-incr": 0.35, "head/head-square": 0.35,
                     "cheek/cheek-bones-incr": 0.3, "mouth/mouth-scale-horiz-incr": 0.25, "eyes/eye-scale-decr": 0.15}),
    "f1": dict(sex="f", age=0.53, muscle=0.5, weight=0.47, height=0.5, cup=0.45, race=CAU, skin="f_hell", front=0.020, line=0.068, hair="lang", beard=0.0,
               brow="eyebrow009", lash="eyelashes02", eye=1,
               face={"nose/nose-scale-horiz-decr": 0.3, "head/head-oval": 0.5, "cheek/cheek-bones-incr": 0.35, "mouth/mouth-lowerlip-volume-incr": 0.3,
                     "chin/chin-width-decr": 0.25}),
}

# Stück: Bild (assets/platz/leute/stoff_<tex>), Dreiecke nah, Lage (höhere liegen außen), Feinteilung
CLOTHES = {
    "male_casualsuit05": dict(tex="feldjacke", tris=11000, lay=2),
    "shoes04": dict(tex="halbschuh", tris=2600, lay=0),
    "punkduck_female_tight_jeans": dict(tex="jeans_eng", tris=4200, lay=1),
    "mindfront_knitted_sweater_01": dict(tex="zopfpulli", tris=5600, lay=2),
    "punkduck_tennis_shoes": dict(tex="turnschuh", tris=3200, lay=0),
}

OUTFITS = {
    "m1": [["male_casualsuit05", "shoes04"]],
    "f1": [["punkduck_female_tight_jeans", "mindfront_knitted_sweater_01", "punkduck_tennis_shoes"]],
}

PEOPLE = {"%s_%d" % (b, i + 1): dict(body=b, clothes=c) for b, l in OUTFITS.items() for i, c in enumerate(l)}
