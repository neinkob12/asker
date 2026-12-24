class_name Splats
extends Node3D
## Kleckse, Pfützen, Scherben und Krümel (Auftrag 69): was nach einem Wurf bleibt. Zeilen aus `ThrowList.MESS`, ein Zug für alle, Obergrenze je
## Grafikstufe (der älteste geht zuerst). An Wänden läuft Flüssiges herunter, an Autos fährt es mit, Regen wäscht es ab.

const B := preload("res://scripts/loses/loses_balance.gd")

class Splat:
	var kind := ""
	var pos := Vector3.ZERO                # Welt, oder im Raum von `on`
	var basis := Basis.IDENTITY
	var size := 0.4
	var color := Color.WHITE
	var core := Color.WHITE
	var cell := 0
	var gloss := 0.5
	var run := 0.0
	var age := 0.0
	var time := 100.0
	var on: Node3D = null                  # Auto, an dem es klebt
	var held := false
	var fade := 1.0

static var current: Splats

var list: Array[Splat] = []
var made := 0
var mm: MultiMesh
var _sys: Node
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _puffs: Array[CPUParticles3D] = []
var _next := 0


func setup(sys: Node) -> void:
	current = self
	_sys = sys
	_rng.seed = 6911
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = int(B.SPLAT_MAX[0])
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = "Kleckse"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/loses_klecks.gdshader")
	mat.set_shader_parameter("kleckse", load("res://assets/loses/kleckse.png"))
	mi.material_override = mat
	add_child(mi)
	for i in 6:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.lifetime = 0.8
		p.local_coords = false
		p.spread = 75.0
		p.gravity = Vector3(0, -9.8, 0)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.mesh = [_bit_mesh(), _drop_mesh()][i % 2]
		add_child(p)
		_puffs.append(p)


func _exit_tree() -> void:
	if current == self:
		current = null


static func _bit_mesh() -> Mesh:
	var m := PrismMesh.new()
	m.size = Vector3(1.0, 0.35, 0.8)
	m.material = _bit_material(0.6)
	return m


static func _drop_mesh() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 6
	m.rings = 3
	m.material = _bit_material(0.15)
	return m


