class_name HandSmoke
extends RefCounted
## Joint oder Kippe rauchen aus den Augen des Spielers (Auftrag 66, docs/haende.md „Rauchen“): aus der Tasche, zum Mund, mit der linken Hand
## anzünden (Funken, Flamme, Schein), Züge mit heller Glut, Ausatmen, Asche abstreifen, wegschnippen. Der Joint wird mit jedem Zug kürzer.
##
## Gedacht wird vom Gegenstand aus: Die Bahn des Joints gibt an, wo sein Mundstück ist, die des Feuerzeugs, wo die Flamme ist. Die Hände
## folgen aus dem Griff (`HandsBalance.GRIPS`), der Arm wie immer über die IK. Hier ist nur das Bild; wer etwas bewirken will
## (Gesundheit), hört auf `dragged`. Abbrechen darf jeder jederzeit (`stop`): Waffe, Schlag, Deckung, Treffer, Klettern, Auto.

signal dragged(number: int, total: int)  # ein Zug ist fertig
signal ended(complete: bool)

const MOUTH := Vector3(0.0, -0.112, -0.105)      # Mundstück im Kamerabild (m): Lippen, knapp unter dem Bildrand
const HALF := 0.046                      # m: vom Mundstück zur Mitte des Joints
const LENGTH := 0.095                    # m: vom Mundstück bis zur Glut, neu
const BURN := 0.42                        # so viel davon ist am Ende verbrannt
const FLAME_UP := 0.047                  # m über der Mitte des Feuerzeugs: Fuß der Flamme
const POCKET := Vector3(0.26, -0.62, 0.02)
const POCKET_L := Vector3(-0.26, -0.62, 0.0)
const E_MOUTH := Vector3(-0.1, 0.02, -1.0)       # Richtung zur Glut, wenn er im Mund steckt
const D_MOUTH := Vector3(0.62, -0.78, -0.05)     # Richtung zum Handgelenk
const E_LOW := Vector3(-0.62, 0.34, -0.7)
const D_LOW := Vector3(0.42, -0.9, -0.05)
const LOW := Vector3(0.15, -0.21, -0.36)         # gesenkte Hand: unten rechts im Bild
const DIR := "res://assets/audio/smoke/"

## Zeiten (s) je Ablauf. `light` Feuerzeug da, `drags` [Anfang, Ende] der Züge, `ash` Asche abstreifen, `flick` wegschnippen, `end` Hände frei.
const PLANS := {
	"stand": {"mouth": 0.95, "light": 1.05, "drags": [[1.55, 2.2], [3.45, 4.1], [5.45, 6.05]], "ash": 4.95, "flick": 6.95, "end": 7.35},
	"down": {"mouth": 0.75, "light": 0.8, "drags": [[1.25, 2.0]], "ash": -1.0, "flick": 3.0, "end": 3.4},
}

var hands: Hands
var t := -1.0                            # läuft (s), −1 = nein
var glow := 0.0
var burn := 0.0                          # 0 neu, 1 ganz geraucht
var haze := false                        # Joint (Wirkung im Bild) oder Kippe
var flame := 0.0                         # Größe der Flamme 0..1
var lit := false
var plan: Dictionary = {}
var _right: Array = []                   # [[s, Mundstück, Richtung zur Glut, Richtung zum Handgelenk]]
var _left: Array = []                    # [[s, Fuß der Flamme, oben, vorn]]
var _done := 0
var _sent := {}
var _fx: SmokeFx
var _air := 0.0


func _init(h: Hands) -> void:
	hands = h


func active() -> bool:
	return t >= 0.0


func start(which: String, with_haze: bool) -> float:
	plan = PLANS[which]
	haze = with_haze
	t = 0.0
	_done = 0
	burn = 0.0
	glow = 0.0
	flame = 0.0
	lit = false
	_sent = {}
	_air = 0.0
	_build_tracks()
	_shape()
	if _fx == null or not is_instance_valid(_fx):
		_fx = SmokeFx.new()
		hands.add_child(_fx)
	hands.show_close(true)
	if hands.motion != null:
		hands.motion.bump()
	return float(plan["end"])


