class_name MocapStyle
extends RefCounted
## Aufgenommene Bewegungen für Passanten (Auftrag 59, Probe): wählt je Person Gehen, Joggen, Rennen und Stand aus
## `assets/characters/people/mocap.res` (gebaut von tools/build_mocap.py, Übersicht in docs/animation.md).
## Schalter: `-- --anim=neu`. Ohne ihn bleibt alles wie bisher (gaits.res), und mocap.res wird gar nicht erst geladen.
## Gewürfelt wird fest aus dem Seed der Figur mit eigenem Generator: Kein anderer Wurf verschiebt sich.

const PATH := "res://assets/characters/people/mocap.res"
const CADENCE := 0.95                    # Doppelschritte je Sekunde, bei denen Gehen natürlich wirkt: bestimmt das Tempo des Stils
const WALK := 1.3                        # m/s, wie Pedestrian.WALK_SPEED
const OLD_FACTOR := 0.85                 # so viel nimmt Pedestrian alten Leuten schon vom Tempo weg

## Stil: [Gewicht jung, mittel, alt, Stand dazu]
const WALKS := {
	"Walk_Neutral": [3.0, 3.5, 1.6, "Stand_Neutral"],
	"Walk_ArmsBySide": [1.0, 1.5, 0.6, "Stand_Neutral"],
	"Walk_HandsInPockets": [2.2, 1.6, 0.4, "Stand_HandsInPockets"],
	"Walk_Rushed": [1.2, 1.4, 0.0, "Stand_Neutral"],
	"Walk_Proud": [1.0, 1.0, 0.0, "Stand_Akimbo"],
	"Walk_Strutting": [0.7, 0.3, 0.0, "Stand_Neutral"],
	"Walk_SwingShoulders": [0.9, 0.4, 0.0, "Stand_Neutral"],
	"Walk_LeanBack": [0.4, 0.2, 0.0, "Stand_Neutral"],
	"Walk_ArmsFolded": [0.4, 0.8, 0.2, "Stand_ArmsFolded"],
	"Walk_ArmsBehindBack": [0.0, 0.5, 2.0, "Stand_ArmsBehindBack"],
	"Walk_LookUp": [0.2, 0.3, 0.2, "Stand_Neutral"],
	"Walk_CrowdAvoidance": [0.4, 0.5, 0.3, "Stand_Neutral"],
	"Walk_Depressed": [0.4, 0.5, 0.6, "Stand_Depressed"],
	"Walk_Angry": [0.3, 0.3, 0.0, "Stand_Angry"],
	"Walk_Elated": [0.25, 0.1, 0.0, "Stand_Neutral"],
	"Walk_LimpLeft": [0.0, 0.1, 0.5, "Stand_Neutral"],
	"Walk_LimpRight": [0.0, 0.1, 0.5, "Stand_Neutral"],
	"Walk_Old": [0.0, 0.0, 1.2, "Stand_Old"],
	"Walk_Drunk": [0.1, 0.12, 0.1, "Stand_Drunk"],
}
const HEAVY := "Walk_Heavyset"           # kräftige Leute: jeder zweite geht so
const HANDS_FREE := ["Walk_HandsInPockets", "Walk_ArmsFolded", "Walk_ArmsBehindBack"]    # geht nicht mit Tüte oder Becher
const JOGS := ["Jog_Rushed", "Jog_Neutral", "Jog_Proud"]
const RUNS := ["Run_Rushed", "Run_Angry", "Run_Angry2", "Run_SwingShoulders"]

static var _on := -1
static var _lib: AnimationLibrary


static func enabled() -> bool:
	if _on < 0:
		_on = 0
		for a in OS.get_cmdline_user_args():
			if String(a) == "--anim=neu" and ResourceLoader.exists(PATH):
				_on = 1
	return _on == 1


## Für Prüfungen und Filme: Schalter im laufenden Programm setzen (gilt für Figuren, die danach entstehen)
static func force(on: bool) -> void:
	_on = 1 if on else 0


static func library() -> AnimationLibrary:
	if _lib == null:
		_lib = load(PATH)
	return _lib


## Clips und Schrittlängen einer Person: {"clips", "strides", "speed" (Faktor auf das Gehtempo)}
static func of(look: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("seed", 1)) * 6700417 + 59
	var old := bool(look.get("old", false))
	var age := 2 if old else clampi(int(look.get("age", 1)), 0, 1)
	var heavy := String(look.get("build", "")).ends_with("heavy")
	var walk := String(look.get("walk_style", ""))
	if walk == "":
		var busy := String(look.get("carry", "")) != ""
		var sum := 0.0
		var pick := []
		for k in WALKS:
			var w := float(WALKS[k][age])
			if busy and k in HANDS_FREE:
				w = 0.0
			if String(look.get("outfit", "civil")) != "civil" and not k in ["Walk_Neutral", "Walk_ArmsBySide", "Walk_Proud"]:
				w = 0.0                         # im Dienst geht niemand betrunken oder mit Händen in den Taschen
			sum += w
			pick.append([k, sum])
		var r := rng.randf() * sum
		for e in pick:
			if r < float(e[1]):
				walk = e[0]
				break
		if heavy and not old and rng.randf() < 0.5:
			walk = HEAVY
	var stand := String(WALKS[walk][3]) if WALKS.has(walk) else "Stand_Neutral"
	var jog: String = "Jog_Heavyset" if heavy else JOGS[rng.randi() % JOGS.size()]
	var run: String = RUNS[rng.randi() % RUNS.size()]
	var st: Dictionary = library().get_meta("stride")
	var out := {"clips": {"stand": "mocap/" + stand, "walk": "mocap/" + walk, "jog": "mocap/" + jog, "run": "mocap/" + run},
			"strides": [float(st[walk]), float(st[jog]), float(st[run])]}
	if old:                                      # schnelles Laufen alter Leute gibt es in den Aufnahmen nicht: das bisherige bleibt
		var g: float = float((PedMotion.LIB.get_meta("stride") as Dictionary)["Run_Old"])
		out["clips"]["jog"] = "gait/Run_Old"
		out["clips"]["run"] = "gait/Run_Old"
		out["strides"] = [float(st[walk]), g, g]
	out["speed"] = clampf(float(st[walk]) * CADENCE / WALK / (OLD_FACTOR if old else 1.0), 0.45, 1.25)
	return out


## Die persönliche Haltung (`PersonStyle`) liegt über der Animation. Aufgenommene Gänge bringen Schultern, Becken und Rücken schon mit:
## Das Wiegen fällt weg, Rücken und Kopf wirken nur noch schwach.
static func soften(style: Dictionary, speed: float) -> Dictionary:
	var s := style.duplicate()
	s["shoulder_roll"] = 0.0
	s["hip_sway"] = 0.0
	for k in ["slouch", "head_pitch", "hunch"]:
		s[k] = float(s[k]) * 0.25
	s["speed"] = speed
	return s
