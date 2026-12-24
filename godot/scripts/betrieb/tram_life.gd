extends Node3D
## Kleinkram an der Bahn (Auftrag 69, docs/betrieb.md): Funken am Fahrdraht (nachts und bei Nässe viel öfter), die Schienen summen vor dem Zug her, Tauben fliegen
## auf, der Fahrtwind reißt Staub und Laub mit. Liest nur die Simulation der Bahn.

const B := preload("res://scripts/betrieb/betrieb_balance.gd")
const WIRE := 5.52
const POOL := 3

var sys: BetriebSystem
var stats := {"sparks": 0, "birds": 0, "hum": 0.0}
var _tram: Node
var _fx: Array = []                      # {node, light, parts, t}
var _hum: AudioStreamPlayer3D
var _wind: GPUParticles3D
var _birds := 0.0
var _beat := 0
var _parts: Array = []                   # Abstand der Stromabnehmer von der Zugspitze
var _next := 0


func setup(s: BetriebSystem) -> void:
	sys = s
	_tram = sys.other("tram")
	for f: String in ["funken"]:
		sys.stream(f)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = sys.stream("summen_gleis", true)
	_hum.bus = "Effects"
	_hum.unit_size = 3.0
	_hum.max_distance = 26.0
	_hum.volume_db = -60.0
	add_child(_hum)
	for i in POOL:
		_fx.append(_make_spark())
	_wind = _make_wind()
	add_child(_wind)


func _make_spark() -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	var q := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(1.5, 1.5)
	q.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/betrieb_schein.gdshader")
	mat.set_shader_parameter("tint", Color(0.55, 0.75, 1.0))
	mat.set_shader_parameter("power", 3.0)
	q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(q)
	var l := OmniLight3D.new()
	l.light_color = Color(0.6, 0.78, 1.0)
	l.omni_range = 13.0
	l.light_energy = 0.0
	l.shadow_enabled = false
	root.add_child(l)
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -0.3, 0)
	pm.spread = 120.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.5
	pm.particle_flag_align_y = true
	var ramp := GradientTexture1D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color(1, 1, 1), Color(1.0, 0.7, 0.25), Color(1.0, 0.25, 0.05, 0.0)])
	ramp.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	pm.color_ramp = ramp
	p.process_material = pm
	var bit := QuadMesh.new()
	bit.size = Vector2(0.018, 0.12)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.vertex_color_use_as_albedo = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bit.material = bm
	p.draw_pass_1 = bit
	root.add_child(p)
	add_child(root)
	return {"node": root, "glow": q, "light": l, "parts": p, "t": 9.0}


func _make_wind() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.6
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 8, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.3, 0.05, 1.5)
	pm.direction = Vector3(0, 0.5, -1)
	pm.spread = 35.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -1.2, 0)
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	pm.scale_min = 0.4
	var ramp := GradientTexture1D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	ramp.gradient.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	pm.color_ramp = ramp
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.32, 0.18)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Abstände der Stromabnehmer (Mittelteil jedes Wagens) von der Zugspitze.
func _pantographs(view: Node) -> Array:
	if _parts.is_empty():
		for p: Dictionary in view.get("parts"):
			if float(p["len"]) < 8.0:
				_parts.append(float(p["front"]) + float(p["len"]) * 0.5)
		if _parts.is_empty():
			_parts.append(14.5)
	return _parts


