class_name RescuePose
extends SkeletonModifier3D
## Haltung einer Einsatzkraft bei der Arbeit (Auftrag 66): eine Aufnahme aus `rescue.res` über der Gehbewegung, dazu Hände, die an echten Punkten
## greifen (Zwei-Knochen-Rechnung, gemessen in `error_of`). Reicht ein Arm nicht, beugt sich der ganze Körper hin, die Füße bleiben stehen.
## Was jemand trägt (`carry`), setzt diese Schicht zuletzt an die fertige Hand: Es hängt nie ein Bild hinterher.

const B := preload("res://scripts/rescue/rescue_balance.gd")
const FINGERS := ["f_index", "f_middle", "f_ring", "f_pinky"]
const CURL := [0.95, 1.25, 0.8]           # rad je Fingerglied bei ganz geschlossener Hand
const PALM := 0.03                        # m: so dick ist die Hand unter dem Handgelenk
const HEEL := 0.1                         # m vom Handgelenk bis zur Mitte der Handfläche

var ped: Pedestrian
var time := 0.0
var clip := ""                            # läuft gerade, "" = keine
var clip_t := 0.0
var clip_rate := 1.0
var weight := 0.0
var want := 0.0
var hands := {"L": _hand0(), "R": _hand0()}
var carry := {}                           # Platz ("L", "R", "back") -> {node, grip: Vector3, turn: Basis, from: Transform3D, k}
var squat := 0.0                          # zusätzliches Absenken der Hüfte (m), zum Beispiel beim Drücken
var heading := 0.0                        # rad: so weit weicht die Gehrichtung vom Blick ab; Hüfte und Beine drehen sich hinein, der Oberkörper bleibt
var _warp := 0.0
var _anim: Animation
var _loop := false
var _cur: Array = []                      # letzte gemischte Haltung (Drehungen), dazu `_cur_hip`
var _cur_hip := Vector3.ZERO
var _from: Array = []
var _from_hip := Vector3.ZERO
var _fade := 1.0
var _last := 0.0
var _id := {}

static var _lib: AnimationLibrary
static var _tracks := {}                  # Animation -> [[Spur, Knochen, Art]]


static func _hand0() -> Dictionary:
	return {"on": false, "w": 0.0, "k": 1.0, "at": Vector3.ZERO, "palm": Vector3.DOWN, "fingers": Vector3.FORWARD, "curl": 0.5, "from": Vector3.ZERO, "key": "", "wrist": Vector3.ZERO, "err": 9.0}


static func library() -> AnimationLibrary:
	if _lib == null and ResourceLoader.exists("res://assets/characters/people/rescue.res"):
		_lib = load("res://assets/characters/people/rescue.res")
	return _lib


static func has_clip(n: String) -> bool:
	return library() != null and _lib.has_animation(n)


static func length_of(n: String) -> float:
	return _lib.get_animation(n).length if has_clip(n) else 0.0


## Eine Aufnahme beginnen. `secs` > 0: so lange dauert sie (Tempo höchstens 0,6 bis 1,8fach). `t` legt nur die Stelle fest (`scrub`).
func play(n: String, loop: bool, secs := 0.0) -> void:
	if not has_clip(n):
		n = ""
	if n == clip and loop == _loop:
		want = 1.0 if n != "" else 0.0
		return
	if weight > 0.01 and not _cur.is_empty():
		_from = _cur.duplicate()
		_from_hip = _cur_hip
		_fade = 0.0
	else:
		_from = []
		_fade = 1.0
	clip = n
	_loop = loop
	clip_t = 0.0
	if n == "":
		want = 0.0
		return
	want = 1.0
	_anim = _lib.get_animation(n)
	clip_rate = clampf(_anim.length / secs, 0.6, 1.8) if secs > 0.0 else 1.0


## Geh-Aufnahme im Takt des Tempos (`stride` an der Bibliothek = m je Sekunde bei Takt 1)
func walk(n: String, speed: float) -> void:
	if clip != n:
		play(n, true)
	if _anim != null and clip == n:
		# große Leute machen längere Schritte: Schrittlänge mal Körpergröße, sonst rutschen die Füße
		var tall := get_skeleton().global_transform.basis.get_scale().y
		clip_rate = clampf(speed / (float((_lib.get_meta("stride", {}) as Dictionary).get(n, 1.0)) * tall), 0.25, 2.2)


func finished() -> bool:
	return clip == "" or (not _loop and clip_t >= _anim.length - 0.001)


