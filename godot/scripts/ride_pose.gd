class_name RidePose
extends SkeletonModifier3D
## Fahrer auf Rad oder Roller: Hüfte auf den Sitz, Oberkörper nach vorn, Hände an die Griffe, Füße auf Pedale oder Trittbrett.
## Zwei-Knochen-Rechnung für Arme und Beine (Gelenk über das Gesetz der Kosinus, Kniebeuge nach vorn, Ellbogen nach außen unten).
## Die Ziele sind Knoten (`Node3D`) am Fahrzeug; sie werden jedes Bild in den Skelettraum umgerechnet, also folgen Lenker und Pedale.
## Die Figur schaut im Skelettraum nach +Z, links ist +X (T-Pose der Quaternius-Bibliothek).

var seat: Node3D
var grip_l: Node3D
var grip_r: Node3D
var foot_l: Node3D
var foot_r: Node3D
var lean_deg := 18.0          # Oberkörper nach vorn
var hip_lift := 0.0           # Hüfte zusätzlich anheben (Stehen auf dem Roller)
var knee_out := 0.12          # Knie nach außen (Motorrad: um den Tank)
var amount := 1.0
var _idx: Dictionary = {}

const ANKLE_HEIGHT := 0.104     # Knöchel über der Sohle
const WRIST_BACK := 0.075       # Handgelenk hinter der Griffmitte (die Handfläche liegt auf)
const WRIST_UP := 0.035         # und etwas darüber


func _bone(sk: Skeleton3D, bone_name: String) -> int:
	if not _idx.has(bone_name):
		_idx[bone_name] = sk.find_bone(bone_name)
	return _idx[bone_name]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or seat == null or amount <= 0.001:
		return
	var inv := sk.global_transform.affine_inverse()
	# Hüfte
	var hips := _bone(sk, "DEF-hips")
	var gh := sk.get_bone_global_pose(hips)
	gh.origin = inv * seat.global_position + Vector3(0, hip_lift, 0)
	# Oberkörper nach vorn (um die Querachse), der Kopf gleicht die Neigung zum Teil aus. Auftrag 56: auch das Becken kippt mit, sonst
	# kamen die Schultern nicht weit genug vor und die Hände schwebten über dem Lenker.
	var lean := deg_to_rad(lean_deg)
	gh.basis = Basis(Vector3.RIGHT, lean * 0.4) * gh.basis
	sk.set_bone_global_pose(hips, gh)
	for pair in [["DEF-spine.001", 0.3], ["DEF-spine.002", 0.3]]:
		var si := _bone(sk, pair[0])
		if si >= 0:
			var g := sk.get_bone_global_pose(si)
			g.basis = Basis(Vector3.RIGHT, lean * float(pair[1])) * g.basis
			sk.set_bone_global_pose(si, g)
	var head := _bone(sk, "DEF-head")
	if head >= 0:
		var gp := sk.get_bone_global_pose(head)
		gp.basis = Basis(Vector3.RIGHT, -lean * 0.75) * gp.basis
		sk.set_bone_global_pose(head, gp)
	# Beine
	for side in ["L", "R"]:
		var foot_node: Node3D = foot_l if side == "L" else foot_r
		if foot_node != null:
			var target := inv * foot_node.global_position + Vector3(0, ANKLE_HEIGHT, 0)
			_ik(sk, "DEF-thigh." + side, "DEF-shin." + side, "DEF-foot." + side, target, Vector3(knee_out if side == "L" else -knee_out, 0.1, 1.0))
			var fi := _bone(sk, "DEF-foot." + side)
			var gf := sk.get_bone_global_pose(fi)
			gf.basis = sk.get_bone_global_rest(fi).basis
			sk.set_bone_global_pose(fi, gf)
	# Arme
	for side in ["L", "R"]:
		var grip: Node3D = grip_l if side == "L" else grip_r
		if grip != null:
			var target := inv * grip.global_position + Vector3(0, WRIST_UP, -WRIST_BACK)
			var s := 1.0 if side == "L" else -1.0
			_ik(sk, "DEF-upper_arm." + side, "DEF-forearm." + side, "DEF-hand." + side, target, Vector3(s * 0.7, -0.7, -0.3))
			_hold(sk, side, s)


## Hand auf dem Griff: Finger nach vorn unten, Handrücken oben, Finger um den Lenker gekrümmt.
func _hold(sk: Skeleton3D, side: String, s: float) -> void:
	var hand := _bone(sk, "DEF-hand." + side)
	var mid := _bone(sk, "DEF-f_middle.01." + side)
	if hand < 0 or mid < 0:
		return
	var g := sk.get_bone_global_pose(hand)
	var along := sk.get_bone_rest(mid).origin.normalized()          # Richtung der Finger in der Hand
	g.basis = Basis(Quaternion((g.basis * along).normalized(), Vector3(-s * 0.12, -0.25, 1.0).normalized())) * g.basis
	sk.set_bone_global_pose(hand, g)
	for f in ["f_index", "f_middle", "f_ring", "f_pinky"]:
		for k in ["01", "02", "03"]:
			var i := _bone(sk, "DEF-%s.%s.%s" % [f, k, side])
			if i >= 0:
				var gf := sk.get_bone_global_pose(i)
				gf.basis = Basis(Vector3.RIGHT, deg_to_rad({"01": 30.0, "02": 45.0, "03": 35.0}[k])) * gf.basis
				sk.set_bone_global_pose(i, gf)


## Zwei-Knochen-Rechnung: `upper` und `lower` so drehen, dass `end` auf `target` zeigt; `hint` gibt die Richtung des Gelenks.
func _ik(sk: Skeleton3D, upper_name: String, lower_name: String, end_name: String, target: Vector3, hint: Vector3) -> void:
	var upper := _bone(sk, upper_name)
	var lower := _bone(sk, lower_name)
	var end := _bone(sk, end_name)
	if upper < 0 or lower < 0 or end < 0:
		return
	var p := sk.get_bone_global_pose(upper).origin
	var m := sk.get_bone_global_pose(lower).origin
	var e := sk.get_bone_global_pose(end).origin
	var l1 := p.distance_to(m)
	var l2 := m.distance_to(e)
	var to := target - p
	var dist := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var u := to.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pole := hint - u * hint.dot(u)
	pole = pole.normalized() if pole.length() > 0.001 else Vector3.UP
	var joint := p + u * a + pole * h
	_aim(sk, upper, m, joint)
	var e2 := sk.get_bone_global_pose(end).origin
	_aim(sk, lower, e2, p + u * dist)


func _aim(sk: Skeleton3D, bone: int, child_now: Vector3, want_point: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone)
	var cur := (child_now - g.origin).normalized()
	var want := (want_point - g.origin).normalized()
	if cur.length() < 0.5 or want.length() < 0.5:
		return
	g.basis = Basis(Quaternion(cur, want)) * g.basis
	sk.set_bone_global_pose(bone, g)
