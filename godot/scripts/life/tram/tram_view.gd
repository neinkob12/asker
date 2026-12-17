extends Node3D
## Darstellung eines Zuges (Auftrag 54, Teil Bahn): sechs Wagenteile (zwei Wagen aus Führerstand, Mittelteil, Führerstand), jedes mit
## Körper (AnimatableBody3D, Ebene 4) und Bild; Scheinwerfer, Türlicht und Klänge. Die Rechnung steht in tram_sim.gd, hier wird nur
## gezeichnet. Die Körper folgen dem Stand der Simulation (je Physikschritt), die Bilder werden zwischen zwei Schritten überblendet.
##
## Jeder Teil sitzt auf zwei Punkten der Gleislinie (Drehgestelle): Lage in der Mitte, Richtung aus der Verbindung. In Kurven
## knickt der Zug so an den Gelenken.

const B = preload("res://scripts/life/tram/tram_balance.gd")
const Track = preload("res://scripts/life/tram/tram_track.gd")
const MODELS := ["tram_nf_cab", "tram_nf_mid", "tram_nf_cab"]

var train                                   # tram_sim.Train
var track: Track                            # Gleis (tram_track.gd)
var speed := 0.0                            # m/s (Gruppe "trams")
var parts: Array = []                       # je Teil: {body, mesh, model, front, len, cz, flip, far, bogie, half_w}
var length := 0.0
var rail_y := 0.045
var light: SpotLight3D
var door_lights: Array = []                 # MeshInstance3D (Türlicht)
var door_mat: StandardMaterial3D
var _roll: AudioStreamPlayer3D
var _fx: Array = []                         # AudioStreamPlayer3D für Klingel, Piepton, Tür, Bremsen
var _streams := {}
var _door_prev := 0.0
var _brake_played := false
var _beeped := false
var _closed_played := false
var _cam_pos := Vector3.ZERO
var _tf: Array = []                         # aktuelle Lage je Teil (physikalischer Stand)


## Baut Teile und Körper. `trn` ist der Zug aus der Simulation, `tk` sein Gleis.
func build(trn, tk, ry: float) -> void:
	train = trn
	track = tk
	rail_y = ry
	name = "Zug%d" % trn.id
	add_to_group("trams")
	var off := 0.0
	for w in B.WAGONS:
		for i in MODELS.size():
			var m: ArrayMesh = CarModels.merged(MODELS[i])
			var a: AABB = m.get_aabb()
			var plen := a.size.z
			var p := {
				"model": MODELS[i], "front": off, "len": plen, "cz": a.position.z + a.size.z * 0.5,
				"flip": i == 2, "bogie": plen * B.BOGIE_FRAC, "half_w": a.size.x * 0.5, "far": false,
			}
			var body := AnimatableBody3D.new()
			body.name = "Teil%d" % parts.size()
			body.collision_layer = 4
			body.collision_mask = 0
			body.sync_to_physics = true
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(a.size.x, B.BODY_HEIGHT, plen)
			cs.shape = box
			cs.position = Vector3(0, B.BODY_HEIGHT * 0.5, 0)
			body.add_child(cs)
			add_child(body)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.top_level = true
			mi.position = Vector3.ZERO
			body.add_child(mi)
			p["body"] = body
			p["mesh"] = mi
			parts.append(p)
			off += plen
		off += B.COUPLER_GAP if w < B.WAGONS - 1 else 0.0
	length = off
	_tf.resize(parts.size())
	_build_lights()
	_build_audio()
	place(trn.s, trn.s, 1.0, true)


func _build_lights() -> void:
	light = SpotLight3D.new()
	light.name = "Scheinwerfer"
	light.spot_range = 45.0
	light.spot_angle = 30.0
	light.spot_attenuation = 0.8
	light.light_energy = 2.6
	light.light_color = Color(1.0, 0.93, 0.78)
	light.shadow_enabled = false
	light.visible = false
	add_child(light)
	# Türlicht: kleine Leuchtstreifen über den Türen (das Modell hat keine Türflügel), leuchten beim Öffnen und Schließen
	door_mat = StandardMaterial3D.new()
	door_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	door_mat.albedo_color = Color(0.25, 1.0, 0.35)
	var strip := BoxMesh.new()
	strip.size = Vector3(0.05, 0.16, 0.7)
	strip.material = door_mat
	for p in parts:
		var zs: Array = [-2.4, 2.4] if String(p["model"]) == "tram_nf_mid" else [1.6]
		for side in [-1.0, 1.0]:
			for z in zs:
				var d := MeshInstance3D.new()
				d.mesh = strip
				d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				d.visible = false
				d.set_meta("part", parts.find(p))
				d.set_meta("local", Vector3(side * (float(p["half_w"]) + 0.02), 2.6, float(p["cz"]) + float(z)))
				d.top_level = true
				add_child(d)
				door_lights.append(d)


func _load_stream(file: String) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var path: String = B.AUDIO_DIR + file + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_streams[file] = s
	return s


