class_name ClimbPose
extends SkeletonModifier3D
## Haltung einer Figur beim Klettern (dritte Person), letzte Schicht am Skelett: Hüfte, Oberkörper, Hände und Füße folgen Punkten, die aus der
## gemessenen Kante gerechnet sind, also passt die Bewegung zu jeder Höhe. Selbst gezeichnet, keine Aufnahme: Freie Aufnahmen gibt es nur für eine
## feste Kistenhöhe. Alle Kurven laufen über `u` (0..1) wie bei `ClimbPath`; Wege entlang der Kletterrichtung in Metern ab der Kante.

const B := preload("res://scripts/climb/climb_balance.gd")

var path: ClimbPath
var u := 0.0
var feet_from: Array = [Vector3.INF, Vector3.INF]     # Fuß L, R (Welt) beim Losklettern
var _id := {}
var _hips0 := Vector3.INF
var _along: Array = []
var _hip_y: Array = []
var _pitch: Array = []
var _roll: Array = []
var _foot := [{}, {}]                                  # je Seite "s" (entlang), "y" (Höhe), "x" (quer), "p" (Neigung)
var _edge := Vector3.ZERO
var _way := Vector3.FORWARD
var _right := Vector3.RIGHT
var _lead := 0                                         # das Bein, das zuerst oben steht (0 links, 1 rechts)


func start(p: ClimbPath, lead_leg: int) -> void:
	path = p
	u = 0.0
	_lead = lead_leg
	_hips0 = Vector3.INF
	var plan := p.plan
	_edge = plan["edge"]
	_way = plan["way"]
	_right = _way.cross(Vector3.UP)
	var y0 := p.from.y - _edge.y                       # alles relativ zur Kante
	var land: Vector3 = plan["land"]
	var y1 := land.y - _edge.y
	var s0 := (p.from - _edge).dot(_way)
	var s1 := (land - _edge).dot(_way)
	var depth := float(plan["depth"])
	if p.kind == "vault":
		var ue := float(p._feet[1][0])
		var um := float(p._feet[2][0])
		var sm := depth * 0.5
		_along = [[0.0, s0], [ue, -0.12], [um, sm + 0.05], [1.0, s1]]
		_hip_y = [[0.0, y0 + 0.93], [ue * 0.45, y0 + 0.84], [um, maxf(0.31, y0 + 0.9)], [1.0, y1 + 0.84]]
		_pitch = [[0.0, 0.1], [ue, 0.55], [um, 0.62], [1.0, 0.22]]
		_roll = [[0.0, 0.0], [ue, 0.35], [um, 0.75], [1.0, 0.0]]
		# beide Beine schwingen auf der Seite ohne Stützhand hinüber, das vordere gestreckt, das hintere angehockt
		_lead = 1 - p.lead
		var away := 1.0 if p.lead == 0 else -1.0
		_foot[_lead] = {"s": [[0.0, s0 + 0.12], [ue * 0.4, s0 + 0.2], [ue, 0.1], [um, sm + 0.5], [1.0, s1 + 0.12]], "y": [[0.0, y0], [ue * 0.35, y0 + 0.02], [ue, 0.12], [um, 0.2], [1.0, y1]],
			"x": [[0.0, 0.1 * away], [um, 0.36 * away], [1.0, 0.1 * away]], "p": [[0.0, 0.0], [ue, -0.5], [um, -0.2], [1.0, 0.0]]}
		_foot[1 - _lead] = {"s": [[0.0, s0 - 0.2], [ue * 0.55, s0 + 0.1], [ue, -0.42], [um, sm + 0.02], [1.0, s1 - 0.36]], "y": [[0.0, y0], [ue * 0.6, y0 + 0.05], [ue, y0 * 0.5], [um, 0.1], [1.0, y1 + 0.16]],
			"x": [[0.0, -0.1 * away], [um, 0.24 * away], [1.0, -0.1 * away]], "p": [[0.0, 0.0], [ue, 0.9], [um, 0.7], [1.0, 0.5]]}
	else:
		_along = [[0.0, s0], [0.24, -0.36], [0.46, -0.3], [0.66, -0.06], [0.84, s1 * 0.7], [1.0, s1]]
		_hip_y = [[0.0, y0 + 0.94], [0.2, maxf(y0 + 0.74, -0.75)], [0.48, 0.10], [0.62, 0.24], [0.82, 0.68], [1.0, y1 + 0.94]]
		var up := clampf(1.0 - (-y0 - 0.95) * 2.2, 0.0, 1.0)          # an hohen Kanten bleibt der Kopf davor, bis er darüber ist
		_pitch = [[0.0, 0.05], [0.2, 0.45 * up], [0.34, 0.6 * up], [0.48, 0.7], [0.64, 1.05], [0.84, 0.55], [1.0, 0.05]]
		_roll = [[0.0, 0.0], [0.5, 0.12], [0.75, -0.08], [1.0, 0.0]]
		_foot[_lead] = {"s": [[0.0, s0], [0.22, -0.4], [0.42, -0.34], [0.58, 0.14], [1.0, s1 + 0.05]], "y": [[0.0, y0], [0.24, y0], [0.44, maxf(-0.45, y0 + 0.1)], [0.53, 0.1], [0.62, 0.0], [1.0, y1]],
			"x": [[0.0, 0.1], [0.55, 0.2], [1.0, 0.1]], "p": [[0.0, 0.0], [0.24, 0.5], [0.44, 0.6], [0.6, 0.0], [1.0, 0.0]]}
		_foot[1 - _lead] = {"s": [[0.0, s0], [0.26, -0.42], [0.5, -0.34], [0.72, -0.24], [0.86, 0.1], [1.0, s1]], "y": [[0.0, y0], [0.28, y0], [0.52, maxf(-0.62, y0 + 0.08)], [0.74, -0.06], [0.84, 0.16], [0.95, y1], [1.0, y1]],
			"x": [[0.0, -0.1], [1.0, -0.1]], "p": [[0.0, 0.0], [0.28, 0.7], [0.74, 0.9], [0.95, 0.0], [1.0, 0.0]]}
		for k in ["x"]:                                 # Vorzeichen: links ist minus
			var sg := 1.0 if _lead == 1 else -1.0
			for side in 2:
				for key: Array in _foot[side][k]:
					key[1] = float(key[1]) * sg


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _id.has(n):
		_id[n] = sk.find_bone(n)
	return _id[n]


