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


# --- Glas (Auftrag 63: jede Scheibe für sich, `car_glass.gd`) ---

const PILES_MAX := 14               # Häufchen Glaskrümel auf der Straße, das älteste wandert weiter
static var _piles: Array = []
static var _pile_i := 0


## Unfall: Die Frontscheibe reißt vom Treffer aus, mit mehr Wucht kommen weitere Sterne dazu, bis sie aufreißt; die anderen Scheiben krümeln
## und fallen heraus, je härter der Stoß, desto weiter weg vom Treffer.
static func glass_crash(v: Vehicle, impact: float, local_pt: Vector3) -> void:
	if impact < PhysicsBalance.GLASS_CRACK_IMPACT:
		return
	var g := v.car_damage.glass
	var list := g.by_distance(local_pt + Vector3(0, 0.35, 0))
	if list.is_empty():
		return
	var over := impact - PhysicsBalance.GLASS_BREAK_IMPACT
	var reach := PhysicsBalance.GLASS_REACH + maxf(over, 0.0) * PhysicsBalance.GLASS_REACH_PER_MS
	for k in list.size():
		var d: float = list[k][0]
		var p: int = list[k][1]
		var at: Vector3 = list[k][2]
		if g.laminated(p):
			if k > 0 and (over < 0.0 or d > reach + 0.6):
				continue
			g.hit(p, at.lerp(g.center(p), v._rng.randf_range(0.2, 0.6)), 0.4 + clampf(impact - 7.0, 0.0, 12.0) * 0.045, false)
			if over >= 0.0:
				g.hit(p, g.center(p) + Vector3(v._rng.randf_range(-0.45, 0.45), 0.05, 0.0), 0.45, false)
			if impact >= PhysicsBalance.GLASS_TEAR_IMPACT:
				g.open(p)
				crumbs(v, p, 10)
		elif over >= 0.0 and (k == 0 or d < reach):
			if g.open(p):
				crumbs(v, p)
		elif k == 0:
			g.hit(p, at, 0.3, false)
	show_glass(v)
	Sfx.play_at("hit", v.global_position + Vector3.UP, -2.0)


## Ein Schuss (Weltkoordinaten): Trifft er eine Scheibe, bekommt sie ein Loch. Einscheibenglas fällt nach `GLASS_SHOTS_OPEN` Treffern heraus.
static func glass_shot(v: Vehicle, pos: Vector3, dir: Vector3) -> bool:
	var g := v.car_damage.glass
	var inv := v.body_mi.global_transform.affine_inverse()
	var d := (inv.basis * dir).normalized()
	var h := g.ray(inv * pos - d * 1.5, d)
	if h.is_empty():
		return false
	var p: int = h["pane"]
	g.hit(p, h["point"], 0.26, true)
	if not g.laminated(p) and g.shots_in(p) >= PhysicsBalance.GLASS_SHOTS_OPEN and g.open(p):
		crumbs(v, p)
	else:
		crumbs(v, p, 5, h["point"])
	show_glass(v)
	return true


## Etwas Schweres fliegt gegen das Auto: Die nächste Scheibe reißt (Frontscheibe) oder fällt heraus.
static func glass_thrown(v: Vehicle, pos: Vector3) -> void:
	var g := v.car_damage.glass
	var list := g.by_distance(v.body_mi.global_transform.affine_inverse() * pos)
	if list.is_empty() or float(list[0][0]) > 0.6:
		return
	var p: int = list[0][1]
	if g.laminated(p):
		g.hit(p, list[0][2], 0.55, false)
		crumbs(v, p, 5, list[0][2])
	elif g.open(p):
		crumbs(v, p)
	show_glass(v)


static func show_glass(v: Vehicle) -> void:
	v.glass_level = maxi(v.glass_level, v.car_damage.glass.level())
	v.car_damage.rebuild()
	v.show_body()


## Glaskrümel: Würfelchen rieseln aus der Scheibe `p`; fällt sie ganz heraus (`amount` 0), bleibt ein Häufchen auf der Straße liegen.
static func crumbs(v: Vehicle, p: int, amount := 0, at := Vector3.INF) -> void:
	if v.is_inside_tree():
		crumbs_of(v, v.car_damage.glass, v.body_mi.global_transform, holder(v), v.linear_velocity, p, amount, at)