func _build_tracks() -> void:
	var m := float(plan["mouth"])
	var drags: Array = plan["drags"]
	_right = [[0.0, POCKET, E_LOW, D_LOW], [0.14, POCKET, E_LOW, D_LOW], [m * 0.62, LOW + Vector3(-0.02, 0.05, 0.02), E_LOW, D_LOW], [m, MOUTH, E_MOUTH, D_MOUTH]]
	for i in drags.size():
		var a := float(drags[i][0])
		var b := float(drags[i][1])
		if i > 0:
			_right.append([a - 0.06, MOUTH, E_MOUTH, D_MOUTH])
		_right.append([b, MOUTH, E_MOUTH, D_MOUTH])
		_right.append([b + 0.42, LOW, E_LOW, D_LOW])
		if i < drags.size() - 1:
			var ash := float(plan["ash"])
			if ash > b and ash < float(drags[i + 1][0]):             # zweimal kurz tippen
				_right.append([ash - 0.12, LOW + Vector3(0, 0.0, 0), E_LOW, D_LOW])
				_right.append([ash - 0.05, LOW + Vector3(0, 0.014, 0), E_LOW + Vector3(0, 0.12, 0), D_LOW])
				_right.append([ash, LOW + Vector3(0, -0.012, 0), E_LOW + Vector3(0, -0.22, 0), D_LOW])
				_right.append([ash + 0.12, LOW, E_LOW, D_LOW])
			else:
				_right.append([float(drags[i + 1][0]) - 0.42, LOW + Vector3(0, 0.004, 0), E_LOW, D_LOW])
	var f := float(plan["flick"])
	_right.append([f - 0.22, LOW + Vector3(0.01, 0.02, 0.05), E_LOW, D_LOW])
	_right.append([f, LOW + Vector3(-0.05, 0.05, -0.12), E_LOW, D_LOW])
	_right.append([float(plan["end"]), LOW + Vector3(0.06, -0.2, 0.04), E_LOW, D_LOW])
	# Feuerzeug: Flamme an die Spitze, dort bleiben bis zum ersten Zug, zurück in die Tasche
	var l := float(plan["light"])
	var view := HandStyle.f("view")
	var tip := MOUTH + E_MOUTH.normalized() * LENGTH * Vector3(view, view, 1.0) + Vector3(0, -0.012, 0)
	var away := float(drags[0][0]) + 0.38
	var up := Vector3(0.12, 0.98, 0.14)
	var front := Vector3(0.3, -0.1, -0.95)
	_left = [[0.0, POCKET_L, up, front], [maxf(l - 0.72, 0.05), POCKET_L, up, front], [l, tip + Vector3(-0.004, -0.02, 0), up, front], [l + 0.34, tip, up, front], [away, tip, up, front],
		[away + 0.45, POCKET_L, up, front]]


## Ort und Richtungen einer Bahn zur Zeit `at`, glatt durch alle Schlüssel.
static func sample(keys: Array, at: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and at > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var span := maxf(float(b[0]) - float(a[0]), 0.001)
	var u := clampf((at - float(a[0])) / span, 0.0, 1.0)
	var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0) if span > 0.2 else smoothstep(0.0, 1.0, u)
	return [(a[1] as Vector3).lerp(b[1], e), (a[2] as Vector3).lerp(b[2], e).normalized(), (a[3] as Vector3).lerp(b[3], e).normalized()]


func has_lighter() -> bool:
	return t >= float(plan["light"]) - 0.72 and t < float(plan["drags"][0][0]) + 0.83


