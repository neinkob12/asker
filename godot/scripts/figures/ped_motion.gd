class_name PedMotion
extends RefCounted
## Wie sich eine Figur bewegt (Auftrag 56, Strang figuren): wählt die Clips zur Person (jung, alt), rechnet aus dem echten Tempo
## Mischung und Takt der Schritte und spielt die Flucht (geduckt, rudernd, Blick zurück, Stolpern, verschnaufen).
## Die Clips liegen in `assets/characters/people/gaits.res` (gebaut von tools/build_gaits.gd): Jede Gangart ist ein Doppelschritt in
## einer Sekunde, die Schrittlänge steht dabei. Takt = Tempo / (Schrittlänge × Körpergröße), darum rutschen die Füße nicht.
## Zufall nur aus dem eigenen Generator (Seed der Figur): kein anderer Wurf verschiebt sich.

const LIB := preload("res://assets/characters/people/gaits.res")
const KINDS := ["Walk", "Jog", "Run"]

var old := false
var pace := 1.0                          # Tempo auf der Flucht, Faktor auf Pedestrian.FLEE_SPEED
var clips := {}
var strides := [1.3, 2.0, 2.9]
var body_scale := 1.0
var mocap_speed := 0.0                   # > 0: aufgenommene Bewegungen, Faktor des Stils auf das Gehtempo (`MocapStyle`)
var panic_stride := 2.5
var slow_gain := 1.0                     # Stile mit kurzen Schritten (alte Leute) sind schon bei kleinem Tempo ganz im Gehen
var cadence := 0.0                       # Doppelschritte je Sekunde (für Prüfungen)
var ready := 0.0                         # 0 entspannter Stand .. 1 Kampfstellung (Clip „Idle“ der Bibliothek)
var panic := 0.0                         # 0 normales Rennen .. 1 Fluchthaltung
var panic_want := 0.0
var panic_left := 0.0
var panic_kind := ""                     # "Run_Cover", "Run_Flail" oder ""
var look_back := 0.0                     # > 0: schaut gerade über die Schulter
var look_back_cd := 1.5
var stumble_left := 0.0
var stumble_cd := 1.0
var stumbles := 0
var spent := 0.0                         # 0 bis 1: außer Atem nach der Flucht
var rng := RandomNumberGenerator.new()
var _nodes := {}


func setup(look: Dictionary) -> void:
	rng.seed = int(look.get("seed", 1)) * 7368787 + 11
	old = bool(look.get("old", false))
	body_scale = float(look.get("scale", 1.0))
	var heavy := String(look.get("build", "")).ends_with("heavy")
	pace = rng.randf_range(FiguresBalance.FLEE_PACE_MIN, FiguresBalance.FLEE_PACE_MAX)
	if old:
		pace *= FiguresBalance.FLEE_PACE_OLD
	elif heavy:
		pace *= FiguresBalance.FLEE_PACE_HEAVY
	# Standbein links, rechts oder fast gleich verteilt: ein Wurf, fest aus dem Seed
	var side := 0.0 if old else rng.randf()
	var stand := "Stand" if side < 0.4 else ("Stand_R" if side < 0.8 else "Stand_Even")
	if heavy:
		stand = "Stand_Heavy"
	if not LIB.has_animation(stand):
		stand = "Stand"
	clips = {
		"stand": "Stand_Old" if old else stand,
		"walk": "Walk_Old" if old else "Walk",
		"jog": "Run_Old" if old else "Jog",
		"run": "Run_Old" if old else "Run",
	}
	var st: Dictionary = LIB.get_meta("stride")
	strides = [float(st[clips["walk"]]), float(st[clips["jog"]]), float(st[clips["run"]])]
	if MocapStyle.enabled():                 # Auftrag 59: aufgenommene Bewegungen statt der gebauten (`--anim=alt` schaltet zurück)
		var m := MocapStyle.of(look)
		clips = m["clips"]
		strides = m["strides"]
		mocap_speed = m["speed"]
		slow_gain = maxf(1.0, FiguresBalance.FULL_WALK_SPEED / (float(strides[0]) * 0.75))


func bind(nodes: Dictionary) -> void:
	_nodes = nodes


## Zielwert im Mischraum (0 steht, 1 geht, 2 joggt, 3 rennt). Wer langsamer geht, macht auch kürzere Schritte (Mischung mit dem Stand).
static func gait_for(speed: float) -> float:
	return pow(clampf(speed / FiguresBalance.FULL_WALK_SPEED, 0.0, 1.0), 0.6) \
			+ smoothstep(FiguresBalance.JOG_FROM, FiguresBalance.JOG_FULL, speed) + smoothstep(FiguresBalance.RUN_FROM, FiguresBalance.RUN_FULL, speed)


## Schrittlänge bei dieser Mischung (Doppelschritt, m)
func stride_at(gait: float) -> float:
	var s := 0.0
	if gait <= 1.0:
		s = float(strides[0]) * gait
	elif gait <= 2.0:
		s = lerpf(strides[0], strides[1], gait - 1.0)
	else:
		s = lerpf(strides[1], strides[2], gait - 2.0)
	return s * body_scale


