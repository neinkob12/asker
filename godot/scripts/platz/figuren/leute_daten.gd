class_name LeuteDaten
extends RefCounted
## Vorzeige-Platz, Leute: Aussehen der realistischen Menschen als Daten (docs/platz/figuren.md). Netze und Bilder baut
## tools/build_people_echt.py; wer hier etwas einträgt, braucht dort ein Netz `<mensch>_<nummer>`.

const DIR := "res://assets/platz/leute/"

## Mensch -> Haut, Augen (Kachel), Haar, Bart. `age` 0 jung, 1 mittel, 2 alt; `shade` 0 hell, 1 mittel, 2 dunkel (wie in `PersonLook`)
const BODIES := {
	"m1": {"sex": "m", "age": 1, "shade": 0, "skin": "m_mittel", "tone": Vector3(0.78, 0.72, 0.68), "eye": 4, "hair": Color(0.115, 0.075, 0.05), "stubble": 0.35},
	"m2": {"sex": "m", "age": 0, "shade": 2, "skin": "m_dunkel", "tone": Vector3(0.84, 0.79, 0.74), "eye": 0, "hair": Color(0.02, 0.016, 0.014), "stubble": 0.25},
	"m3": {"sex": "m", "age": 2, "shade": 0, "skin": "m_alt", "tone": Vector3(0.80, 0.74, 0.70), "eye": 1, "hair": Color(0.40, 0.385, 0.365), "stubble": 0.5, "grey": 0.4},
	"m4": {"sex": "m", "age": 0, "shade": 1, "skin": "m_olive", "tone": Vector3(0.67, 0.57, 0.48), "eye": 0, "hair": Color(0.045, 0.033, 0.026), "stubble": 0.85},
	"f1": {"sex": "f", "braue": 0.62, "age": 0, "shade": 0, "skin": "f_hell", "tone": Vector3(0.81, 0.73, 0.68), "eye": 3, "hair": Color(0.20, 0.13, 0.08), "stubble": 0.0},
	"f2": {"sex": "f", "braue": 0.62, "age": 1, "shade": 2, "skin": "f_dunkel", "tone": Vector3(0.84, 0.79, 0.74), "eye": 0, "hair": Color(0.025, 0.018, 0.015), "stubble": 0.0},
	"f3": {"sex": "f", "braue": 0.62, "age": 2, "shade": 0, "skin": "f_alt", "tone": Vector3(0.80, 0.74, 0.70), "eye": 2, "hair": Color(0.48, 0.45, 0.41), "stubble": 0.0, "grey": 0.6},
	"f4": {"sex": "f", "braue": 0.62, "age": 0, "shade": 1, "skin": "f_asia", "tone": Vector3(0.80, 0.73, 0.66), "eye": 0, "hair": Color(0.035, 0.028, 0.026), "stubble": 0.0},
}

## Stoffe: Bild -> Werte für leute_stoff.gdshader (`mitte` = Helligkeit des Bilds, druckt der Bau aus)
const FABRICS := {
	"feldjacke": {"rau": 0.86, "gewebe": 0.25, "faden": 900.0},
	"halbschuh": {"rau": 0.45, "gewebe": 0.0, "flaum": 0.0},
	"jeans_eng": {"rau": 0.88, "gewebe": 0.35, "faden": 900.0},
	"zopfpulli": {"rau": 0.95, "gewebe": 0.2, "flaum": 0.2, "mitte": 0.24},
	"turnschuh": {"rau": 0.7, "gewebe": 0.0, "flaum": 0.05},
	"kapuzenjacke": {"rau": 0.92, "gewebe": 0.15, "faden": 700.0, "mitte": 0.17},
	"rippenpulli": {"rau": 0.95, "gewebe": 0.1, "mitte": 0.052},
	"shirt": {"rau": 0.9, "gewebe": 0.15, "faden": 900.0, "mitte": 0.24},
	"polo": {"rau": 0.88, "gewebe": 0.25, "faden": 700.0, "mitte": 0.30},
	"hemd": {"rau": 0.82, "gewebe": 0.2, "faden": 700.0, "mitte": 0.011},
	"strickjacke": {"rau": 0.95, "gewebe": 0.1, "mitte": 0.28},
	"zopfpulli2": {"rau": 0.95, "gewebe": 0.1, "mitte": 0.05},
	"jeans": {"rau": 0.88, "gewebe": 0.3, "faden": 900.0, "mitte": 0.023},
	"jeans_grau": {"rau": 0.88, "gewebe": 0.3, "faden": 900.0, "mitte": 0.1},
	"jeans_blau": {"rau": 0.88, "gewebe": 0.3, "faden": 900.0},
	"cargohose": {"rau": 0.9, "gewebe": 0.2, "faden": 700.0, "mitte": 0.012},
	"wollhose": {"rau": 0.92, "gewebe": 0.1, "mitte": 0.036},
	"rock": {"rau": 0.85, "gewebe": 0.1},
	"vshirt": {"rau": 0.9, "gewebe": 0.15, "faden": 700.0, "mitte": 0.80},
	"lederschuh": {"rau": 0.45, "gewebe": 0.0, "flaum": 0.0},
	"sneaker": {"rau": 0.65, "gewebe": 0.0, "flaum": 0.05},
	"oxford": {"rau": 0.35, "gewebe": 0.0, "flaum": 0.0},
	"stiefelette": {"rau": 0.5, "gewebe": 0.0, "flaum": 0.0, "mitte": 0.43},
	"anzug": {"rau": 0.86, "gewebe": 0.2, "faden": 900.0, "flaum": 0.1},
	"kostuem": {"rau": 0.86, "gewebe": 0.2, "faden": 900.0, "flaum": 0.1},
	"halbstiefel": {"rau": 0.5, "gewebe": 0.0, "flaum": 0.0},
}

