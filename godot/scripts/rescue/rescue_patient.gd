class_name RescuePatient
extends RefCounted
## Der Verletzte oder Tote während des Einsatzes: Er gehört so lange dem Einsatz (`Pedestrian.climber`), verschwindet also nicht von selbst. Erst wird
## er weich auf den Rücken gedreht (gleiche Stelle, gleiche Kopfrichtung), danach wandert er als Ganzes mit der Trage.

var ped: Pedestrian
var dead := false
var laid := false
var _from: Array[Transform3D] = []         # Knochen in der Welt, bevor er gedreht wird


func take(p: Pedestrian) -> void:
	ped = p
	dead = p.dead or p.state == Pedestrian.State.DEAD
	ped.climber = self
	ped.set_meta("keep_live", true)
	ped.set_meta("ems_done", true)
	ped.crawling = false


func ok() -> bool:
	return is_instance_valid(ped) and not ped.is_queued_for_deletion() and ped.climber == self and ped.state in [Pedestrian.State.KO, Pedestrian.State.DEAD]


## Ruhig liegen: Die eigenen Regeln (nach einer Weile verschwinden) gelten solange nicht.
func drive(o: Object, _delta: float) -> bool:
	return o == ped and ped.state in [Pedestrian.State.KO, Pedestrian.State.DEAD]


func release() -> void:
	if is_instance_valid(ped) and ped.climber == self:
		ped.climber = null
		ped.remove_meta("keep_live")
		ped.state_time = 0.0


## Lage merken und nach `_begin_getup` wieder einsetzen: Er steht aus der Rückenlage auf, in der er versorgt wurde (nicht aus der des Sturzes).
func keep() -> Array:
	return [ped.global_position, ped.look_yaw, ped.blend.snapshot.duplicate()]


func rise(was: Array) -> void:
	if not laid or not is_instance_valid(ped) or ped.state != Pedestrian.State.GETUP:
		return
	ped.global_position = was[0]
	ped.look_yaw = was[1]
	ped.model.position = Vector3.ZERO
	ped.model.rotation = Vector3(0, ped.look_yaw - ped.rotation.y, 0)
	ped.frozen = false
	ped.getup_face_up = true
	ped.blend.snapshot = was[2]
	ped.blend.seq = PoseLib.get_up_sequence(ped.pose_keys, true)
	ped.blend.seq_time = 0.0


func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, ped.look_yaw), ped.global_position)


func bone(n: String) -> Vector3:
	var i := ped.skeleton.find_bone(n)
	var p := Vector3.ZERO
	if ped.blend.amount >= 0.999 and i < ped.blend.snapshot.size():
		p = ped.blend.snapshot[i].origin
	else:
		p = ped.skeleton.get_bone_global_pose(i).origin
	return ped.skeleton.global_transform * p


## Ausgangslage festhalten und die Figur an die Liegepose ausrichten: Hüfte bleibt, wo sie ist, der Kopf zeigt weiter in seine Richtung.
func begin_lay() -> void:
	ped._ensure_keys()
	_from.clear()
	BodyHit.drawn(ped.skeleton, func() -> void:
		for i in ped.skeleton.get_bone_count():
			_from.append(ped.skeleton.global_transform * ped.skeleton.get_bone_global_pose(i)))
	var hips := _from[ped.hips_bone].origin
	var head := _from[ped.skeleton.find_bone("DEF-head")].origin
	var dir := Vector3(head.x - hips.x, 0, head.z - hips.z)
	if dir.length() > 0.05:
		ped.look_yaw = atan2(-dir.x, -dir.z)
	ped.global_position = Vector3(hips.x, ped._ground_y(hips), hips.z)
	ped.rotation.y = 0.0
	ped.model.position = Vector3.ZERO
	ped.model.rotation = Vector3(0, ped.look_yaw, 0)
	_hold(0.0)


func lay(v: float) -> void:
	if _from.is_empty():
		if not dead:
			ped.treat()                                          # ab hier blutet er nicht weiter
		begin_lay()
	_hold(v)
	if v >= 1.0 and not laid:
		laid = true
		ped._bake(ped.blend.snapshot)
		ped.frozen = true


func _hold(v: float) -> void:
	var k := PoseLib.smooth01(v)
	var sk := ped.skeleton
	var goal: Array[Transform3D] = PoseLib.to_globals(sk, ped.pose_keys["back"])
	var inv := sk.global_transform.affine_inverse()
	var out: Array[Transform3D] = []
	for i in goal.size():
		var a := inv * _from[i]
		var g := Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(goal[i].basis.get_rotation_quaternion(), k)), a.origin.lerp(goal[i].origin, k))
		g.origin.y += sin(PI * k) * 0.05                          # beim Drehen hebt sich der Körper etwas
		out.append(g)
	ped.blend.snapshot = out
	ped.blend.seq = []
	ped.blend.seq_time = -1.0
	ped.blend.amount = 1.0
	ped.settling = false
	ped.frozen = false


## An eine andere Stelle (Trage): Die Haltung bleibt, nur der Körper wandert.
func put(xf: Transform3D) -> void:
	ped.global_position = xf.origin
	ped.look_yaw = xf.basis.get_euler().y
	ped.rotation.y = 0.0
	ped.model.position = Vector3.ZERO
	ped.model.basis = xf.basis.scaled(Vector3.ONE * float(ped.look["scale"]))
	ped.velocity = Vector3.ZERO
