class_name AlltagPose
extends SkeletonModifier3D
## Letzte Schicht über der Haltung (nach Gesten und Blick, vor den Füßen): Hände halten Dinge, kleine Handlungen setzen Arme, Rücken und
## Kopf, und alles Gehaltene sitzt danach genau an der fertigen Hand (nie ein Bild hinterher). Zahlen je Haltung in `CarryData.POSES`.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const PALM := 0.035                      # m von der Handmitte zum Griff in der Handfläche
const REACH := 0.075                     # m vom Handgelenk zum Griff

var ped: Pedestrian
var time := 0.0
var items: Array = []                    # {node, hold, side ("L", "R", "both", ""), pose, …} von `carry.gd`
var act_arms := {"L": "", "R": ""}       # Haltung einer Handlung (gewinnt gegen das Halten)
var bend := 0.0                          # Wünsche der Handlung: Rücken vor (rad), Kopf nicken und drehen (rad), in die Knie (m)
var nod := 0.0
var turn := 0.0
var squat := 0.0
var rate := 5.0                          # 1/s: so schnell laufen die Wünsche nach
var paused := false                      # eine andere Haltung führt die Arme (Knien): nur noch die Dinge setzen

var grips := {}                          # "L", "R" -> Griffpunkt der fertigen Hand (Skelettraum), solange `keep_grip` gilt: für die Leine
var keep_grip := false

var _bend := 0.0
var _nod := 0.0
var _turn := 0.0
var _squat := 0.0
var _last := 0.0
var _arm := {"L": {"pose": "", "w": 0.0, "cur": Vector3.ZERO}, "R": {"pose": "", "w": 0.0, "cur": Vector3.ZERO}}
var _id := {}
var _at := Vector3.ZERO
var _vel := Vector3.ZERO


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _id.has(n):
		_id[n] = sk.find_bone(n)
	return _id[n]


func idle() -> bool:
	return items.is_empty() and act_arms["L"] == "" and act_arms["R"] == "" and bend == 0.0 and nod == 0.0 and turn == 0.0 and squat == 0.0 \
			and absf(_bend) + absf(_nod) + absf(_turn) + absf(_squat) < 0.004 and float(_arm["L"]["w"]) + float(_arm["R"]["w"]) < 0.01


## Seite der Haupthand ("main") oder der freien ("off")
func side_of(which: String) -> String:
	return "R" if (which == "main") == ped.main_right else "L"


func set_arm(which: String, pose: String) -> void:
	act_arms[side_of(which)] = pose


func rest() -> void:
	act_arms = {"L": "", "R": ""}
	bend = 0.0
	nod = 0.0
	turn = 0.0
	squat = 0.0
	rate = 5.0


static var spent := 0                    # µs aller Haltungen seit dem Start (Prüfung `lauf`)


func _process_modification() -> void:
	var t0 := Time.get_ticks_usec()
	_shape()
	spent += Time.get_ticks_usec() - t0


func _shape() -> void:
	var sk := get_skeleton()
	if sk == null or ped == null:
		return
	var dt := clampf(time - _last, 0.0, 0.12)
	_last = time
	var here := ped.global_position
	if dt > 0.0:
		var v := (here - _at) / dt
		_vel = v if v.length() < 9.0 else Vector3.ZERO
		_at = here
	var k := 1.0 - exp(-dt * rate)
	_bend = lerpf(_bend, bend, k)
	_nod = lerpf(_nod, nod, k)
	_turn = lerpf(_turn, turn, k)
	_squat = lerpf(_squat, squat, k)
	if not paused:
		if _squat > 0.004:
			_lower(sk, _squat)
		if absf(_bend) > 0.004:
			for n: String in ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]:
				_rot(sk, n, Vector3.RIGHT, _bend / 3.0)
		if absf(_nod) > 0.004:
			_rot(sk, "DEF-neck", Vector3.RIGHT, _nod * 0.4)
			_rot(sk, "DEF-head", Vector3.RIGHT, _nod * 0.6)
		if absf(_turn) > 0.004:
			_rot(sk, "DEF-neck", Vector3.UP, _turn * 0.4)
			_rot(sk, "DEF-head", Vector3.UP, _turn * 0.6)
	for it: Dictionary in items:
		if it["hold"] == "push" and is_instance_valid(it["node"]):
			_push(sk, it)
	for s: String in ["L", "R"]:
		_hand(sk, s, dt)
	for it: Dictionary in items:
		if is_instance_valid(it["node"]):
			_place(sk, it, dt)
	if keep_grip:
		for s: String in ["L", "R"]:
			grips[s] = grip(sk, s)