const NAVY := Color(0.115, 0.135, 0.195)
const UNIFORM := {"hemd": Color(0.17, 0.215, 0.33), "cargohose": NAVY}

## Person: Mensch (`body`), Stücke, die ihre Farbe aus dem Aussehen der Figur nehmen (`dye`: Stoff -> Platz in `PersonLook`; `zeug` und
## `zeug2` sind die zwei Farben des Zubehörs), feste Farben (`fest`) und was vom Menschen abweicht (`hair`, `eye`, `stubble`, `grey`, `age`,
## `tone`: Hautton mal diesen Wert). `role`: wofür sie gedacht ist (`LeuteModell.role_of`), ohne Angabe Passanten.
const PEOPLE := {
	"m1_1": {"body": "m1"},
	"m1_2": {"body": "m1", "dye": {"rippenpulli": "top"}},
	"m1_3": {"body": "m1", "age": 2, "dye": {"kapuzenjacke": "top", "shirt": "top2", "zeug": "hat"}, "hair": Color(0.15, 0.12, 0.10), "stubble": 0.7, "grey": 0.2, "eye": 1, "tone": 1.04},
	"m1_4": {"body": "m1", "age": 0, "dye": {"polo": "top", "zeug": "acc"}, "hair": Color(0.21, 0.145, 0.085), "stubble": 0.15, "eye": 2},
	"m2_1": {"body": "m2", "dye": {"kapuzenjacke": "top", "shirt": "top2", "cargohose": "bottom"}},
	"m2_2": {"body": "m2", "dye": {"polo": "top"}},
	"m2_3": {"body": "m2", "age": 1, "dye": {"hemd": "top", "wollhose": "bottom"}, "stubble": 0.6, "tone": 1.18},
	"m2_4": {"body": "m2", "dye": {"zeug": "hat"}, "stubble": 0.1, "tone": 0.92},
	"m3_1": {"body": "m3", "dye": {"hemd": "top", "wollhose": "bottom"}},
	"m3_2": {"body": "m3", "dye": {"rippenpulli": "top"}},
	"m3_3": {"body": "m3", "dye": {"zopfpulli2": "top", "wollhose": "bottom", "zeug": "layer", "zeug2": "acc"}, "eye": 4, "stubble": 0.25, "tone": 1.05},
	"m4_1": {"body": "m4", "dye": {"kapuzenjacke": "top", "shirt": "top2"}},
	"m4_2": {"body": "m4", "dye": {"hemd": "top"}},
	"m4_3": {"body": "m4", "age": 1, "dye": {"rippenpulli": "top", "zeug": "acc"}, "stubble": 0.3, "eye": 4, "tone": 1.06},
	"m4_4": {"body": "m4", "dye": {"shirt": "top", "cargohose": "bottom", "zeug": "hat"}, "stubble": 0.5, "tone": 0.94},
	"f1_1": {"body": "f1", "dye": {"zopfpulli": "top"}},
	"f1_2": {"body": "f1", "dye": {"shirt": "top2", "strickjacke": "top", "stiefelette": "shoes"}},
	"f1_3": {"body": "f1", "dye": {"kapuzenjacke": "top", "shirt": "top2", "zeug": "hat"}, "eye": 4},
	"f1_4": {"body": "f1", "age": 1, "dye": {"zopfpulli2": "top", "stiefelette": "shoes", "zeug": "acc"}, "eye": 1, "tone": 0.97},
	"f2_1": {"body": "f2", "dye": {"zopfpulli2": "top", "stiefelette": "shoes"}},
	"f2_2": {"body": "f2", "dye": {"vshirt": "top"}},
	"f2_3": {"body": "f2", "age": 0, "dye": {"zopfpulli": "top", "zeug": "acc"}, "tone": 1.16},
	"f3_1": {"body": "f3", "dye": {"zopfpulli2": "top", "wollhose": "bottom"}},
	"f3_2": {"body": "f3", "dye": {"shirt": "top2", "strickjacke": "top"}},
	"f3_3": {"body": "f3", "dye": {"rippenpulli": "top", "zeug": "acc"}, "eye": 1, "tone": 1.03},
	"f4_1": {"body": "f4", "dye": {"shirt": "top"}},
	"f4_2": {"body": "f4", "dye": {"zopfpulli": "top", "wollhose": "bottom"}},
	"f4_3": {"body": "f4", "dye": {"vshirt": "top", "zeug": "acc"}, "tone": 0.94},
	"f4_4": {"body": "f4", "age": 1, "dye": {"shirt": "top2", "strickjacke": "top", "wollhose": "bottom", "stiefelette": "shoes"}, "tone": 1.03},
	"p_1": {"body": "m1", "role": "streife", "fest": UNIFORM},
	"p_2": {"body": "m4", "role": "streife", "fest": UNIFORM, "stubble": 0.35},
	"p_3": {"body": "m2", "role": "streife", "fest": UNIFORM},
	"p_4": {"body": "m1", "role": "einsatzzug", "fest": UNIFORM, "stubble": 0.45, "eye": 1},
	"p_5": {"body": "m4", "role": "einsatzzug", "fest": UNIFORM, "stubble": 0.2},
	"p_6": {"body": "f1", "role": "einsatzzug streife", "fest": UNIFORM, "hair": Color(0.13, 0.09, 0.06), "eye": 4},
	"r_1": {"body": "m4", "role": "crew_ems", "dye": {"kapuzenjacke": "layer", "shirt": "top", "cargohose": "bottom"}},
	"r_2": {"body": "f1", "role": "crew_ems", "dye": {"kapuzenjacke": "layer", "shirt": "top", "cargohose": "bottom"}, "eye": 4},
	"w_1": {"body": "m1", "role": "crew_fire", "dye": {"shirt": "top", "cargohose": "bottom", "zeug": "hat"}, "fest": {"kapuzenjacke": NAVY}, "stubble": 0.5},
	"w_2": {"body": "m2", "role": "crew_fire", "dye": {"shirt": "top", "cargohose": "bottom", "zeug": "hat"}, "fest": {"kapuzenjacke": NAVY}},
	"b_1": {"body": "m4", "role": "worker", "dye": {"kapuzenjacke": "layer", "shirt": "top", "cargohose": "bottom", "zeug": "hat"}},
	"b_2": {"body": "f2", "role": "worker", "dye": {"kapuzenjacke": "layer", "shirt": "top", "cargohose": "bottom", "zeug": "hat"}},
	"d_1": {"body": "m1", "role": "driver", "dye": {"hemd": "top", "wollhose": "bottom", "zeug": "hat"}, "grey": 0.35, "hair": Color(0.22, 0.20, 0.18)},
	"d_2": {"body": "f1", "role": "driver", "dye": {"hemd": "top", "wollhose": "bottom", "zeug": "hat"}},
	"l_1": {"body": "m4", "role": "latz", "dye": {"hemd": "top", "zeug": "layer", "zeug2": "layer2"}, "stubble": 0.6},
	"l_2": {"body": "f1", "role": "latz", "dye": {"polo": "top", "zeug": "layer", "zeug2": "layer2"}},
	"l_3": {"body": "m2", "role": "latz", "dye": {"polo": "top", "zeug": "layer", "zeug2": "layer2"}},
	"l_4": {"body": "f4", "role": "latz", "dye": {"hemd": "top", "zeug": "layer", "zeug2": "layer2"}},
	"l_5": {"body": "m1", "role": "halb", "dye": {"polo": "top", "zeug": "layer", "zeug2": "layer2"}, "stubble": 0.7},
	"l_6": {"body": "f2", "role": "halb", "dye": {"polo": "top", "zeug": "layer", "zeug2": "layer2"}},
	"k_1": {"body": "m1", "role": "kittel", "dye": {"wollhose": "bottom", "hemd": "layer", "zeug": "layer"}, "grey": 0.25, "stubble": 0.2},
	"k_2": {"body": "f4", "role": "kittel", "dye": {"wollhose": "bottom", "hemd": "layer", "zeug": "layer"}},
	"k_3": {"body": "f1", "role": "kittel", "dye": {"wollhose": "bottom", "hemd": "layer", "zeug": "layer"}},
	"a_1": {"body": "m4", "role": "anzug", "stubble": 0.35},
	"a_2": {"body": "f1", "role": "anzug", "fest": {"stiefelette": Color(0.10, 0.09, 0.09)}, "hair": Color(0.10, 0.065, 0.045)},
}

static var _who := {}


## Mensch einer Person mit ihren Abweichungen.
static func who(id: String) -> Dictionary:
	if not _who.has(id):
		var p: Dictionary = PEOPLE[id]
		var b: Dictionary = (BODIES[p["body"]] as Dictionary).duplicate()
		for k: String in ["hair", "eye", "stubble", "grey", "age"]:
			if p.has(k):
				b[k] = p[k]
		b["tone"] = (b["tone"] as Vector3) * float(p.get("tone", 1.0))
		b["role"] = p.get("role", "")
		_who[id] = b
	return _who[id]