func weight() -> float:
	var end := 1.0 if path.kind == "vault" else B.PEOPLE_GO
	return smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(end - 0.14, end, u))


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or path == null:
		return
	var w := weight()
	if w <= 0.001:
		return
	var inv := sk.global_transform.affine_inverse()
	var turn := inv.basis.orthonormalized()
	var size := sk.global_transform.basis.get_scale().y
	var fwd := (turn * _way).normalized()
	var side := (turn * _right).normalized()
	# Hüfte und Oberkörper
	var ih := _bone(sk, "DEF-hips")
	var hips := sk.get_bone_global_pose(ih)
	var hp := _edge + _way * ClimbPath.curve(_along, u) + Vector3(0, ClimbPath.curve(_hip_y, u) * 1.0, 0) + _drift()
	var pitch := ClimbPath.curve(_pitch, u)
	var roll := ClimbPath.curve(_roll, u) * (1.0 if path.lead == 0 else -1.0)
	var lean := Basis(fwd, roll) * Basis(side, -pitch * 0.55)
	var hip_basis := Basis(hips.basis.get_rotation_quaternion().slerp((lean * hips.basis).get_rotation_quaternion(), w)).scaled(hips.basis.get_scale())
	sk.set_bone_global_pose(ih, Transform3D(hip_basis, hips.origin.lerp(inv * hp, w)))
	for n: String in ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]:
		var i := _bone(sk, n)
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(side, -pitch * 0.17 * w) * g.basis
		sk.set_bone_global_pose(i, g)
	# der Kopf schaut nach vorn, nicht auf die Schuhe
	var inn := _bone(sk, "DEF-neck")
	if inn >= 0:
		var nk := sk.get_bone_global_pose(inn)
		nk.basis = Basis(side, pitch * 0.75 * w) * nk.basis
		sk.set_bone_global_pose(inn, nk)
	_lean_in(sk, inv, ih)
	# Füße
	for i in 2:
		var s: String = "LR"[i]
		var f: Dictionary = _foot[i]
		var at := _edge + _way * ClimbPath.curve(f["s"], u) + _right * ClimbPath.curve(f["x"], u) + Vector3(0, ClimbPath.curve(f["y"], u), 0) + _drift()
		if feet_from[i] != Vector3.INF:
			at = (feet_from[i] as Vector3).lerp(at, smoothstep(0.0, 0.3, u))
		var iff := _bone(sk, "DEF-foot." + s)
		var foot := sk.get_bone_global_pose(iff)
		var rest := sk.get_bone_global_rest(iff)
		var tilt := ClimbPath.curve(f["p"], u)
		at.y += rest.origin.y * size + 0.06 * maxf(tilt, 0.0)
		var goal := foot.origin.lerp(inv * at, w)
		var pole := fwd + side * (0.12 if i == 1 else -0.12)
		var p := LimbIK.reach(sk, _bone(sk, "DEF-thigh." + s), _bone(sk, "DEF-shin." + s), iff, goal, pole, 1.0)
		# Sohle: in Ruhe flach, geneigt um die Querachse (positiv = Ferse hoch)
		var yaw := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
		var want := Basis(side, -tilt) * yaw * rest.basis.orthonormalized()
		var q := foot.basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), w)
		sk.set_bone_global_pose(iff, Transform3D(Basis(q).scaled(foot.basis.get_scale()), p))
	# Hände
	var grips: Array = path.plan["hands"]
	for i in 2:
		var hw := hand_weight(i)
		if hw <= 0.001:
			if path.kind == "vault" and i != path.lead:
				_balance(sk, "LR"[i], fwd, side * (1.0 if i == 1 else -1.0), w * smoothstep(0.1, 0.45, u) * (1.0 - smoothstep(0.7, 1.0, u)))
			continue
		_hand(sk, inv, "LR"[i], grips[i], fwd, side * (1.0 if i == 1 else -1.0), hw)