func _rot(sk: Skeleton3D, n: String, axis: Vector3, angle: float) -> void:
	var i := _bone(sk, n)
	var g := sk.get_bone_global_pose(i)
	g.basis = Basis(axis, angle) * g.basis
	sk.set_bone_global_pose(i, g)


## Hüfte tiefer, Füße bleiben stehen
func _lower(sk: Skeleton3D, by: float) -> void:
	var feet := {}
	for s: String in ["L", "R"]:
		feet[s] = sk.get_bone_global_pose(_bone(sk, "DEF-foot." + s))
	var ih := _bone(sk, "DEF-hips")
	var hips := sk.get_bone_global_pose(ih)
	hips.origin.y -= by
	sk.set_bone_global_pose(ih, hips)
	for s: String in ["L", "R"]:
		var f: Transform3D = feet[s]
		var p := LimbIK.reach(sk, _bone(sk, "DEF-thigh." + s), _bone(sk, "DEF-shin." + s), _bone(sk, "DEF-foot." + s), f.origin, Vector3(0.12 if s == "L" else -0.12, 0, 1), 1.0)
		sk.set_bone_global_pose(_bone(sk, "DEF-foot." + s), Transform3D(f.basis, p))


## Welche Haltung hat diese Hand gerade? Handlung vor Ding; Fäuste, Deckung und Schreck bleiben immer, wie sie sind.
func _wish(s: String) -> String:
	if paused:
		return ""
	if String(act_arms[s]) != "":
		return act_arms[s]
	var which := "main" if (s == "R") == ped.main_right else "off"
	var g := String(ped.layers.arm_want[which])
	if g.begins_with("guard") or g.begins_with("box") or g in ["flinch", "grab", "windup"]:
		return ""
	for it: Dictionary in items:
		if (it["side"] == s or it["side"] == "both") and String(it["pose"]) != "":
			return it["pose"]
	return ""


func _hand(sk: Skeleton3D, s: String, dt: float) -> void:
	var a: Dictionary = _arm[s]
	var want := _wish(s)
	if want != "" and want != a["pose"]:
		a["snap"] = float(a["w"]) < 0.05
		a["pose"] = want
	a["w"] = move_toward(float(a["w"]), 1.0 if want != "" else 0.0, dt * 4.5)
	if ped.cam_dist > B.FINGERS and float(a["w"]) <= 0.002:       # nichts zu halten, nichts zu schließen
		return
	var spec: Dictionary = CarryData.POSES.get(a["pose"], {})
	var near := ped.cam_dist < B.FINGERS
	if float(a["w"]) > 0.002 and not spec.is_empty():
		_reach(sk, s, a, spec, dt, near)
	elif near and not paused:
		for it: Dictionary in items:                         # der Arm schwingt frei, nur die Finger schließen sich um den Griff
			if it["side"] == s and it["hold"] == "hang":
				_fingers(sk, s, 0.85)


func _reach(sk: Skeleton3D, s: String, a: Dictionary, spec: Dictionary, dt: float, near: bool) -> void:
	var sgn := -1.0 if s == "R" else 1.0
	var anchor := sk.get_bone_global_pose(_bone(sk, spec["anchor"])).origin
	var at: Vector3 = spec["at"]
	if spec.has("wobble"):
		var wob: Vector3 = spec["wobble"]
		var t := time * float(spec["freq"]) * TAU + (0.0 if s == "R" else 1.7)
		at += Vector3(sin(t) * wob.x, sin(t * 1.3 + 0.8) * wob.y, sin(t * 0.9 + 2.0) * wob.z)
	if spec.has("swing"):                                    # Stock: setzt mit dem Schritt des anderen Beins auf
		var foot := sk.get_bone_global_pose(_bone(sk, "DEF-foot." + ("L" if s == "R" else "R"))).origin.z - sk.get_bone_global_pose(_bone(sk, "DEF-hips")).origin.z
		at.z += clampf(foot, -0.3, 0.3) * float(spec["swing"]) * 4.0
	var goal := anchor + Vector3(at.x * sgn, at.y, at.z)
	if a.has("goal"):
		goal = a["goal"]
		a.erase("goal")
	a["cur"] = goal if a.get("snap", true) else (a["cur"] as Vector3).lerp(goal, 1.0 - exp(-dt * 11.0))
	a["snap"] = false
	var w := PoseLib.smooth01(a["w"]) * float(spec.get("w", 1.0))
	var pl: Vector3 = spec["pole"]
	var ih := _bone(sk, "DEF-hand." + s)
	LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), _bone(sk, "DEF-forearm." + s), ih, a["cur"], Vector3(pl.x * sgn, pl.y, pl.z), w)
	if spec.has("palm"):
		var pal: Vector3 = spec["palm"]
		var hg := sk.get_bone_global_pose(ih)
		var finger := hg.basis.y.normalized()
		var cur: Vector3 = hg.basis * Vector3(sgn, 0, 0)
		cur = (cur - finger * cur.dot(finger)).normalized()
		var to := anchor + Vector3(pal.x * sgn, pal.y, pal.z) - hg.origin
		to = (to - finger * to.dot(finger)).normalized()
		hg.basis = Basis(finger, cur.signed_angle_to(to, finger) * w) * hg.basis
		sk.set_bone_global_pose(ih, hg)
	if near and spec.has("grip"):
		_fingers(sk, s, float(spec["grip"]) * float(a["w"]))


