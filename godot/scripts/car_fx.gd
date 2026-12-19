class_name CarFx
extends RefCounted
## Unfallfolgen eines Autos (Auftrag 55, Strang `physics`): abfallende Teile als begrenzter Pool, Glasbruch mit Splittern, platte
## Reifen, Brand, Explosion mit Druckwelle, Tunnelblick des Fahrers. `Vehicle` ruft nur die statischen Funktionen auf;
## Zahlen in `physics_balance.gd`. Nichts hier kennt andere Systeme: Passanten, Gegenstände und Spieler werden über Gruppen
## und `has_method` angesprochen.

## Abgefallene Teile (RigidBody3D), das älteste zuerst; höchstens `PhysicsBalance.PARTS_MAX`.
static var parts: Array = []
static var _holder: Node3D
static var _tunnel_layer: CanvasLayer
static var _tunnel_rect: ColorRect
static var _tunnel_tween: Tween

const TUNNEL_SHADER := "shader_type canvas_item;\nuniform float intensity = 0.0;\nvoid fragment() {\n\tvec2 uv = UV - 0.5;\n\tfloat d = length(uv * vec2(1.0, 0.8));\n\tfloat v = smoothstep(0.16, 0.62, d) * intensity;\n\tCOLOR = vec4(0.03, 0.0, 0.0, clamp(v * 1.15, 0.0, 0.93));\n}\n"


## Ein Knoten für alles, was herumliegt (liegt neben dem Fahrzeug-Knoten, damit dessen Kinder nur Autos bleiben).
static func holder(v: Node) -> Node3D:
	if _holder != null and is_instance_valid(_holder) and _holder.is_inside_tree():
		return _holder
	var host: Node = v.get_parent()
	if host != null and host.get_parent() != null:
		host = host.get_parent()
	_holder = Node3D.new()
	_holder.name = "CarParts"
	host.add_child(_holder)
	return _holder


## Anzahl lebender Teile (für `PhysBudget`).
static func part_count() -> int:
	var n := 0
	for p in parts:
		if is_instance_valid(p):
			n += 1
	return n


# --- Glas ---

static func glass_crash(v: Vehicle, impact: float, local_pt: Vector3) -> void:
	if impact >= PhysicsBalance.GLASS_BREAK_IMPACT and v.glass_level < 2:
		v.glass_level = 2
		v.car_damage.set_glass_state(2)
		shards(v, local_pt + Vector3(0, 0.9, 0), PhysicsBalance.GLASS_SHARDS)
	elif impact >= PhysicsBalance.GLASS_CRACK_IMPACT and v.glass_level < 1:
		v.glass_level = 1
		v.car_damage.set_glass_state(1)
		shards(v, local_pt + Vector3(0, 0.9, 0), int(PhysicsBalance.GLASS_SHARDS / 3.0))


## Splitter: ein kurzer Stoß kleiner heller Plättchen, die fallen und verschwinden.
static func shards(v: Vehicle, local_pt: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = maxi(amount, 4)
	p.lifetime = 1.1
	p.explosiveness = 1.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.9, 0.95, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.75, 0.85)
	mat.emission_energy_multiplier = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder(v).add_child(p)
	p.global_position = v.to_global(local_pt)
	p.emitting = true
	v.get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)
	Sfx.play_at("hit", p.global_position, -2.0)


# --- Teile ---

static func parts_crash(v: Vehicle, impact: float, local_pt: Vector3) -> void:
	if impact >= PhysicsBalance.PART_BUMPER_IMPACT:
		if local_pt.z < -v.size.z * 0.25 and not v.lost_parts.has("bumper_f"):
			drop_part(v, "bumper_f", impact)
		elif local_pt.z > v.size.z * 0.25 and not v.lost_parts.has("bumper_r"):
			drop_part(v, "bumper_r", impact)
	if impact >= PhysicsBalance.PART_DOOR_IMPACT and absf(local_pt.x) > v.size.x * 0.3 and absf(local_pt.z) < v.size.z * 0.3:
		var kind := "door_l" if local_pt.x < 0.0 else "door_r"
		if not v.lost_parts.has(kind):
			drop_part(v, kind, impact)