## Hand an einen Weltpunkt. `key` nennt das Ziel: Wechselt es, wandert die Hand in `REACH_TIME` hinüber, sonst folgt sie ihm starr.
func hold(side: String, key: String, at: Vector3, palm: Vector3, fingers: Vector3, curl: float) -> void:
	var h: Dictionary = hands[side]
	if not h["on"] or h["key"] != key:
		h["from"] = h["wrist"]
		h["k"] = 0.0
		h["key"] = key
	h["on"] = true
	h["at"] = at
	h["palm"] = palm.normalized()
	h["fingers"] = fingers.normalized()
	h["curl"] = curl


func free_hand(side: String) -> void:
	(hands[side] as Dictionary)["on"] = false


func free_hands() -> void:
	free_hand("L")
	free_hand("R")


## Liegt die Hand wirklich an? (gemessen, nicht nur gewollt)
func touching(side: String) -> bool:
	var h: Dictionary = hands[side]
	return h["on"] and h["k"] >= 1.0 and float(h["err"]) < B.CONTACT


func settled(side: String) -> bool:
	return (hands[side] as Dictionary)["on"] and float((hands[side] as Dictionary)["k"]) >= 1.0


func error_of(side: String) -> float:
	return float((hands[side] as Dictionary)["err"])


func attach(slot: String, node: Node3D, grip: Vector3, turn := Basis.IDENTITY) -> void:
	carry[slot] = {"node": node, "grip": grip, "turn": turn, "from": node.global_transform, "k": 0.0}


func detach(slot: String) -> Node3D:
	var c: Dictionary = carry.get(slot, {})
	carry.erase(slot)
	return c["node"] if not c.is_empty() and is_instance_valid(c["node"]) else null


func busy() -> bool:
	return weight > 0.0 or want > 0.0 or absf(_warp) > 0.01 or absf(heading) > 0.01 or not carry.is_empty() or float(hands["L"]["w"]) > 0.0 or float(hands["R"]["w"]) > 0.0 or hands["L"]["on"] or hands["R"]["on"]


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _id.has(n):
		_id[n] = sk.find_bone(n)
	return _id[n]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or ped == null:
		return
	var dt := clampf(time - _last, 0.0, 0.1)
	_last = time
	if not busy():
		if ped.foot_lock != null:
			ped.foot_lock.measure = false
		for s: String in ["L", "R"]:
			hands[s]["wrist"] = sk.global_transform * sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin
		return
	weight = move_toward(weight, want, dt / B.FADE)
	if ped.foot_lock != null:
		ped.foot_lock.measure = weight > 0.5
	if _anim != null and weight > 0.0:
		_play(sk, dt)
	_warp = move_toward(_warp, heading, dt * (5.0 if absf(heading) > absf(_warp) else 2.6))      # zurück langsamer: Erst der eine Fuß setzt nach, dann der andere
	if absf(_warp) > 0.01:
		_turn_legs(sk)
	if squat > 0.0:
		_shift(sk, Vector3(0, -squat, 0), 0.0, Vector3.RIGHT)
	var goals := {}
	for s: String in ["L", "R"]:
		var h: Dictionary = hands[s]
		h["w"] = move_toward(float(h["w"]), 1.0 if h["on"] else 0.0, dt / B.REACH_TIME)
		h["k"] = minf(float(h["k"]) + dt / B.REACH_TIME, 1.0)
		if float(h["w"]) > 0.0:
			goals[s] = _goal(sk, s, h)
	if not goals.is_empty():
		_help(sk, goals)
	for s: String in ["L", "R"]:
		if goals.has(s):
			_reach(sk, s, hands[s], goals[s])
		else:
			hands[s]["wrist"] = sk.global_transform * sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin
			hands[s]["err"] = 9.0
	_place(sk, dt)


## Beine in die Gehrichtung, Rücken zurückgedreht: So kann jemand zur Trage schauen und trotzdem schräg gehen, ohne dass die Füße rutschen
func _turn_legs(sk: Skeleton3D) -> void:
	var ih := _bone(sk, "DEF-hips")
	var h := sk.get_bone_global_pose(ih)
	h.basis = Basis(Vector3.UP, _warp) * h.basis
	sk.set_bone_global_pose(ih, h)
	for n: String in ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]:
		var i := _bone(sk, n)
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(Vector3.UP, -_warp / 3.0) * g.basis
		sk.set_bone_global_pose(i, g)


