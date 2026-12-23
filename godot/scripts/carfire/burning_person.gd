class_name BurningPerson
extends RefCounted
## Eine Person, deren Kleidung brennt (Auftrag 66, docs/autobrand.md): Sie rennt mit den Armen schlagend los, wirft sich hin, wälzt sich, und
## steht danach verletzt auf, bleibt liegen oder stirbt. Sie hängt als `Pedestrian.climber` an der Figur (`drive`), kennt also keine
## anderen Systeme; `FireHarm` startet sie und fragt `done`.

const B := preload("res://scripts/carfire/fire_balance.gd")
const SMOTHERED := 1.4                   # so lange glimmt es am Ende noch nach

var id := 0
var phase := "run"                       # run, fall, roll, dead, out
var done := false
var from := Vector3.ZERO                 # weg von diesem Feuer
var _t := 0.0
var _run := 2.0
var _power := 0.3
var _soot := 0.0
var _fx: Node3D
var _flames: Array[CPUParticles3D] = []
var _smoke: CPUParticles3D
var _meshes: Array[MeshInstance3D] = []
var _roll_from := 0.0                    # Stelle der Aufnahme, an der er zu wälzen begann


static func ignite(ped: Pedestrian, fire_pos: Vector3) -> BurningPerson:
	var b := BurningPerson.new()
	b.id = ped.get_instance_id()
	b.from = fire_pos
	b._run = ped.rng.randf_range(B.RUN_TIME.x, B.RUN_TIME.y)
	b._build(ped)
	ped.set_meta("burning", true)
	ped.set_meta("keep_live", true)
	if ped.detail >= 2:
		ped.set_detail(1)
	if ped.dead or not ped.on_feet():
		b.phase = "dead" if ped.dead or ped.state == Pedestrian.State.KO else "fall"
		if b.phase == "fall":
			ped.climber = b
		return b
	ped.climber = b
	ped.flee_from = fire_pos
	ped.phone_mode = false
	ped._begin_flee(true)
	ped.motion.wild()
	ped._cry("help")
	return b


## Aufruf aus `Pedestrian._physics_process`: true = wir führen die Beine.
func drive(ped: Pedestrian, delta: float) -> bool:
	_t += delta
	match phase:
		"run":
			if ped.dead or not ped.on_feet():
				phase = "dead" if ped.dead else "fall"
				_t = 0.0
				return false
			if ped.state != Pedestrian.State.FLEE:
				ped._stop_all()
				ped.state = Pedestrian.State.FLEE
			ped.flee_left = 9.0
			if ped.agent.is_navigation_finished():
				ped._pick_target(ped.rng.randf_range(18.0, 30.0))
			ped._do_move(delta, B.RUN_SPEED)
			if _t > _run or ped.health < 16.0:
				var v := ped.velocity
				ped.start_ragdoll(Vector3(v.x, 0.6, v.z) * 0.85)
				phase = "fall"
				_t = 0.0
			return true
		"fall":
			if ped.dead or ped.state == Pedestrian.State.DEAD:
				phase = "dead"
				ped.climber = null
				return false
			if ped.state != Pedestrian.State.RAGDOLL:
				return false                       # taumelt noch oder steht gerade auf
			Ragdoll.update(ped.ragdoll, delta)
			if ped.state_time > 0.7 and (Ragdoll.max_speed(ped.ragdoll) < 1.4 or ped.state_time > 2.4):
				_begin_roll(ped)
			return true
		"roll":
			if ped.dead or ped.state != Pedestrian.State.GETUP:      # erschossen oder angefahren: wieder ein Körper
				phase = "dead" if ped.dead else "fall"
				_t = 0.0
				return false
			_do_roll(ped, delta)
			return true
	return false


func _begin_roll(ped: Pedestrian) -> void:
	phase = "roll"
	_t = 0.0
	ped._begin_getup()                             # setzt Momentaufnahme, Ausrichtung am Boden und Zustand; nur die Abfolge ist unsere
	_roll_from = RollPoses.begin_at(ped.getup_face_up)
	if not ped.getup_face_up:
		# auf dem Bauch zeigt der Kopf nach +Z des Modells, die Aufnahme braucht ihn bei −Z: Modell drehen, die Momentaufnahme mit
		ped.look_yaw += PI
		ped.model.rotation.y = ped.look_yaw
		var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		for i in ped.blend.snapshot.size():
			ped.blend.snapshot[i] = turn * ped.blend.snapshot[i]
	ped.blend.seq = RollPoses.at(ped, _roll_from)
	ped.blend.seq_time = 0.0


func _do_roll(ped: Pedestrian, delta: float) -> void:
	ped._apply_gravity(delta)
	var now := _roll_from + _t
	var v := ped.model.global_basis * ((RollPoses.travel(now) - RollPoses.travel(now - delta)) / maxf(delta, 0.001))
	ped.velocity.x = v.x
	ped.velocity.z = v.z
	ped.move_and_slide()
	ped.blend.seq = RollPoses.at(ped, now)
	ped.blend.seq_time = 0.0
	ped.blend.amount = 1.0 - PoseLib.smooth01(_t / 0.45)
	if _t >= B.ROLL_TIME:
		_finish(ped)


## Das Feuer ist aus: aufstehen und weg, oder liegen bleiben.
func _finish(ped: Pedestrian) -> void:
	phase = "out"
	_t = 0.0
	if ped.climber == self:
		ped.climber = null
	if ped.dead:
		return
	var bad := ped.health < 22.0
	if ped.state == Pedestrian.State.GETUP:
		ped.velocity = Vector3.ZERO
		ped.wake_body()
	if ped.state == Pedestrian.State.RAGDOLL:
		ped.stay_down = bad
		ped.tripped = not bad
	ped.wounded = true


