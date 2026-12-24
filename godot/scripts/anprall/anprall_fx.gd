class_name AnprallFx
extends Node3D
## Klänge, Laub, Bilder an Wänden für `anprall` (docs/anprall.md): fester Vorrat, Bilder und Töne aus `tools/build_anprall.py`.

const DIR := "res://assets/audio/anprall/"
const FILES := {"laub": 3, "holz": 2, "mauer": 3, "muenzen": 2, "piep": 1}
const LEAVES := 260                      # so viele Blätter liegen höchstens da
const SHADER := "shader_type spatial;
render_mode cull_disabled;
uniform sampler2D blatt : source_color, filter_linear_mipmap;
varying vec3 ton;
void vertex() { UV.x = (UV.x + min(floor(INSTANCE_CUSTOM.z * 4.0), 3.0)) * 0.25; ton = COLOR.rgb; }       // z: bei Partikeln die Phase
void fragment() { vec4 c = texture(blatt, UV); ALBEDO = c.rgb * ton; ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.5; ROUGHNESS = 0.8; }"

var played: Array = []
var _streams := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _fall: Array[CPUParticles3D] = []
var _next_fall := 0
var _lying: MultiMesh
var _lie := 0
var _decals: Array[Decal] = []
var _tex := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 6969
	var bus := "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	for k: String in FILES:
		_streams[k] = range(int(FILES[k])).map(func(i: int) -> AudioStream: return load("%s%s_%d.wav" % [DIR, k, i]))
	for i in 6:
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		p.max_distance = 120.0
		add_child(p)
		_voices.append(p)
	for k in ["putz0", "putz1", "ziegel", "kratzer", "lack", "rinde", "delle", "flicken"]:       # jetzt laden, nicht beim ersten Aufprall
		tex(k)
		tex(k + "_n")
	var shader := Shader.new()
	shader.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("blatt", tex("laub"))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	quad.material = mat
	for i in 4:
		var c := CPUParticles3D.new()
		c.mesh = quad
		c.amount = 46
		c.lifetime = 2.6
		c.one_shot = true
		c.explosiveness = 0.55
		c.emitting = false
		c.local_coords = false
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		c.direction = Vector3.UP
		c.spread = 180.0
		c.gravity = Vector3(0, -1.9, 0)
		c.damping_min = 0.6
		c.damping_max = 1.4
		c.angular_velocity_min = -260.0
		c.angular_velocity_max = 260.0
		c.angle_max = 360.0
		c.particle_flag_rotate_y = true
		c.anim_offset_max = 1.0
		add_child(c)
		_fall.append(c)
	_lying = MultiMesh.new()
	_lying.transform_format = MultiMesh.TRANSFORM_3D
	_lying.use_custom_data = true
	_lying.use_colors = true
	var flat := PlaneMesh.new()
	flat.size = Vector2(0.11, 0.11)
	flat.material = mat
	_lying.mesh = flat
	_lying.instance_count = LEAVES
	_lying.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _lying
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-900, -20, -900), Vector3(1800, 60, 1800))
	add_child(mmi)


func tex(key: String) -> Texture2D:
	if not _tex.has(key):
		var path := "res://assets/anprall/%s.png" % key
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]


func play(key: String, at: Vector3, db := 0.0, unit := 8.0) -> void:
	played.append(key)
	if played.size() > 40:
		played.pop_front()
	if not Sfx.enabled:
		return
	var p := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	p.stream = (_streams[key] as Array)[_rng.randi() % (_streams[key] as Array).size()]
	p.global_position = at
	p.volume_db = db
	p.unit_size = unit
	p.pitch_scale = _rng.randf_range(0.92, 1.08)
	p.play()


## `count` Blätter aus einer Krone (Mitte `at`, Radius `r`) fallen; ein Teil bleibt am Boden `floor_y` liegen.
func leaves(at: Vector3, r: float, count: int, floor_y: float, tone := Color.WHITE) -> void:
	var c := _fall[_next_fall]
	_next_fall = (_next_fall + 1) % _fall.size()
	c.global_position = at
	c.emission_sphere_radius = r
	c.initial_velocity_max = 0.6 + r * 0.4
	c.lifetime = clampf(sqrt(maxf(at.y - floor_y, 0.3)) * 1.25, 0.9, 3.4)
	c.amount = clampi(count, 6, 60)
	c.color = Color(tone.r, tone.g, tone.b, 1.0)
	c.restart()
	c.emitting = true
	for i in mini(count, 40):
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * (r + 0.8)
		var tilt := Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.0, 0.3))
		_lying.set_instance_transform(_lie, Transform3D(tilt * Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * _rng.randf_range(0.7, 1.25)),
				Vector3(at.x + cos(a) * d, floor_y + 0.012 + _rng.randf() * 0.012, at.z + sin(a) * d)))
		_lying.set_instance_color(_lie, Color(tone.r, tone.g, tone.b))
		_lying.set_instance_custom_data(_lie, Color(0, 0, _rng.randf(), 0))
		_lie = (_lie + 1) % LEAVES
		_lying.visible_instance_count = maxi(_lying.visible_instance_count, _lie if _lie > 0 else LEAVES)


## Ein Bild auf einer Fläche. `normal` zeigt aus der Wand, `along` ist die Bildbreite. Der älteste weicht, wenn es zu viele werden.
func mark(key: String, at: Vector3, normal: Vector3, along: Vector3, size: Vector2, tint := Color.WHITE, order := 0.0) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex(key)
	d.texture_normal = tex(key + "_n")
	d.modulate = tint
	d.normal_fade = 0.4
	d.upper_fade = 0.02
	d.lower_fade = 0.02
	d.sorting_offset = order
	d.distance_fade_enabled = true
	d.distance_fade_begin = AnprallBalance.MARK_SEEN
	d.distance_fade_length = 12.0
	add_child(d)
	place(d, at, normal, along, size)
	_decals.append(d)
	while _decals.size() > AnprallBalance.MARKS_MAX:
		drop(_decals[0])
	return d


static func place(d: Decal, at: Vector3, normal: Vector3, along: Vector3, size: Vector2) -> void:
	var y := normal.normalized()
	var x := (along - y * along.dot(y)).normalized()
	if x.length() < 0.5:
		x = y.cross(Vector3.UP).normalized()
	d.global_transform = Transform3D(Basis(x, y, x.cross(y)), at)
	d.size = Vector3(size.x, 0.36, size.y)


func drop(d: Decal) -> void:
	_decals.erase(d)
	if is_instance_valid(d):
		d.queue_free()


func marks() -> int:
	return _decals.size()


func clear() -> void:
	for d in _decals:
		if is_instance_valid(d):
			d.queue_free()
	_decals.clear()
	_lying.visible_instance_count = 0
	_lie = 0
