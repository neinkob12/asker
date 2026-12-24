extends Node3D
## Darstellung eines Zuges (Auftrag 54, Teil Bahn; Wagen neu mit Auftrag 56): zwei begehbare Wagen (`transit_vehicle.gd`, je drei Teile
## mit Gelenken), dazu je Teil ein Körper (AnimatableBody3D, Ebene 4), Scheinwerfer und Klänge. Die Rechnung steht in tram_sim.gd, hier wird nur
## gezeichnet. Die Körper folgen dem Stand der Simulation (je Physikschritt), die Bilder werden zwischen zwei Schritten überblendet.
##
## Jeder Teil sitzt auf zwei Punkten der Gleislinie (Drehgestelle): Lage in der Mitte, Richtung aus der Verbindung. In Kurven
## knickt der Zug so an den Gelenken.

const B = preload("res://scripts/life/tram/tram_balance.gd")
const Track = preload("res://scripts/life/tram/tram_track.gd")
const TransitVehicle := preload("res://scripts/life/transit/transit_vehicle.gd")
const Riders := preload("res://scripts/life/transit/transit_riders.gd")
const TB := preload("res://scripts/life/transit/transit_balance.gd")

var train                                   # tram_sim.Train
var track: Track                            # Gleis (tram_track.gd)
var speed := 0.0                            # m/s (Gruppe "trams")
var parts: Array = []                       # je Teil: {body, mesh, model, front, len, bogie, half_w, wagon}
var wagons: Array = []                      # zwei `transit_vehicle.gd`
var length := 0.0
var rail_y := 0.045
var light: SpotLight3D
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
func build(trn, tk, ry: float, with_riders := true, night := false) -> void:
	train = trn
	track = tk
	rail_y = ry
	name = "Zug%d" % trn.id
	add_to_group("trams")
	var off := 0.0
	for w in B.WAGONS:
		var veh: Node3D = TransitVehicle.new()
		veh.name = "Wagen%d" % w
		add_child(veh)
		veh.build("tram", trn.id * 2 + w)
		veh.vehicle = trn
		veh.owner_node = self
		veh.index = w
		veh.front_lit = w == 0
		veh.rear_lit = w == B.WAGONS - 1
		wagons.append(veh)
		if with_riders:
			var rd: Node3D = Riders.new()
			veh.add_child(rd)
			rd.setup(veh, trn.id * 2 + w)
			var span: Array = TB.RIDER_SHARE_NIGHT if night else TB.RIDER_SHARE_DAY
			rd.fill(lerpf(span[0], span[1], fmod(trn.id * 0.618 + w * 0.37, 1.0)))
		for i in veh.lay["parts"].size():
			var lp: Dictionary = veh.lay["parts"][i]
			var plen: float = lp["len"]
			var hw: float = veh.lay["hw"]
			var body := AnimatableBody3D.new()
			body.name = "Teil%d" % parts.size()
			body.collision_layer = 4
			body.collision_mask = 0
			body.set_meta("interactable", veh)          # E an der offenen Tür: einsteigen (Auftrag 56)
			body.sync_to_physics = true
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(hw * 2.0, B.BODY_HEIGHT, plen)
			cs.shape = box
			cs.position = Vector3(0, B.BODY_HEIGHT * 0.5, 0)
			body.add_child(cs)
			parts.append({"model": lp["model"], "front": off + float(lp["front"]), "len": plen, "bogie": plen * B.BOGIE_FRAC,
				"half_w": hw, "wagon": w, "body": body, "mesh": veh.mesh_of(i)})
		off += float(veh.lay["len"])
		off += B.COUPLER_GAP if w < B.WAGONS - 1 else 0.0
	length = off
	if TB.WRAP_EVERY > 0 and trn.id % TB.WRAP_EVERY == 3:
		for veh in wagons:
			veh.set_wrap(TB.WRAP_TEXTS[trn.id % TB.WRAP_TEXTS.size()])
	_tf.resize(parts.size())
	_build_lights()
	_build_audio()
	# Erst hinstellen, dann in die Welt: Sonst liegen die Körper für einen Schritt am Nullpunkt der Karte und erfassen dort den Spieler (Auftrag 67)
	var at := global_transform.affine_inverse()
	var k := 0
	for w in wagons.size():
		wagons[w].snap(_wagon_tf(w, train.s))
		for xf in wagons[w].phys:
			var body: Node3D = parts[k]["body"]
			body.transform = at * xf
			add_child(body)
			k += 1
	resnap()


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


## Notbremsung: Klingel und kreischende Bremsen.
func panic() -> void:
	_play(0, "bell")
	if train.v > 1.0:
		_play(2, "brake")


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
	var pos := (p0 + p1) * 0.5
	pos.y = rail_y - B.RIDE_DROP
	return Transform3D(bas, pos)


