extends Node3D
## Bremsspuren, Reifenrauch und Quietschen der Autos (Auftrag 67, docs/details-autos.md). Jeder radierende Reifen (`Vehicle.wheel_slip`, im Verkehr
## eine Vollbremsung) zieht seine eigene, durchgehende Spur. Alle Spuren liegen in EINEM Netz mit fester Größe (Ring aus `SEGMENTS` Vierecken, ein
## Zeichenaufruf); neue Vierecke überschreiben die ältesten, das Verblassen rechnet der Shader. Zweiräder haben ihre eigene Spur (`SkidFx`).

const SEGMENTS := 3200                   # Vierecke insgesamt, zusammen rund 900 m Reifenspur
const STEP := 0.28                       # m je Viereck
const LIFE := 100.0                      # s, davon die letzten `FADE` zum Verblassen
const FADE := 30.0
const LIFT := 0.024
const REACH := 70.0                      # m um den Spieler
const MIN := 0.12                        # darunter bleibt nichts liegen
const DARK := 0.86                       # Deckkraft bei voller Stärke
const WET := 0.75                        # so viel davon nimmt Nässe weg
const PUFFS := 6                         # Rauchquellen
const NEAR_EVERY := 0.4
const TRAFFIC_DECEL := Vector2(4.6, 7.5) # Verzögerung im Verkehr, ab der Reifen radieren (m/s²)
const SOUND := "res://assets/audio/wreck/skid_loop.wav"
const VOICES := 2                        # so viele Autos quietschen zugleich

var sys: Node
var length := 0.0                        # gelegte Spur in m (Prüfung)
var wet := 0.0
var clock := 0.0
var used := 0                            # belegte Vierecke
var smoking := 0                         # Rauchquellen, die gerade laufen
var _mesh := ArrayMesh.new()
var _mat := ShaderMaterial.new()
var _next := 0
var _tracks := {}                        # Reifen -> {at, a, b, k, way, seen}
var _frame := 0
var _puffs: Array[CPUParticles3D] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _loud: Array[float] = []
var _speeds := {}                        # Fahrzeug im Verkehr -> [Tempo, geglättete Verzögerung]
var lawn := LawnMap.new()
var _near: Array = []                    # Autos des Verkehrs in Reichweite, alle `NEAR_EVERY` s neu gesucht
var _near_t := 0.0


func setup(s: Node) -> void:
	sys = s
	build()
	lawn.setup(sys.game.world)
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _on_weather(d: Dictionary) -> void:
	wet = clampf(float(d.get("wet", 0.0)), 0.0, 1.0)


func build() -> void:
	top_level = true
	var verts := PackedVector3Array()
	verts.resize(SEGMENTS * 4)
	var custom := PackedFloat32Array()
	custom.resize(SEGMENTS * 16)
	var idx := PackedInt32Array()
	idx.resize(SEGMENTS * 6)
	for i in SEGMENTS:
		var q := i * 4
		var o := i * 6
		idx[o] = q
		idx[o + 1] = q + 1
		idx[o + 2] = q + 2
		idx[o + 3] = q
		idx[o + 4] = q + 2
		idx[o + 5] = q + 3
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_mat.shader = preload("res://shaders/skid_track.gdshader")
	_mat.set_shader_parameter("life", LIFE)
	_mat.set_shader_parameter("fade", FADE)
	_mat.render_priority = -6                # unter Rauch, Pfützen und Blut
	var mi := MeshInstance3D.new()
	mi.name = "Spuren"
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	add_child(mi)
	for i in PUFFS:
		_puffs.append(_puff())
	for i in VOICES:
		_voices.append(_voice())
		_loud.append(0.0)


func _puff() -> CPUParticles3D:
	var p := CarFx.make_smoke(self, Vector3.ZERO)
	p.name = "Reifenrauch"
	p.mesh = _smoke_mesh()
	p.amount = 64
	p.lifetime = 1.7
	var fade := Gradient.new()
	fade.set_color(0, Color(0.86, 0.87, 0.89, 0.0))
	fade.set_color(1, Color(0.9, 0.9, 0.92, 0.0))
	fade.add_point(0.12, Color(0.86, 0.87, 0.89, 0.26))
	p.color_ramp = fade
	p.emission_box_extents = Vector3(0.2, 0.05, 0.2)
	p.spread = 55.0
	p.gravity = Vector3(0.2, 0.55, 0.1)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.scale_amount_min = 0.9
	p.scale_amount_max = 1.6
	p.emitting = false
	return p


