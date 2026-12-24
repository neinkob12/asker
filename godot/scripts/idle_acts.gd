class_name IdleActs
extends RefCounted
## Was Leute tun, wenn sie stehen: Verhalten als Daten. Eine Figur wählt aus ihrem eigenen, fest gesäten Zufallsgenerator
## (`Pedestrian.rng`) einen Zeitvertreib nach Rolle und Möglichkeiten (Wand in der Nähe, freie Bank), kein globales `randf()`.
##
## Posen für Hände sind Zielpunkte relativ zu einem Knochen, in (außen, oben, vorn): „außen“ zeigt zur Seite der jeweiligen
## Hand weg von der Körpermitte, „vorn“ in Blickrichtung. `LimbIK` bringt die Hand dorthin, der Ellbogen knickt zur Seite
## von `pole` (gleiche Achsen). `palm` (optional) = Punkt (außen, oben, vorn vom selben Knochen), zu dem die Handfläche zeigt.

## Zielpunkte der Hände. wobble = Zittern (Amplitude in m), freq = Hz.
const ARM_POSES := {
	"call": {"anchor": "DEF-head", "at": Vector3(0.12, 0.09, 0.0), "pole": Vector3(0.5, -0.4, 0.9), "palm": Vector3(0.0, 0.1, 0.0)},
	"smoke_drag": {"anchor": "DEF-head", "at": Vector3(0.03, -0.09, 0.19), "pole": Vector3(0.45, -1.0, -0.2), "palm": Vector3(0.0, 0.07, 0.15)},
	"smoke_hold": {"anchor": "DEF-hips", "at": Vector3(0.17, 0.36, 0.19), "pole": Vector3(0.5, -1.0, -0.3)},
	"smoke_support": {"anchor": "DEF-hips", "at": Vector3(-0.07, 0.30, 0.18), "pole": Vector3(0.2, -1.0, -0.2)},
	"fidget_main": {"anchor": "DEF-hips", "at": Vector3(0.05, 0.37, 0.21), "pole": Vector3(0.6, -1.0, -0.3), "wobble": Vector3(0.025, 0.02, 0.015), "freq": 1.3},
	"fidget_off": {"anchor": "DEF-hips", "at": Vector3(0.03, 0.34, 0.20), "pole": Vector3(0.6, -1.0, -0.3), "wobble": Vector3(0.02, 0.02, 0.012), "freq": 1.7},
	# Auftrag 56: die verschränkten Arme liegen vor dem neuen Körper, nicht darin
	"cross_main": {"anchor": "DEF-spine.002", "at": Vector3(-0.05, 0.0, 0.19), "pole": Vector3(1.0, -0.75, 0.35)},
	"cross_off": {"anchor": "DEF-spine.002", "at": Vector3(-0.05, -0.055, 0.225), "pole": Vector3(1.0, -0.75, 0.35)},
	"pocket": {"anchor": "DEF-hips", "at": Vector3(0.19, -0.02, 0.02), "pole": Vector3(1.0, -0.2, -1.0)},
	# Auftrag 55 (figures): Gruß, Hände in die Hüften, Kopf kratzen, Uhr, Becher, Schirm, Gesten beim Reden
	"wave": {"anchor": "DEF-head", "at": Vector3(0.27, 0.12, 0.13), "pole": Vector3(0.9, -0.2, -0.3), "wobble": Vector3(0.05, 0.012, 0.0), "freq": 3.2},
	"hips_main": {"anchor": "DEF-hips", "at": Vector3(0.20, 0.13, 0.04), "pole": Vector3(1.0, 0.1, -0.5)},
	"hips_off": {"anchor": "DEF-hips", "at": Vector3(0.20, 0.13, 0.04), "pole": Vector3(1.0, 0.1, -0.5)},
	"flinch": {"anchor": "DEF-head", "at": Vector3(0.10, -0.03, 0.17), "pole": Vector3(0.7, -1.0, 0.1)},     # Schreck (Auftrag 59)
	"scratch": {"anchor": "DEF-head", "at": Vector3(0.10, 0.07, -0.05), "pole": Vector3(0.6, -0.5, -0.7), "wobble": Vector3(0.0, 0.012, 0.012), "freq": 4.0},
	"watch": {"anchor": "DEF-spine.003", "at": Vector3(0.0, -0.10, 0.27), "pole": Vector3(0.3, -1.0, 0.2)},
	"coffee_hold": {"anchor": "DEF-spine.002", "at": Vector3(-0.06, -0.04, 0.22), "pole": Vector3(0.5, -1.0, 0.0)},
	"coffee_sip": {"anchor": "DEF-head", "at": Vector3(0.0, -0.09, 0.15), "pole": Vector3(0.45, -1.0, -0.2)},
	"umbrella": {"anchor": "DEF-head", "at": Vector3(0.22, -0.16, 0.14), "pole": Vector3(0.9, -0.6, -0.3)},
	"gesture_a": {"anchor": "DEF-spine.003", "at": Vector3(0.14, -0.10, 0.28), "pole": Vector3(0.6, -1.0, 0.1), "wobble": Vector3(0.05, 0.04, 0.05), "freq": 1.6},
	"gesture_b": {"anchor": "DEF-spine.003", "at": Vector3(0.10, -0.15, 0.26), "pole": Vector3(0.6, -1.0, 0.1), "wobble": Vector3(0.04, 0.05, 0.03), "freq": 1.2},
	# Auftrag 63: Fäuste oben (Deckung) und Ausholen neben der Schulter
	"guard_main": {"anchor": "DEF-head", "at": Vector3(0.10, -0.10, 0.21), "pole": Vector3(0.45, -1.0, 0.0), "wobble": Vector3(0.012, 0.02, 0.015), "freq": 1.5},
	"guard_off": {"anchor": "DEF-head", "at": Vector3(0.08, -0.13, 0.30), "pole": Vector3(0.45, -1.0, 0.0), "wobble": Vector3(0.012, 0.02, 0.015), "freq": 1.5},
	# Deckung mit geschlossenen Fäusten (Auftrag 67), passend zum Beginn und Ende der Schläge aus Aufnahmen (`PedBox`)
	"box_main": {"anchor": "DEF-head", "at": Vector3(0.12, -0.10, 0.20), "pole": Vector3(0.35, -1.0, 0.0), "wobble": Vector3(0.012, 0.02, 0.015), "freq": 1.5, "fist": true},
	"box_off": {"anchor": "DEF-head", "at": Vector3(0.12, -0.12, 0.31), "pole": Vector3(0.35, -1.0, 0.0), "wobble": Vector3(0.012, 0.02, 0.015), "freq": 1.5, "fist": true},
	"grab": {"anchor": "DEF-spine.003", "at": Vector3(0.10, -0.06, 0.50), "pole": Vector3(0.5, -1.0, -0.1)},     # Beamter greift nach dem Arm
	"flyer_stack": {"anchor": "DEF-spine.002", "at": Vector3(0.13, 0.0, 0.27), "pole": Vector3(0.6, -1.0, -0.2)},     # Stapel vor dem Bauch (loses)
	"flyer_offer": {"anchor": "DEF-spine.003", "at": Vector3(0.16, -0.12, 0.47), "pole": Vector3(0.5, -1.0, -0.1)},    # Flyer hinhalten
	"windup": {"anchor": "DEF-spine.003", "at": Vector3(0.30, 0.08, -0.12), "pole": Vector3(0.8, -0.3, -1.0)},
}

