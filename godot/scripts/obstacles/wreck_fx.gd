class_name WreckFx
extends Node3D
## Töne, Funken, Splitter und herausfallender Kram für demolierte Straßendinge (Auftrag 65, docs/hindernisse.md).
## Fester Vorrat: nichts entsteht mitten im Aufprall außer ein paar Netzen für den Kram. Klänge aus `tools/build_wreck_audio.py`.

const DIR := "res://assets/audio/wreck/"
const FILES := {"snap": 2, "creak": 2, "clang": 3, "dent": 2, "glass": 2, "buzz": 3, "crunch": 3, "scrape": 2}
const VOICES := 8
const BURSTS := 4
const SCATTER_MAX := 60                  # so viel Kram liegt höchstens herum

var played: Array = []                   # die letzten Klänge (Prüfungen)
var _streams := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _last := {}
var _sparks: Array[CPUParticles3D] = []
var _spark := 0
var _chips: CPUParticles3D
var _flash: OmniLight3D
var _flash_t := 0.0
var _bits: Array = []                    # {node, v, spin, floor, t}: Kram im Flug oder am Boden
var _rng := RandomNumberGenerator.new()
static var _letter: ArrayMesh


func _ready() -> void:
	_rng.seed = 6514
	for k: String in FILES:
		var list: Array = []
		for i in int(FILES[k]):
			var path := "%s%s_%d.wav" % [DIR, k, i]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[k] = list
	var bus := "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		p.max_distance = 140.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_voices.append(p)
	for i in BURSTS:
		var s := CPUParticles3D.new()
		s.amount = 26
		s.lifetime = 0.55
		s.one_shot = true
		s.explosiveness = 0.92
		s.emitting = false
		s.local_coords = false
		s.mesh = _spark_mesh()
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.particle_flag_align_y = true
		s.direction = Vector3.UP
		s.spread = 70.0
		s.initial_velocity_min = 1.5
		s.initial_velocity_max = 5.5
		s.gravity = Vector3(0, -9.0, 0)
		s.scale_amount_min = 0.5
		s.scale_amount_max = 1.2
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.95, 0.7))
		g.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
		s.color_ramp = g
		add_child(s)
		_sparks.append(s)
	_chips = CPUParticles3D.new()
	_chips.amount = 34
	_chips.lifetime = 0.9
	_chips.one_shot = true
	_chips.explosiveness = 0.97
	_chips.emitting = false
	_chips.local_coords = false
	_chips.mesh = _chip_mesh()
	_chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chips.direction = Vector3.UP
	_chips.spread = 80.0
	_chips.initial_velocity_min = 1.0
	_chips.initial_velocity_max = 4.0
	_chips.gravity = Vector3(0, -9.8, 0)
	_chips.angular_velocity_min = -500.0
	_chips.angular_velocity_max = 500.0
	_chips.particle_flag_rotate_y = true
	_chips.scale_amount_min = 0.4
	add_child(_chips)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(0.7, 0.82, 1.0)
	_flash.omni_range = 4.5
	_flash.visible = false
	add_child(_flash)


func play(key: String, at: Vector3, db := 0.0, unit := 9.0) -> void:
	played.append(key)
	if played.size() > 40:
		played.pop_front()
	var list: Array = _streams.get(key, [])
	if list.is_empty() or not Sfx.enabled:
		return
	var i := _rng.randi() % list.size()
	if list.size() > 1 and i == int(_last.get(key, -1)):
		i = (i + 1) % list.size()
	_last[key] = i
	var p := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	p.stream = list[i]
	p.global_position = at
	p.unit_size = unit
	p.volume_db = db + _rng.randf_range(-1.0, 1.0)
	p.pitch_scale = _rng.randf_range(0.92, 1.08)
	p.play()


func sparks(at: Vector3, dir := Vector3.UP, strong := 1.0) -> void:
	var s := _sparks[_spark]
	_spark = (_spark + 1) % _sparks.size()
	s.global_position = at
	s.direction = dir
	s.initial_velocity_max = 5.5 * strong
	s.restart()
	s.emitting = true


## Kurzschluss am Stumpf: Funken, Knistern, ein Lichtblitz.
func buzz(at: Vector3, strong := 1.0) -> void:
	sparks(at, Vector3.UP, 0.75 * strong)
	play("buzz", at, -4.0 + 3.0 * strong, 5.0)
	_flash.global_position = at + Vector3(0, 0.15, 0)
	_flash.light_energy = 2.2 * strong
	_flash.visible = true
	_flash_t = 0.07