func _fingers(sk: Skeleton3D, s: String, w: float) -> void:
	var f := PedBox.fist(s)
	for n: String in f:
		var i := _bone(sk, n)
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(f[n], w))


## Griffpunkt in der Hand (Skelettraum)
func grip(sk: Skeleton3D, s: String) -> Vector3:
	var g := sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s))
	var b := g.basis.orthonormalized()
	return g.origin + b.y * REACH + b.x * (-PALM if s == "R" else PALM)


func grip_world(s: String) -> Vector3:
	var sk := get_skeleton()
	return sk.global_transform * grip(sk, s)


## Rollator: Er steht fest vor der Figur, die Hände greifen seine Griffe.
func _push(sk: Skeleton3D, it: Dictionary) -> void:
	for s: String in ["L", "R"]:
		var a: Dictionary = _arm[s]
		var at := Vector3(0.245 if s == "L" else -0.245, 0.93, 0.27) / sk.global_basis.get_scale().y
		a["goal"] = at + Vector3(0, 0.035, -0.09)
	it["pose"] = "schiebt"


func _place(sk: Skeleton3D, it: Dictionary, dt: float) -> void:
	var node: Node3D = it["node"]
	var hold: String = it["hold"]
	if it.has("at"):                                         # abgestellt oder kurz woanders: fester Platz in der Welt
		node.global_transform = it["at"]
		return
	var inv := sk.global_basis.orthonormalized().inverse()
	var up := (inv * Vector3.UP).normalized()                # das Modell kann sich anlehnen, Hängendes hängt trotzdem senkrecht
	var level := Basis(Quaternion(Vector3.UP, up)) if up.y < 0.9999 else Basis.IDENTITY
	var shrink := 1.0 / sk.global_basis.get_scale().y        # große Leute haben keine größeren Tüten
	var xf := Transform3D.IDENTITY
	match hold:
		"hang", "arm":
			var s: String = it["side"]
			var p := grip(sk, s)
			if hold == "arm":
				p = sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin.lerp(sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin, 0.45) + Vector3(0, 0.035, 0)
			else:
				p.x += (-0.045 if s == "R" else 0.045)       # die Tüte hängt neben dem Bein, nicht darin
			xf = Transform3D(level * _swing(it, sk.global_transform * p, dt), p)
		"level":
			var p := grip(sk, it["side"]) if it["side"] != "both" else (grip(sk, "L") + grip(sk, "R")) * 0.5
			xf = Transform3D(level * (it.get("turn", Basis.IDENTITY) as Basis), p)
			xf.origin += xf.basis * (it.get("off", Vector3.ZERO) as Vector3) * shrink
		"fixed":
			var g := sk.get_bone_global_pose(_bone(sk, "DEF-hand." + String(it["side"])))
			xf = Transform3D(g.basis.orthonormalized() * (it.get("turn", Basis.IDENTITY) as Basis), grip(sk, it["side"]))
			xf.origin += xf.basis * (it.get("off", Vector3.ZERO) as Vector3) * shrink
		"back", "head":
			var i := _bone(sk, "DEF-spine.003" if hold == "back" else "DEF-head")
			var g := sk.get_bone_global_pose(i)
			var rest0 := sk.get_bone_global_rest(i)
			var b := g.basis.orthonormalized() * rest0.basis.orthonormalized().inverse()
			xf = Transform3D(b, g.origin + b * (it.get("off_neu" if it.has("off_neu") and sk.has_meta(&"leute") else "off", Vector3.ZERO) as Vector3))
			shrink = 1.0
		"push":
			xf = Transform3D(level, Vector3(0, 0, 0.44) * shrink)
			_roll_sound(it, dt)
		"roll":
			_trail(sk, it, dt)
			return
		"stick":
			_stick(sk, it, dt)
			return
	xf.basis = xf.basis.scaled(Vector3.ONE * shrink * float(it.get("size", 1.0)))
	node.transform = xf


