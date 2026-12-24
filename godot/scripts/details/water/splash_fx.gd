class_name SplashFx
extends Node3D
## Spritzer, Ringe und Klänge am Wasser (Auftrag 67, docs/wasser.md), für Rhein und Pfützen. Alles aus festen Vorräten: Ist einer leer,
## nimmt der nächste Spritzer den ältesten. `SplashFx.current` darf fehlen (Prüfräume), die statischen Aufrufe tun dann nichts.

const B := preload("res://scripts/details/water/water_balance.gd")
const DIR := "res://assets/audio/water/"
const SOUNDS := {
	&"small": ["splash_small_0", "splash_small_1", "splash_small_2"], &"big": ["splash_big_0", "splash_big_1"],
	&"swim": ["swim_0", "swim_1", "swim_2", "swim_3"], &"bubbles": ["bubbles_0", "bubbles_1"], &"out": ["climb_out"],
	&"drive": ["puddle_drive_0", "puddle_drive_1", "puddle_drive_2"], &"step": ["puddle_step_0", "puddle_step_1", "puddle_step_2"],
	&"rail": ["../wreck/clang_0", "../wreck/clang_1", "../wreck/snap_0"],
}
## Vorräte: Zahl der Quellen, Tropfen je Quelle, Größe eines Tropfens
const POOLS := {"small": [8, 14, 0.035], "mid": [5, 40, 0.06], "big": [4, 130, 0.19], "mist": [8, 12, 0.9], "side": [14, 38, 0.028], "haze": [5, 5, 0.5]}

const FANS := 28                       # Wasserfächer der Reifen zugleich
const FAN_LIFE := 0.55                 # s, wie `LIFE` in water_fan.gdshader

static var current: SplashFx
static var _streams := {}

var _pool := {}
var _next := {}
var _rings: MultiMesh
var _ring_data: Array[Dictionary] = []
var _fans: MultiMesh
var _fan_data: Array[Dictionary] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _rng := RandomNumberGenerator.new()
var count := {"splash": 0, "ring": 0, "side": 0, "sound": 0}


func _init() -> void:
	name = "Spritzer"
	_rng.seed = 67


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	var drop := StandardMaterial3D.new()
	drop.albedo_color = Color(0.82, 0.88, 0.9)
	drop.roughness = 0.25
	drop.metallic_specular = 0.7
	drop.rim_enabled = true
	drop.rim = 0.6
	var dim := drop.duplicate() as StandardMaterial3D      # Straßenwasser: dunkler
	dim.albedo_color = Color(0.5, 0.58, 0.64, 0.62)
	dim.rim_enabled = false
	dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mist := StandardMaterial3D.new()
	mist.albedo_color = Color(0.88, 0.93, 0.96)
	mist.albedo_texture = _puff()
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.vertex_color_use_as_albedo = true
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist.roughness = 1.0
	var haze := mist.duplicate() as StandardMaterial3D
	haze.albedo_color = Color(0.4, 0.47, 0.53, 0.28)
	for key: String in POOLS:
		var list: Array[CPUParticles3D] = []
		for i in int(POOLS[key][0]):
			var p := CPUParticles3D.new()
			p.emitting = false
			p.one_shot = true
			p.amount = int(POOLS[key][1])
			p.explosiveness = 0.94
			p.local_coords = false
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var s := float(POOLS[key][2])
			if key in ["mist", "haze"]:
				var q := QuadMesh.new()
				q.size = Vector2(s, s)
				q.material = mist if key == "mist" else haze
				p.mesh = q
				p.color_ramp = _fade()
			else:
				var m := SphereMesh.new()
				m.radius = s * 0.5
				m.height = s * 1.5
				m.radial_segments = 4
				m.rings = 2
				m.material = drop if key != "side" else dim
				p.mesh = m
				p.scale_amount_curve = _shrink()
			add_child(p)
			list.append(p)
		_pool[key] = list
		_next[key] = 0
	_rings = MultiMesh.new()
	_rings.transform_format = MultiMesh.TRANSFORM_3D
	_rings.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water_ring.gdshader")
	mat.render_priority = 1
	quad.material = mat
	_rings.mesh = quad
	_rings.instance_count = B.RINGS_MAX
	_rings.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Ringe"
	mmi.multimesh = _rings
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-900, -10, -900), Vector3(1800, 20, 1800))
	add_child(mmi)
	_fans = MultiMesh.new()
	_fans.transform_format = MultiMesh.TRANSFORM_3D
	_fans.use_custom_data = true
	var fan := _fan_mesh()
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/water_fan.gdshader")
	fan.surface_set_material(0, skin)
	_fans.mesh = fan
	_fans.instance_count = FANS
	_fans.visible_instance_count = 0
	var fmi := MultiMeshInstance3D.new()
	fmi.name = "Faecher"
	fmi.multimesh = _fans
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fmi.custom_aabb = AABB(Vector3(-900, -10, -900), Vector3(1800, 20, 1800))
	add_child(fmi)
	for i in 8:
		var a := AudioStreamPlayer3D.new()
		a.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
		a.max_distance = 70.0
		a.unit_size = 7.0
		add_child(a)
		_voices.append(a)