## Dasselbe für jeden Wagenkörper, auch im Verkehr (Auftrag 67). `xf` = Lage der Karosserie, `under` = dort hängen Krümel und Häufchen.
static func crumbs_of(body: CollisionObject3D, glass: CarGlass, xf: Transform3D, under: Node, vel: Vector3, p: int, amount := 0, at := Vector3.INF) -> void:
	var e: Dictionary = glass.layout["panes"][p]
	var mid: Vector3 = e["center"] if at == Vector3.INF else at
	var basis := xf.basis
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.explosiveness = 0.92
	c.amount = amount if amount > 0 else clampi(int(float(e["area"]) * 140.0), 24, PhysicsBalance.GLASS_SHARDS)
	c.lifetime = 0.9
	c.local_coords = false
	c.mesh = crumb_mesh()
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var half := 0.03 if amount > 0 else minf(sqrt(float(e["area"])) * 0.5, 0.6)
	c.emission_box_extents = Vector3(half, half * 0.6, 0.02)
	c.direction = Vector3(0, 0.25, 1)
	c.spread = 38.0
	c.initial_velocity_min = 0.4
	c.initial_velocity_max = 2.4
	c.gravity = Vector3(0, -9.8, 0)
	c.particle_flag_rotate_y = true
	c.angular_velocity_min = -500.0
	c.angular_velocity_max = 500.0
	c.scale_amount_min = 0.7
	c.scale_amount_max = 1.6
	under.add_child(c)
	var out_dir := (basis * (e["normal"] as Vector3)).normalized()
	var side := Vector3.UP.cross(out_dir).normalized()
	if side == Vector3.ZERO:
		side = basis.x
	c.global_transform = Transform3D(Basis(side, out_dir.cross(side), out_dir), xf * mid)
	c.emitting = true
	body.get_tree().create_timer(c.lifetime + 0.4).timeout.connect(c.queue_free)
	if amount == 0:
		var foot := xf * mid + out_dir * 0.35
		_drop_pile(body, under, foot, vel * 0.25)


static func _drop_pile(body: CollisionObject3D, under: Node, from: Vector3, slip: Vector3) -> void:
	var to := from + Vector3(slip.x, 0.0, slip.z)
	var q := PhysicsRayQueryParameters3D.create(to + Vector3.UP * 0.3, to + Vector3.DOWN * 4.0, 1, [body.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return
	_piles = _piles.filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).is_inside_tree())
	var m: MeshInstance3D
	if _piles.size() < PILES_MAX:
		m = MeshInstance3D.new()
		m.name = "Glaskruemel"
		m.mesh = pile_mesh()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 35.0
		under.add_child(m)
		_piles.append(m)
	else:
		_pile_i = (_pile_i + 1) % _piles.size()
		m = _piles[_pile_i]
	m.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * randf_range(0.85, 1.25)), hit["position"])


static var _crumb: BoxMesh
static func crumb_mesh() -> BoxMesh:
	if _crumb == null:
		_crumb = BoxMesh.new()
		_crumb.size = Vector3(0.012, 0.009, 0.011)
		_crumb.material = crumb_material()
	return _crumb


static var _crumb_mat: StandardMaterial3D
static func crumb_material() -> StandardMaterial3D:
	if _crumb_mat == null:
		_crumb_mat = StandardMaterial3D.new()
		_crumb_mat.albedo_color = Color(0.62, 0.74, 0.72)
		_crumb_mat.roughness = 0.12
		_crumb_mat.metallic_specular = 0.9
	return _crumb_mat


## Ein Häufchen Krümel als ein Mesh: dicht in der Mitte, verstreut am Rand.
static var _pile: ArrayMesh
static func pile_mesh() -> ArrayMesh:
	if _pile != null:
		return _pile
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 631
	var cube := BoxMesh.new()
	cube.size = Vector3(0.013, 0.009, 0.012)
	for i in 150:
		var r := absf(rng.randfn(0.0, 0.24))
		var a := rng.randf() * TAU
		var k := rng.randf_range(0.6, 1.6)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * k)
		st.append_from(cube, 0, Transform3D(b, Vector3(cos(a) * r, 0.006, sin(a) * r * 0.7)))
	st.set_material(crumb_material())
	_pile = st.commit()
	return _pile


