class_name ActLayers
extends SkeletonModifier3D
## Legt über die Animation (Stehen, Gehen, Sitzen) zusätzliche Haltungen, die das Paket nicht hat: Hand ans Ohr, Zigarette zum
## Mund, Arme verschränkt, Hände in der Tasche, Unruhe von Fuß zu Fuß, Umsehen mit dem Oberkörper, ein Bein an die Wand.
## Alles sind Gewichte, die weich auf ihren Wunsch zulaufen (`step`); die Rechnung selbst liegt in `_process_modification`.
## Hände und Füße gehen über `LimbIK` an Zielpunkte (Daten in `IdleActs.ARM_POSES`), so passt die Pose zu jeder Körpergröße
## und zu jeder darunterliegenden Animation.

const ARM_RATE := 4.0                   # 1/s: Gewicht einer Handpose (also etwa 0,25 s bis voll)
const LAYER_RATE := 1.6                 # 1/s: Unruhe, Fußwippen, Wand
const SWAY_FREQ := 1.15                 # rad/s: Gewichtsverlagerung (eine Schaukel etwa alle 5 s, bei Unruhe schneller)
const SWAY_FREQ_NERVOUS := 2.3
const SWAY_SHIFT := 0.04                # m: Hüfte seitlich
const SWAY_ROLL := 0.055                # rad: Oberkörper dagegen
const TAP_FREQ := 11.0                  # rad/s: Wippen mit dem Fuß
const TAP_LIFT := 0.035                 # m
const LEAN_FOOT := Vector3(0.0, 0.12, -0.2)     # Fuß der Wandseite: hoch und zurück zur Wand
const HEAD_ROLL_MAX := 0.35

var enabled := true
var time := 0.0
var phase := 0.0
var main_right := true                  # Haupthand rechts (sonst links)
var nervous_rate := 0.0                 # 0 ruhig, 1 unruhig (schnelleres Schaukeln)

var sway := 0.0
var tap := 0.0
var lean_leg := 0.0
var twist := 0.0
var head_roll := 0.0
var want_sway := 0.0
var want_tap := 0.0
var want_lean_leg := 0.0
var want_twist := 0.0
var want_head_roll := 0.0

var arm_pose := {"main": "", "off": ""}             # Pose, die gerade gezeigt wird (bleibt beim Ausblenden stehen)
var arm_want := {"main": "", "off": ""}
var arm_w := {"main": 0.0, "off": 0.0}
var arm_cur := {"main": Vector3.ZERO, "off": Vector3.ZERO}
var _snap := {"main": true, "off": true}
var _k := 0.2
var _ids := {}


## Wunsch für eine Hand setzen ("" = Hand frei lassen). Gewicht und Pose laufen in `step` weich nach.
func set_arm(which: String, pose: String) -> void:
	arm_want[which] = pose


func step(delta: float) -> void:
	time += delta
	_k = 1.0 - exp(-delta * 7.0)
	for which in ["main", "off"]:
		var want: String = arm_want[which]
		if want != "" and want != arm_pose[which]:
			# Pose wechseln: das Ziel gleitet von der alten zur neuen, nur aus dem Nichts springt es
			_snap[which] = float(arm_w[which]) < 0.05
			arm_pose[which] = want
		arm_w[which] = move_toward(arm_w[which], 1.0 if want != "" else 0.0, delta * ARM_RATE)
	sway = move_toward(sway, want_sway, delta * LAYER_RATE)
	tap = move_toward(tap, want_tap, delta * LAYER_RATE)
	lean_leg = move_toward(lean_leg, want_lean_leg, delta * LAYER_RATE)
	twist = lerpf(twist, want_twist, _k)
	head_roll = lerpf(head_roll, want_head_roll, clampf(delta * 3.0, 0.0, 1.0))


## true, wenn die Schicht gerade irgendetwas bewirkt (sonst kann der Aufrufer sie ausschalten).
func has_effect() -> bool:
	return sway > 0.002 or tap > 0.002 or lean_leg > 0.002 or absf(twist) > 0.002 or absf(head_roll) > 0.002 \
			or float(arm_w["main"]) > 0.002 or float(arm_w["off"]) > 0.002 or want_sway > 0.0 or want_tap > 0.0


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _process_modification() -> void:
	if not enabled:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if sway > 0.002 or tap > 0.002 or lean_leg > 0.002:
		_legs(sk)
	if absf(twist) > 0.002:
		for pair in [["DEF-spine.001", 0.25], ["DEF-spine.002", 0.4], ["DEF-spine.003", 0.35]]:
			_rot(sk, _bone(sk, pair[0]), Vector3.UP, twist * float(pair[1]))
	if absf(head_roll) > 0.002:
		_rot(sk, _bone(sk, "DEF-head"), Vector3(0, 0, 1), head_roll)
	for which in ["main", "off"]:
		if float(arm_w[which]) > 0.002:
			_arm(sk, which)
	_snap = {"main": false, "off": false}


func _rot(sk: Skeleton3D, i: int, axis: Vector3, angle: float) -> void:
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i)
	g.basis = Basis(axis, angle) * g.basis
	sk.set_bone_global_pose(i, g)


