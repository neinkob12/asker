class_name Throwable
extends RigidBody3D
## Ein Ding zum Aufheben und Werfen (Auftrag 55, Strang `actions`), Gruppe `throwables`, Physik-Ebene 32 (wie die Gegenstände der Welt).
## Liegt es nur herum, tut es nichts; erst ein Wurf (`launch`) macht es gefährlich: Treffer an Figuren (Schaden, Zucken, Ärger), an Autos
## (Beule, Scheibe springt, Fleck) und an der Welt. Auftrag 69: Alle Arten mit Masse, Klang, Bruch und Wirkung stehen in `ThrowList.ITEMS`.

signal shattered(pos: Vector3)

var kind := "bottle"
var variant := 0
var thrown := false              # fliegt gerade (oder flog) als Wurf des Spielers
var thrower_pos := Vector3.ZERO
var age := 0.0
var hit_peds: Array = []         # wer von diesem Wurf schon getroffen wurde (nur einmal)
var broken := false
var spec := {}
var stays := false               # ein Körper, den ein anderes System aufräumt (`lots`)
var _prev_speed := 0.0
var _prev_velocity := Vector3.ZERO
var _sound_cd := 0.0
var _last_at := Vector3.ZERO

static var live_bursts := 0
static var _mats := {}


## Erzeugt ein Wurfding (noch nicht im Baum). Ort setzt der Aufrufer mit `global_position` nach `add_child`.
static func create(item_kind: String, item_variant := 0) -> Throwable:
	var t := Throwable.new()
	t.kind = item_kind if ThrowList.has(item_kind) else "bottle"
	t.spec = ThrowList.item(t.kind)
	t.variant = item_variant
	t.name = "Wurf_" + t.kind
	t.mass = float(t.spec["mass"])
	t.collision_layer = PhysProps.LAYER
	t.collision_mask = 1 | 4 | 8 | 16 | PhysProps.LAYER
	t.contact_monitor = true
	t.max_contacts_reported = 4
	t.continuous_cd = true
	t.can_sleep = true
	t.linear_damp = 0.15
	t.angular_damp = float(t.spec["roll"]) if float(t.spec["roll"]) > 0.0 else 0.4
	if ActionsBalance.THROW_KINDS.has(t.kind):
		t.angular_damp = 0.4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6 if t.kind == "ball" else 0.5
	pm.bounce = float(t.spec["bounce"])
	t.physics_material_override = pm
	t.add_child(_collider(t.spec["shape"]))
	t.add_child(view_of(t.kind, item_variant))
	t.add_to_group("throwables")
	t.body_entered.connect(t._on_body_entered)
	return t


static func _collider(form: Array) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	match String(form[0]):
		"rod":
			if float(form[2]) > float(form[1]) * 5.0:                 # Flaschen: Kapsel, sie rutschen nicht auf der Kante
				var cap := CapsuleShape3D.new()
				cap.radius = float(form[1])
				cap.height = float(form[2])
				cs.shape = cap
			else:
				var cyl := CylinderShape3D.new()
				cyl.radius = float(form[1])
				cyl.height = float(form[2])
				cs.shape = cyl
			cs.position.y = float(form[2]) * 0.5
		"ball":
			var sph := SphereShape3D.new()
			sph.radius = float(form[1])
			cs.shape = sph
			cs.position.y = float(form[1])
		_:
			var box := BoxShape3D.new()
			box.size = (form[1] as Vector3) * 2.0
			cs.shape = box
			cs.position.y = (form[1] as Vector3).y
	return cs


## Fertiges Bild eines Wurfdings (am Boden und in der Hand gleich).
static func view_of(item_kind: String, item_variant := 0) -> MeshInstance3D:
	if item_kind == "bottle":
		return BottleView.create(item_variant)
	var view := String(ThrowList.item(item_kind)["view"])
	if view != "":
		return LosesModels.create(view, item_variant)
	var mi := ItemView.create(String({"stone": "stein", "can": "dose"}.get(item_kind, "ziegel")), mesh_for(item_kind, item_variant))      # Auftrag 58
	mi.position.y = mesh_lift(item_kind)
	return mi


static func mesh_for(item_kind: String, item_variant := 0) -> Mesh:
	match item_kind:
		"bottle":
			return PhysProps.bottle_mesh(item_variant)
		"stone":
			var s := SphereMesh.new()
			s.radius = 0.055
			s.height = 0.1
			s.radial_segments = 8
			s.rings = 4
			s.material = _mat("stone", Color(0.42, 0.41, 0.4), 0.95)
			return s
		"can":
			var c := CylinderMesh.new()
			c.top_radius = 0.033
			c.bottom_radius = 0.033
			c.height = 0.12
			c.radial_segments = 8
			c.material = _mat("can", Color(0.72, 0.74, 0.78), 0.4, 0.7)
			return c
	var b := BoxMesh.new()
	b.size = Vector3(0.21, 0.065, 0.1)
	b.material = _mat("brick", Color(0.55, 0.24, 0.18), 0.9)
	return b


