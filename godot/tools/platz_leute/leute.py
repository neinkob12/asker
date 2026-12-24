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
    # erfundener Mann Mitte zwanzig, westafrikanische Züge
    "m2": dict(sex="m", age=0.52, muscle=0.66, weight=0.46, height=0.58, race=AFR, skin="m_dunkel", front=0.008, line=0.082, hair="stoppel", beard=0.0,
               brow="eyebrow001", lash="eyelashes01", eye=0,
               face={"head/head-oval": 0.4, "cheek/cheek-bones-incr": 0.35, "chin/chin-width-incr": 0.2, "nose/nose-scale-vert-decr": 0.2,
                     "mouth/mouth-scale-horiz-incr": 0.2}),
    # alter Mann um die siebzig, grau, etwas Bauch
    "m3": dict(sex="m", age=0.86, muscle=0.40, weight=0.62, height=0.44, race=CAU, skin="m_alt", front=0.0, line=0.092, hair="duenn", beard=0.55,
               brow="eyebrow006", lash="eyelashes01", eye=1,
               face={"nose/nose-volume-incr": 0.4, "nose/nose-hump-incr": 0.3, "ears/ear-scale-incr": 0.4, "ears/ear-lobe-incr": 0.5,
                     "head/head-rectangular": 0.3, "neck/neck-double-incr": 0.35, "eyes/eye-bag-incr": 0.5}),
    # Mann um die dreißig, dunkles Haar, kurzer Vollbart
    "m4": dict(sex="m", age=0.56, muscle=0.58, weight=0.56, height=0.48, race={"caucasian": 0.8, "asian": 0.1, "african": 0.1}, skin="m_olive", front=0.016, line=0.070,
               hair="kurz2", beard=0.30, brow="eyebrow006", lash="eyelashes01", eye=0,
               face={"nose/nose-hump-incr": 0.5, "nose/nose-scale-vert-incr": 0.35, "nose/nose-scale-depth-incr": 0.25, "head/head-diamond": 0.3,
                     "chin/chin-prominent-incr": 0.2, "eyes/eye-scale-incr": 0.15}),
    # Frau um die fünfunddreißig, afrikanische Züge
    "f2": dict(sex="f", age=0.57, muscle=0.5, weight=0.60, height=0.52, cup=0.55, race=AFR, skin="f_dunkel", front=0.012, line=0.072, hair="dutt", beard=0.0,
               brow="eyebrow009", lash="eyelashes02", eye=0,
               face={"head/head-round": 0.3, "cheek/cheek-bones-incr": 0.3, "nose/nose-scale-horiz-decr": 0.15}),
    # alte Frau um die siebzig
    "f3": dict(sex="f", age=0.85, muscle=0.40, weight=0.60, height=0.40, cup=0.5, race=CAU, skin="f_alt", front=0.018, line=0.070, hair="kinn", beard=0.0,
               brow="eyebrow010", lash="eyelashes02", eye=2,
               face={"nose/nose-hump-incr": 0.25, "head/head-oval": 0.3, "eyes/eye-bag-incr": 0.35, "neck/neck-double-incr": 0.25, "mouth/mouth-angles-up": 0.2}),
    # junge Frau, ostasiatische Züge
    "f4": dict(sex="f", age=0.51, muscle=0.48, weight=0.42, height=0.44, cup=0.35, race={"asian": 0.85, "caucasian": 0.15}, skin="f_asia", front=0.018, line=0.066, hair="bob", beard=0.0,
               brow="eyebrow010", lash="eyelashes02", eye=0,
               face={"head/head-oval": 0.4, "chin/chin-width-decr": 0.3, "mouth/mouth-lowerlip-volume-incr": 0.2}),
}

