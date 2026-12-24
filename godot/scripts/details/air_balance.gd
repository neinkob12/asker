class_name AirBalance
extends RefCounted
## Was in der Luft schwebt (Auftrag 67, docs/details.md, „Luft“). Eine neue Quelle ist eine Zeile in `PUFFS` und eine Stelle, die sie ruft.

const PUFF_MAX := {1: 260, 2: 150, 3: 0}
const LEAF_MAX := {1: 160, 2: 90, 3: 0}
const COLD_HOURS := [20.5, 9.5]          # abends ab, morgens bis: dann sieht man Atem und Auspuff
const RANGE := 26.0                      # m: Atem
const RANGE_CAR := 45.0
const RANGE_STEAM := 60.0
const PEOPLE := 14                       # so viele Leute atmen zugleich sichtbar

## size: Radius am Anfang und Ende (m), life: s, a: Dichte, every: s zwischen zwei Stößen (von bis)
const PUFFS := {
	"breath": {"size": Vector2(0.04, 0.20), "life": 1.1, "a": 0.34, "every": Vector2(2.6, 4.2)},
	"exhaust": {"size": Vector2(0.06, 0.42), "life": 1.5, "a": 0.30, "every": Vector2(0.10, 0.18)},
	"gully": {"size": Vector2(0.20, 1.30), "life": 4.6, "a": 0.34, "every": Vector2(0.28, 0.5)},
	"zug": {"size": Vector2(0.03, 0.26), "life": 1.9, "a": 0.42, "every": Vector2(1.0, 1.0)},          # Zigarettenrauch am Fenster (System hausleben)
	"staub": {"size": Vector2(0.12, 0.75), "life": 2.4, "a": 0.26, "every": Vector2(1.0, 1.0)},       # ausgeschlagene Decke (System hausleben)
	"kitchen": {"size": Vector2(0.14, 0.95), "life": 3.0, "a": 0.20, "every": Vector2(0.25, 0.45)},
}
const GULLIES := 3                       # die nächsten dampfen, aber nicht jeder: fest aus dem Ort
const GULLY_SHARE := 0.3
const KITCHENS := 3
const KITCHEN_SHOPS := ["imbiss", "doener", "pizzeria", "restaurant", "nudel", "baeckerei", "kneipe"]
const KITCHEN_HOURS := [11.0, 23.0]
const LEAF_SPEED := 7.0                  # m/s: ab hier wirbelt ein Auto Laub auf
const LEAF_RATE := 0.55                  # Blätter je Meter
const LEAF_PAPER := 0.14                 # Anteil Papier