static func _bit_material(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	return m


## Etwas zerplatzt an `pos` auf einer Fläche mit `normal`. `tint` färbt (Lack), `on`: Fahrzeug, an dem es kleben bleibt, `power` in m/s.
func burst(kind: String, pos: Vector3, normal: Vector3, tint := Color.TRANSPARENT, on: Node3D = null, power := 8.0) -> void:
	var row: Dictionary = ThrowList.MESS.get(kind, {})
	if row.is_empty():
		return
	var color: Color = row["color"] if tint.a <= 0.0 else tint
	var core: Color = row["core"] if tint.a <= 0.0 else tint.lightened(0.12)
	var bits: Array = row["bits"]
	if int(bits[0]) > 0:
		_puff(0, pos, normal, int(bits[0]), bits[1], float(bits[2]), power)
	if int(row["drops"]) > 0:
		_puff(1, pos, normal, int(row["drops"]), Color(color, 1.0), 0.014, power)
	if String(row["sound"]) != "" and LosesAudio.current != null:
		LosesAudio.current.play_at(row["sound"], pos, clampf(-6.0 + power * 0.5, -6.0, 2.0))
	if bool(row.get("floor", false)) and absf(normal.y) < 0.6:      # Trockenes hält nicht an der Wand: Es liegt darunter
		var q := PhysicsRayQueryParameters3D.create(pos + normal * 0.15, pos + normal * 0.15 + Vector3(0, -6.0, 0), 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return
		pos = hit["position"]
		normal = hit["normal"]
		on = null
	put(kind, pos, normal, color, core, on, row)
	if bool(row.get("shards", false)):
		burst("scherben", pos, normal, Color.TRANSPARENT, null, power)


func put(kind: String, pos: Vector3, normal: Vector3, color: Color, core: Color, on: Node3D, row: Dictionary) -> Splat:
	while list.size() >= int(B.SPLAT_MAX[LosesSystem.level() - 1]):
		list.pop_front()
	var s := Splat.new()
	s.kind = kind
	s.cell = (row["cell"] as Array)[_rng.randi() % (row["cell"] as Array).size()]
	s.size = float(row["size"]) * _rng.randf_range(0.85, 1.2)
	s.color = color
	s.core = core
	s.gloss = float(row["gloss"])
	s.time = float(row["time"])
	var wall := absf(normal.y) < 0.55
	s.run = float(row["run"]) if wall else 0.0
	var down := (Vector3.DOWN - normal * Vector3.DOWN.dot(normal)).normalized() if wall else Vector3(sin(made * 2.4), 0, cos(made * 2.4))
	down = (down - normal * down.dot(normal)).normalized()
	s.basis = Basis(normal.cross(down).normalized() * -1.0, normal, down)
	if s.basis.determinant() < 0.0:
		s.basis.x = -s.basis.x
	s.pos = pos + normal * (0.008 + 0.0007 * (made % 6))            # frische liegen immer etwas anders hoch: kein Flimmern
	made += 1
	if on != null and is_instance_valid(on):
		s.on = on
		s.held = true
		var inv := on.global_transform.affine_inverse()
		s.pos = inv * s.pos
		s.basis = inv.basis * s.basis
	list.append(s)
	_write_all()
	return s


func _puff(which: int, pos: Vector3, normal: Vector3, count: int, color: Color, size: float, power: float) -> void:
	_next = (_next + 2) % _puffs.size()
	var p := _puffs[_next + which]
	p.global_position = pos + normal * 0.05
	p.amount = maxi(count, 1)
	p.direction = normal
	p.color = color
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size * 1.3
	p.initial_velocity_min = 0.6 + power * 0.06
	p.initial_velocity_max = 1.6 + power * 0.24
	p.angular_velocity_max = 500.0
	p.restart()


func tick(delta: float) -> void:
	if list.is_empty():
		return
	_t += delta
	var moving := false
	for s in list:
		if s.held or s.age < B.SPLAT_RUN and s.run > 0.0:
			moving = true
			break
	if _t < 0.25 and not moving:
		return
	var dt := _t
	_t = 0.0
	var me: Vector3 = _sys.call("player_pos")
	var air: Node = _sys.get("parts").get("air")
	var rain := float(air.get("rain")) if air != null else 0.0
	for i in range(list.size() - 1, -1, -1):
		var s := list[i]
		s.age += dt * (1.0 + rain * B.RAIN_WASH)
		var gone := s.held and not is_instance_valid(s.on)
		if gone or s.age > s.time or (not s.held and s.pos.distance_squared_to(me) > B.SPLAT_RANGE * B.SPLAT_RANGE):
			list.remove_at(i)
	_write_all()


func _write_all() -> void:
	mm.visible_instance_count = mini(list.size(), mm.instance_count)
	for i in mm.visible_instance_count:
		var s := list[i]
		var p := s.pos
		var b := s.basis
		if s.held and is_instance_valid(s.on):
			var xf := s.on.global_transform
			p = xf * p
			b = xf.basis.orthonormalized() * b
		var grow := 1.0 - pow(1.0 - clampf(s.age / 0.12, 0.0, 1.0), 2.0) * 0.45
		var run := s.run * (1.0 - pow(1.0 - clampf(s.age / B.SPLAT_RUN, 0.0, 1.0), 2.0))
		var long := 1.0 + 0.8 * run
		var size := s.size * grow
		p += b.z * size * 0.4 * run
		mm.set_instance_transform(i, Transform3D(Basis(b.x * size, b.y, b.z * size * long), p))
		var fade := clampf((s.time - s.age) / minf(20.0, s.time * 0.3), 0.0, 1.0)
		mm.set_instance_color(i, Color(s.color, s.color.a * fade))
		mm.set_instance_custom_data(i, Color(s.cell + s.gloss * 0.98 * lerpf(1.0, 0.5, clampf(s.age / s.time, 0.0, 1.0)), floorf(s.core.r * 31.0) * 32.0 + floorf(s.core.g * 31.0), s.core.b, run))


func clear() -> void:
	list.clear()
	mm.visible_instance_count = 0


## Trägt dieser Fleck den Schuh (Pfütze, Ei, Farbe)? Für Schritte und Tauben.
func near(pos: Vector3, r: float) -> Splat:
	for s in list:
		if not s.held and s.pos.distance_squared_to(pos) < r * r:
			return s
	return null