## Pendel: Beschleunigt die Hand, bleibt die Tüte zurück. Zwei Winkel (vor/zurück, seitlich) mit Rückstellung und Dämpfung.
func _swing(it: Dictionary, world: Vector3, dt: float) -> Basis:
	var ang: Vector2 = it.get("ang", Vector2.ZERO)
	if dt > 0.0:
		var spin: Vector2 = it.get("spin", Vector2.ZERO)
		var last: Vector3 = it.get("p", world)
		var v := (world - last) / dt
		var old: Vector3 = it.get("v", v)
		if v.length() > 9.0:
			v = Vector3.ZERO
			old = v
		var acc := (Basis(Vector3.UP, -ped.look_yaw) * (v - old) / dt).limit_length(14.0)
		var free := float(it.get("swing", 1.0))
		spin += Vector2(acc.z, -acc.x) * free * 1.5 * dt - ang * B.SWING_K * dt - spin * B.SWING_D * dt
		ang = (ang + spin * dt).limit_length(B.SWING_MAX)
		it["ang"] = ang
		it["spin"] = spin
		it["p"] = world
		it["v"] = v
	return Basis(Vector3.RIGHT, ang.x) * Basis(Vector3.BACK, ang.y) * Basis(Vector3.UP, float(it.get("yaw", 0.0)))


## Koffer und Einkaufsroller: Die Räder laufen dem Griff nach wie ein Anhänger. Steht die Person, richtet sich das Ding auf.
func _trail(sk: Skeleton3D, it: Dictionary, dt: float) -> void:
	var node: Node3D = it["node"]
	var h := sk.global_transform * grip(sk, it["side"])
	var ground := sk.global_position.y
	var tall: float = it["grip_h"]
	var hand_h := clampf(h.y - ground, 0.3, tall * 0.995)
	var reach := sqrt(maxf(tall * tall - hand_h * hand_h, 0.0004))        # so weit hinten berühren die Räder den Boden
	var axle: Vector3 = it.get("axle", h + Basis(Vector3.UP, ped.look_yaw) * Vector3(0, 0, -reach))
	axle.y = ground
	var flat := Vector3(h.x, ground, h.z)
	var back := axle - flat
	if back.length() > 3.0 or back.length() < 0.001:
		back = Basis(Vector3.UP, ped.look_yaw) * Vector3(0, 0, -reach)
	var was := axle
	axle = flat + back.normalized() * reach
	it["axle"] = axle
	var fwd := -back.normalized()
	var up := (h - axle).normalized()
	var side := up.cross(fwd).normalized() if absf(up.dot(fwd)) < 0.999 else Vector3.RIGHT
	# Die Seite mit den Rädern und dem Griff zeigt zur Person: So kippt ein Koffer beim Ziehen wirklich
	var b := Basis(-side, up, -side.cross(up))
	node.global_transform = Transform3D(b, axle - b.z * float(it["grip_z"]))
	if dt > 0.0:
		it["speed"] = lerpf(float(it.get("speed", 0.0)), minf(was.distance_to(axle) / dt, 4.0), 0.2)


func _roll_sound(it: Dictionary, dt: float) -> void:
	if dt > 0.0:
		it["speed"] = lerpf(float(it.get("speed", 0.0)), Vector2(_vel.x, _vel.z).length(), 0.2)


## Gehstock: Die Spitze steht auf dem Boden, bis die Hand weit genug weiter ist, dann schwingt sie in einem flachen Bogen nach vorn.
func _stick(sk: Skeleton3D, it: Dictionary, dt: float) -> void:
	var node: Node3D = it["node"]
	var h := sk.global_transform * grip(sk, it["side"])
	var ground := sk.global_position.y
	var fwd := Basis(Vector3.UP, ped.look_yaw) * Vector3.BACK
	var tip: Vector3 = it.get("tip", h + fwd * 0.05)
	tip.y = ground
	var t: float = it.get("t", 1.0)
	var off := Vector3(tip.x - h.x, 0, tip.z - h.z)
	if t >= 1.0 and (off.dot(fwd) < -0.24 or off.length() > 0.45):
		it["from"] = tip
		t = 0.0
	if t < 1.0:
		t = minf(t + dt / 0.36, 1.0)
		var reach := clampf(ped.speed_now * 0.26, 0.04, 0.27)
		var to := Vector3(h.x, ground, h.z) + fwd * reach
		tip = (it.get("from", to) as Vector3).lerp(to, PoseLib.smooth01(t))
		tip.y = ground + sin(t * PI) * 0.07
		if t >= 1.0:
			it["knock"] = true
	it["t"] = t
	it["tip"] = Vector3(tip.x, ground, tip.z)
	var d := (h - tip).normalized()
	var side := d.cross(fwd).normalized()
	node.global_transform = Transform3D(Basis(side, d, side.cross(d)), h)