## Haltung einer Hand; leer = diese Hand hat gerade nichts damit zu tun.
func pose(i: int) -> Dictionary:
	if i == 0:
		if not has_lighter():
			return {}
		var o := sample(_left, t)
		var lb := Hands._melee_basis(o[1], o[2])
		var lp := _pose_of("lighter", 0, lb, Vector3(0, FLAME_UP, 0), o[0])
		lp["e"] = (lp["p"] as Vector3) + Vector3(-0.1, -0.24, 0.14)       # Ellbogen bleibt unten, sonst zieht der Ärmel durchs Bild
		lp["el"] = 1.0
		return lp
	var s := sample(_right, t)
	var b := Hands._melee_basis(s[2], s[1])
	var out := _pose_of("joint", 1, b, Vector3(0, 0, HALF), s[0])
	var f := float(plan["flick"])
	if t > f - 0.2:                          # Wegschnippen: Zeigefinger spannt sich und schnellt vor
		var j: PackedFloat32Array = (out["j"] as PackedFloat32Array).duplicate()
		var bend := smoothstep(f - 0.2, f - 0.06, t) * (1.0 - smoothstep(f - 0.05, f + 0.02, t))
		j[0] += 26.0 * bend - 8.0 * smoothstep(f - 0.05, f + 0.02, t) 
		j[1] += 38.0 * bend
		out["j"] = j
	return out


## Haltung, bei der der Punkt `point` des Gegenstands (Drehung `b`) genau bei `at` im Kamerabild liegt. Das Handbild ist gestreckt (`from_cam`), deshalb zählt der
## Versatz im Raum der Hände.
func _pose_of(key: String, side: int, b: Basis, point: Vector3, at: Vector3) -> Dictionary:
	var grip := hands._hand_in_item(key, 1.0)
	var h := Transform3D(b, Vector3.ZERO) * grip
	h.origin = Hands.from_cam(at) - h.basis * (grip.affine_inverse() * point)
	return {"p": h.origin, "r": Hands._euler_deg(h.basis), "f": PackedFloat32Array([0.5, 0.5, 0.5, 0.5, 0.5]), "s": 0.0, "j": hands._grip_of(key, side), "ik": 1.0, "g": key}


func _once(key: String, at: float) -> bool:
	if at < 0.0 or t < at or _sent.has(key):
		return false
	_sent[key] = true
	return true