## Lagen aller Teile eines Wagens bei Spitze `s`.
func _wagon_tf(w: int, s: float) -> Array:
	var out := []
	for i in parts.size():
		if int(parts[i]["wagon"]) == w:
			out.append(part_transform(i, s))
	return out


## Setzt die Körper auf den Stand der Simulation (je Physikschritt). Die Bilder folgen in `place`.
func sync_bodies() -> void:
	speed = train.v
	for w in wagons.size():
		wagons[w].set_physics(_wagon_tf(w, train.s), train.v)
	var k := 0
	for veh in wagons:
		for xf in veh.phys:
			_tf[k] = xf
			(parts[k]["body"] as AnimatableBody3D).global_transform = xf
			k += 1


## Der Zug steht plötzlich woanders (Aufbau, Wende am Kartenrand): nichts überblenden, Körper sofort dorthin.
func resnap(new_track = null) -> void:
	if new_track != null:
		track = new_track
	speed = train.v
	var k := 0
	for w in wagons.size():
		wagons[w].snap(_wagon_tf(w, train.s))
		wagons[w].speed = train.v
		for xf in wagons[w].phys:
			_tf[k] = xf
			var body: AnimatableBody3D = parts[k]["body"]
			body.sync_to_physics = false
			body.global_transform = xf
			body.sync_to_physics = true
			k += 1


## Bilder zwischen zwei Simulationsschritten: Spitze bei s_prev + (s_cur - s_prev) * frac.
func place(s_prev: float, s_cur: float, frac: float, _force := false) -> void:
	var s := lerpf(s_prev, s_cur, frac)
	for w in wagons.size():
		wagons[w].set_render(_wagon_tf(w, s))


## Seite des Bahnsteigs am Halt, an dem der Zug steht (oder der als Nächstes kommt): +1 rechts, −1 links der Fahrtrichtung.
func door_side() -> int:
	var k: int = clampi(train.next_stop, 0, track.stops.size() - 1)
	return int(track.stops[k]["side"])


## So oft wird der Zug gezeichnet und seine Körper gesetzt (Auftrag 56, Leistung): 1 jedes Bild, weit weg seltener. Die Bahn fährt auf der
## ganzen Karte, sechs Züge kosteten sonst auch hinter drei Häuserblöcken jedes Bild volle Rechnung. Wo niemand hinsieht, reicht grob.
func stride(cam_pos: Vector3) -> int:
	var d := global_position.distance_to(cam_pos) - length * 0.5
	return 1 if d < B.FULL_RATE_DIST else (B.FAR_STRIDE if d < B.SLOW_RATE_DIST else B.SLOW_STRIDE)


## Jedes Bild: Licht, Klänge, grobes Modell weit weg.
func update_life(cam_pos: Vector3, night: float, delta: float) -> void:
	_cam_pos = cam_pos
	var nose_pos: Vector3 = track.pos_at(train.s)
	var nose_dir: Vector3 = track.dir_at(train.s)
	# Scheinwerfer
	var near_cam := nose_pos.distance_to(cam_pos) < B.LIGHT_RANGE
	light.visible = night > B.LIGHTS_ON_NIGHT and near_cam
	if light.visible:
		var from := nose_pos + nose_dir * 0.4 + Vector3(0, 1.3, 0)
		light.global_position = from
		light.look_at(from + nose_dir * 10.0 + Vector3(0, -0.35, 0), Vector3.UP)
	var mid_pos: Vector3 = track.pos_at(train.s - length * 0.5)
	# Türen: gemeinsam auf der Bahnsteigseite, Warnleuchten beim Öffnen und in den letzten Sekunden
	var left: float = train.dwell - train.dwell_t
	var warn: bool = train.hand and train.doors > 0.0 and train.doors < 0.98 or train.state == "dwell" and (left < B.DOOR_CLOSE_LEAD + 1.0 or (train.doors > 0.0 and train.doors < 0.98))
	var side := door_side()
	for w in wagons:
		w.set_doors(train.doors, side, warn)
		w.update_visual(cam_pos, night, train.a < -0.15 or train.v < 0.05, delta)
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
		if train.doors < _door_prev and _door_prev > 0.98:          # von Hand geschlossen (Auftrag 67)
			_play(1, "door")
		_beeped = false
		_closed_played = false
	_door_prev = train.doors


func release() -> void:
	for p in parts:
		var body := p["body"] as CollisionObject3D
		body.collision_layer = 0            # sofort aus der Physik (der Knoten selbst verschwindet erst am Bildende)
	visible = false
	queue_free()