## Dose, Stein und Ziegel sind um ihre Mitte modelliert, der Körper steht auf dem Boden (vorher steckten sie zur Hälfte darin).
static func mesh_lift(item_kind: String) -> float:
	return float({"stone": 0.05, "can": 0.06, "brick": 0.0325}.get(item_kind, 0.0))


static func _mat(key: String, color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


func is_glass() -> bool:
	return bool(spec.get("glass", false))


## Bricht das Ding bei diesem Tempo?
func would_break(speed: float) -> bool:
	var at := float(spec["breaks"])
	return at > 0.0 and speed >= at and (thrown or speed > at * 1.6)


## Der Wurf: Geschwindigkeit setzen, leicht drehen, scharf schalten.
func launch(velocity_vec: Vector3, from_pos: Vector3, spin_seed := 1) -> void:
	thrown = true
	thrower_pos = from_pos
	age = 0.0
	hit_peds.clear()
	sleeping = false
	linear_velocity = velocity_vec
	var r := RandomNumberGenerator.new()
	r.seed = spin_seed
	angular_velocity = Vector3(r.randf_range(-9.0, 9.0), r.randf_range(-4.0, 4.0), r.randf_range(-9.0, 9.0))
	_prev_speed = velocity_vec.length()
	_prev_velocity = velocity_vec
	_last_at = global_position
	if Shot.cabin_at(get_tree(), global_position) != null:
		collision_mask &= ~4                          # an Bord: Der Wagenkasten ist ein voller Quader, die Wände prüft `ThrowHit.in_cabin`


func _physics_process(delta: float) -> void:
	age += delta
	_sound_cd = maxf(_sound_cd - delta, 0.0)
	_prev_speed = linear_velocity.length()
	_prev_velocity = linear_velocity
	if thrown and spec.has("glide") and not sleeping:
		_glide(delta)
	if thrown and not freeze and global_position != _last_at:
		var end := ThrowHit.in_cabin(self, _last_at, global_position, hit_peds, kind, ActionRules.throw_damage(kind, _prev_speed), thrower_pos)
		_last_at = global_position
		if end and would_break(_prev_speed):
			shatter()
			return
	if (thrown and age > ActionsBalance.THROW_LIFETIME) or global_position.y < -25.0:
		queue_free()                    # Wurf zu alt, oder durch den Boden gefallen (Kachel noch nicht geladen)


## Papierflieger: Die Nase folgt dem Flug, der Auftrieb trägt ihn, bis er langsam wird, dann sticht er herunter. Der Wind schiebt mit.
func _glide(delta: float) -> void:
	var v := linear_velocity
	var speed := v.length()
	if get_contact_count() > 0 or speed < 0.4:
		gravity_scale = 1.0
		return
	gravity_scale = 0.0
	var dir := v / speed
	var lift := clampf(speed / 6.5, 0.0, 1.15)
	v += Vector3(0, -9.8 * (1.0 - lift * lift) - 0.55, 0) * delta
	v -= dir * speed * speed * 0.013 * delta
	var turn := (0.22 if variant % 2 == 0 else -0.22) + sin(age * 1.7 + variant) * 0.25
	v = v.rotated(Vector3.UP, turn * delta)
	var air: Node = AirField.current
	if air != null:
		var w: Vector3 = air.call("flow", global_position)
		v += Vector3(w.x - v.x, w.y, w.z - v.z).limit_length(6.0) * 0.12 * delta * (1.0 if w.length() > 1.0 else 0.0)
	linear_velocity = v
	angular_velocity = Vector3.ZERO
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() > 0.5:
		global_basis = global_basis.orthonormalized().slerp(Basis(side, side.cross(dir), -dir).rotated(dir, -turn * 1.4), minf(delta * 9.0, 1.0))


func _on_body_entered(body: Node) -> void:
	if broken or not is_inside_tree():
		return
	var speed := maxf(_prev_speed, linear_velocity.length())
	var touch := _touch(body)
	if thrown:
		var ped := ActionRules.ped_of(body)
		if ped != null and not ped.dead and not hit_peds.has(ped) and speed > 3.0:
			hit_peds.append(ped)
			_hit_ped(ped, speed)
		elif body.is_in_group("vehicles") and speed > 3.0:
			_hit_vehicle(body as Node3D, speed)
		elif body is StaticBody3D and speed > 6.0:             # Auftrag 67 (`details`): ein Wurf ins Fenster
			Events.send("glass_hit", {"pos": global_position, "dir": _prev_velocity, "source": "throw", "player": true, "claimed": false})
	if would_break(speed):
		shatter(touch, speed)
	elif speed > 0.9:
		if touch["surface"] == "earth" and not freeze:
			linear_velocity *= 0.55                             # Wiese und Erde schlucken den Sprung
		if _sound_cd <= 0.0:
			_sound_cd = 0.12
			if LosesAudio.current != null:
				LosesAudio.current.impact(String(spec["sound"]), global_position, speed, touch["surface"])
			elif speed > 1.2:
				Sfx.play_at("click" if kind != "can" else "thud", global_position, clampf(-14.0 + speed, -14.0, -4.0))
		if thrown and speed > 3.0:
			Events.send("throwable_landed", {"pos": global_position, "kind": kind, "speed": speed, "surface": touch["surface"], "body": self})


## Wo und worauf es aufgeschlagen ist: {pos, normal, surface, node}.
func _touch(body: Node) -> Dictionary:
	var dir := _prev_velocity.normalized() if _prev_velocity.length() > 0.3 else Vector3.DOWN
	var mid := global_transform * Vector3(0, ThrowList.half_height(kind), 0)
	var out := {"pos": mid, "normal": -dir, "surface": "stone", "node": body}
	var q := PhysicsRayQueryParameters3D.create(mid - dir * 0.5, mid + dir * 0.6, 1 | 4 | PhysProps.LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() and dir.y < 0.0:
		q.from = mid + Vector3(0, 0.2, 0)
		q.to = mid + Vector3(0, -0.5, 0)
		hit = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit["collider"] == body:
		out["pos"] = hit["position"]
		out["normal"] = hit["normal"]
		out["surface"] = ShotSurface.of(hit)
	return out


func _hit_ped(ped: Pedestrian, speed: float) -> void:
	ThrowHit.hit_ped(ped, kind, mass * speed, ActionRules.throw_damage(kind, speed), linear_velocity, global_position, thrower_pos, speed)


func _hit_vehicle(v: Node3D, speed: float) -> void:
	# harte Dinge (Ziegel, Stein) lassen die Scheibe springen, eine Flasche nicht
	var hard := not is_glass() and speed > 8.0 and mass * speed > 3.5 and not bool(spec.get("soft", false))
	var harm := float(spec["damage"])
	ThrowHit.hit_vehicle(v, kind, clampf(speed * 0.12 * harm, 0.4 if harm > 0.2 else 0.0, 4.0), hard, global_position, speed)


## Zersplittert, zerplatzt, reißt auf: Reste fliegen, ein Klang, der Fleck bleibt, das Ding verschwindet (oder ist danach leer).
func shatter(touch := {}, speed := 8.0) -> void:
	if broken:
		return
	broken = true
	var pos := global_position
	var at: Vector3 = touch.get("pos", pos)
	var normal: Vector3 = touch.get("normal", Vector3.UP)
	var on := touch.get("node") as Node3D
	var mess := String(spec.get("mess", "scherben"))
	if is_glass() or LosesAudio.current == null:
		Sfx.play_at("hit", pos, -8.0)
	if LosesAudio.current != null:
		LosesAudio.current.impact(String(spec["sound"]), pos, speed, String(touch.get("surface", "")))
	Events.send("throwable_shattered", {"pos": pos, "kind": kind, "mess": mess, "surface": touch.get("surface", ""), "node": on})
	shattered.emit(pos)
	if is_inside_tree():
		if Splats.current != null:
			var sticks := on != null and (on.is_in_group("vehicles") or on.is_in_group("trams"))
			if on is Pedestrian or on is PhysicalBone3D:
				Splats.current.burst(mess, at, normal if normal.y > -0.5 else Vector3.UP, _tint(), null, speed)
			else:
				Splats.current.burst(mess, at, normal, _tint(), on if sticks else null, speed)
		elif is_glass():
			burst(get_parent(), pos)
		if spec.has("leaves"):
			_leave.call_deferred(get_parent(), String(spec["leaves"]), variant, global_transform, _prev_velocity)
	queue_free()


func _tint() -> Color:
	return LosesModels.paint_color(variant) if kind == "paint" else Color.TRANSPARENT


## Was nach dem Bruch übrig bleibt (leere Dose, leerer Becher), springt noch ein Stück weiter.
static func _leave(parent: Node, what: String, look: int, xf: Transform3D, vel: Vector3) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var t := Throwable.create(what, look)
	parent.add_child(t)
	t.global_transform = xf
	t.linear_velocity = -vel * 0.12 + Vector3(0, 1.2, 0)
	t.angular_velocity = Vector3(6, 2, 5)
	t.thrown = true


static func burst(parent: Node, pos: Vector3) -> void:
	if Splats.current != null:
		Splats.current.burst("scherben", pos, Vector3.UP)
		return
	if parent == null or live_bursts >= 6:
		return
	live_bursts += 1
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 16
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -9.8, 0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.004, 0.02)
	bm.material = _mat("glass", Color(0.72, 0.86, 0.8), 0.15, 0.1)
	p.mesh = bm
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tree := parent.get_tree()
	if tree != null:
		var burst_id := p.get_instance_id()
		tree.create_timer(1.2).timeout.connect(func() -> void:
			live_bursts = maxi(live_bursts - 1, 0)
			var puff := instance_from_id(burst_id) as Node
			if puff != null:
				puff.queue_free())
