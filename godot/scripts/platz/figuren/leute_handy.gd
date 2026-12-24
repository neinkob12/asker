class_name LeuteHandy
extends RefCounted
## Realistische Leute (Auftrag 68) halten das Handy wirklich in der Hand: Handfläche zum Gesicht, Finger dahinter, Daumen am Rand. Die alte
## Haltung (`PhonePose`) legt es auf die Faust; dort bleibt alles, wie es war. Aufgerufen am Ende von `PhonePose`, alles im Skelettraum.

const CURL := {"f_index": [6.0, 12.0, 10.0], "f_middle": [8.0, 14.0, 12.0], "f_ring": [10.0, 18.0, 14.0], "f_pinky": [12.0, 24.0, 18.0]}      # Grad je Glied
const LIFT := 0.019            # Handy über den Knochen der Finger, m
const OUT := 0.030             # und so weit vor den Fingeransätzen
const RAISE := -16.0           # Unterarm höher als in der alten Haltung, Grad
const WRIST := 24.0            # Hand nach innen gebeugt: der Schirm schaut zum Gesicht
const THUMB := 45.0            # Daumen an die Kante

static var _ids := {}


static func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


static func hold(sk: Skeleton3D, amount: float) -> void:
	var hand := _bone(sk, "DEF-hand.R")
	var fore := _bone(sk, "DEF-forearm.R")
	var up := sk.get_bone_global_pose(fore)
	up.basis = Basis(Vector3.RIGHT, deg_to_rad(RAISE) * amount) * up.basis
	sk.set_bone_global_pose(fore, up)
	var hg := sk.get_bone_global_pose(hand)
	var arm := (hg.origin - sk.get_bone_global_pose(fore).origin).normalized()
	# Finger zuerst in die Ruhelage (gestreckt), dann leicht gekrümmt: Achse quer zur Hand
	var hr := sk.get_bone_global_rest(hand)
	var idx := sk.get_bone_global_rest(_bone(sk, "DEF-f_index.01.R")).origin
	var pin := sk.get_bone_global_rest(_bone(sk, "DEF-f_pinky.01.R")).origin
	var along := (((idx + pin) * 0.5) - hr.origin).normalized()
	var across := (idx - pin).normalized()              # vom kleinen Finger zum Zeigefinger
	var palm := across.cross(along).normalized()        # rechte Hand: aus der Handfläche heraus
	var to_hand := hr.basis.inverse()
	# Unterarm und Hand drehen, bis die Handfläche zum Gesicht zeigt
	var now := (hg.basis * (to_hand * palm)).normalized()
	var eye := sk.get_bone_global_pose(_bone(sk, "DEF-head")).origin + Vector3(0, 0.10, 0.08)
	var want := (eye - hg.origin).normalized()
	var a := (now - arm * now.dot(arm)).normalized()
	var b := (want - arm * want.dot(arm)).normalized()
	var turn := a.signed_angle_to(b, arm) * amount
	var fg := sk.get_bone_global_pose(fore)
	fg.basis = Basis(arm, turn * 0.5) * fg.basis
	sk.set_bone_global_pose(fore, fg)
	hg.basis = Basis(arm, turn) * hg.basis
	var bend := (hg.basis * (to_hand * across)).normalized()
	hg.basis = Basis(bend, deg_to_rad(WRIST) * amount) * hg.basis
	sk.set_bone_global_pose(hand, hg)
	for f: String in CURL:
		for k in 3:
			var i := _bone(sk, "DEF-%s.0%d.R" % [f, k + 1])
			var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			var ax := (sk.get_bone_global_rest(i).basis.inverse() * across).normalized()
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(rest * Quaternion(ax, deg_to_rad(float(CURL[f][k]))), amount))
	var th := _bone(sk, "DEF-thumb.01.R")
	var tg := sk.get_bone_global_pose(th)
	tg.basis = Basis((hg.basis * (to_hand * along)).normalized(), deg_to_rad(-THUMB) * amount) * tg.basis
	sk.set_bone_global_pose(th, tg)
	var prop := sk.get_node_or_null("HandyHand") as BoneAttachment3D
	if prop == null or prop.get_child_count() == 0 or prop.has_meta("leute"):
		return
	# das Handy liegt auf den Fingeransätzen: Schirm (−Y) aus der Handfläche, lange Seite (Z) längs der Finger
	var v := prop.get_child(0) as Node3D
	prop.set_meta("leute", v.transform)
	var y := -(to_hand * palm).normalized()
	var z := (to_hand * along).normalized()
	z = (z - y * z.dot(y)).normalized()
	v.transform = Transform3D(Basis(y.cross(z), y, z), to_hand * (((idx + pin) * 0.5) + palm * LIFT + along * OUT - hr.origin))


static func release(sk: Skeleton3D) -> void:
	var prop := sk.get_node_or_null("HandyHand") as BoneAttachment3D
	if prop != null and prop.has_meta("leute"):
		(prop.get_child(0) as Node3D).transform = prop.get_meta("leute")
		prop.remove_meta("leute")