## Löst ein Teil vom Auto: Die Karosserie bekommt an der Stelle eine Lücke (`CarDamage.lose_part`), das Teil fliegt als Körper davon.
static func drop_part(v: Vehicle, kind: String, impact: float) -> RigidBody3D:
	v.lost_parts[kind] = true
	v.car_damage.lose_part(kind)
	v.body_mi.mesh = v.car_damage.mesh
	var sz := v.size
	var local_pos := Vector3.ZERO
	var dims := Vector3.ONE
	var out_dir := Vector3.ZERO
	var color := Color(0.1, 0.1, 0.11)
	match kind:
		"bumper_f":
			dims = Vector3(sz.x * 0.9, 0.2, 0.3)
			local_pos = Vector3(0, v.car_damage.base_y + 0.38, -sz.z * 0.5 + 0.12)
			out_dir = Vector3(0, 0.3, -1)
		"bumper_r":
			dims = Vector3(sz.x * 0.9, 0.2, 0.3)
			local_pos = Vector3(0, v.car_damage.base_y + 0.38, sz.z * 0.5 - 0.12)
			out_dir = Vector3(0, 0.3, 1)
		_:
			var side := -1.0 if kind == "door_l" else 1.0
			dims = Vector3(0.07, 0.78, sz.z * 0.2)
			local_pos = Vector3(side * (sz.x * 0.5 - 0.04), v.car_damage.base_y + 0.82, v.car_damage.hood_back_z * 0.25 + v.car_damage.trunk_front_z * 0.25)
			out_dir = Vector3(side, 0.4, 0)
			color = v.paint_color
	var body := RigidBody3D.new()
	body.name = "Teil_" + kind
	body.mass = 14.0 if kind.begins_with("bumper") else 22.0
	body.collision_layer = PhysProps.LAYER
	body.collision_mask = 1 | 4 | PhysProps.LAYER
	body.can_sleep = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.15
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = dims
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = dims
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45 if kind.begins_with("door") else 0.8
	mat.metallic = 0.35 if kind.begins_with("door") else 0.0
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	body.add_to_group("car_parts")
	holder(v).add_child(body)
	body.global_transform = v.global_transform * Transform3D(Basis.IDENTITY, local_pos)
	var world_dir := (v.global_transform.basis * out_dir).normalized()
	body.linear_velocity = v.linear_velocity * 0.7 + world_dir * PhysicsBalance.PART_KICK * clampf(impact / 12.0, 0.6, 1.6)
	body.angular_velocity = Vector3(v._rng.randf_range(-4.0, 4.0), v._rng.randf_range(-4.0, 4.0), v._rng.randf_range(-4.0, 4.0))
	parts.append(body)
	while parts.size() > PhysicsBalance.PARTS_MAX or PhysBudget.over_budget():
		var old: Variant = parts.pop_front()
		if old != null and is_instance_valid(old):
			(old as Node).queue_free()
		if parts.is_empty():
			break
	v.get_tree().create_timer(PhysicsBalance.PART_LIFE).timeout.connect(expire_part.bind(body))
	Sfx.play_at("thud", body.global_position, 0.0)
	Events.send("car_part_lost", {"vehicle": v, "kind": kind, "pos": body.global_position})
	return body


static func expire_part(body) -> void:
	if body == null or not is_instance_valid(body):
		return
	parts.erase(body)
	var node := body as Node
	var mi := node.get_child(1) as Node3D
	if mi == null or not node.is_inside_tree():
		node.queue_free()
		return
	var tw: Tween = node.create_tween()
	tw.tween_property(mi, "scale", Vector3.ZERO, 0.8)
	tw.tween_callback(node.queue_free)


# --- Reifen ---