## Glas zerspringt: Splitter fliegen, ein Rest bleibt liegen (gibt ihn zurück, der Aufrufer räumt ihn weg).
func glass(at: Vector3, floor_y: float) -> MeshInstance3D:
	_chips.global_position = at
	_chips.restart()
	_chips.emitting = true
	play("glass", at, 0.0, 10.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _pile_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	add_child(mi)
	mi.global_position = Vector3(at.x, floor_y + 0.006, at.z)
	mi.rotation.y = _rng.randf() * TAU
	return mi


func scatter(list: Array, at: Vector3, vel: Vector3) -> void:
	for e: Array in list:
		var mesh: Mesh = e[0] if e[0] is Mesh else _letter_mesh() if e[0] is String and e[0] == "letter" else (FindsModels.mesh_of(e[0]) if FindsModels.parts.has(e[0]) else null)
		if mesh == null:
			continue
		for i in int(e[1]):
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 60.0
			add_child(mi)
			mi.global_position = at + Vector3(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.12, 0.12))
			mi.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0)
			var spread := 1.0 + vel.length() * 0.14
			var v := vel * _rng.randf_range(0.25, 0.7) + Vector3(_rng.randf_range(-1, 1) * spread, _rng.randf_range(0.8, 2.6), _rng.randf_range(-1, 1) * spread)
			var end := at + v * 0.7
			_bits.append({"node": mi, "v": v, "spin": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-5, 5), _rng.randf_range(-9, 9)), "floor": floor_under(end, at.y), "down": false})
	while _bits.size() > SCATTER_MAX:
		var old: Dictionary = _bits.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node).queue_free()


func floor_under(p: Vector3, near: float) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, near + 0.6, p.z), Vector3(p.x, near - 3.0, p.z), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else near - 0.8


func clear() -> void:
	for b in _bits:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
	_bits.clear()


func _process(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
	for b: Dictionary in _bits:
		if b["down"]:
			continue
		var n: MeshInstance3D = b["node"]
		var v: Vector3 = b["v"]
		v.y -= 9.8 * delta
		v *= exp(-0.9 * delta)
		b["v"] = v
		n.global_position += v * delta
		n.rotation += (b["spin"] as Vector3) * delta
		if n.global_position.y <= float(b["floor"]) + 0.012 and v.y < 0.0:
			n.global_position.y = float(b["floor"]) + 0.012
			n.rotation = Vector3(0, n.rotation.y, 0)
			b["down"] = true


# ------------------------------------------------------------------------------------------------------ Netze

static func _plain(color: Color, rough: float, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = glow > 0.0
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func _spark_mesh() -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(0.007, 0.06, 0.007)
	b.material = _plain(Color(1.6, 1.4, 1.0), 1.0, 1.0)
	return b


static func _glass_material() -> StandardMaterial3D:
	var m := _plain(Color(0.80, 0.86, 0.84), 0.12)
	m.metallic_specular = 0.9
	return m


static func _chip_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_glass_material())
	st.set_normal(Vector3.UP)
	for p: Vector3 in [Vector3(-0.022, 0, -0.012), Vector3(0.024, 0, -0.004), Vector3(0.002, 0.004, 0.026)]:
		st.add_vertex(p)
	return st.commit()


## Scherben am Boden: ein Haufen in der Mitte, einzelne weiter draußen.
static func _pile_mesh() -> Mesh:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_glass_material())
	for i in 46:
		var a := r.randf() * TAU
		var d := pow(r.randf(), 1.6) * 0.75
		var c := Vector3(cos(a) * d, r.randf_range(0.0, 0.015), sin(a) * d)
		var s := r.randf_range(0.012, 0.045)
		var tilt := Vector3(r.randf_range(-0.4, 0.4), 1, r.randf_range(-0.4, 0.4)).normalized()
		st.set_normal(tilt)
		for k in 3:
			var w := a + TAU * k / 3.0 + r.randf_range(-0.5, 0.5)
			st.add_vertex(c + Vector3(cos(w) * s, r.randf_range(0, 0.012), sin(w) * s * 0.7))
	return st.commit()


static func _letter_mesh() -> Mesh:
	if _letter == null:
		var r := RandomNumberGenerator.new()
		r.seed = 3
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var m := _plain(Color.WHITE, 0.9)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		st.set_material(m)
		var quad := func(x0: float, z0: float, x1: float, z1: float, y: float, c: Color) -> void:
			st.set_color(c)
			st.set_normal(Vector3.UP)
			for p: Vector3 in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
				st.add_vertex(p)
		quad.call(-0.11, -0.055, 0.11, 0.055, 0.0, Color(0.90, 0.88, 0.82))
		quad.call(0.07, -0.045, 0.10, -0.01, 0.001, Color(0.62, 0.30, 0.22))       # Marke
		quad.call(-0.03, 0.0, 0.05, 0.004, 0.001, Color(0.25, 0.25, 0.3))          # Anschrift
		quad.call(-0.03, 0.014, 0.035, 0.018, 0.001, Color(0.25, 0.25, 0.3))
		_letter = st.commit()
	return _letter