static var _veil: QuadMesh
static func _smoke_mesh() -> Mesh:
	if _veil == null:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/tire_smoke.gdshader")
		mat.set_shader_parameter("noise", CarFx.fire_noise())
		_veil = QuadMesh.new()
		_veil.size = Vector2(1.5, 1.5)
		_veil.material = mat
	return _veil


func _voice() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.unit_size = 11.0
	a.max_distance = 90.0
	a.volume_db = -60.0
	a.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	if ResourceLoader.exists(SOUND):
		var s := (load(SOUND) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		a.stream = s
	add_child(a)
	return a


func tick(delta: float) -> void:
	step(delta, sys.player_pos(), sys.game.vehicles.get_children(), sys.game.systems.get("traffic"))


## Ein Bild: `cars` = fahrbare Autos (`Vehicle`), `traffic` = Verkehrssystem oder null.
func step(delta: float, center: Vector3, cars: Array, traffic: Node) -> void:
	clock += delta
	_frame += 1
	_mat.set_shader_parameter("now", clock)
	var hot: Array = []                      # [Stärke, Ort, Tempo] je Auto, die stärksten rauchen und quietschen
	for n: Node in cars:
		if n is Vehicle and (n as Vehicle).global_position.distance_squared_to(center) < REACH * REACH:
			_car(n, hot)
	if traffic != null and bool(traffic.get("enabled")):
		_traffic(traffic, center, delta, hot)
	for key: int in _tracks.keys():
		if int(_tracks[key]["seen"]) != _frame:
			_tracks.erase(key)
	_smoke_and_sound(hot, delta)


func _car(v: Vehicle, hot: Array) -> void:
	var best := 0.0
	var where := Vector3.ZERO
	for i in v.wheels.size():
		var k: float = v.wheel_slip[i]
		if k < MIN or not v.wheels[i].is_in_contact():
			continue
		var at: Vector3 = v.wheels[i].get_contact_point()
		var wide: float = float(v.wheel_specs[i]["radius"]) * 0.58 * (1.25 if v.wheel_flat[i] else 1.0)
		_rub(v.get_instance_id() * 8 + i, at, wide, k)
		if k > best:
			best = k
			where = at
		hot.append([k, at, v.linear_velocity, -1])
	if best > 0.0:
		hot.append([best, where, v.linear_velocity, v.get_instance_id()])


## Autos des Verkehrs haben keine echten Räder: Es zählt, wie hart sie bremsen (Vollbremsung vor jemandem, Streife vor der Sperre).
func _traffic(traffic: Node, center: Vector3, delta: float, hot: Array) -> void:
	_near_t -= delta
	if _near_t <= 0.0:
		_near_t = NEAR_EVERY
		_near.clear()
		var c := Vector2(center.x, center.z)
		for b: Node3D in traffic.bodies.values():
			if is_instance_valid(b) and b.veh.pos.distance_squared_to(c) < REACH * REACH and b.veh.kind not in TrafficBalance.TWO_WHEELERS:
				_near.append(b)
	for ref: Variant in _near:
		if not is_instance_valid(ref):
			continue
		var body: Node3D = ref
		var veh: TrafficVeh = body.veh
		var id := body.get_instance_id()
		var e: Array = _speeds.get(id, [veh.speed, 0.0])
		var dec := (float(e[0]) - veh.speed) / maxf(delta, 0.001)
		e[0] = veh.speed
		e[1] = lerpf(e[1], dec, clampf(delta * 10.0, 0.0, 1.0))
		_speeds[id] = e
		var k := smoothstep(TRAFFIC_DECEL.x, TRAFFIC_DECEL.y, maxf(float(e[1]), veh.halt)) * smoothstep(1.0, 3.5, veh.speed)
		if k < MIN:
			continue
		var i := 0
		for w: Dictionary in CarModels.parts(veh.model)["wheels"] if CarModels.SPECS.has(veh.model) else []:
			var p: Vector3 = w["pos"]
			var at := body.global_transform * Vector3(p.x, 0.0, p.z)
			_rub(id * 8 + i, at, float(w["radius"]) * 0.58, k * (1.0 if bool(w["steer"]) else 0.7))
			if i == 0:
				hot.append([k, body.global_transform * Vector3(0, 0, p.z), Vector3(veh.dir.x, 0, veh.dir.y) * veh.speed, id])
			hot.append([k, at, Vector3(veh.dir.x, 0, veh.dir.y) * veh.speed, -1])
			i += 1


## Der Reifen `key` radiert mit Stärke `k` (0..1) über `at` am Boden: verlängert seine Spur oder fängt eine an.
func _rub(key: int, at: Vector3, wide: float, k: float) -> void:
	at.y += LIFT
	var t: Dictionary = _tracks.get(key, {})
	if t.is_empty() or (t["at"] as Vector3).distance_squared_to(at) > 9.0:
		_tracks[key] = {"at": at, "a": Vector3.INF, "b": Vector3.INF, "k": 0.0, "way": randf() * 50.0, "seen": _frame}
		return
	t["seen"] = _frame
	var to := at - (t["at"] as Vector3)
	var d := to.length()
	if d < STEP:
		return
	var earth := 1.0 if lawn.has(at) else 0.0
	k *= DARK * (1.0 - wet * (WET if earth == 0.0 else 0.0))
	# Quer zur Fahrt des Reifens, höchstens leicht breiter: ein quer rutschender Reifen zieht eine breite, aber keine meterbreite Spur
	var side := Vector3(-to.z, 0.0, to.x).normalized() * wide * 0.5
	if (t["a"] as Vector3) == Vector3.INF:
		t["a"] = (t["at"] as Vector3) - side
		t["b"] = (t["at"] as Vector3) + side
	var a := at - side
	var b := at + side
	_put(t["a"], t["b"], b, a, float(t["way"]), float(t["way"]) + d, float(t["k"]), k, earth)
	t["at"] = at
	t["a"] = a
	t["b"] = b
	t["k"] = k
	t["way"] = float(t["way"]) + d
	length += d


func _put(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, w0: float, w1: float, k0: float, k1: float, earth: float) -> void:
	_mesh.surface_update_vertex_region(0, _next * 48, PackedVector3Array([p0, p1, p2, p3]).to_byte_array())
	_mesh.surface_update_attribute_region(0, _next * 64, PackedFloat32Array([clock, w0, k0, earth, clock, w0, k0, earth, clock, w1, k1, earth, clock, w1, k1, earth]).to_byte_array())
	_next = (_next + 1) % SEGMENTS
	used = mini(used + 1, SEGMENTS)


func _smoke_and_sound(hot: Array, delta: float) -> void:
	hot.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var most := PUFFS if DetailsSystem.level() < 3 else 2
	var dry := 1.0 - wet * 0.85
	var n := 0
	for h: Array in hot:
		if int(h[3]) >= 0 or n >= most or float(h[0]) * dry < 0.55:
			continue
		var p := _puffs[n]
		p.global_position = (h[1] as Vector3) + Vector3(0, 0.1, 0)
		p.color = Color(1, 1, 1, remap(clampf(float(h[0]) * dry, 0.5, 1.0), 0.5, 1.0, 0.3, 1.0))
		if not p.emitting:
			p.emitting = true
		n += 1
	smoking = n
	for i in range(n, PUFFS):
		if _puffs[i].emitting:
			_puffs[i].emitting = false
	var singing: Array = hot.filter(func(h: Array) -> bool: return int(h[3]) >= 0)
	for i in VOICES:
		var a := _voices[i]
		var want := 0.0
		if i < singing.size():
			want = float(singing[i][0]) * (1.0 - wet * 0.6)
			a.global_position = singing[i][1]
		_loud[i] = move_toward(_loud[i], want, delta * (12.0 if want > _loud[i] else 6.0))
		if _loud[i] > 0.02 and a.stream != null:
			if not a.playing:
				a.play(randf() * 0.4)
			a.volume_db = lerpf(-28.0, -7.0, sqrt(_loud[i]))
			if i < singing.size():
				a.pitch_scale = 0.78 + 0.3 * clampf((singing[i][2] as Vector3).length() / 25.0, 0.0, 1.0) + 0.06 * i
		elif a.playing:
			a.stop()


## Neues Spiel: Straße wieder sauber.
func clear() -> void:
	_tracks.clear()
	_speeds.clear()
	_near_t = 0.0
	used = 0
	_next = 0
	length = 0.0
	clock += LIFE + 1.0                      # alles, was liegt, ist damit verblasst


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Bremsspuren wegwischen", func() -> String:
		clear()
		return "Straße sauber")
