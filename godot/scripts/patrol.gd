class_name Patrol
extends Node3D
## Streife zu Fuß: zwei Polizisten (dunkelblau, ohne Waffen) laufen eine Runde. Sehen sie einen Verkauf oder eine Schlägerei
## (Abstand, Blickrichtung, Sichtlinie), steigt die Aufmerksamkeit. Ab der Schwelle rufen sie und laufen dem Spieler nach;
## holen sie ihn ein, gibt es die Festnahme (`GameState.arrest`). Außer Sicht sinkt die Aufmerksamkeit.

signal chase_started
signal chase_ended
signal spotted(reason: String)

var officers: Array[Pedestrian] = []
var route: Array[Vector3] = []
var nav_map: RID
var target_fn: Callable                  # liefert den Spieler- oder Fahrzeugort
var chasing := false
var wp_index := 0
var wait_left := 2.0
var follow_timer := 0.0
var eval_timer := 0.0
var chase_timer := 0.0
var enabled := true
var last_seen := false
var arrest_pending := false


func setup(map: RID, waypoints: Array, target_callable: Callable) -> void:
	nav_map = map
	target_fn = target_callable
	route.clear()
	for w in waypoints:
		route.append(w)
	for i in Balance.COP_COUNT:
		var o := Pedestrian.new()
		o.name = "Streife%d" % (i + 1)
		add_child(o)
		o.setup(9100 + i, {
			"shirt": Color(0.07, 0.11, 0.27), "pants": Color(0.05, 0.07, 0.16),
			"hair": Color(0.1, 0.08, 0.06), "shoes": Color(0.03, 0.03, 0.04),
		}, "officer")
		o.can_get_up_always = true
		o.add_to_group("officers")
		o.global_position = route[(i * 2) % route.size()] if not route.is_empty() else Vector3.ZERO
		_dress(o)
		o.provoked.connect(func(_p: Vector3) -> void: _on_provoked())
		officers.append(o)
		o.stand_still(false)
	wait_left = 1.0


## Dienstmütze und Schrift „POLIZEI“ (vorn und hinten), keine Waffen.
func _dress(o: Pedestrian) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "DEF-head"
	o.skeleton.add_child(att)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.125
	cm.bottom_radius = 0.135
	cm.height = 0.07
	cm.radial_segments = 8
	cap.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.08, 0.2)
	cap.material_override = m
	cap.position = Vector3(0, 0.15, 0.0)
	att.add_child(cap)
	var visor := MeshInstance3D.new()
	var vb := BoxMesh.new()
	vb.size = Vector3(0.16, 0.012, 0.07)
	visor.mesh = vb
	visor.material_override = m
	visor.position = Vector3(0, 0.12, 0.13)
	att.add_child(visor)
	for side in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = "POLIZEI"
		l.font_size = 40
		l.pixel_size = 0.0035
		l.modulate = Color(0.9, 0.93, 1.0)
		l.shaded = false
		l.double_sided = false
		l.position = Vector3(0, 1.3, 0.16 * side)
		l.rotation.y = 0.0 if side > 0 else PI
		o.model.add_child(l)


func reset() -> void:
	chasing = false
	arrest_pending = false
	for i in officers.size():
		var o := officers[i]
		if not is_instance_valid(o):
			continue
		o.global_position = route[(i * 2) % route.size()]
		o.state = Pedestrian.State.STAND
		o.stand_still(false)
	wp_index = 0
	wait_left = 2.0


func _player_pos() -> Vector3:
	return target_fn.call() as Vector3


func _facing(o: Pedestrian) -> Vector3:
	return Vector3(sin(o.look_yaw), 0.0, cos(o.look_yaw))


func _active(o: Pedestrian) -> bool:
	return is_instance_valid(o) and o.state not in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.GETUP]


## Sieht dieser Polizist den Punkt? Abstand, Blickrichtung (Kegel) und freie Sichtlinie.
func sees(o: Pedestrian, point: Vector3) -> bool:
	if not _active(o):
		return false
	var eye := o.global_position + Vector3(0, Balance.COP_EYE_HEIGHT, 0)
	var to := point - eye
	var flat := Vector3(to.x, 0, to.z)
	var dist := flat.length()
	if dist > Balance.COP_VIEW_DISTANCE:
		return false
	if dist > 1.5:
		var ang := rad_to_deg(acos(clampf(_facing(o).dot(flat.normalized()), -1.0, 1.0)))
		if ang > Balance.COP_VIEW_ANGLE:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, point, 1 | 4)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func seen_by_any(point: Vector3) -> Pedestrian:
	for o in officers:
		if sees(o, point + Vector3(0, 1.4, 0)):
			return o
	return null


func nearest_distance(point: Vector3) -> float:
	var best := 9999.0
	for o in officers:
		if is_instance_valid(o):
			best = minf(best, Vector2(o.global_position.x - point.x, o.global_position.z - point.z).length())
	return best


