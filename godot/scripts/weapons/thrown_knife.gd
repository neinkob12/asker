class_name ThrownKnife
extends FoundWeapon
## Geworfenes Messer (Auftrag 66): fliegt mit sichtbarer Drehung, steckt in Körpern, Holz, Erde und Reifen, prallt von Stein, Blech und Glas
## ab und bleibt liegen. Ruht es, gehört es zur Gruppe `found_weapons`: E nimmt es wie jedes Fundstück (`ActionThrow.take_found`).
## Ursprung ist der Griff, die Spitze zeigt nach +Y. Treffer laufen über `Shot.cast` und `Shot.apply`, also über den gezeichneten Körper.

enum Mode { FLY, STUCK, DROP, REST }

var armory: Armory
var mode := Mode.REST
var surface := ""                     # worin es steckt oder wovon es abprallte
var result := {}                      # Ergebnis des Treffers (Prüfskripte)
var age := 0.0
var _vel := Vector3.ZERO
var _angle := 0.0                     # Spitze über der Flugrichtung (rad)
var _rate := 0.0
var _host_id := 0
var _hook: Node3D
var _in_hook := Transform3D.IDENTITY
var _body: RigidBody3D
var _fall_at := INF
var _g := 9.8


static func make(a: Armory) -> ThrownKnife:
	var k := ThrownKnife.new()
	k.weapon = WeaponDefs.KNIFE
	k.armory = a
	k.name = "GeworfenesMesser"
	k.add_to_group("thrown_knives")
	k._g = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var model := WeaponModels.build(WeaponDefs.KNIFE)
	model.scale = Vector3.ONE * float(HandsBalance.weapon("knife")["scale"])       # so groß wie in der Hand
	k.add_child(model)
	for n: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		n.visibility_range_end = 60.0
		n.layers = 1
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return k


## `time`: Flugzeit bis zum Ziel, `up`: Winkel der Spitze über der Flugrichtung beim Loslassen. Die Drehung geht so auf, dass die Spitze
## am Ziel vorn ist.
func launch(from: Vector3, vel: Vector3, time: float, up: float) -> void:
	mode = Mode.FLY
	_vel = vel
	var turns := maxi(roundi(vel.length() * time / KnifeBalance.TURN), 0)
	_angle = TAU * turns + clampf(up, 0.0, PI)
	_rate = -_angle / maxf(time, 0.02)
	global_position = from
	_pose()
	reset_physics_interpolation()


## Flach auf dem Boden (Spielstand).
func lie(at: Vector3) -> void:
	global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, at.x * 7.0), at)
	_rest()


## Lage im Flug: Die Klinge dreht sich um die Querachse der Bahn, der Schwerpunkt liegt kurz vor dem Griff.
func _pose() -> void:
	var fwd := _vel.normalized()
	var side := fwd.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var y := fwd.rotated(side, _angle)
	global_basis = Basis(y.cross(side).cross(y).normalized(), y, y.cross(side).cross(y).normalized().cross(y))


## Wie weit die Spitze von der Flugrichtung weg zeigt (Grad).
func _off_point() -> float:
	return absf(rad_to_deg(wrapf(_angle, -PI, PI)))


func _physics_process(delta: float) -> void:
	age += delta
	match mode:
		Mode.FLY:
			_fly(delta)
		Mode.STUCK:
			_follow()
		Mode.DROP:
			_tumble()