static func tire_crash(v: Vehicle, impact: float, local_pt: Vector3) -> void:
	if impact < PhysicsBalance.TIRE_BURST_IMPACT or v._rng.randf() >= PhysicsBalance.TIRE_BURST_CHANCE:
		return
	var best := -1
	var best_d := INF
	for i in v.wheels.size():
		if v.wheel_flat[i]:
			continue
		var wp := v.wheels[i].position
		var d := Vector2(wp.x - local_pt.x, wp.z - local_pt.z).length()
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		burst_tire(v, best)


static func burst_tire(v: Vehicle, idx: int) -> void:
	if idx < 0 or idx >= v.wheels.size() or v.wheel_flat[idx]:
		return
	v.wheel_flat[idx] = true
	(v._wheel_mi[idx] as MeshInstance3D).scale = Vector3(1.0, PhysicsBalance.TIRE_FLAT_SQUASH, 1.0)
	v.wheels[idx].suspension_stiffness *= 0.78
	Sfx.play_at("thud", v.wheels[idx].global_position, 3.0)
	Events.send("tire_burst", {"vehicle": v, "wheel": idx, "pos": v.wheels[idx].global_position})


# --- Brand und Explosion ---

static func _flame_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.7)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	mat.albedo_texture = tex
	quad.material = mat
	return quad


## Flammen und Feuerschein am Wrack: Vorn an der Haube, dazu ein flackerndes Licht.
static func make_fire(v: Vehicle) -> Dictionary:
	var fl := CPUParticles3D.new()
	fl.name = "Flammen"
	fl.position = Vector3(0, v.car_damage.hood_y + 0.15, v.car_damage.hood_back_z - 0.4)
	fl.local_coords = false
	fl.amount = 22
	fl.lifetime = 0.9
	fl.direction = Vector3.UP
	fl.spread = 18.0
	fl.initial_velocity_min = 1.0
	fl.initial_velocity_max = 2.4
	fl.gravity = Vector3(0, 1.4, 0)
	fl.scale_amount_min = 0.6
	fl.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.8))
	curve.add_point(Vector2(1, 0.15))
	fl.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.35, 0.95))
	grad.set_color(1, Color(0.9, 0.15, 0.02, 0.0))
	fl.color_ramp = grad
	fl.mesh = _flame_mesh()
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(fl)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.0, -0.6)
	light.light_color = Color(1.0, 0.55, 0.2)
	light.omni_range = 9.0
	light.light_energy = 2.2
	light.shadow_enabled = false
	v.add_child(light)
	if v.smoke == null:
		v._make_smoke()
	v.smoke.emitting = true
	v.smoke.amount = 30
	v.smoke.color_ramp.set_color(0, Color(0.1, 0.1, 0.1, 0.6))
	v.smoke.color_ramp.set_color(1, Color(0.08, 0.08, 0.08, 0.0))
	return {"flames": fl, "light": light}


## Explosion: Feuerball, Druckwelle auf alles in der Nähe, Wrack wird angehoben und schwarz.
static func explode(v: Vehicle) -> void:
	var pos := v.global_position + Vector3(0, 0.8, 0)
	var tree := v.get_tree()
	var ball := CPUParticles3D.new()
	ball.one_shot = true
	ball.amount = 44
	ball.lifetime = 1.5
	ball.explosiveness = 0.95
	ball.local_coords = false
	ball.direction = Vector3.UP
	ball.spread = 180.0
	ball.initial_velocity_min = 3.0
	ball.initial_velocity_max = 9.0
	ball.gravity = Vector3(0, 1.0, 0)
	ball.damping_min = 2.0
	ball.damping_max = 4.0
	ball.scale_amount_min = 1.6
	ball.scale_amount_max = 3.0
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	grad.set_color(1, Color(0.15, 0.1, 0.08, 0.0))
	ball.color_ramp = grad
	ball.mesh = _flame_mesh()
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder(v).add_child(ball)
	ball.global_position = pos
	ball.emitting = true
	tree.create_timer(ball.lifetime + 0.5).timeout.connect(ball.queue_free)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.3)
	flash.omni_range = 22.0
	flash.light_energy = 14.0
	holder(v).add_child(flash)
	flash.global_position = pos
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.6)
	tw.tween_callback(flash.queue_free)
	Sfx.play_at("thud", pos, 8.0)
	Sfx.play_at("hit", pos, 6.0)
	# Wrack: schwarz, angehoben
	v.car_damage.scorch()
	v.apply_central_impulse(Vector3.UP * v.mass * 2.2)
	v.apply_torque_impulse(Vector3(v._rng.randf_range(-1.0, 1.0), 0.0, v._rng.randf_range(-1.0, 1.0)) * v.mass * 0.8)
	_blast(v, pos)