func _play(sk: Skeleton3D, dt: float) -> void:
	clip_t += dt * clip_rate
	if _loop:
		clip_t = fmod(clip_t, _anim.length)
	else:
		clip_t = minf(clip_t, _anim.length)
	var id := _anim.get_instance_id()
	if not _tracks.has(id):
		var list: Array = []
		for k in _anim.get_track_count():
			var i := sk.find_bone(String(_anim.track_get_path(k)).get_slice(":", 1))
			if i >= 0 and _anim.track_get_type(k) in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
				list.append([k, i, _anim.track_get_type(k)])
		_tracks[id] = list
	var n := sk.get_bone_count()
	if _cur.size() != n:
		_cur.resize(n)
	for i in n:
		_cur[i] = null
	for row: Array in _tracks[id]:
		if int(row[2]) == Animation.TYPE_ROTATION_3D:
			_cur[row[1]] = _anim.rotation_track_interpolate(row[0], clip_t)
		elif sk.get_bone_name(row[1]) == "DEF-hips":
			_cur_hip = _anim.position_track_interpolate(row[0], clip_t)
	if _fade < 1.0:
		_fade = minf(_fade + dt / B.FADE, 1.0)
		var k := PoseLib.smooth01(_fade)
		for i in n:
			if _cur[i] != null and i < _from.size() and _from[i] != null:
				_cur[i] = (_from[i] as Quaternion).slerp(_cur[i], k)
		_cur_hip = _from_hip.lerp(_cur_hip, k)
	var w := PoseLib.smooth01(weight)
	for i in n:
		if _cur[i] != null:
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(_cur[i], w))
	var ih := _bone(sk, "DEF-hips")
	sk.set_bone_pose_position(ih, sk.get_bone_pose_position(ih).lerp(_cur_hip, w))


## Wo das Handgelenk hinsoll und wie die Hand liegt (Skelettraum)
func _goal(sk: Skeleton3D, s: String, h: Dictionary) -> Dictionary:
	var inv := sk.global_transform.affine_inverse()
	var turn := inv.basis.orthonormalized()
	var palm: Vector3 = h["palm"]
	var fingers: Vector3 = h["fingers"]
	fingers = (fingers - palm * fingers.dot(palm)).normalized()
	var wrist: Vector3 = (h["at"] as Vector3) - palm * PALM - fingers * HEEL
	var k := PoseLib.smooth01(h["k"])
	if k < 1.0:
		wrist = (h["from"] as Vector3).lerp(wrist, k)
	h["wrist_goal"] = wrist
	var rest := sk.get_bone_global_rest(_bone(sk, "DEF-hand." + s))
	var along := (rest.origin - sk.get_bone_global_rest(_bone(sk, "DEF-forearm." + s)).origin).normalized()
	var want_b := ClimbPose._frame(turn * fingers, -(turn * palm)) * ClimbPose._frame(along, Vector3.UP).inverse() * rest.basis.orthonormalized()
	return {"at": inv * wrist, "q": want_b.get_rotation_quaternion(), "w": PoseLib.smooth01(h["w"])}


## Reicht ein Arm nicht: Rücken beugen, dann die Hüfte mitnehmen. Die Füße bleiben, wo sie sind.
func _help(sk: Skeleton3D, goals: Dictionary) -> void:
	var bent := 0.0
	for turn in 3:
		var miss := Vector3.ZERO
		for s: String in goals:
			var a := sk.get_bone_global_pose(_bone(sk, "DEF-upper_arm." + s)).origin
			var arm := a.distance_to(sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin) \
					+ sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin.distance_to(sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin)
			var to: Vector3 = goals[s]["at"] - a
			var over := (to.length() - arm * 0.955) * float(goals[s]["w"])
			if over > miss.length():
				miss = to.normalized() * over
		if miss.length() < 0.002:
			return
		if turn < 2 and bent < B.HELP_BEND:
			var hip := sk.get_bone_global_pose(_bone(sk, "DEF-hips")).origin
			var flat := Vector3(miss.x, 0, miss.z)
			var away := Vector3(0, 0, 1) if flat.length() < 0.03 else flat.normalized()
			if away.z < 0.0:
				away = Vector3(signf(away.x), 0, 0.2).normalized()
			var chest := sk.get_bone_global_pose(_bone(sk, "DEF-spine.003")).origin.distance_to(hip) + 0.12
			var add := minf(miss.length() / chest, B.HELP_BEND - bent)
			bent += add
			_bend(sk, Vector3.UP.cross(away).normalized(), add)
		else:
			_shift(sk, miss.limit_length(B.HELP_SHIFT), 0.0, Vector3.RIGHT)


func _bend(sk: Skeleton3D, axis: Vector3, angle: float) -> void:
	for n: String in ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]:
		var i := _bone(sk, n)
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(axis, angle / 3.0) * g.basis
		sk.set_bone_global_pose(i, g)
	var h := _bone(sk, "DEF-neck")
	var ng := sk.get_bone_global_pose(h)
	ng.basis = Basis(axis, -angle * 0.35) * ng.basis        # der Kopf bleibt bei der Arbeit, nicht am Boden
	sk.set_bone_global_pose(h, ng)