# --- Teile ---

## Stoßstangen. Türen, Haube und Klappe: `details/car_panels.gd` (Auftrag 67).
static func parts_crash(v: Vehicle, impact: float, local_pt: Vector3) -> void:
	if impact >= PhysicsBalance.PART_BUMPER_IMPACT:
		if local_pt.z < -v.size.z * 0.25 and not v.lost_parts.has("bumper_f"):
			drop_part(v, "bumper_f", impact)
		elif local_pt.z > v.size.z * 0.25 and not v.lost_parts.has("bumper_r"):
			drop_part(v, "bumper_r", impact)


## Löst ein Teil vom Auto: Die Karosserie bekommt an der Stelle eine Lücke (`CarDamage.lose_part`), das Teil fliegt als Körper davon.
## Türen, Haube und Klappe sind das echte Blech des Modells mit seinen Beulen (Auftrag 67), dahinter liegt ein Raum (`PanelRig`).
static func drop_part(v: Vehicle, kind: String, impact: float) -> RigidBody3D:
	var leaf: Mesh = null
	var leaf_at := Transform3D.IDENTITY
	var rig := PanelRig.of(v) if not kind.begins_with("bumper") else null
	if rig != null and rig.has(kind):
		rig._ensure([kind])
		leaf = v.car_damage.panel_meshes.get(kind)
		leaf_at = rig.leaf_transform(kind)
	v.lost_parts[kind] = true
	if rig != null:
		v.car_damage.open_parts.erase(kind)
		v.car_damage.lose_part(kind)
		rig.drop(kind)
	else:
		v.car_damage.lose_part(kind)
	v.show_body()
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
	if leaf != null:
		var box := leaf.get_aabb()
		dims = box.size.max(Vector3(0.05, 0.05, 0.05))
		local_pos = box.get_center()
		out_dir = {"hood": Vector3(0, 1.0, 0.5), "trunk": Vector3(0, 0.9, 0.7)}.get(kind, Vector3(-1.0 if kind.ends_with("l") else 1.0, 0.4, 0.2))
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
	if leaf != null:
		mi.mesh = leaf
		mi.position = -local_pos
	else:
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
	body.global_transform = (leaf_at if leaf != null else v.global_transform) * Transform3D(Basis.IDENTITY, local_pos)
	var world_dir := (v.global_transform.basis * out_dir).normalized()
	body.linear_velocity = v.linear_velocity * 0.7 + world_dir * PhysicsBalance.PART_KICK * clampf(impact / 12.0, 0.6, 1.6)
	body.angular_velocity = Vector3(v._rng.randf_range(-4.0, 4.0), v._rng.randf_range(-4.0, 4.0), v._rng.randf_range(-4.0, 4.0))
	keep_part(body, PhysicsBalance.PART_LIFE)
	Sfx.play_at("thud", body.global_position, 0.0)
	Events.send("car_part_lost", {"vehicle": v, "kind": kind, "pos": body.global_position})
	return body


## Buch über die losen Teile: Sind es zu viele, verschwindet das älteste; nach `life` Sekunden jedes.
static func keep_part(body: RigidBody3D, life: float) -> void:
	parts.append(body)
	while parts.size() > PhysicsBalance.PARTS_MAX or PhysBudget.over_budget():
		var old: Variant = parts.pop_front()
		if old != null and is_instance_valid(old):
			(old as Node).queue_free()
		if parts.is_empty():
			break
	body.get_tree().create_timer(life).timeout.connect(expire_part.bind(body))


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
	v.set_flat(idx)
	Sfx.play_at("thud", v.wheels[idx].global_position, 3.0)
	Events.send("tire_burst", {"vehicle": v, "wheel": idx, "pos": v.wheels[idx].global_position})


