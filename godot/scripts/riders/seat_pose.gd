class_name SeatPose
extends RefCounted
## Die Haltung eines Fahrers auf dem Zweirad an einen frei beweglichen Körper weitergeben (Auftrag 66): Wer vom Rad fällt, beginnt genau so,
## wie er eben noch saß, statt für ein Bild daneben zu stehen.


## Lage aller Knochen des sitzenden Fahrers in der Welt, leer ohne Fahrer.
static func take(two: TwoWheeler) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if two == null or two.rider == null or not is_instance_valid(two.rider) or not two.is_inside_tree():
		return out
	var sk := two.rider.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return out
	var base := sk.global_transform
	BodyHit.drawn(sk, func() -> void:
		for i in sk.get_bone_count():
			out.append(base * sk.get_bone_global_pose(i)))
	return out


## Setzt die Figur `ped` (steht schon am Ort des Rades) in diese Haltung. Danach gleich `start_ragdoll` rufen.
static func give(ped: Pedestrian, pose: Array[Transform3D]) -> bool:
	if ped == null or ped.skeleton == null or pose.size() != ped.skeleton.get_bone_count():
		return false
	var inv := ped.skeleton.global_transform.affine_inverse()
	var local: Array[Transform3D] = []
	for t in pose:
		var l := inv * t
		local.append(Transform3D(l.basis.orthonormalized(), l.origin))
	ped.anim_tree.active = false
	ped.blend.amount = 0.0
	ped._bake(local)
	ped._skeleton_manual(false)
	BodyHit.drawn(ped.skeleton, func() -> void: pass)
	return true