func _shift(sk: Skeleton3D, by: Vector3, _angle: float, _axis: Vector3) -> void:
	var feet := {}
	for s: String in ["L", "R"]:
		feet[s] = sk.get_bone_global_pose(_bone(sk, "DEF-foot." + s))
	var ih := _bone(sk, "DEF-hips")
	var hips := sk.get_bone_global_pose(ih)
	hips.origin += by
	sk.set_bone_global_pose(ih, hips)
	for s: String in ["L", "R"]:
		var f: Transform3D = feet[s]
		var th := _bone(sk, "DEF-thigh." + s)
		var sh := _bone(sk, "DEF-shin." + s)
		var fo := _bone(sk, "DEF-foot." + s)
		var root := sk.get_bone_global_pose(th).origin
		var knee := sk.get_bone_global_pose(sh).origin
		var pole := knee - (root + f.origin) * 0.5
		if pole.length() < 0.03:
			pole = Vector3(0, 0, 1)
		var p := LimbIK.reach(sk, th, sh, fo, f.origin, pole, 1.0)
		sk.set_bone_global_pose(fo, Transform3D(f.basis, p))


func _reach(sk: Skeleton3D, s: String, h: Dictionary, g: Dictionary) -> void:
	var out := Vector3(1.0 if s == "L" else -1.0, 0, 0)
	var ihand := _bone(sk, "DEF-hand." + s)
	var ifore := _bone(sk, "DEF-forearm." + s)
	var cur := sk.get_bone_global_pose(ihand)
	var w: float = g["w"]
	var pole := out * 0.7 + Vector3(0, -0.7, -0.6)
	var p := LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), ifore, ihand, cur.origin.lerp(g["at"], w), pole, w)
	var q := sk.get_bone_global_pose(ihand).basis.get_rotation_quaternion().slerp(g["q"], w)
	sk.set_bone_global_pose(ihand, Transform3D(Basis(q).scaled(cur.basis.get_scale()), p))
	h["wrist"] = sk.global_transform * p
	h["err"] = (h["wrist"] as Vector3).distance_to(h["wrist_goal"])
	var curl: float = h["curl"]
	var side := -1.0 if s == "L" else 1.0
	for f: String in FINGERS:
		for j in 3:
			_curl(sk, "DEF-%s.0%d.%s" % [f, j + 1, s], Vector3(0, 0, 1), side * CURL[j] * curl, w)
	for j in 3:
		_curl(sk, "DEF-thumb.0%d.%s" % [j + 1, s], Vector3(0, 0.7, 0.7).normalized(), side * -0.35 * curl, w)


func _curl(sk: Skeleton3D, n: String, axis: Vector3, angle: float, w: float) -> void:
	var i := _bone(sk, n)
	if i < 0:
		return
	var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
	var ax := (sk.get_bone_global_rest(i).basis.orthonormalized().inverse() * axis).normalized()
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(rest * Quaternion(ax, angle), w))


## Getragenes an seinen Platz: in die Hand (aufrecht, in Blickrichtung) oder auf den Rücken
func _place(sk: Skeleton3D, dt: float) -> void:
	for slot: String in carry.keys():
		var c: Dictionary = carry[slot]
		if not is_instance_valid(c["node"]):
			carry.erase(slot)
			continue
		var xf: Transform3D
		if slot == "back":
			var i := _bone(sk, "DEF-spine.002")
			var g := sk.global_transform * sk.get_bone_global_pose(i)
			var b := g.basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()
			xf = Transform3D(b * (c["turn"] as Basis), g.origin + b * (c["grip"] as Vector3))
		else:
			var i := _bone(sk, "DEF-hand." + slot)
			var g := sk.global_transform * sk.get_bone_global_pose(i)
			var b := g.basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()
			var out := Vector3(1.0 if slot == "L" else -1.0, 0, 0)
			var palm := g.origin + b * (out * HEEL + Vector3(0, -PALM, 0))
			var up := Basis(Vector3.UP, ped.look_yaw) * (c["turn"] as Basis)
			xf = Transform3D(up, palm - up * (c["grip"] as Vector3))
		c["k"] = minf(float(c["k"]) + dt / 0.3, 1.0)
		if float(c["k"]) < 1.0:
			xf = (c["from"] as Transform3D).interpolate_with(xf, PoseLib.smooth01(c["k"]))
		(c["node"] as Node3D).global_transform = xf