# --- Rauch, Brand und Explosion ---
# Alles hier hängt an einem beliebigen Knoten (Auto, geparktes Auto, Verkehr, Bus): Meshes und Materialien gibt es je einmal, das
# System `carfire` wärmt sie beim Start vor (`warm_meshes`). Echtes Licht haben höchstens `FIRE_LIGHTS_MAX` Brände (Auftrag 56).

const FIRE_AUDIO := "res://assets/audio/fire/"
static var _fx_mesh := {}
static var _fire_lights: Array = []
static var _boom_i := 0


static var _noise: NoiseTexture2D
## Kachelndes Rauschen für Flammen, Rauch und Flimmern.
static func fire_noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = 11
		n.frequency = 0.022
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 128
		_noise.height = 128
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = n
	return _noise


## Bilderbogen aus der Gassimulation (`tools/sim_fire.py`): "flamme", "knall", "qualm".
static func _sheet_mat(file: String, sheet: String, values := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	m.set_shader_parameter("sheet", load("res://assets/fire/%s.png" % sheet))
	for k: String in values:
		m.set_shader_parameter(k, values[k])
	return m


static func _shader_mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	m.set_shader_parameter("noise", fire_noise())
	return m


## Die Partikel-Meshes: "flame" (Zunge, steht auf ihrem Fuß), "smoke" (Rauchballen), "soot" (Rauch über Flammen, unten angeglüht),
## "ball" (Feuerball der Explosion), "spark" (kleiner heller Strich), "chunk" (Blechstück).
static func fx_mesh(kind: String) -> Mesh:
	if _fx_mesh.has(kind):
		return _fx_mesh[kind]
	var mat := StandardMaterial3D.new()
	var mesh: PrimitiveMesh
	if kind == "chunk":
		var box := BoxMesh.new()
		box.size = Vector3(0.22, 0.05, 0.15)
		mat.albedo_color = Color(0.06, 0.055, 0.05)
		mat.roughness = 0.9
		mesh = box
	elif kind != "spark":
		var q := QuadMesh.new()
		match kind:                                      # Maße wie das Gitter der Simulation (m); die Karten stehen auf ihrem Fuß
			"flame":
				q.size = Vector2(2.8, 4.2)
				q.center_offset = Vector3(0, 1.95, 0)
				q.material = _sheet_mat("fire", "flamme")
			"ball":
				q.size = Vector2(10.0, 9.0)
				q.center_offset = Vector3(0, 4.3, 0)
				q.material = _sheet_mat("fire", "knall", {"once": 1.0})
			_:
				q.size = Vector2(1.3, 1.3)
				q.material = _sheet_mat("fire_smoke", "qualm", {"ember": 1.0 if kind == "soot" else 0.0})
		_fx_mesh[kind] = q
		return q
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2(0.05, 0.05)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh = quad
	mesh.material = mat
	_fx_mesh[kind] = mesh
	return mesh


static func warm_meshes() -> Array:
	return [fx_mesh("flame"), fx_mesh("smoke"), fx_mesh("soot"), fx_mesh("ball"), fx_mesh("spark"), fx_mesh("chunk"), crumb_mesh(), pile_mesh()]


static func _curve(pts: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 6.0
	for p: Vector2 in pts:
		c.add_point(p)
	return c


static func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(cols.map(func(c: Array) -> float: return c[0]))
	g.colors = PackedColorArray(cols.map(func(c: Array) -> Color: return c[1]))
	return g


static func _emitter(kind: String, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.mesh = fx_mesh(kind)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.anim_offset_min = 0.0                            # Zufall je Teilchen für die Shader (INSTANCE_CUSTOM.z)
	p.anim_offset_max = 1.0
	return p


## Rauch aus der Haube; `smoke_stage` stellt ihn ein.
static func make_smoke(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var s := _emitter("smoke", 14, 2.2)
	s.name = "Rauch"
	s.position = pos
	s.spread = 16.0
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	s.emission_box_extents = Vector3(0.45, 0.02, 0.25)
	s.initial_velocity_min = 0.8
	s.initial_velocity_max = 1.6
	s.gravity = Vector3(0.25, 0.9, 0.1)
	s.angular_velocity_min = -30.0
	s.angular_velocity_max = 30.0
	s.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(1, 2.6)])
	parent.add_child(s)
	smoke_stage(s, 1)
	return s


## 1 = heller Dampf, 2 = dunkler Rauch, 3 = schwarze Säule über den Flammen.
static func smoke_stage(s: CPUParticles3D, stage: int) -> void:
	var c: Color = [Color(0.85, 0.85, 0.86, 0.5), Color(0.85, 0.85, 0.86, 0.5), Color(0.13, 0.125, 0.12, 0.72), Color(0.03, 0.028, 0.027, 0.95)][stage]
	s.amount = [18, 18, 26, 44][stage]
	s.lifetime = [2.0, 2.0, 2.6, 4.6][stage]
	s.scale_amount_min = [0.6, 0.6, 0.8, 1.3][stage]
	s.scale_amount_max = [1.1, 1.1, 1.4, 2.2][stage]
	s.color_ramp = _ramp([[0.0, Color(c, 0.0)], [0.12, c], [0.55, Color(c, c.a * (0.8 if stage == 3 else 0.6))], [1.0, Color(c, 0.0)]])
	s.mesh = fx_mesh("soot" if stage == 3 else "smoke")
	s.emitting = true


## Flammenzungen. `extent` ist die halbe Fläche, aus der es brennt (Motorraum), `size` die Größe der Zungen.
static func make_flames(parent: Node3D, pos: Vector3, extent: Vector3, size := 1.0) -> CPUParticles3D:
	var area := clampf(extent.x * extent.z * 4.0, 0.4, 5.0)
	var f := _emitter("flame", int(4.0 + area * 1.6), 1.5)      # wenige große Karten: Jede zeigt schon eine ganze Flamme
	f.name = "Flammen"
	f.position = pos
	f.spread = 10.0
	f.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = extent
	f.initial_velocity_min = 0.0
	f.initial_velocity_max = 0.15 * size
	f.gravity = Vector3.ZERO
	f.lifetime_randomness = 0.3
	f.scale_amount_min = 0.55 * size
	f.scale_amount_max = 0.95 * size
	f.preprocess = 1.0
	parent.add_child(f)
	return f


## Glut und Funken, die aus dem Feuer aufsteigen.
static func make_embers(parent: Node3D, size := 1.0) -> CPUParticles3D:
	var e := _emitter("spark", int(16 * size), 1.7)
	e.name = "Funken"
	e.spread = 32.0
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	e.emission_box_extents = Vector3(0.6, 0.2, 0.9) * size
	e.initial_velocity_min = 1.2
	e.initial_velocity_max = 3.4
	e.gravity = Vector3(0.5, 0.9, 0.2)
	e.damping_min = 0.3
	e.damping_max = 1.0
	e.lifetime_randomness = 0.6
	e.scale_amount_min = 0.35
	e.scale_amount_max = 0.9
	e.color_ramp = _ramp([[0.0, Color(1.0, 0.8, 0.4, 1.0)], [0.5, Color(1.0, 0.4, 0.08, 1.0)], [1.0, Color(0.6, 0.08, 0.0, 0.0)]])
	parent.add_child(e)
	return e


## Weißer Dampf, solange gelöscht wird.
static func make_steam(parent: Node3D, half: Vector3) -> CPUParticles3D:
	var s := _emitter("smoke", 22, 2.0)
	s.name = "Dampf"
	s.spread = 40.0
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	s.emission_box_extents = half * 0.8
	s.initial_velocity_min = 0.8
	s.initial_velocity_max = 2.2
	s.gravity = Vector3(0.4, 1.1, 0.1)
	s.scale_amount_min = 1.0
	s.scale_amount_max = 1.9
	s.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(1, 2.4)])
	s.color_ramp = _ramp([[0.0, Color(0.9, 0.91, 0.93, 0.0)], [0.15, Color(0.9, 0.91, 0.93, 0.5)], [1.0, Color(0.9, 0.91, 0.93, 0.0)]])
	s.emitting = false
	parent.add_child(s)
	return s