func _fly(delta: float) -> void:
	var from := global_position
	_vel.y -= _g * delta
	_angle += _rate * delta
	var step := _vel * delta
	var skip: Array = [armory.player.get_rid()] if is_instance_valid(armory.player) else []
	# von der Mitte der Klinge aus, mit der halben Klinge voraus: So steckt es im Bild des Treffers und nicht eins später
	var hit := Shot.cast(get_world_3d().direct_space_state, from, step.normalized(), step.length() + KnifeBalance.TIP * 0.6, skip)
	var cabin := Shot.cabin_at(get_tree(), from)              # an Bord: Wand, Boden und Decke des Wagens (Auftrag 67)
	if cabin != null:
		var wall: Dictionary = cabin.inside_hit(from, from + step * 1.02 + step.normalized() * KnifeBalance.TIP * 0.6)
		if not wall.is_empty() and (hit.is_empty() or from.distance_to(wall["position"]) < from.distance_to(hit["position"])):
			surface = "metal"
			if armory.audio != null:
				armory.audio.impact("metal", wall["position"])
			_stick(wall["node"], wall["position"], step.normalized(), 0.004)
			return
	if not hit.is_empty():
		_strike(hit)
		return
	global_position = from + step
	_pose()
	if age > KnifeBalance.FLIGHT_MAX or global_position.y < -25.0:
		_drop(Vector3.ZERO)


func _strike(hit: Dictionary) -> void:
	var dir := _vel.normalized()
	var pos: Vector3 = hit["position"]
	var col := hit["collider"] as Node
	var point := _off_point() < KnifeBalance.POINT_DEG
	var ped := Shot.ped_of(col)
	var def := WeaponDefs.get_def(WeaponDefs.KNIFE).duplicate()
	def["blade"] = point
	def["damage"] = KnifeBalance.DAMAGE * (1.0 if point else KnifeBalance.FLAT_DAMAGE)
	if ped != null or hit.has("zone"):
		_strike_body(hit, ped, def, dir, pos, point)
		return
	if point and col != null and col.has_method("glass_hit"):
		var seated := _through_glass(hit, dir)
		if not seated.is_empty():
			_strike_body(seated, null, def, dir, seated["position"], point)
			return
	surface = "tyre" if is_tyre(col, pos) else ShotSurface.of(hit)
	Shot.apply_world(hit, dir, def, armory.gore, 1.0, false)
	if armory.audio != null:
		armory.audio.impact("wood" if surface == "tyre" else String((GunFx.LOOK.get(surface, GunFx.LOOK["stone"]) as Dictionary)["sound"]), pos)
	result = {"kind": "world", "surface": surface, "pos": pos, "stuck": false}
	if point and KnifeBalance.STICK.has(surface) and not col is RigidBody3D or surface == "tyre" and point:
		if surface == "tyre" and col is Vehicle:
			CarFx.burst_tire(col as Vehicle, _wheel_at(col as Vehicle, pos))
		_stick(col as Node3D, pos, dir, float(KnifeBalance.STICK[surface]))
		return
	# abgeprallt: zurück und ein Stück nach oben, mit Drall
	var n: Vector3 = hit["normal"]
	global_position = pos + n * 0.06
	_drop(_vel.bounce(n) * 0.22 + n * 0.8 + Vector3(0, 0.9, 0))


## Mit der Spitze voran durch die Scheibe eines Wagens: der Mensch, der dahinter in der Flugbahn sitzt (mit `entry`, damit die Scheibe ihr
## Loch bekommt), oder leer. Blech hält das Messer auf.
func _through_glass(hit: Dictionary, dir: Vector3) -> Dictionary:
	var skin := hit["collider"] as Node
	if not (bool(skin.call("glass_at", hit["position"], dir)) if skin.has_method("glass_at") else ShotSurface.of(hit) == "glass"):
		return {}
	var from := (hit["position"] as Vector3) - dir * 0.2
	var skip: Array = [armory.player.get_rid()] if is_instance_valid(armory.player) else []
	var deep := Shot.cast(get_world_3d().direct_space_state, from, dir, KnifeBalance.THROUGH_GLASS, skip)
	return deep if deep.has("zone") and deep.has("entry") else {}