## Verkauf an dieser Stelle: sieht ihn eine Streife, steigt die Aufmerksamkeit.
func on_sale(where: Vector3) -> bool:
	return _witness(where, Balance.SALE_SEEN_ATTENTION, true, "Eine Streife hat den Verkauf gesehen.")


func on_fight(where: Vector3) -> bool:
	return _witness(where, Balance.FIGHT_SEEN_ATTENTION, false, "Eine Streife hat die Schlägerei gesehen.")


func _witness(where: Vector3, amount: float, close_bonus: bool, text: String) -> bool:
	if not enabled:
		return false
	var o := seen_by_any(where)
	if o == null:
		return false
	var add := amount
	if close_bonus and nearest_distance(where) < Balance.CLOSE_DISTANCE:
		add += Balance.SALE_SEEN_CLOSE_BONUS
	GameState.add_attention(add)
	GameState.toast.emit(text, "warn")
	spotted.emit(text)
	if GameState.attention >= Balance.ATTENTION_ALERT:
		start_chase()
	return true


func _on_provoked() -> void:
	GameState.set_attention(100.0)
	start_chase()


func start_chase() -> void:
	if chasing:
		return
	chasing = true
	chase_timer = 0.0
	follow_timer = 0.0
	Sfx.play("alert")
	GameState.toast.emit("Halt! Stehen bleiben!", "warn")
	chase_started.emit()
	_chase_orders()


func end_chase() -> void:
	if not chasing:
		return
	chasing = false
	wait_left = 3.0
	chase_ended.emit()
	for o in officers:
		if is_instance_valid(o) and _active(o):
			o.stand_still(false)


func _chase_orders() -> void:
	var p := _player_pos()
	for o in officers:
		if is_instance_valid(o) and _active(o):
			var tp := NavigationServer3D.map_get_closest_point(nav_map, p)
			o.go_to(tp, Balance.COP_CHASE_SPEED)


func _physics_process(delta: float) -> void:
	if not enabled or officers.is_empty() or route.is_empty():
		return
	if chasing:
		_tick_chase(delta)
	else:
		_tick_patrol(delta)
	eval_timer -= delta
	if eval_timer <= 0.0:
		eval_timer = 0.25
		_evaluate(0.25)


func _tick_patrol(delta: float) -> void:
	var leader := officers[0]
	if is_instance_valid(leader) and _active(leader) and leader.state != Pedestrian.State.ORDER:
		wait_left -= delta
		if wait_left <= 0.0:
			wp_index = (wp_index + 1) % route.size()
			leader.go_to(route[wp_index], Balance.COP_PATROL_SPEED)
			wait_left = GameState.rng.randf_range(2.0, 5.0)
	follow_timer -= delta
	if follow_timer <= 0.0:
		follow_timer = 0.6
		for i in range(1, officers.size()):
			var f := officers[i]
			if not is_instance_valid(f) or not _active(f) or not is_instance_valid(leader):
				continue
			var d := Vector2(f.global_position.x - leader.global_position.x, f.global_position.z - leader.global_position.z).length()
			if d > 2.8:
				var behind := leader.global_position - _facing(leader) * 1.7 + Vector3(1.1 * i, 0, 0).rotated(Vector3.UP, leader.look_yaw)
				f.go_to(NavigationServer3D.map_get_closest_point(nav_map, behind), Balance.COP_PATROL_SPEED * (1.0 + minf(d / 8.0, 1.2)))
			elif f.state == Pedestrian.State.ORDER and d < 2.0:
				f.stand_still(false)
				f.look_yaw = leader.look_yaw


func _tick_chase(delta: float) -> void:
	chase_timer += delta
	follow_timer -= delta
	if follow_timer <= 0.0:
		follow_timer = 0.3
		_chase_orders()
	# Festnahme: nah genug, flach gemessen
	var p := _player_pos()
	for o in officers:
		if not is_instance_valid(o) or not _active(o):
			continue
		var flat := Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length()
		if flat < Balance.ARREST_DISTANCE and absf(o.global_position.y - p.y) < 2.0 and not arrest_pending:
			arrest_pending = true
			chasing = false
			for oo in officers:
				if is_instance_valid(oo):
					oo.stand_still(false)
			GameState.arrest()
			return


func _evaluate(dt: float) -> void:
	var p := _player_pos()
	var seen := seen_by_any(p) != null
	last_seen = seen
	if chasing:
		if seen:
			if GameState.attention < Balance.ATTENTION_SEEN_CHASE:
				GameState.set_attention(Balance.ATTENTION_SEEN_CHASE)
		else:
			GameState.add_attention(-Balance.ATTENTION_DECAY_CHASE * dt)
		if GameState.attention <= Balance.ATTENTION_CHASE_END:
			end_chase()
	else:
		if GameState.attention >= Balance.ATTENTION_ALERT:
			start_chase()
		elif GameState.attention > 0.0 and not seen:
			GameState.add_attention(-Balance.ATTENTION_DECAY * dt)