## Setzt Mischung und Takt im Baum. Gibt die neue Mischung zurück.
func drive(tree: AnimationTree, gait: float, speed: float, fighting: bool, delta: float) -> float:
	gait = move_toward(gait, gait_for(maxf(speed, minf(speed * slow_gain, FiguresBalance.FULL_WALK_SPEED))), FiguresBalance.GAIT_RATE * delta)
	tree.set(PedAnim.P_GAIT, gait)
	var stride := stride_at(gait)
	if mocap_speed > 0.0 and panic > 0.0:     # die Fluchthaltung hat eine andere Schrittlänge als das aufgenommene Rennen
		stride = lerpf(stride, panic_stride * body_scale, panic * clampf(gait - 2.0, 0.0, 1.0))
	cadence = clampf(speed / maxf(stride, 0.12), FiguresBalance.CADENCE_MIN, FiguresBalance.CADENCE_MAX)
	tree.set(PedAnim.P_SPEED, lerpf(1.0, cadence, clampf(gait * 4.0, 0.0, 1.0)))
	var want_ready := 1.0 if fighting else 0.0
	if ready != want_ready:
		ready = move_toward(ready, want_ready, delta * 4.0)
		tree.set(PedAnim.P_READY, ready)
	if panic_left > 0.0:
		panic_left -= delta
	else:
		panic_want = 0.0
	if panic != panic_want:
		panic = move_toward(panic, panic_want, delta * FiguresBalance.PANIC_RATE)
		tree.set(PedAnim.P_PANIC, panic)
	return gait


## Die Flucht beginnt. `shots`: Es wird geschossen (dann ducken sich mehr und halten die Hände über den Kopf).
func begin_flee(shots: bool) -> void:
	look_back_cd = rng.randf_range(0.8, 2.5)
	stumble_cd = rng.randf_range(0.8, 2.0)
	spent = 0.0
	if old:
		return
	var r := rng.randf()
	var kind := ""
	if r < (FiguresBalance.COVER_SHARE if shots else FiguresBalance.COVER_SHARE_CALM):
		kind = "Run_Cover"
	elif r > 1.0 - (FiguresBalance.FLAIL_SHARE if shots else FiguresBalance.FLAIL_SHARE_CALM):
		kind = "Run_Flail"
	if kind == "":
		return
	if panic < 0.05 and _nodes.has("panic"):
		panic_kind = kind
		(_nodes["panic"] as AnimationNodeAnimation).animation = StringName("gait/" + kind)
		if mocap_speed > 0.0:
			var flail := kind == "Run_Flail"
			panic_stride = float(((MocapStyle.library() if flail else LIB).get_meta("stride") as Dictionary)["Run_Panic" if flail else kind])
			if flail:
				(_nodes["panic"] as AnimationNodeAnimation).animation = &"mocap/Run_Panic"
	panic_want = 1.0
	panic_left = rng.randf_range(FiguresBalance.PANIC_MIN, FiguresBalance.PANIC_MAX)


## Brennende Kleidung (Auftrag 66): die Arme schlagen, bis die Person fällt.
func wild() -> void:
	if not _nodes.has("panic"):
		return
	panic_kind = "Run_Flail"
	var new_style := mocap_speed > 0.0
	(_nodes["panic"] as AnimationNodeAnimation).animation = &"mocap/Run_Panic" if new_style else &"gait/Run_Flail"
	if new_style:
		panic_stride = float((MocapStyle.library().get_meta("stride") as Dictionary)["Run_Panic"])
	panic_want = 1.0
	panic_left = 30.0


## Jeder Schritt auf der Flucht: Blick zurück, Stolpern. Gibt den Faktor auf das Tempo zurück; `trip` in `out` heißt: hinfallen.
func flee_step(speed: float, delta: float, may_trip: bool, out: Dictionary) -> float:
	spent = minf(spent + delta / FiguresBalance.SPENT_AFTER, 1.0)
	look_back_cd -= delta
	if look_back > 0.0:
		look_back -= delta
	elif look_back_cd <= 0.0 and panic_kind_active() != "Run_Cover":
		look_back = rng.randf_range(0.5, 0.9)
		look_back_cd = look_back + rng.randf_range(1.6, 4.0)
	if stumble_left > 0.0:
		stumble_left -= delta
		return FiguresBalance.STUMBLE_SPEED
	stumble_cd -= delta
	if stumble_cd <= 0.0 and speed > 3.0:
		stumble_cd = 1.0
		if rng.randf() < FiguresBalance.STUMBLE_CHANCE:
			stumbles += 1
			if may_trip and rng.randf() < FiguresBalance.TRIP_SHARE:
				out["trip"] = true
			else:
				stumble_left = 0.9
				out["stumble"] = true
	return 1.0


func panic_kind_active() -> String:
	return panic_kind if panic > 0.3 else ""


## Verschnaufen (wenn die Flucht vorbei ist)
func rest_step(delta: float) -> void:
	spent = move_toward(spent, 0.0, delta / FiguresBalance.SPENT_REST)
	look_back = 0.0