func _strike_body(hit: Dictionary, ped: Pedestrian, def: Dictionary, dir: Vector3, pos: Vector3, point: bool) -> void:
	surface = "body"
	var shooter := armory.player.global_position
	var was_dead := ped != null and ped.dead
	var quiet := ped != null and not was_dead and armory.knife.is_quiet(ped)
	if ped != null and quiet:
		ped.cry_cd = maxf(ped.cry_cd, KnifeBalance.QUIET_CRY)
	var r := Shot.apply(hit, dir, def, shooter, armory.gore)
	result = {"kind": r["kind"], "surface": "body", "pos": pos, "zone": r["zone"], "damage": r["damage"], "killed": r["killed"], "ped": r["ped"], "stuck": false}
	if armory.audio != null:
		armory.audio.melee_hit("stab" if point else "body", pos)
	if String(r["kind"]) == "ped" and float(r["damage"]) > 0.0:
		if ped != null and not ped.dead and point:
			armory._start_bleeding(ped, def["melee"], dir)
		Events.send("crime", {"kind": "assault", "pos": shooter, "severity": ArmsBalance.MELEE_SEVERITY_STAB})
		if bool(r["killed"]):
			Events.send("crime", {"kind": "kill", "pos": pos, "severity": 100})
		Events.send("melee_hit", {"target": r["ped"], "weapon": WeaponDefs.KNIFE, "pos": pos, "damage": r["damage"], "zone": r["zone"], "killed": r["killed"], "stunned": false, "thrown": true})
		if ped != null:
			if quiet:
				armory.knife.scare_quiet(ped, ped.global_position)
			else:
				armory._scare_witnesses(ped, ped.global_position, float(def["melee"]["witness_radius"]))
		armory.swung.emit({"kind": "ped", "pos": pos, "ped": r["ped"], "zone": r["zone"], "killed": r["killed"], "damage": r["damage"], "power": 1.0, "weapon": WeaponDefs.KNIFE, "stunned": false, "bleeding": point, "thrown": true})
	var sk: Variant = ped.skeleton if ped != null else col_skeleton(hit)
	if point and sk is Skeleton3D and hit.has("bone"):
		var h := BoneAttachment3D.new()
		h.name = "Messer"
		h.bone_name = hit["bone"]
		(sk as Skeleton3D).add_child(h)
		_fall_at = age + lerpf(KnifeBalance.FALL_OUT.x, KnifeBalance.FALL_OUT.y, fposmod(pos.x * 3.7 + pos.z * 1.9, 1.0))
		_stick(h, pos, dir, float(KnifeBalance.STICK["body"]))
		return
	global_position = pos - dir * 0.1
	_drop(-dir * 1.2 + Vector3(0, 0.6, 0))


## Skelett von jemandem, der in einem Fahrzeug sitzt, sonst null.
static func col_skeleton(hit: Dictionary) -> Variant:
	return (hit["collider"] as Node).get("skeleton")


## Steckt mit der Spitze `deep` Meter tief an `pos`, an `host` festgemacht.
func _stick(host: Node3D, pos: Vector3, dir: Vector3, deep: float) -> void:
	result["stuck"] = true
	mode = Mode.STUCK
	# etwas von der Restdrehung bleibt zu sehen, es steckt nie genau gerade
	_angle = clampf(wrapf(_angle, -PI, PI), -0.3, 0.3)
	_pose()
	global_position = pos + dir * deep - global_basis.y * KnifeBalance.TIP
	_hook = host
	_host_id = host.get_instance_id()
	_in_hook = host.global_transform.affine_inverse() * global_transform
	add_to_group("found_weapons")
	reset_physics_interpolation()


## Folgt dem, worin es steckt. Verschwindet der (freigegeben, ausgeblendet) oder läuft er zu lange damit herum, fällt es heraus.
func _follow() -> void:
	var host := instance_from_id(_host_id) as Node3D
	if host == null or not host.is_inside_tree() or not host.is_visible_in_tree():
		_hook = null
		_drop(Vector3.ZERO)
		return
	if surface == "body":
		var ped := Shot.ped_of(host)
		if ped != null and not ped.dead and age > _fall_at:
			_free_hook()
			_drop(Vector3(0, 0.3, 0))
			return
	elif host is StaticBody3D and not host is AnimatableBody3D and not host.is_in_group("traffic_vehicles"):
		return                                   # Welt: bewegt sich nicht
	global_transform = host.global_transform * _in_hook