## Druckwelle: Passanten werden verletzt oder erschrecken, leichte Körper und Autos fliegen, der Spieler zu Fuß bekommt Schaden.
static func _blast(v: Vehicle, pos: Vector3) -> void:
	var r := PhysicsBalance.EXPLODE_RADIUS
	var tree := v.get_tree()
	for n in tree.get_nodes_in_group("pedestrians"):
		var p := n as Node3D
		if p == null:
			continue
		var d := p.global_position.distance_to(pos)
		var dir := (p.global_position - pos)
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
		if d < r and p.has_method("take_hit"):
			var fall := 1.0 - d / r
			p.call("take_hit", dir, PhysicsBalance.EXPLODE_PED_DAMAGE * fall + 8.0, pos)
		elif d < r * 3.0 and p.has_method("panic"):
			p.call("panic", pos)
	for n in tree.get_nodes_in_group("physprops"):
		var b := n as RigidBody3D
		if b == null:
			continue
		var d := b.global_position.distance_to(pos)
		if d < r * 1.3:
			var dir := (b.global_position - pos).normalized()
			b.sleeping = false
			b.apply_central_impulse((dir + Vector3(0, 0.5, 0)).normalized() * b.mass * PhysicsBalance.EXPLODE_IMPULSE * (1.0 - d / (r * 1.3)))
	for n in tree.get_nodes_in_group("vehicles"):
		var other := n as RigidBody3D
		if other == null or other == v:
			continue
		var d := other.global_position.distance_to(pos)
		if d < r:
			var dir := (other.global_position - pos).normalized()
			other.apply_central_impulse((dir + Vector3(0, 0.3, 0)).normalized() * other.mass * 2.0 * (1.0 - d / r))
	for n in tree.get_nodes_in_group("car_parts"):
		var b := n as RigidBody3D
		if b != null and b.global_position.distance_to(pos) < r:
			b.apply_central_impulse((b.global_position - pos).normalized() * b.mass * 6.0)
	var player := tree.get_first_node_in_group("player")
	if player != null and not v.driven and player is Node3D:
		var d := (player as Node3D).global_position.distance_to(pos)
		if d < r and player.has_method("take_damage"):
			player.call("take_damage", PhysicsBalance.EXPLODE_PLAYER_DAMAGE * (1.0 - d / r) + 5.0, pos)


# --- Tunnelblick ---

## Dunkler Rand um das Bild, der nach `seconds` wieder weg ist.
static func tunnel_vision(v: Node, seconds: float) -> void:
	if _tunnel_layer == null or not is_instance_valid(_tunnel_layer):
		_tunnel_layer = CanvasLayer.new()
		_tunnel_layer.layer = 4
		_tunnel_layer.name = "Tunnelblick"
		_tunnel_rect = ColorRect.new()
		_tunnel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tunnel_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sh := Shader.new()
		sh.code = TUNNEL_SHADER
		var sm := ShaderMaterial.new()
		sm.shader = sh
		_tunnel_rect.material = sm
		_tunnel_layer.add_child(_tunnel_rect)
		v.add_child(_tunnel_layer)
	var m := _tunnel_rect.material as ShaderMaterial
	m.set_shader_parameter("intensity", 1.0)
	if _tunnel_tween != null and _tunnel_tween.is_valid():
		_tunnel_tween.kill()               # zwei Aufprälle kurz nacheinander: nicht zwei Tweens um die Helligkeit streiten lassen
	var tw := _tunnel_rect.create_tween()
	_tunnel_tween = tw
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("intensity", x), 1.0, 0.0, seconds)
