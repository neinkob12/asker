class_name Throwable
extends RigidBody3D
## Ein Ding zum Aufheben und Werfen (Auftrag 55, Strang `actions`): Flasche, Stein, Dose, Ziegel. Gruppe `throwables`, Physik-Ebene 32
## (wie die Gegenstände der Welt). Liegt es nur herum, tut es nichts; erst ein Wurf (`launch`) macht es gefährlich: Treffer an Figuren
## (Schaden, Zucken), an Autos (Beule, Scheibe springt) und an der Welt (Flaschen zersplittern über `THROW_SHATTER_SPEED`).
## Die Form- und Meshdaten stehen hier, die Zahlen in `ActionsBalance.THROW_KINDS`.

signal shattered(pos: Vector3)

var kind := "bottle"
var variant := 0
var thrown := false              # fliegt gerade (oder flog) als Wurf des Spielers
var thrower_pos := Vector3.ZERO
var age := 0.0
var hit_peds: Array = []         # wer von diesem Wurf schon getroffen wurde (nur einmal)
var broken := false
var _prev_speed := 0.0
var _sound_cd := 0.0

static var live_bursts := 0
static var _mats := {}


## Erzeugt ein Wurfding (noch nicht im Baum). Ort setzt der Aufrufer mit `global_position` nach `add_child`.
static func create(item_kind: String, item_variant := 0) -> Throwable:
	var spec: Dictionary = ActionsBalance.THROW_KINDS.get(item_kind, ActionsBalance.THROW_KINDS["bottle"])
	var t := Throwable.new()
	t.kind = item_kind if ActionsBalance.THROW_KINDS.has(item_kind) else "bottle"
	t.variant = item_variant
	t.name = "Wurf_" + t.kind
	t.mass = float(spec["mass"])
	t.collision_layer = PhysProps.LAYER
	t.collision_mask = 1 | 4 | 8 | 16 | PhysProps.LAYER
	t.contact_monitor = true
	t.max_contacts_reported = 4
	t.continuous_cd = true
	t.can_sleep = true
	t.linear_damp = 0.15
	t.angular_damp = 0.4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.5
	pm.bounce = 0.25 if t.kind != "brick" else 0.08
	t.physics_material_override = pm
	var cs := CollisionShape3D.new()
	match t.kind:
		"bottle":
			var cap := CapsuleShape3D.new()
			cap.radius = 0.034
			cap.height = 0.24
			cs.shape = cap
			cs.position = Vector3(0, 0.13, 0)
		"stone":
			var sph := SphereShape3D.new()
			sph.radius = 0.055
			cs.shape = sph
			cs.position = Vector3(0, 0.055, 0)
		"can":
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.033
			cyl.height = 0.12
			cs.shape = cyl
			cs.position = Vector3(0, 0.06, 0)
		_:
			var box := BoxShape3D.new()
			box.size = Vector3(0.21, 0.065, 0.1)
			cs.shape = box
			cs.position = Vector3(0, 0.0325, 0)
	t.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = mesh_for(t.kind, item_variant)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(mi)
	t.add_to_group("throwables")
	t.body_entered.connect(t._on_body_entered)
	return t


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
	return bool((ActionsBalance.THROW_KINDS[kind] as Dictionary)["glass"])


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


func _physics_process(delta: float) -> void:
	age += delta
	_sound_cd = maxf(_sound_cd - delta, 0.0)
	_prev_speed = linear_velocity.length()
	if (thrown and age > ActionsBalance.THROW_LIFETIME) or global_position.y < -25.0:
		queue_free()                    # Wurf zu alt, oder durch den Boden gefallen (Kachel noch nicht geladen)


func _on_body_entered(body: Node) -> void:
	if broken or not is_inside_tree():
		return
	var speed := maxf(_prev_speed, linear_velocity.length())
	if thrown:
		var ped := ActionRules.ped_of(body)
		if ped != null and not ped.dead and not hit_peds.has(ped) and speed > 3.0:
			hit_peds.append(ped)
			_hit_ped(ped, speed)
		elif body is Node and (body as Node).is_in_group("vehicles") and speed > 3.0:
			_hit_vehicle(body as Node3D, speed)
	if is_glass() and speed >= ActionsBalance.THROW_SHATTER_SPEED and (thrown or speed > ActionsBalance.THROW_SHATTER_SPEED * 1.6):
		shatter()
	elif _sound_cd <= 0.0 and speed > 1.2:
		_sound_cd = 0.2
		Sfx.play_at("click" if kind != "can" else "thud", global_position, clampf(-14.0 + speed, -14.0, -4.0))


func _hit_ped(ped: Pedestrian, speed: float) -> void:
	if ped.is_protected():
		Sfx.play_at("click", global_position, -8.0)         # Hein, der Waffenhändler und Missionsfiguren nehmen keinen Schaden
		return
	var dir := linear_velocity
	if dir.length() < 0.5:
		dir = global_position - thrower_pos
	dir.y = 0.15
	dir = dir.normalized()
	var dmg := ActionRules.throw_damage(kind, speed)
	ped.take_hit(dir, dmg, thrower_pos)
	Events.send("throwable_hit", {"ped": ped, "kind": kind, "damage": dmg, "pos": global_position, "speed": speed})
	Events.send("crime", {"kind": "assault", "pos": thrower_pos, "severity": 25})
	Sfx.play_at("hit", global_position, -4.0)


func _hit_vehicle(v: Node3D, speed: float) -> void:
	var local := v.to_local(global_position)
	if v.has_method("apply_damage"):
		v.call("apply_damage", clampf(speed * 0.12 * float((ActionsBalance.THROW_KINDS[kind] as Dictionary)["damage"]), 0.4, 4.0), local)
	var cd: Variant = v.get("car_damage")
	if cd != null and (cd as Object).has_method("set_glass_state") and local.y > 0.8 and is_glass() == false and speed > 8.0:
		(cd as Object).call("set_glass_state", 1)          # harte Dinge (Ziegel, Stein) lassen die Scheibe springen
	Events.send("throwable_hit", {"vehicle": v, "kind": kind, "pos": global_position, "speed": speed, "window": local.y > 0.8})


## Zersplittert: Scherben fliegen, ein Klang, das Ding verschwindet.
func shatter() -> void:
	if broken:
		return
	broken = true
	var pos := global_position
	Sfx.play_at("hit", pos, -8.0)
	Events.send("throwable_shattered", {"pos": pos, "kind": kind})
	shattered.emit(pos)
	if is_inside_tree():
		_burst(get_parent(), pos)
	queue_free()


func _burst(parent: Node, pos: Vector3) -> void:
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
		tree.create_timer(1.2).timeout.connect(func() -> void:
			live_bursts = maxi(live_bursts - 1, 0)
			if is_instance_valid(p):
				p.queue_free())
