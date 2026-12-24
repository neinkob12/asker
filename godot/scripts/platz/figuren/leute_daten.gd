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
	"halbstiefel": {"rau": 0.5, "gewebe": 0.0, "flaum": 0.0},
}

## Person: Mensch und welche Stücke ihre Farbe aus dem Aussehen der Figur nehmen (`PersonLook`-Platz)
const PEOPLE := {
	"m1_1": {"body": "m1"},
	"m1_2": {"body": "m1", "dye": {"rippenpulli": "top"}},
	"m2_1": {"body": "m2", "dye": {"kapuzenjacke": "top", "shirt": "top2", "cargohose": "bottom"}},
	"m2_2": {"body": "m2", "dye": {"polo": "top"}},
	"m3_1": {"body": "m3", "dye": {"hemd": "top", "wollhose": "bottom"}},
	"m3_2": {"body": "m3", "dye": {"rippenpulli": "top"}},
	"m4_1": {"body": "m4", "dye": {"kapuzenjacke": "top", "shirt": "top2"}},
	"m4_2": {"body": "m4", "dye": {"hemd": "top"}},
	"f1_1": {"body": "f1", "dye": {"zopfpulli": "top"}},
	"f1_2": {"body": "f1", "dye": {"shirt": "top2", "strickjacke": "top", "stiefelette": "shoes"}},
	"f2_1": {"body": "f2", "dye": {"zopfpulli2": "top", "stiefelette": "shoes"}},
	"f2_2": {"body": "f2", "dye": {"vshirt": "top"}},
	"f3_1": {"body": "f3", "dye": {"zopfpulli2": "top", "wollhose": "bottom"}},
	"f3_2": {"body": "f3", "dye": {"shirt": "top2", "strickjacke": "top"}},
	"f4_1": {"body": "f4", "dye": {"shirt": "top"}},
	"f4_2": {"body": "f4", "dye": {"zopfpulli": "top", "wollhose": "bottom"}},
}