static func _puff() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t


static func _fade() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.75))
	g.set_color(1, Color(1, 1, 1, 0.0))
	return g


static func _shrink() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.6, 0.8))
	c.add_point(Vector2(1, 0.15))
	return c


func _take(key: String) -> CPUParticles3D:
	var list: Array = _pool[key]
	var i := int(_next[key])
	_next[key] = (i + 1) % list.size()
	return list[i]


func _seen(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(at) < B.FAR


func _burst(key: String, at: Vector3, dir: Vector3, spread: float, v0: float, v1: float, life: float, box := Vector3.ZERO, scale := 1.0) -> void:
	var p := _take(key)
	p.global_position = at
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.lifetime = life
	p.gravity = Vector3(0, -9.8, 0) if key not in ["mist", "haze"] else Vector3(0, -2.2, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX if box != Vector3.ZERO else CPUParticles3D.EMISSION_SHAPE_POINT
	p.emission_box_extents = box
	p.scale_amount_min = 0.55 * scale
	p.scale_amount_max = 1.25 * scale
	if key in ["mist", "haze"]:
		p.scale_amount_min = 0.7 * scale
		p.scale_amount_max = 1.6 * scale
	p.restart()


## Etwas taucht ein: `speed` (m/s, nach unten), `mass` (kg), `size` (m, waagerecht) → klein, mittel oder groß.
static func splash(at: Vector3, speed: float, mass: float, size := 0.5) -> void:
	if current != null:
		current._splash(at, speed, mass, size)


func _splash(at: Vector3, speed: float, mass: float, size: float) -> void:
	count["splash"] += 1
	var top := Vector3(at.x, B.LEVEL + 0.03, at.z)
	var k := clampf(speed / 9.0, 0.1, 1.3)
	ring(top, size * 2.0 + 1.6 + 5.0 * k * clampf(mass / 400.0, 0.12, 1.0), clampf(0.4 + k, 0.4, 1.0))
	var loud := clampf(-14.0 + 12.0 * k + 8.0 * clampf(mass / 900.0, 0.0, 1.0), -18.0, 5.0)
	sound(&"big" if mass > 45.0 and speed > 2.0 else &"small", top, loud)
	if speed < B.SPLASH_MIN or not _seen(at):
		return
	var low := DetailsSystem.level() == 3
	var box := Vector3(size * 0.4, 0.02, size * 0.4)
	if mass < 25.0:
		_burst("small", top, Vector3.UP, 38.0, 1.2, 1.5 + 3.4 * k, 0.8, box)
		return
	foam(top, size * 1.3 + 1.4 * k, 1.0, 3.5)
	_burst("mid", top, Vector3.UP, 48.0, 1.5, 2.6 + 4.4 * k, 1.15, box)
	if not low:
		_burst("mist", top + Vector3(0, 0.2, 0), Vector3.UP, 40.0, 0.6, 1.4 + 2.4 * k, 0.9, box, 0.6 + 0.5 * k)
	if mass > 300.0:
		# Ein Wagen: erst die Wand nach außen, darüber die Fontäne, und Gischt, die stehen bleibt
		_burst("big", top, Vector3.UP, 24.0, 3.0, 5.5 + 5.5 * k, 1.9, box * 1.3)
		_burst("big", top, Vector3.UP, 66.0, 3.5, 5.5 + 4.0 * k, 1.5, box * 2.0, 0.8)
		foam(top, size * 3.0 + 3.0 * k, 1.0, 6.0)
		if not low:
			_burst("mist", top + Vector3(0, 0.5, 0), Vector3.UP, 26.0, 2.0, 4.0 + 4.5 * k, 1.6, box * 1.3, 3.0)
			_burst("mist", top + Vector3(0, 0.2, 0), Vector3.UP, 70.0, 2.0, 3.5 + 3.0 * k, 1.3, box * 2.0, 2.4)

## Wasser, das zur Seite wegspritzt (Reifen in der Pfütze): ein flacher Fächer, der oben in Tropfen zerfällt. `out` zeigt nach außen, `carry` ist
## das Fahrtempo, `length` der Weg, den das Rad bis zum nächsten Fächer zurücklegt.
static func side(at: Vector3, out: Vector3, speed: float, carry: Vector3, length := 0.8) -> void:
	if current != null:
		current._side(at, out, speed, carry, length)


func _side(at: Vector3, out: Vector3, speed: float, carry: Vector3, length: float) -> void:
	count["side"] += 1
	if not _seen(at):
		return
	var k := clampf(speed / 13.0, 0.15, 1.2)
	var x := Vector3(carry.x, 0, carry.z).normalized()
	if x == Vector3.ZERO:
		x = Vector3.UP.cross(out)
	var z := (Vector3(out.x, 0, out.z) - x * out.dot(x)).normalized()
	if z == Vector3.ZERO:
		return
	if _fan_data.size() >= FANS:
		_fan_data.pop_front()
	var over := length * 1.7                                   # überlappt, sonst sieht man die Stücke
	_fan_data.append({"xf": Transform3D(Basis(x * over, Vector3.UP, z), at - x * length * 0.5), "t": 0.0, "k": k, "r": _rng.randf(),
		"lag": minf(over / maxf(Vector2(carry.x, carry.z).length(), 1.0), 0.16)})
	var dir := (z * (1.3 + 3.0 * k) + x * 0.4 + Vector3(0, 1.0 + 2.3 * k, 0)).normalized()
	_burst("side", at + z * 0.12 + Vector3(0, 0.06, 0), dir, 14.0, 1.6 + 1.9 * k, 2.6 + 4.2 * k, 0.65, Vector3(0.3, 0.01, 0.3), 0.6 + 0.5 * k)
	if k > 0.8 and DetailsSystem.level() < 3 and _rng.randf() < 0.4:
		_burst("haze", at + z * 0.3 + Vector3(0, 0.15, 0), dir, 16.0, 0.8, 2.4, 0.4, Vector3(0.2, 0, 0.2), 1.0)


func _step_fans(delta: float) -> void:
	var i := 0
	while i < _fan_data.size():
		var d := _fan_data[i]
		d["t"] = float(d["t"]) + delta
		if float(d["t"]) > FAN_LIFE + float(d["lag"]):
			_fan_data.remove_at(i)
			continue
		_fans.set_instance_transform(i, d["xf"])
		_fans.set_instance_custom_data(i, Color(float(d["t"]), float(d["k"]), float(d["r"]), float(d["lag"])))
		i += 1
	if _fans.visible_instance_count != i:
		_fans.visible_instance_count = i


## Gitter für den Fächer: x −0,5 .. 0,5 längs, UV.y von unten nach oben; die Form macht der Shader.
static func _fan_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in 7:
		for u in 13:
			st.set_uv(Vector2(u / 12.0, v / 6.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(u / 12.0 - 0.5, 0, v / 6.0))
	for v in 6:
		for u in 12:
			var i := v * 13 + u
			for n: int in [i, i + 1, i + 14, i, i + 14, i + 13]:
				st.add_index(n)
	return st.commit()


static func drops(at: Vector3, power: float) -> void:
	if current != null and current._seen(at):
		current._burst("small", at, Vector3.UP, 55.0, 0.5, 0.9 + 1.6 * power, 0.5, Vector3(0.06, 0, 0.06), 0.55 + 0.4 * power)


static func ring(at: Vector3, size: float, strength := 0.8, time := 2.6) -> void:
	if current != null:
		current._add_ring(at, size, strength, time, 0.0)


static func foam(at: Vector3, size: float, strength := 0.9, time := 3.0) -> void:
	if current != null:
		current._add_ring(at, size, strength, time, 1.0)


func _add_ring(at: Vector3, size: float, strength: float, time: float, kind: float) -> void:
	count["ring"] += 1
	if not _seen(at):
		return
	if _ring_data.size() >= B.RINGS_MAX:
		_ring_data.pop_front()
	_ring_data.append({"at": Vector3(at.x, at.y, at.z), "size": size, "s": strength, "t": 0.0, "time": time, "kind": kind, "r": _rng.randf()})


static func sound(what: StringName, at: Vector3, db := 0.0) -> void:
	if current != null:
		current._sound(what, at, db)


func _sound(what: StringName, at: Vector3, db: float) -> void:
	count["sound"] += 1
	if not Sfx.enabled:
		return
	var list: Array = SOUNDS[what]
	var file := String(list[_rng.randi() % list.size()])
	if not _streams.has(file):
		var path := (DIR + file + ".wav").simplify_path()
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	if _streams[file] == null:
		return
	var a := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	a.stream = _streams[file]
	a.global_position = at
	a.volume_db = db
	a.pitch_scale = _rng.randf_range(0.93, 1.07)
	a.play()


func _process(delta: float) -> void:
	if not _fan_data.is_empty() or _fans.visible_instance_count > 0:
		_step_fans(delta)
	if _ring_data.is_empty():
		if _rings.visible_instance_count != 0:
			_rings.visible_instance_count = 0
		return
	var n := 0
	var i := 0
	while i < _ring_data.size():
		var d := _ring_data[i]
		d["t"] = float(d["t"]) + delta
		var age := float(d["t"]) / float(d["time"])
		if age >= 1.0:
			_ring_data.remove_at(i)
			continue
		var at: Vector3 = d["at"]
		if at.y < -1.0:                                        # im Fluss nimmt die Strömung sie mit
			at += WaterArea.flow(at) * delta
			d["at"] = at
		var grow := (1.0 - pow(1.0 - age, 2.2)) if float(d["kind"]) < 0.5 else 0.7 + 0.45 * age
		var size := maxf(float(d["size"]) * grow, 0.05)
		_rings.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size, 1, size)), at + Vector3(0, 0.004 * (n % 5), 0)))
		_rings.set_instance_custom_data(n, Color(age, float(d["s"]), float(d["kind"]), float(d["r"])))
		n += 1
		i += 1
	_rings.visible_instance_count = n


func clear() -> void:
	_ring_data.clear()
	_fan_data.clear()