# Stück: Bild (assets/platz/leute/stoff_<tex>), Dreiecke nah, Lage (höhere liegen außen), Feinteilung
CLOTHES = {
    "male_casualsuit05": dict(tex="feldjacke", tris=11000, lay=2),
    "shoes04": dict(tex="halbschuh", tris=2600, lay=0),
    "punkduck_female_tight_jeans": dict(tex="jeans_eng", tris=4200, lay=1),
    "mindfront_knitted_sweater_01": dict(tex="zopfpulli", tris=5600, lay=2),
    "punkduck_tennis_shoes": dict(tex="turnschuh", tris=3200, lay=0),
    "elvs_hooded_sweat_jacket1": dict(tex="kapuzenjacke", tris=9000, lay=3, sub=0, plain=True),
    "toigo_fisherman_sweater": dict(tex="rippenpulli", tris=6000, lay=2),
    "toigo_basic_tucked_t-shirt": dict(tex="shirt", tris=4200, lay=1),
    "namuhekam_male_polo_shirt": dict(tex="polo", tris=5200, lay=2),
    "elvs_male_shirt_untucked_bd1": dict(tex="hemd", tris=8000, lay=2, sub=0),
    "mindfront_cardigan_long_open_front": dict(tex="strickjacke", tris=9000, lay=3, sub=0),
    "mindfront_knitted_sweater_02": dict(tex="zopfpulli2", tris=5600, lay=2),
    "punkduck_male_classic_jeans": dict(tex="jeans", tris=5200, lay=1),
    "mindfront_male_trousers_1": dict(tex="jeans_grau", tris=5000, lay=1),
    "mindfront_female_trousers_1": dict(tex="jeans_blau", tris=5000, lay=1),
    "cortu_cargo_pants": dict(tex="cargohose", tris=4200, lay=1, sub=2),
    "toigo_wool_pants": dict(tex="wollhose", tris=4200, lay=1),
    "toigo_long_full_skirt": dict(tex="rock", tris=6000, lay=1),
    "punkduck_v_neck_top": dict(tex="vshirt", tris=3600, lay=1),
    "shoes01": dict(tex="lederschuh", tris=2800, lay=0),
    "punkduck_comfortable_sneakers": dict(tex="sneaker", tris=3000, lay=0),
    "mindfront_shoes_oxford_male": dict(tex="oxford", tris=3000, lay=0, sub=0),
    "toigo_ankle_boots_female": dict(tex="stiefelette", tris=3000, lay=0, sub=0),
    "punkduck_female_half-boots": dict(tex="halbstiefel", tris=3000, lay=0, sub=0),
}

OUTFITS = {
    "m1": [["male_casualsuit05", "shoes04"], ["punkduck_male_classic_jeans", "toigo_fisherman_sweater", "mindfront_shoes_oxford_male"]],
    "m2": [["cortu_cargo_pants", "toigo_basic_tucked_t-shirt", "elvs_hooded_sweat_jacket1", "punkduck_comfortable_sneakers"], ["punkduck_male_classic_jeans", "namuhekam_male_polo_shirt", "punkduck_tennis_shoes"]],
    "m3": [["toigo_wool_pants", "elvs_male_shirt_untucked_bd1", "shoes01"], ["mindfront_male_trousers_1", "toigo_fisherman_sweater", "shoes04"]],
    "m4": [["mindfront_male_trousers_1", "toigo_basic_tucked_t-shirt", "elvs_hooded_sweat_jacket1", "punkduck_tennis_shoes"], ["punkduck_male_classic_jeans", "elvs_male_shirt_untucked_bd1", "shoes04"]],
    "f1": [["punkduck_female_tight_jeans", "mindfront_knitted_sweater_01", "punkduck_tennis_shoes"],
           ["punkduck_female_tight_jeans", "toigo_basic_tucked_t-shirt", "mindfront_cardigan_long_open_front", "toigo_ankle_boots_female"]],
    "f2": [["mindfront_female_trousers_1", "mindfront_knitted_sweater_02", "toigo_ankle_boots_female"], ["toigo_long_full_skirt", "punkduck_v_neck_top", "punkduck_comfortable_sneakers"]],
    "f3": [["toigo_wool_pants", "mindfront_knitted_sweater_02", "shoes01"], ["mindfront_female_trousers_1", "toigo_basic_tucked_t-shirt", "mindfront_cardigan_long_open_front", "shoes04"]],
    "f4": [["punkduck_female_tight_jeans", "toigo_basic_tucked_t-shirt", "punkduck_comfortable_sneakers"], ["toigo_wool_pants", "mindfront_knitted_sweater_01", "punkduck_female_half-boots"]],
}

PEOPLE = {"%s_%d" % (b, i + 1): dict(body=b, clothes=c) for b, l in OUTFITS.items() for i, c in enumerate(l)}
