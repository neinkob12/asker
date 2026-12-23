class_name SkidFx
extends Node3D
## Rutschender Reifen (Auftrag 65): schwarze Spur auf dem Boden, Rauch und Quietschen. Gebaut für die Handbremse der Zweiräder,
## `mark` nimmt aber jeden Reifen (Ort am Boden, Breite, Stärke). Die Spur besteht aus Stücken zu `CHUNK` Vierecken, nur das letzte
## wird neu gebaut; alte Stücke verblassen und verschwinden.

const STEP := 0.22                   # m je Viereck
const CHUNK := 24
const CHUNKS := 30                   # so viele Stücke liegen höchstens
const LIFE := 45.0                   # s, davon die letzten 8 zum Verblassen
const LIFT := 0.026                  # m über der Straße (die Farbstriche liegen bis 0,02 darüber)
const WIDTH := {"motorbike": 0.13, "moped": 0.09, "bike": 0.035, "scooter": 0.03}
const SOUND := "res://assets/audio/wreck/skid_loop.wav"

var chunks: Array[Dictionary] = []   # {mi, mat, age}
var length := 0.0                    # gelegte Spur in m (Prüfung)
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _last := Vector3.INF
var _edge: Array[Vector3] = []
var _dark := 0.0
var _smoke: CPUParticles3D
var _player: AudioStreamPlayer3D
var _loud := 0.0


func _ready() -> void:
	top_level = true
	_smoke = CarFx.make_smoke(self, Vector3.ZERO)
	_smoke.name = "Reifenrauch"
	_smoke.amount = 52
	_smoke.lifetime = 1.3
	_smoke.color = Color(0.86, 0.87, 0.9, 0.34)
	_smoke.color_ramp = null
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_smoke.color_ramp = fade
	_smoke.emission_box_extents = Vector3(0.08, 0.02, 0.08)
	_smoke.spread = 40.0
	_smoke.gravity = Vector3(0.15, 0.55, 0.05)
	_smoke.initial_velocity_min = 0.4
	_smoke.initial_velocity_max = 1.1
	_smoke.emitting = false
	_player = AudioStreamPlayer3D.new()
	_player.unit_size = 9.0
	_player.max_distance = 70.0
	_player.volume_db = -60.0
	_player.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	if ResourceLoader.exists(SOUND):
		var s := (load(SOUND) as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		_player.stream = s
	add_child(_player)


## Jedes Physikbild: `w` = das gefahrene Zweirad oder null.
func follow(w: TwoWheeler, delta: float, sound: bool) -> void:
	var k := 0.0
	if w != null and w.is_on_floor():
		k = w.drift.slip(w.speed)
	if k > 0.05:
		var back := w.wheel_r.position.z if w.wheel_r != null else float(w.spec["wheelbase"]) * 0.5
		var at := w.global_transform * Vector3(0.0, 0.0, back)
		mark(at, float(WIDTH[w.kind]) * (1.0 + absf(sin(w.drift.angle)) * 0.35), k)
		_smoke.global_position = at + Vector3(0, 0.08, 0)
		_player.global_position = at
	else:
		_last = Vector3.INF
	var puff: float = k * float(w.drift.spec["smoke"]) if w != null else 0.0
	var spinning: bool = w != null and (w.drift.spin > 5.0 or absf(w.drift.angle) > 0.2)
	_smoke.emitting = puff > 0.25 and (spinning or w.speed > 9.0)
	_loud = move_toward(_loud, k if sound else 0.0, delta * (12.0 if k > _loud else 5.0))
	if _loud > 0.02 and _player.stream != null:
		if not _player.playing:
			_player.play()
		var thin := 1.0 if w == null or w.kind in ["motorbike", "moped"] else 1.35
		_player.volume_db = lerpf(-30.0, -9.0, sqrt(_loud))
		_player.pitch_scale = thin * (0.85 + 0.3 * clampf((w.speed if w != null else 3.0) / 20.0, 0.0, 1.0))
	elif _player.playing:
		_player.stop()
	_age(delta)


## Ein Reifen rutscht über `at` (Boden): verlängert die Spur oder fängt eine neue an.
func mark(at: Vector3, width: float, strength: float) -> void:
	at.y += LIFT
	if _last == Vector3.INF or _last.distance_to(at) > 2.0:
		_last = at
		_edge.clear()
		_open()
		return
	var to := at - _last
	if to.length() < STEP:
		return
	var side := Vector3(-to.z, 0.0, to.x).normalized() * width * 0.5
	var now: Array[Vector3] = [at - side, at + side]
	if _edge.is_empty():
		_edge = [_last - side, _last + side]
		_dark = 0.0
	if _verts.size() >= CHUNK * 6:
		_open()
	var a := Color(0.02, 0.02, 0.022, 0.72 * _dark)
	_dark = clampf(strength, 0.25, 1.0)
	var b := Color(0.02, 0.02, 0.022, 0.72 * _dark)
	_verts.append_array([_edge[0], _edge[1], now[1], _edge[0], now[1], now[0]])
	_cols.append_array([a, a, b, a, b, b])
	length += to.length()
	_edge = now
	_last = at
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_COLOR] = _cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var c: Dictionary = chunks.back()
	(c["mi"] as MeshInstance3D).mesh = mesh
	c["age"] = 0.0


func _open() -> void:
	_verts = PackedVector3Array()
	_cols = PackedColorArray()
	if not chunks.is_empty() and (chunks.back()["mi"] as MeshInstance3D).mesh == null:
		return
	if chunks.size() >= CHUNKS:
		(chunks.pop_front()["mi"] as Node).queue_free()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	add_child(mi)
	chunks.append({"mi": mi, "mat": mat, "age": 0.0})


func _age(delta: float) -> void:
	for i in range(chunks.size() - 1, -1, -1):
		var c := chunks[i]
		c["age"] = float(c["age"]) + delta
		var left := LIFE - float(c["age"])
		if left <= 0.0 and i < chunks.size() - 1:
			(c["mi"] as Node).queue_free()
			chunks.remove_at(i)
		elif left < 8.0:
			(c["mat"] as StandardMaterial3D).albedo_color.a = clampf(left / 8.0, 0.0, 1.0)