func tick(delta: float) -> void:
	for f: Dictionary in _fx:
		f["t"] += delta
		var t: float = f["t"]
		if t < 1.2:
			var on := t < 0.22 and sin(t * 130.0) > -0.3
			(f["glow"] as Node3D).visible = on
			(f["light"] as OmniLight3D).light_energy = 5.0 * (1.0 - t / 0.22) if on else 0.0
		elif (f["node"] as Node3D).visible:
			(f["node"] as Node3D).visible = false
	if _tram == null or _tram.get("sim") == null:
		return
	var me := sys.player_pos()
	var wx: Dictionary = sys.game.day_night.weather
	var wet := float(wx.get("wet", 0.0))
	var rate := lerpf(B.SPARK_DRY, B.SPARK_WET, wet) * (1.0 + float(sys.game.day_night.night))
	var hum := 0.0
	var hum_at := Vector3.ZERO
	var gust: Dictionary = {}
	_birds -= delta
	_beat = (_beat + 1) % 3                              # Summen und Fahrtwind genügen in jedem dritten Bild, Funken werfen jedes Mal
	if _beat != 0:
		return
	delta *= 3.0
	for trn: Variant in _tram.sim.trains:
		var rail: Variant = _tram.rails[trn.track]
		var nose: Vector3 = rail.pos_at(trn.s)
		var d := Vector2(nose.x - me.x, nose.z - me.z).length()
		if d < B.HUM_AHEAD + 10.0 and trn.v > 1.5 and me.y > -3.0:
			var q: Vector3 = rail.project(me, B.HUM_AT)              # (Strecke, Abstand, …) am Gleis neben dem Spieler
			if q.x >= 0.0 and absf(q.y) < B.HUM_AT:
				var ahead: float = q.x - float(trn.s)
				if ahead > -60.0 and ahead < B.HUM_AHEAD:
					var h := clampf(1.0 - maxf(ahead, 0.0) / B.HUM_AHEAD, 0.0, 1.0) * clampf(float(trn.v) / 9.0, 0.2, 1.0) * (1.0 - absf(q.y) / B.HUM_AT)
					if h > hum:
						hum = h
						hum_at = rail.pos_at(q.x)
		if d > B.TRAM_NEAR or trn.v < 2.0:
			continue
		if _birds <= 0.0:
			var birds := sys.other("life")
			var pigeons: Variant = (birds.get("parts") as Dictionary).get("pigeons") if birds != null and birds.get("parts") is Dictionary else null
			if pigeons is Node and (pigeons as Node).has_method("scatter_all"):
				stats["birds"] += int((pigeons as Node).call("scatter_all", nose, 7.0))
		if randf() < rate * delta * clampf(float(trn.v) / 8.0, 0.3, 1.3):
			spark(trn)
		if wet < 0.2 and trn.v > 5.0 and d < 60.0 and gust.is_empty():
			gust = {"s": float(trn.s), "rail": rail, "id": trn.id}
	if _birds <= 0.0:
		_birds = 0.4
	stats["hum"] = hum
	if hum > 0.02:
		_hum.global_position = hum_at + Vector3(0, 0.1, 0)
		_hum.volume_db = lerpf(-30.0, -5.0, sqrt(hum))
		_hum.pitch_scale = 0.9 + hum * 0.25
		if not _hum.playing:
			_hum.play(randf() * 2.0)
	elif _hum.playing:
		_hum.stop()
	_wind.emitting = not gust.is_empty()
	if not gust.is_empty():
		var tail := maxf(float(gust["s"]) - 60.0, 0.0)
		_wind.global_position = (gust["rail"].pos_at(tail) as Vector3) + Vector3(0, 0.12, 0)
		_wind.global_rotation.y = atan2(-gust["rail"].dir_at(tail).x, -gust["rail"].dir_at(tail).z)


func spark(trn: Variant) -> void:
	var view: Variant = _tram.views.get(trn.id)
	if view == null:
		return
	var at := _pantographs(view)
	var s: float = trn.s - float(at[randi() % at.size()])
	if s < 0.0:
		return
	var f: Dictionary = _fx[_next]
	_next = (_next + 1) % _fx.size()
	var pos: Vector3 = _tram.rails[trn.track].pos_at(s)
	pos.y = WIRE
	(f["node"] as Node3D).global_position = pos
	(f["node"] as Node3D).visible = true
	(f["parts"] as GPUParticles3D).restart()
	f["t"] = 0.0
	stats["sparks"] += 1
	sys.play("funken", pos, -4.0, 55.0)


func clear() -> void:
	_hum.stop()
	_wind.emitting = false


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Stadtbetrieb", "Funken an der nächsten Bahn", func() -> String:
		if _tram == null or _tram.get("sim") == null:
			return "Keine Bahn da"
		var best: Variant = null
		for trn: Variant in _tram.sim.trains:
			if best == null or (_tram.rails[trn.track].pos_at(trn.s) as Vector3).distance_to(sys.player_pos()) < (_tram.rails[best.track].pos_at(best.s) as Vector3).distance_to(sys.player_pos()):
				best = trn
		if best == null:
			return "Gerade fährt keine Bahn"
		spark(best)
		return "Es funkt am Draht")