## Wann Hand `i` greift, liegt und loslässt (wie `ClimbPath.hand_times`, aber eher los: Die Arme einer Figur sind kürzer als die Bewegung).
func hand_times(i: int) -> Array:
	if path.plan["hands"][i] == null:
		return []
	if path.kind == "vault":
		if i != path.lead:
			return []
		var e := float(path._along[1][0])
		var m := float(path._feet[2][0])
		return [0.0, e * 0.8, lerpf(e, m, 0.7), m + (1.0 - m) * 0.5]
	return [0.02, 0.2, 0.6 if i == _lead else 0.55, 0.8 if i == _lead else 0.75]


func hand_weight(i: int) -> float:
	var t := hand_times(i)
	if t.is_empty():
		return 0.0
	return smoothstep(float(t[0]), float(t[1]), u) * (1.0 - smoothstep(float(t[2]), float(t[3]), u))


## Reicht ein Arm nicht bis zur Kante, geht der ganze Körper das fehlende Stück hin (höchstens `PEOPLE_PULL`), statt dass die Hand rutscht.
func _lean_in(sk: Skeleton3D, inv: Transform3D, ih: int) -> void:
	var pull := Vector3.ZERO
	for i in 2:
		var hw := hand_weight(i)
		if hw <= 0.0:
			continue
		var s: String = "LR"[i]
		var a := sk.get_bone_global_pose(_bone(sk, "DEF-upper_arm." + s)).origin
		var b := sk.get_bone_global_pose(_bone(sk, "DEF-forearm." + s)).origin
		var c := sk.get_bone_global_pose(_bone(sk, "DEF-hand." + s)).origin
		var grip: Dictionary = path.plan["hands"][i]
		var to := inv * ((grip["at"] as Vector3) + (grip["up"] as Vector3) * 0.035) - a
		var miss := to.length() - (a.distance_to(b) + b.distance_to(c)) * 0.985
		if miss > 0.0 and miss * hw > pull.length():
			pull = to.normalized() * miss * hw
	if pull != Vector3.ZERO:
		var hips := sk.get_bone_global_pose(ih)
		hips.origin += pull.limit_length(B.PEOPLE_PULL)
		sk.set_bone_global_pose(ih, hips)


func _hand(sk: Skeleton3D, inv: Transform3D, s: String, grip: Dictionary, fwd: Vector3, out: Vector3, w: float) -> void:
	var ihand := _bone(sk, "DEF-hand." + s)
	var ifore := _bone(sk, "DEF-forearm." + s)
	var rest := sk.get_bone_global_rest(ihand)
	var along := (rest.origin - sk.get_bone_global_rest(ifore).origin).normalized()
	var up := (inv.basis.orthonormalized() * (grip["up"] as Vector3)).normalized()
	var fingers := (fwd - up * fwd.dot(up) - out * 0.3).normalized()
	# Ruhehaltung: Arm zur Seite, Handrücken oben. Daraus die Drehung zur flach aufgelegten Hand
	var r := _frame(along, Vector3.UP)
	var want := _frame(fingers, up) * r.inverse() * rest.basis.orthonormalized()
	var size := sk.global_transform.basis.get_scale().y
	var wrist := inv * (grip["at"] as Vector3) + up * 0.035 / size - fingers * 0.07 / size
	var cur := sk.get_bone_global_pose(ihand)
	var pole := out * 1.0 + up * 0.1 - fwd * 0.6
	var p := LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + s), ifore, ihand, cur.origin.lerp(wrist, w), pole, w)
	var q := sk.get_bone_global_pose(ihand).basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), w)
	sk.set_bone_global_pose(ihand, Transform3D(Basis(q).scaled(cur.basis.get_scale()), p))


## Die freie Hand geht beim Drüberschwingen zur Seite hoch, statt durch das Geländer zu schwingen.
func _balance(sk: Skeleton3D, s: String, fwd: Vector3, out: Vector3, w: float) -> void:
	if w <= 0.001:
		return
	var arm := _bone(sk, "DEF-upper_arm." + s)
	var goal := sk.get_bone_global_pose(arm).origin + out * 0.36 + fwd * 0.2 - Vector3(0, 0.04, 0)
	LimbIK.reach(sk, arm, _bone(sk, "DEF-forearm." + s), _bone(sk, "DEF-hand." + s), goal, out - Vector3(0, 0.8, 0) - fwd * 0.4, w)


static func _frame(fingers: Vector3, back: Vector3) -> Basis:
	var z := -fingers.normalized()
	var x := back.cross(z).normalized()
	return Basis(x, z.cross(x), z)


## Quer stand man beim Losklettern vielleicht neben der Mitte der Kante: bis zur Kante ausgeglichen (wie `ClimbPath.feet_at`).
func _drift() -> Vector3:
	return _right * (path.from - _edge).dot(_right) * (1.0 - smoothstep(0.0, 0.7, u)) + _right * ((path.plan["land"] as Vector3) - _edge).dot(_right) * smoothstep(0.0, 0.7, u)