func step(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	var drags: Array = plan["drags"]
	var l := float(plan["light"])
	hands.prop_joint.visible = t > 0.16 and t < float(plan["flick"])
	hands.prop_lighter.visible = has_lighter() and hands.motion != null
	if _once("strike1", l + 0.06):           # der erste Versuch gibt nur Funken
		_sound("lighter", -8.0)
		_fx.spark(_wheel())
	if _once("strike2", l + 0.3):
		_fx.spark(_wheel())
	var out_at := float(drags[0][0]) + 0.38
	flame = smoothstep(l + 0.31, l + 0.4, t) * (1.0 - smoothstep(out_at - 0.05, out_at, t)) if hands.motion != null else 0.0
	_fx.set_flame(_flame_foot(), flame, glow)
	var want := 0.0
	for i in drags.size():
		var a := float(drags[i][0])
		var b := float(drags[i][1])
		if _once("in%d" % i, a):
			lit = true
			_sound("drag", -9.0)
		if t >= a and t < b:
			want = 1.0
			burn = (i + (t - a) / (b - a)) / drags.size()
		if _once("done%d" % i, b):
			burn = (i + 1.0) / drags.size()
			_done = i + 1
			dragged.emit(_done, drags.size())
			if haze and SmokeHaze.current != null:
				SmokeHaze.current.add(1.0 / drags.size())
			if t < 0.0:
				return                       # wer zuhört, hat abgebrochen
		if _once("out%d" % i, b + 0.32):
			_sound("exhale", -10.0)
		if t >= b + 0.32 and t < b + 1.05:
			_breathe_out(delta, 1.0 - (t - b - 0.32) / 0.73)
	glow = lerpf(glow, want if want > 0.0 else (0.22 if lit else 0.0), 1.0 - exp(-delta * (9.0 if want > 0.0 else 4.0)))
	_shape()
	if lit and flame < 0.01 and hands.prop_joint.visible:
		_air += delta
		if _air > 0.09:                      # dünner Faden von der Glut
			_air = 0.0
			_puff(ember(), Vector3(randf_range(-0.02, 0.02), randf_range(0.16, 0.24), randf_range(-0.02, 0.02)), 0.006, 0.05, 1.1, 0.1)
	if _once("ash", float(plan["ash"])):
		_fx.ash(ember(), 5)
	if _once("flick", float(plan["flick"])):
		_sound("flick", -12.0)
		_drop(true)
	if t >= float(plan["end"]):
		t = -1.0
		_quiet()
		ended.emit(true)


## Sofort Schluss: Die Hände sind frei, ein brennender Joint fällt zu Boden.
func stop() -> void:
	if t < 0.0:
		return
	if hands.prop_joint.visible and lit:
		_drop(false)
	t = -1.0
	_quiet()
	ended.emit(false)


func _quiet() -> void:
	glow = 0.0
	flame = 0.0
	hands.prop_joint.visible = false
	hands.prop_lighter.visible = false
	if _fx != null and is_instance_valid(_fx):
		_fx.set_flame(Vector3.ZERO, 0.0, 0.0)
		_fx.hush()
	burn = 0.0
	_shape()
	hands.show_close(false)
	if hands.motion != null:
		hands.motion.bump()


## Der Joint schrumpft zum Mundstück hin.
func _shape() -> void:
	if hands.joint_body != null:
		hands.joint_body.scale.z = 1.0 - BURN * burn


## Glut und Mundstück in der Welt.
func ember() -> Vector3:
	return hands.prop_joint.global_transform * Vector3(0, 0, HALF - LENGTH * (1.0 - BURN * burn))


func mouthpiece() -> Vector3:
	return hands.prop_joint.global_transform * Vector3(0, 0, HALF)


func _flame_foot() -> Vector3:
	return hands.prop_lighter.global_transform * Vector3(0, FLAME_UP, 0)


func _wheel() -> Vector3:
	return hands.prop_lighter.global_transform * Vector3(0, FLAME_UP - 0.008, 0)


func _drop(flicked: bool) -> void:
	var xf := hands.prop_joint.global_transform
	var cam := hands.global_basis.orthonormalized()
	var v := cam * Vector3(-0.5, 1.3, -3.4) if flicked else Vector3(0, -0.2, 0)
	if hands._player_body != null and is_instance_valid(hands._player_body) and hands._player_body.get("velocity") is Vector3:
		v += hands._player_body.get("velocity") as Vector3
	_fx.stub(xf, v, 1.0 - BURN * burn)
	hands.prop_joint.visible = false


func _breathe_out(delta: float, power: float) -> void:
	_fx.breath += delta
	while _fx.breath > 0.035:
		_fx.breath -= 0.035
		var cam := hands.global_basis.orthonormalized()
		var dir := cam * Vector3(randf_range(-0.12, 0.12), randf_range(-0.16, 0.04), -1.0)
		_puff(hands.global_position + cam * Vector3(0, -0.09, -0.16), dir * (0.5 + 1.0 * power), 0.03, randf_range(0.24, 0.42), randf_range(1.1, 1.8), 0.13 * (0.4 + 0.6 * power))


func _puff(at: Vector3, vel: Vector3, size: float, grow: float, life: float, alpha: float) -> void:
	if GunFx.current != null and hands.is_inside_tree():
		GunFx.current.puff(at, vel, size, grow, life, Color(0.74, 0.75, 0.77, alpha))


func _sound(key: String, db: float) -> void:
	_fx.sound(DIR + key + ".wav", db)