func _make_player(range_m: float, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
	p.max_distance = range_m
	p.unit_size = unit
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	add_child(p)
	return p


func _build_audio() -> void:
	_roll = _make_player(130.0, 14.0)
	var rs := _load_stream("roll")
	if rs is AudioStreamWAV:
		var w := (rs as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.data.size() / 2.0)
		rs = w
	_roll.stream = rs
	_roll.volume_db = -60.0
	for i in 3:
		_fx.append(_make_player(90.0, 10.0))


func _play(slot: int, file: String, db := 0.0) -> void:
	var s := _load_stream(file)
	if s == null:
		return
	var p: AudioStreamPlayer3D = _fx[slot]
	p.stream = s
	p.volume_db = B.FX_DB + db
	p.play()


func ring() -> void:
	_play(0, "bell")


## Lage des Teils i bei Spitze `s` (Strecke): Mitte, Richtung aus zwei Punkten der Gleislinie.
func part_transform(i: int, s: float) -> Transform3D:
	var p: Dictionary = parts[i]
	var c: float = s - float(p["front"]) - float(p["len"]) * 0.5
	var d: float = p["bogie"]
	var p1 := track.pos_at(c + d)
	var p0 := track.pos_at(c - d)
	var dir := p1 - p0
	dir.y = 0.0
	if dir.length() < 0.0001:
		dir = track.dir_at(c)
	dir = dir.normalized()
	var bas := Basis.looking_at(dir, Vector3.UP)
	if p["flip"]:
		bas = bas * Basis(Vector3.UP, PI)
	var pos := (p0 + p1) * 0.5
	pos.y = rail_y - B.RIDE_DROP
	return Transform3D(bas, pos)


## Setzt die Körper auf den Stand `s` (je Physikschritt). Die Bilder folgen in `place`.
func sync_bodies() -> void:
	for i in parts.size():
		var xf := part_transform(i, train.s)
		_tf[i] = xf
		(parts[i]["body"] as AnimatableBody3D).global_transform = xf
	speed = train.v


## Bilder zwischen zwei Simulationsschritten: Spitze bei s_prev + (s_cur - s_prev) * frac.
func place(s_prev: float, s_cur: float, frac: float, _force := false) -> void:
	var s := lerpf(s_prev, s_cur, frac)
	for i in parts.size():
		var p: Dictionary = parts[i]
		var xf := part_transform(i, s)
		var mi: MeshInstance3D = p["mesh"]
		# Bild so verschieben, dass die Mitte seines Netzes auf der Mitte des Teils liegt
		mi.global_transform = Transform3D(xf.basis, xf.origin + xf.basis * Vector3(0, 0, -float(p["cz"])))
	_update_door_lights()


func _update_door_lights() -> void:
	var on: bool = train.doors > 0.02 or (train.state == "dwell" and train.dwell - train.dwell_t < B.DOOR_CLOSE_LEAD)
	for d in door_lights:
		d.visible = on
		if on:
			var p: Dictionary = parts[int(d.get_meta("part"))]
			var xf: Transform3D = (p["mesh"] as MeshInstance3D).global_transform
			d.global_transform = Transform3D(xf.basis, xf * (d.get_meta("local") as Vector3))
	if on:
		# öffnend grün, schließend (letzte Sekunden der Haltezeit) rot
		var closing: bool = train.dwell - train.dwell_t < B.DOOR_CLOSE_LEAD + B.DOOR_TIME
		door_mat.albedo_color = Color(1.0, 0.3, 0.2) if closing else Color(0.25, 1.0, 0.35)


## Jedes Bild: Licht, Klänge, grobes Modell weit weg.
func update_life(cam_pos: Vector3, night: float, _delta: float) -> void:
	_cam_pos = cam_pos
	var nose_pos: Vector3 = track.pos_at(train.s)
	var nose_dir: Vector3 = track.dir_at(train.s)
	# Scheinwerfer
	var near_cam := nose_pos.distance_to(cam_pos) < B.LIGHT_RANGE
	light.visible = night > B.LIGHTS_ON_NIGHT and near_cam
	if light.visible:
		var from := nose_pos + nose_dir * 0.4 + Vector3(0, 1.0, 0)
		light.global_position = from
		light.look_at(from + nose_dir * 10.0 + Vector3(0, -0.35, 0), Vector3.UP)
	# grobe Stufe, wenn weit weg (Mitte des Zuges)
	var mid_pos: Vector3 = track.pos_at(train.s - length * 0.5)
	var far := mid_pos.distance_to(cam_pos) - length * 0.5 > B.NEAR_LOD
	for p in parts:
		if bool(p["far"]) != far:
			p["far"] = far
			(p["mesh"] as MeshInstance3D).mesh = CarModels.far(String(p["model"])) if far else CarModels.merged(String(p["model"]))
	# Klänge am Ort des Zuges (Mitte)
	global_position = mid_pos
	var v: float = train.v
	if _roll.stream != null:
		if v > 0.3:
			if not _roll.playing:
				_roll.play()
			var k: float = clampf(v / B.VMAX, 0.03, 1.0)
			_roll.volume_db = lerpf(B.ROLL_DB - 24.0, B.ROLL_DB, sqrt(k))
			_roll.pitch_scale = 0.7 + 0.55 * k
		elif _roll.playing:
			_roll.volume_db = -60.0
			_roll.stop()
	# Bremsen kreischt kurz vor dem Stehen
	if train.state == "run" and v < 3.6 and v > 0.5 and train.a < -0.4 and not _brake_played:
		_brake_played = true
		_play(2, "brake", -3.0)
	if v > 5.0:
		_brake_played = false
	# Tür: Zischen beim Öffnen und Schließen, Piepton vor dem Schließen
	if train.doors > 0.02 and _door_prev <= 0.02:
		_play(1, "door")
	if train.state == "dwell":
		var closing_start: float = train.dwell - B.DOOR_CLOSE_LEAD
		if train.dwell_t >= closing_start and not _beeped:
			_beeped = true
			_play(0, "beep", -2.0)
		if train.dwell_t >= closing_start + 0.8 and not _closed_played:
			_closed_played = true
			_play(1, "door")
	else:
		_beeped = false
		_closed_played = false
	_door_prev = train.doors


func release() -> void:
	for p in parts:
		var body := p["body"] as CollisionObject3D
		body.collision_layer = 0            # sofort aus der Physik (der Knoten selbst verschwindet erst am Bildende)
		(p["mesh"] as MeshInstance3D).visible = false
	visible = false
	queue_free()
