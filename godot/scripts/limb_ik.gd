class_name LimbIK
extends RefCounted
## Zwei-Knochen-Rechnung für Arme und Beine im Skelettraum (Y oben, Figur schaut nach +Z): Die Hand bzw. der Fuß soll an einen
## Zielpunkt, das Gelenk (Ellbogen, Knie) knickt zur Seite der Knickrichtung `pole` aus. Das Gewicht `w` mischt von der
## vorhandenen Pose (0) zur Zielpose (1); bei 1 liegt das Ende genau auf dem Ziel, wenn es in Reichweite ist.
## Nur Drehungen der beiden oberen Knochen, die Längen kommen aus der Pose selbst (also auch bei jeder Körpergröße richtig).


## Bringt das Ende der Kette (root -> mid -> end) an `target`. Gibt die tatsächliche Endposition zurück.
static func reach(sk: Skeleton3D, root: int, mid: int, end: int, target: Vector3, pole: Vector3, w: float) -> Vector3:
	var gr := sk.get_bone_global_pose(root)
	var gm := sk.get_bone_global_pose(mid)
	var ge := sk.get_bone_global_pose(end)
	if w <= 0.001:
		return ge.origin
	var s := gr.origin
	var l1 := (gm.origin - s).length()
	var l2 := (ge.origin - gm.origin).length()
	var d := target - s
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.004)
	var dir := d.normalized() if d.length() > 0.001 else (ge.origin - s).normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.001:
		perp = (gm.origin - s) - dir * (gm.origin - s).dot(dir)
	perp = perp.normalized()
	var elbow := s + dir * a + perp * h
	# Oberer Knochen: kürzester Bogen von der jetzigen zur gewünschten Richtung des Gelenks
	var q_up := _arc((gm.origin - s).normalized(), (elbow - s).normalized())
	q_up = Quaternion.IDENTITY.slerp(q_up, clampf(w, 0.0, 1.0))
	sk.set_bone_global_pose(root, Transform3D(Basis(q_up) * gr.basis, s))
	# Unterer Knochen: das Gelenk hat sich bewegt, also neu lesen
	var gm2 := sk.get_bone_global_pose(mid)
	var ge2 := sk.get_bone_global_pose(end)
	var goal := ge2.origin.lerp(s + dir * dist, clampf(w, 0.0, 1.0))
	var q_lo := _arc((ge2.origin - gm2.origin).normalized(), (goal - gm2.origin).normalized())
	sk.set_bone_global_pose(mid, Transform3D(Basis(q_lo) * gm2.basis, gm2.origin))
	return sk.get_bone_global_pose(end).origin


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var dot := clampf(from.dot(to), -1.0, 1.0)
	if dot > 0.99999:
		return Quaternion.IDENTITY
	if dot < -0.99999:
		var ax := from.cross(Vector3.UP)
		if ax.length() < 0.01:
			ax = from.cross(Vector3.RIGHT)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(from.cross(to).normalized(), acos(dot))