## Zeitvertreibe im Stehen.
##  w      Gewicht je Rolle (0 = nie), t = [kürzeste, längste] Dauer in s
##  needs  "wall" (Wand in Reichweite), "seat" (freie Bank in Reichweite)
##  arms   {main, off} Handposen (Namen aus ARM_POSES); main ist die Haupthand der Figur
##  props  was in der Hand ist ("cig", "phone_call")
##  sway   Gewichtsverlagerung von Fuß zu Fuß (0 bis 1), tap = Fußwippen, twist = Oberkörper mitdrehen (Bogenmaß)
##  glance = [kürzeste Pause, längste Pause, Blickweite] fürs Umsehen
const ACTS := {
	"idle": {"w": {"civil": 0.0, "customer": 1.0, "dealer": 3.0, "officer": 4.0}, "t": [3.0, 6.0]},
	"look": {"w": {"civil": 0.0, "customer": 3.0, "dealer": 3.0, "officer": 3.0}, "t": [3.0, 6.0], "glance": [0.7, 1.8, 1.5], "twist": 0.35},
	"nervous": {"w": {"civil": 0.0, "customer": 4.0, "dealer": 1.0, "officer": 0.0}, "t": [7.0, 14.0], "glance": [0.45, 1.3, 1.9], "twist": 0.55,
			"sway": 1.0, "tap": 0.6, "arms": {"main": "fidget_main", "off": "fidget_off"}},
	"lean": {"w": {"civil": 2.0, "customer": 3.0, "dealer": 3.0, "officer": 0.0}, "t": [12.0, 28.0], "needs": "wall", "sway": 0.25, "glance": [1.5, 4.0, 0.9]},
	"smoke": {"w": {"civil": 1.5, "customer": 2.5, "dealer": 3.0, "officer": 0.0}, "t": [16.0, 30.0], "props": ["cig"], "glance": [2.0, 5.0, 0.6],
			"arms": {"main": "smoke_hold", "off": "smoke_support"}, "sway": 0.15},
	"call": {"w": {"civil": 1.5, "customer": 2.0, "dealer": 1.5, "officer": 0.0}, "t": [9.0, 22.0], "props": ["phone_call"], "sway": 0.2, "glance": [2.0, 5.0, 0.5],
			"arms": {"main": "call", "off": "pocket"}},
	"phone": {"w": {"civil": 1.5, "customer": 3.0, "dealer": 1.0, "officer": 0.0}, "t": [4.0, 8.0], "phone_mode": true},
	"sit": {"w": {"civil": 4.0, "customer": 0.0, "dealer": 0.0, "officer": 0.0}, "t": [18.0, 60.0], "needs": "seat"},
	# Auftrag 55 (figures): mehr Zeitvertreib, alles Haltungen aus Daten. Polizisten bleiben bei "idle" und "look".
	"hips": {"w": {"civil": 1.0, "customer": 1.5, "dealer": 1.0, "officer": 0.0}, "t": [6.0, 14.0], "sway": 0.3, "glance": [1.2, 3.5, 1.1],
			"arms": {"main": "hips_main", "off": "hips_off"}},
	"scratch": {"w": {"civil": 0.6, "customer": 1.0, "dealer": 0.5, "officer": 0.0}, "t": [3.0, 5.0], "glance": [1.0, 2.5, 0.8], "arms": {"main": "scratch"}},
	"watch": {"w": {"civil": 1.0, "customer": 1.6, "dealer": 0.6, "officer": 0.0}, "t": [3.0, 6.0], "glance": [3.0, 5.0, 0.4], "arms": {"off": "watch"}},
	"coffee": {"w": {"civil": 3.0, "customer": 2.0, "dealer": 0.0, "officer": 0.0}, "t": [14.0, 30.0], "needs": "coffee", "props": ["coffee"], "sway": 0.15,
			"glance": [2.0, 5.0, 0.8], "arms": {"main": "coffee_hold", "off": "pocket"}},
	"talk": {"w": {"civil": 0.4, "customer": 1.5, "dealer": 1.2, "officer": 0.0}, "t": [6.0, 12.0], "glance": [1.5, 3.5, 0.9], "sway": 0.2, "twist": 0.2,
			"arms": {"main": "gesture_a", "off": "gesture_b"}},
}