## Gewichtsverlagerung: Hüfte seitlich, Oberkörper kippt dagegen, die Füße bleiben stehen (Beine neu gerechnet).
## Fußwippen: der Fuß hebt sich in Schüben. Wand: ein Fuß hoch und nach hinten.
func _legs(sk: Skeleton3D) -> void:
	var i_hips := _bone(sk, "DEF-hips")
	var feet := {}
	for side in ["L", "R"]:
		var i_foot := _bone(sk, "DEF-foot." + side)
		feet[side] = sk.get_bone_global_pose(i_foot)
	var freq := lerpf(SWAY_FREQ, SWAY_FREQ_NERVOUS, nervous_rate)
	var s := sin(time * freq + phase)
	var hips := sk.get_bone_global_pose(i_hips)
	hips.origin.x += SWAY_SHIFT * sway * s
	hips.origin.y -= 0.012 * sway * absf(s)
	sk.set_bone_global_pose(i_hips, hips)
	_rot(sk, _bone(sk, "DEF-spine.001"), Vector3(0, 0, 1), -SWAY_ROLL * sway * s)
	for side in ["L", "R"]:
		var foot: Transform3D = feet[side]
		var target := foot.origin
		var unloaded := maxf(0.0, s if side == "R" else -s)            # das Bein, das gerade entlastet ist, hebt leicht an
		target.y += 0.015 * sway * unloaded
		if side == "R" and tap > 0.002:
			var burst := clampf(sin(time * 0.55 + phase * 2.0) * 2.5, 0.0, 1.0)
			target.y += TAP_LIFT * tap * burst * (0.5 + 0.5 * sin(time * TAP_FREQ))
		if side == "L" and lean_leg > 0.002:
			target += LEAN_FOOT * lean_leg
		var pole := Vector3(0.15 if side == "L" else -0.15, 0.0, 1.0)
		var p := LimbIK.reach(sk, _bone(sk, "DEF-thigh." + side), _bone(sk, "DEF-shin." + side), _bone(sk, "DEF-foot." + side), target, pole, 1.0)
		# Der Fuß behält seine Ausrichtung, nur der Ort folgt
		sk.set_bone_global_pose(_bone(sk, "DEF-foot." + side), Transform3D(foot.basis, p))


func _arm(sk: Skeleton3D, which: String) -> void:
	var arm_name: String = arm_pose[which]
	if arm_name == "" or not IdleActs.ARM_POSES.has(arm_name):
		return
	var spec: Dictionary = IdleActs.ARM_POSES[arm_name]
	var right := (which == "main") == main_right
	var side := "R" if right else "L"
	var sgn := -1.0 if right else 1.0               # die Figur schaut nach +Z, ihre rechte Seite liegt bei −X
	var anchor := sk.get_bone_global_pose(_bone(sk, spec["anchor"])).origin
	var at: Vector3 = spec["at"]
	if spec.has("wobble"):
		var wob: Vector3 = spec["wobble"]
		var f: float = float(spec.get("freq", 1.0)) * TAU
		var t := time * f + phase + (0.0 if which == "main" else 1.7)
		at += Vector3(sin(t) * wob.x, sin(t * 1.3 + 0.8) * wob.y, sin(t * 0.9 + 2.0) * wob.z)
	var goal := anchor + Vector3(at.x * sgn, at.y, at.z)
	if _snap[which] or arm_w[which] < 0.05:
		arm_cur[which] = goal
	else:
		arm_cur[which] = (arm_cur[which] as Vector3).lerp(goal, _k)
	var pl: Vector3 = spec["pole"]
	var w := PoseLib.smooth01(float(arm_w[which]))
	var i_hand := _bone(sk, "DEF-hand." + side)
	LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + side), _bone(sk, "DEF-forearm." + side), i_hand,
			arm_cur[which], Vector3(pl.x * sgn, pl.y, pl.z), w)
	if spec.has("fist"):
		var fingers := PedBox.fist(side)
		for n: String in fingers:
			var fi := _bone(sk, n)
			sk.set_bone_pose_rotation(fi, sk.get_bone_pose_rotation(fi).slerp(fingers[n], w))
	if spec.has("palm"):
		# Handfläche zum Punkt drehen (Drehung um die Fingerachse; lokal zeigt Y zu den Fingern, die Fläche liegt bei −X (rechts) bzw. +X (links))
		var pal: Vector3 = spec["palm"]
		var look := anchor + Vector3(pal.x * sgn, pal.y, pal.z)
		var hg := sk.get_bone_global_pose(i_hand)
		var finger := hg.basis.y.normalized()
		var cur: Vector3 = hg.basis * Vector3(-1.0 if right else 1.0, 0, 0)
		cur = (cur - finger * cur.dot(finger)).normalized()
		var want := look - hg.origin
		want = (want - finger * want.dot(finger)).normalized()
		hg.basis = Basis(finger, cur.signed_angle_to(want, finger) * w) * hg.basis
		sk.set_bone_global_pose(i_hand, hg)
