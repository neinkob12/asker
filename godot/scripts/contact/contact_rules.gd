class_name ContactRules
extends RefCounted
## Wer trifft wen, und was passiert dann (Auftrag 66, docs/kontakt.md)? Die eine Stelle für alle Systeme: je Paar eine Regel mit den
## Tempi (m/s, relativ), ab denen etwas geschieht. Was hier fehlt, bekommt die Regel seiner Art „light“; `check_contacts` wird dann rot.
## Ohne Autoloads.

## Arten, in der Reihenfolge ihres Gewichts
const KINDS := ["light", "person", "player", "bike", "rider", "heavy", "mast", "car", "bus", "tram", "fixed"]

const I := preload("res://scripts/impact/impact_balance.gd")
const O := preload("res://scripts/obstacles/obstacles_balance.gd")

## Regel eines Paars „wer fährt | wen er trifft“: [ab Tempo, Folge] aufsteigend. Folgen:
##   none     nichts                     push   wird weggeschoben        nudge/stumble/fall/hard   Person taumelt, stolpert, stürzt, fliegt
##   tip      Zweirad fällt um           break  Zweirad geht kaputt (`BikeDamage`)       throw   der Fahrer stürzt vom Rad
##   dent     Delle, beide halten an     stop   der Fahrende steht       bend/kink/tear   Mast (Tempi je Art in `ObstaclesBalance.BREAK`)
const VEHICLE := {
	"light": [[0.1, "push"]],
	"heavy": [[0.1, "push"]],
	"person": [[0.3, "nudge"], [I.NUDGE_MAX, "stumble"], [I.STUMBLE_MAX, "fall"], [I.HARD_MAX, "hard"]],
	"player": [[0.3, "nudge"], [I.NUDGE_MAX, "stumble"], [I.STUMBLE_MAX, "fall"], [I.HARD_MAX, "hard"]],
	"bike": [[0.1, "tip"], [BikeDamage.SCRATCH, "scratch"], [O.WRECK_SPEED, "break"]],
	"rider": [[0.8, "throw"]],
	"mast": [[0.8, "bend"], [1.8, "kink"], [11.0, "tear"]],
	"car": [[0.5, "push"], [4.5, "dent"]],
	"bus": [[0.5, "push"], [4.5, "dent"]],
	"tram": [[0.5, "stop"]],
	"fixed": [[0.5, "stop"]],
}
## Abweichungen je Paar; sonst gilt für car, bus und tram die Zeile oben
const PAIRS := {
	"tram|car": [[0.5, "push"]],
	"tram|bus": [[0.5, "dent"]],
	"tram|tram": [[0.5, "stop"]],
	"rider|person": [[1.0, "nudge"], [3.0, "fall"]],
	"rider|player": [[1.0, "nudge"], [3.0, "fall"]],
	"rider|bike": [[1.0, "tip"]],
	"rider|rider": [[2.0, "throw"]],
	"rider|light": [[0.5, "push"]],
	"rider|heavy": [[2.0, "stop"]],
	"rider|mast": [[2.0, "stop"]],
	"rider|car": [[1.0, "stop"]],
	"rider|bus": [[1.0, "stop"]],
	"rider|tram": [[1.0, "stop"]],
	"rider|fixed": [[1.0, "stop"]],
	"person|light": [[0.5, "push"]],
	"player|light": [[0.5, "push"]],
}
const DEFAULT := [[0.5, "push"]]

## Bekannte Arten nach Gruppe des Knotens. Neue Dinge melden sich mit einer dieser Gruppen oder der Marke `contact_kind`.
const GROUPS := {"player": "player", "pedestrians": "person", "bodies": "person", "vehicles": "car", "trams": "tram", "fallen_bikes": "bike", "physprops": "light", "parked_cars": "car"}
## Möbel der Straße, die weder Mast noch loses Ding sind (`placement.json`): fest im Boden, oder flach (man fährt darüber)
const FIXED_PROPS := ["bikestand", "bollard", "hydrant", "glasscont", "bench", "bench_grid", "bench_grid_red", "cabinet", "planterbox", "column", "ticket"]
const SOFT_PROPS := ["manhole"]
const HEAVY_FROM := 40.0                 # kg: ab hier zählt ein loses Ding als schwer


static func outcome(who: String, whom: String, speed: float) -> String:
	var out := "none"
	for step: Array in rule(who, whom):
		if speed >= float(step[0]):
			out = step[1]
	return out


## Ab welchem Tempo die Folge `what` eintritt (INF, wenn das Paar sie nicht kennt). So lesen die Systeme ihre Grenzen.
static func from(who: String, whom: String, what: String) -> float:
	for step: Array in rule(who, whom):
		if step[1] == what:
			return step[0]
	return INF


static func rule(who: String, whom: String) -> Array:
	var key := who + "|" + whom
	if PAIRS.has(key):
		return PAIRS[key]
	if who in ["car", "bus", "tram"] and VEHICLE.has(whom):
		return VEHICLE[whom]
	return DEFAULT


## Hat das Paar eine eigene Regel? Wer nicht selbst fährt (Mast, Haus, lose Dinge), braucht keine als Treffender.
static func known(who: String, whom: String) -> bool:
	return PAIRS.has(who + "|" + whom) or who in ["car", "bus", "tram"] and VEHICLE.has(whom)


static func kind_of(n: Object) -> String:
	if n == null or not n is Node:
		return "fixed"
	var node := n as Node
	if node.has_meta("contact_kind"):
		return node.get_meta("contact_kind")
	if node is TwoWheeler:
		return "rider" if (node as TwoWheeler).mounted else "bike"
	var veh: Variant = node.get("veh")
	if node.is_in_group("traffic_vehicles") and veh != null:
		return "bus" if veh.kind == "bus" else ("rider" if veh.kind in ["bike", "scooter", "motorbike"] else "car")
	for g: String in GROUPS:
		if node.is_in_group(g):
			if g == "physprops":
				if node.get("kind") == "pole":
					return "mast"
				return "heavy" if node is RigidBody3D and (node as RigidBody3D).mass >= HEAVY_FROM else "light"
			return GROUPS[g]
	return "fixed" if node is StaticBody3D or node is AnimatableBody3D else "light"