func _free_hook() -> void:
	var host := instance_from_id(_host_id) as Node
	if surface == "body" and host != null:
		host.queue_free()
	_hook = null
	_host_id = 0


## Fällt als kleiner Körper und bleibt liegen.
func _drop(vel: Vector3) -> void:
	mode = Mode.DROP
	remove_from_group("found_weapons")
	_body = RigidBody3D.new()
	_body.name = "MesserKoerper"
	_body.collision_layer = 0                    # hält niemanden auf
	_body.collision_mask = 1
	_body.mass = 0.25
	_body.continuous_cd = true
	_body.angular_damp = 1.5
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.035, 0.4, 0.05)
	cs.shape = box
	cs.position = Vector3(0, 0.13, 0)
	_body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.25
	_body.physics_material_override = pm
	get_parent().add_child(_body)
	_body.global_transform = Transform3D(global_basis.orthonormalized(), global_position)
	_body.linear_velocity = vel
	if vel.length() > 1.0:
		_body.angular_velocity = global_basis.x * -11.0 + Vector3(0, 3, 0)
	_fall_at = age + 4.0


func _tumble() -> void:
	if _body == null or not is_instance_valid(_body):
		_rest()
		return
	global_transform = _body.global_transform
	if _body.sleeping or age > _fall_at or _body.global_position.y < -25.0:
		_body.queue_free()
		_body = null
		if global_position.y < -25.0 and is_instance_valid(armory.player):
			lie(armory.player.global_position + Vector3(0, 0.02, 0))       # durch den Boden gefallen: vor die Füße, nie verloren
			return
		_rest()


func _rest() -> void:
	mode = Mode.REST
	add_to_group("found_weapons")


## Der Spieler nimmt es: aus einem Körper gezogen kommt noch etwas Blut mit.
func pull_out() -> void:
	if mode == Mode.STUCK and surface == "body":
		if armory.gore != null:
			armory.gore.spurt(global_position + global_basis.y * KnifeBalance.TIP * 0.7, -global_basis.y, 0.35)
		if armory.audio != null:
			armory.audio.melee_hit("stab", global_position)
		_free_hook()


func ground_spot() -> Vector3:
	if mode == Mode.REST or surface != "body" and mode == Mode.STUCK:
		return global_position
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.2, 0), global_position - Vector3(0, 4, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] + Vector3(0, 0.02, 0) if not hit.is_empty() else global_position


func _exit_tree() -> void:
	if is_queued_for_deletion():
		if mode == Mode.STUCK and surface == "body":
			_free_hook()
		if _body != null and is_instance_valid(_body):
			_body.queue_free()


# ------------------------------------------------------------------------------------------------------ Reifen

## Hat es ein Rad getroffen? Fahrbare Autos kennen ihre Räder, geparkte über ihr Modell.
static func is_tyre(col: Node, pos: Vector3) -> bool:
	if col is Vehicle:
		return _wheel_at(col as Vehicle, pos) >= 0
	if col == null or not col.has_meta("parked_car"):
		return false
	var l := (col as Node3D).to_local(pos)
	for w: Dictionary in CarModels.parts(String((col.get_meta("parked_car") as Dictionary)["model"]))["wheels"]:
		if _on_wheel(l, w["pos"], float(w["radius"])):
			return true
	return false


static func _wheel_at(v: Vehicle, pos: Vector3) -> int:
	var l := v.to_local(pos)
	for i in v.wheels.size():
		if _on_wheel(l, v.wheel_views[i].position, v.wheels[i].wheel_radius):
			return i
	return -1


static func _on_wheel(l: Vector3, at: Vector3, r: float) -> bool:
	return Vector2(l.y - at.y, l.z - at.z).length() < r + KnifeBalance.TYRE_GROW and absf(l.x) > absf(at.x) - 0.3