static var _haze_mat: ShaderMaterial
static func haze_material() -> ShaderMaterial:
	if _haze_mat == null:
		_haze_mat = _shader_mat("fire_haze")
		_haze_mat.render_priority = -20           # vor Rauch und Flammen: Das Flimmern zeigt nur, was dahinter fest steht, und stanzte sonst ein Loch in den Rauch
	return _haze_mat


## Haut aus Ruß und Glut für ein brennendes Fahrzeug; `source` = Brandherd im Raum des Netzes. `reach` stellt, wer sie anlegt.
static func burn_skin(source: Vector3) -> ShaderMaterial:
	var m := _shader_mat("car_burn")
	m.set_shader_parameter("source", source)
	return m


## Flirrende Luft über dem Feuer.
static func make_haze(parent: Node3D, half: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Flimmern"
	var q := QuadMesh.new()
	q.size = Vector2(clampf(half * 2.2, 1.8, 6.0), 3.2)
	q.material = haze_material()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Flackerlicht, wenn noch eines frei ist (sonst null: Der Brand leuchtet dann nur durch seine Flammen).
static func make_fire_light(parent: Node3D, pos: Vector3) -> OmniLight3D:
	_fire_lights = _fire_lights.filter(func(l: Variant) -> bool: return is_instance_valid(l) and (l as OmniLight3D).visible and not (l as Node).is_queued_for_deletion())
	if _fire_lights.size() >= PhysicsBalance.FIRE_LIGHTS_MAX:
		return null
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(1.0, 0.56, 0.2)
	light.omni_range = 9.0
	light.light_energy = 2.2
	light.shadow_enabled = false
	parent.add_child(light)
	_fire_lights.append(light)
	return light


## Knistern des Feuers als Schleife am Ort.
static func make_fire_sound(parent: Node3D, pos: Vector3) -> AudioStreamPlayer3D:
	var p := _player(parent, "fire_loop_0", 7.0, 45.0)
	if p != null:
		p.position = pos
		var s := (p.stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		p.stream = s
		p.play()
	return p


static func _player(parent: Node, file: String, unit: float, dist: float) -> AudioStreamPlayer3D:
	if not Sfx.enabled or not ResourceLoader.exists(FIRE_AUDIO + file + ".wav"):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = load(FIRE_AUDIO + file + ".wav")
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	p.unit_size = unit
	p.max_distance = dist
	parent.add_child(p)
	return p


## Vorwarnung kurz vor dem Knall: Druck zischt aus dem Motorraum.
static func hiss(parent: Node3D, pos: Vector3) -> void:
	var p := _player(parent, "hiss_0", 9.0, 60.0)
	if p != null:
		p.position = pos
		p.finished.connect(p.queue_free)
		p.play()


## Brand am Auto: erst schlagen Flammen vorn aus dem Motorraum, dann brennt es in der Kabine, zuletzt hinten und unter dem Wagen.
static func make_fire(v: Vehicle) -> Blaze:
	var cd := v.car_damage
	var front := -v.size.z * 0.5
	var cabin := cd.hood_back_z
	var w := v.size.x * 0.5
	var top := cd.base_y + v.size.y
	if v.smoke != null:
		v.smoke.emitting = false                         # ab jetzt raucht das Feuer
	var low := Vector3(-w, 0.0, front)
	return Blaze.start(v, [
		{"pos": Vector3(0, cd.hood_y - 0.08, (cabin + front) * 0.5), "extent": Vector3(w * 0.62, 0.04, absf(cabin - front) * 0.32), "size": 1.15,
				"zone": AABB(low, Vector3(w * 2.0, cd.hood_y + 0.5, absf(cabin - front) + 0.5))},
		{"pos": Vector3(0, lerpf(cd.hood_y, top, 0.45), cabin + v.size.z * 0.2), "extent": Vector3(w * 0.75, 0.15, v.size.z * 0.14), "size": 1.0, "after": 3.0,
				"zone": AABB(low, Vector3(w * 2.0, top, v.size.z * 0.75))},
		{"pos": Vector3(0, 0.3, v.size.z * 0.18), "extent": Vector3(w * 1.02, 0.05, v.size.z * 0.3), "size": 0.8, "after": 5.0,
				"zone": AABB(low, Vector3(w * 2.0, top, v.size.z))}],
		Vector3(0, top, cabin + 0.4))


## Ruß auf dem Lack, solange es brennt (`k` 0..1); ein eigenes Netz darüber, das Material des Autos bleibt.
static func soot(mi: MeshInstance3D, k: float) -> void:
	var m := mi.material_overlay as StandardMaterial3D
	if k <= 0.0:
		mi.material_overlay = null
		return
	if m == null:
		m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 1.0
		m.metallic_specular = 0.1
		m.grow = true                         # ein Hauch über dem Lack, sonst flimmern beide Flächen
		m.grow_amount = 0.006
		mi.material_overlay = m
	m.albedo_color = Color(0.02, 0.017, 0.015, clampf(sqrt(maxf(k, 0.0)) * 1.1, 0.0, 0.97))


## Das Auto ist ausgebrannt: Ruß statt Lack, dunkle Löcher statt Scheiben und Lampen.
static func char_car(v: Vehicle) -> void:
	soot(v.body_mi, 0.0)
	v.glass_level = 2
	v.car_damage.set_glass_state(2)
	v.car_damage.char_all(char_material(), hole_material())
	v.show_body()
	for mi in v.find_children("*", "MeshInstance3D", true, false):      # Lack, Glas, Lampen, Kennzeichen: alles verkohlt
		if (mi as MeshInstance3D).mesh != null and mi != v.body_mi and not (v.fire != null and is_instance_valid(v.fire) and v.fire.is_ancestor_of(mi)):
			(mi as MeshInstance3D).material_override = char_material()
	v._update_lights(0.0, 0.0)


## Explosion eines Autos: Aus der Karosserie werden Gerippe und Einzelteile, dann kracht es mehrmals (`CarWreck`, Ablauf in `wreck_balance.gd`).
static func explode(v: Vehicle) -> void:
	var w: CarWreck = v.burn.wreck if v.burn != null else null
	if w == null:
		w = CarWreck.new(v)
	char_car(v)
	for i in v.wheels.size():                         # Reifen sind weg, das Wrack liegt tief
		v.wheel_flat[i] = true
		v.wheel_views[i].squash(PhysicsBalance.TIRE_FLAT_SQUASH, 0.9)
	v.wreck = w
	w.strip(v)
	w.advance(v, 0.0)


## Dunkles Loch, wo Scheiben und Lampen waren.
static var _hole_mat: StandardMaterial3D
static func hole_material() -> StandardMaterial3D:
	if _hole_mat == null:
		_hole_mat = StandardMaterial3D.new()
		_hole_mat.albedo_color = Color(0.004, 0.004, 0.004)
		_hole_mat.roughness = 1.0
		_hole_mat.metallic_specular = 0.0
	return _hole_mat


static var _char_mat: StandardMaterial3D
static func char_material() -> StandardMaterial3D:
	if _char_mat == null:
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.035
		noise.fractal_octaves = 4
		var img := noise.get_seamless_image(64, 64)
		img.convert(Image.FORMAT_RGB8)
		var soot_c := Color(0.055, 0.052, 0.05)
		var rust := Color(0.15, 0.1, 0.072)
		for y in 64:
			for x in 64:
				img.set_pixel(x, y, soot_c.lerp(rust, smoothstep(0.3, 0.95, img.get_pixel(x, y).r)))
		img.generate_mipmaps()
		_char_mat = StandardMaterial3D.new()
		_char_mat.albedo_texture = ImageTexture.create_from_image(img)
		_char_mat.uv1_triplanar = true
		_char_mat.uv1_scale = Vector3.ONE * 0.6
		_char_mat.roughness = 1.0
		_char_mat.metallic_specular = 0.15
	return _char_mat


## Feuerball, schwarze Wolke, Funken, Blechstücke, Lichtblitz und Knall an einem Ort. `scale` > 1 für den Bus.
static func boom(host: Node, pos: Vector3, scale: float) -> void:
	var tree := host.get_tree()
	var all: Array = []
	var ball := _emitter("ball", 2, 64.0 / 24.0)            # die Simulation läuft mit 24 Bildern je Sekunde
	ball.spread = 90.0
	ball.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	ball.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ball.emission_box_extents = Vector3(0.9, 0.0, 0.9) * scale
	ball.initial_velocity_max = 0.4 * scale
	ball.gravity = Vector3(0.12, 0, 0.05)
	ball.scale_amount_min = 0.75 * scale
	ball.scale_amount_max = 1.1 * scale
	all.append(ball)
	var cloud := _emitter("smoke", maxi(int(30 * scale), 2), 4.2)
	cloud.spread = 70.0
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	cloud.emission_sphere_radius = 0.9 * scale
	cloud.initial_velocity_min = 1.5 * scale
	cloud.initial_velocity_max = 6.0 * scale
	cloud.gravity = Vector3(0.3, 1.9, 0.1)
	cloud.damping_min = 1.6
	cloud.damping_max = 3.0
	cloud.angular_velocity_min = -25.0
	cloud.angular_velocity_max = 25.0
	cloud.scale_amount_min = 1.8 * scale
	cloud.scale_amount_max = 3.2 * scale
	cloud.scale_amount_curve = _curve([Vector2(0, 0.5), Vector2(1, 2.0)])
	cloud.color_ramp = _ramp([[0.0, Color(0.1, 0.06, 0.03, 0.0)], [0.14, Color(0.07, 0.05, 0.04, 0.0)], [0.35, Color(0.055, 0.05, 0.047, 0.75)], [0.6, Color(0.06, 0.055, 0.05, 0.6)], [1.0, Color(0.08, 0.08, 0.08, 0.0)]])
	all.append(cloud)
	var sparks := _emitter("spark", maxi(int(60 * scale), 2), 1.3)
	sparks.spread = 85.0
	sparks.initial_velocity_min = 6.0
	sparks.initial_velocity_max = 17.0
	sparks.gravity = Vector3(0, -14.0, 0)
	sparks.scale_amount_min = 0.35
	sparks.scale_amount_max = 0.9
	sparks.color_ramp = _ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [0.7, Color(1.0, 0.45, 0.1, 0.9)], [1.0, Color(0.6, 0.1, 0.0, 0.0)]])
	all.append(sparks)
	var chunks := _emitter("chunk", maxi(int(16 * scale), 2), 1.6)
	chunks.spread = 75.0
	chunks.initial_velocity_min = 5.0
	chunks.initial_velocity_max = 12.0
	chunks.gravity = Vector3(0, -12.0, 0)
	chunks.particle_flag_rotate_y = true
	chunks.angular_velocity_min = -700.0
	chunks.angular_velocity_max = 700.0
	chunks.scale_amount_min = 0.5
	chunks.scale_amount_max = 1.5
	all.append(chunks)
	for p: CPUParticles3D in all:
		p.one_shot = true
		p.explosiveness = 0.96
		host.add_child(p)
		p.global_position = pos + Vector3(0, (-0.7 if p == ball else (0.7 * scale if p == cloud else 0.0)), 0)
		p.emitting = true
		tree.create_timer(p.lifetime * 2.0 + 0.5).timeout.connect(p.queue_free)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.68, 0.32)
	flash.omni_range = 26.0
	flash.light_energy = 16.0 * minf(scale, 1.2)
	flash.shadow_enabled = false
	host.add_child(flash)
	flash.global_position = pos + Vector3(0, 1.0, 0)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.55)
	tw.tween_callback(flash.queue_free)
	_boom_i += 1
	var snd := _player(host, "explosion_%d" % (_boom_i % 2), 30.0, 420.0)
	if snd != null:
		snd.global_position = pos
		snd.volume_db = 4.0 + 14.0 * (minf(scale, 1.0) - 1.0)
		snd.pitch_scale = clampf(1.0 / sqrt(maxf(scale, 0.2)), 0.85, 1.5)      # kleine Knalle klingen heller
		snd.finished.connect(snd.queue_free)
		snd.play()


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
