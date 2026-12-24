class_name LeuteDaten
extends RefCounted
## Vorzeige-Platz, Leute: Aussehen der realistischen Menschen als Daten (docs/platz/figuren.md). Netze und Bilder baut
## tools/build_people_echt.py; wer hier etwas einträgt, braucht dort ein Netz `<mensch>_<nummer>`.

const DIR := "res://assets/platz/leute/"

## Mensch -> Haut, Augen (Kachel), Haar, Bart
const BODIES := {
	"m1": {"sex": "m", "skin": "m_mittel", "tone": Vector3(0.93, 0.88, 0.85), "eye": 4, "hair": Color(0.115, 0.075, 0.05), "stubble": 0.55},
	"f1": {"sex": "f", "skin": "f_hell", "tone": Vector3(0.96, 0.89, 0.85), "eye": 3, "hair": Color(0.20, 0.13, 0.08), "stubble": 0.0},
}

## Stoffe: Bild -> Werte für leute_stoff.gdshader
const FABRICS := {
	"feldjacke": {"rau": 0.86, "gewebe": 0.25, "faden": 900.0},
	"halbschuh": {"rau": 0.45, "gewebe": 0.0, "flaum": 0.0},
	"jeans_eng": {"rau": 0.88, "gewebe": 0.35, "faden": 900.0},
	"zopfpulli": {"rau": 0.95, "gewebe": 0.2, "flaum": 0.2},
	"turnschuh": {"rau": 0.7, "gewebe": 0.0, "flaum": 0.05},
}

const PEOPLE := {
	"m1_1": {"body": "m1"},
	"f1_1": {"body": "f1"},
}