## Von außen gelöscht (`fire_douse`).
func douse(ped: Pedestrian) -> void:
	if phase in ["out", "dead"]:
		phase = "out"
		_t = 0.0
		return
	_finish(ped)


## Takt aus `FireHarm`: Schaden, Flammen, Ruß. Läuft auch, wenn die Figur gerade niemand führt.
func tick(ped: Pedestrian, delta: float) -> void:
	if phase in ["dead", "out"]:
		_t += delta
	var want := 1.0
	match phase:
		"roll":
			want = clampf(1.0 - _t / B.ROLL_TIME, 0.12, 1.0)
		"dead":
			want = clampf(1.0 - (_t - 5.0) / 6.0, 0.0, 0.8)
		"out":
			want = 0.0
	if phase == "run" or phase == "fall":
		_hurt(ped, B.BURN_PERSON_DPS * delta)
	elif phase == "roll":
		_hurt(ped, B.ROLL_DPS * delta)
	_power = move_toward(_power, want, delta * (1.2 if want > _power else 0.9))
	_soot = minf(_soot + delta * 0.16 * _power, 0.86)
	for mi in _meshes:
		CarFx.soot(mi, _soot)
	_place(ped)
	if (phase == "out" and _t > SMOTHERED) or (phase == "dead" and _t > 11.0):
		done = true
		release(ped)


func _hurt(ped: Pedestrian, amount: float) -> void:
	if ped.dead or ped.is_protected():
		return
	ped.health -= amount
	if ped.health <= 0.0:
		var v := ped.velocity
		ped.die(Vector3(v.x, 0.0, v.z).normalized() if Vector2(v.x, v.z).length() > 0.3 else -ped.model.global_basis.z)
		phase = "dead"
		_t = 0.0
		if ped.climber == self:
			ped.climber = null


func release(ped: Pedestrian) -> void:
	if ped != null:
		if ped.climber == self:
			ped.climber = null
		ped.remove_meta("burning")
		if not ped.has_meta("crew"):
			ped.remove_meta("keep_live")
	if _fx != null and is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null


# ------------------------------------------------------------------------------------------------------ Bild

func _build(ped: Pedestrian) -> void:
	_fx = Node3D.new()
	_fx.name = "Brennt"
	_fx.top_level = true
	ped.add_child(_fx)
	for k in 2:
		var f := CarFx.make_flames(_fx, Vector3.ZERO, Vector3(0.22, 0.3, 0.22), 0.5)
		f.amount = 7
		f.lifetime = 0.8
		f.local_coords = true                  # sonst bleiben die Flammen hinter der rennenden Person zurück
		f.emitting = true
		_flames.append(f)
	_smoke = CarFx.make_smoke(_fx, Vector3(0, 0.5, 0))
	CarFx.smoke_stage(_smoke, 2)
	_smoke.amount = 10
	_smoke.scale_amount_min = 0.35
	_smoke.scale_amount_max = 0.6
	_smoke.emission_box_extents = Vector3(0.15, 0.2, 0.15)
	_soot = 0.0
	for mi: MeshInstance3D in ped.model.find_children("*", "MeshInstance3D", true, false):
		if mi.material_overlay == null:
			_meshes.append(mi)
	_place(ped)


static func clean(ped: Pedestrian) -> void:
	for mi: MeshInstance3D in ped.model.find_children("*", "MeshInstance3D", true, false):
		CarFx.soot(mi, 0.0)


## Flammen am Rumpf und an den Beinen, stehend übereinander, liegend nebeneinander.
func _place(ped: Pedestrian) -> void:
	var hips := ped._hips_world()
	var chest := ped.skeleton.find_bone("DEF-spine.002")
	var top: Vector3 = Ragdoll.bone_world(ped.ragdoll, ped.skeleton, "DEF-spine.002").origin if ped.state == Pedestrian.State.RAGDOLL \
			else ped.skeleton.global_transform * ped.skeleton.get_bone_global_pose(chest).origin
	if ped.state == Pedestrian.State.GETUP or ped.settling:      # die Lage entsteht erst beim Zeichnen (`PoseBlend`): am Boden, Kopf nach −Z oder +Z
		hips = ped.global_position + Vector3(0, 0.15, 0)
		top = hips + ped.model.global_basis.z.normalized() * (0.42 if phase != "roll" and not ped.getup_face_up else -0.42)
	_fx.global_position = hips
	var lying := absf(top.y - hips.y) < 0.2
	var lag := Vector3(ped.velocity.x, 0.0, ped.velocity.z) if phase == "run" else Vector3.ZERO      # der Fahrtwind drückt sie nach hinten
	_flames[0].global_position = top + Vector3(0, -0.05, 0)
	_flames[1].global_position = hips.lerp(top, -0.9) if lying else hips + Vector3(0, -0.3, 0)
	for k in 2:
		var f := _flames[k]
		f.emission_box_extents = Vector3(0.28, 0.06, 0.28) if lying else (Vector3(0.24, 0.26, 0.2) if k == 0 else Vector3(0.2, 0.3, 0.2))
		var s := 0.25 + 0.75 * _power
		f.scale_amount_min = 0.2 * s
		f.scale_amount_max = 0.36 * s
		f.gravity = -lag * 1.2
		f.color.a = clampf(_power * 2.2, 0.0, 1.0)
		if _power < 0.03 and f.emitting:
			f.emitting = false
	_smoke.color.a = clampf(0.25 + _power, 0.0, 1.0) if phase != "out" else maxf(0.6 - _t * 0.4, 0.0)