## Beim Gehen: Anteil der Passanten, die dabei telefonieren (fest je Figur).
const WALK_CALL_SHARE := 0.12


## Wählt einen Zeitvertreib. `caps` = {wall: bool, seat: bool}; `last` wird nicht gleich wiederholt.
static func pick(role: String, rng: RandomNumberGenerator, caps: Dictionary, last := "") -> String:
	var names: Array = []
	var weights: Array = []
	var total := 0.0
	for n in ACTS:
		var a: Dictionary = ACTS[n]
		var need: String = a.get("needs", "")
		if need != "" and not caps.get(need, false):
			continue
		if n == last and n != "idle":
			continue
		var w: float = float((a["w"] as Dictionary).get(role, 0.0))
		if w <= 0.0:
			continue
		names.append(n)
		weights.append(w)
		total += w
	if total <= 0.0:
		return "idle"
	var r := rng.randf() * total
	for i in names.size():
		r -= float(weights[i])
		if r <= 0.0:
			return names[i]
	return names[names.size() - 1]


static func duration(act: String, rng: RandomNumberGenerator) -> float:
	var t: Array = ACTS[act]["t"]
	return rng.randf_range(float(t[0]), float(t[1]))


static func glance(act: String) -> Array:
	return ACTS.get(act, ACTS["idle"]).get("glance", [1.5, 5.0, 0.9])
