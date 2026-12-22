class_name UndergroundSound
extends Node
## Klang der Station: Lüftung, Rolltreppen, Luftzug aus dem Tunnel, ab und zu fernes Rollen, Gong mit Durchsage. Unten hallt alles, was
## über die Busse „Effects“ und „Ambience“ läuft; Verkehr und Bahn von oben gehen dumpf und leise über den Bus „Oben“.

const DIR := "res://assets/audio/underground/%s.wav"
const GONG_EVERY := Vector2(70.0, 140.0)
const ROLL_EVERY := Vector2(35.0, 80.0)
const HALL_WET := 0.24

var station: UndergroundStation
var game: Node
var depth := 0.0                          # 0 oben bis 1 unten, vom System gesetzt
var gongs := 0
var last_text := ""
var _loops: Array[AudioStreamPlayer3D] = []
var _gongs: Array[AudioStreamPlayer3D] = []
var _roll: AudioStreamPlayer3D
var _reverbs: Array[AudioEffectReverb] = []
var _next_gong := 18.0
var _next_roll := 9.0
var _scan := 0.0
var _moved := {}                          # Instanz-Nummer -> alter Bus
var _rng := RandomNumberGenerator.new()


func build(st: UndergroundStation, g: Node) -> void:
	station = st
	game = g
	_rng.seed = 6262
	for b: String in ["Effects", "Ambience"]:
		var idx := AudioServer.get_bus_index(b)
		if idx < 0:
			continue
		var rv: AudioEffectReverb = null
		for i in AudioServer.get_bus_effect_count(idx):
			if AudioServer.get_bus_effect(idx, i).resource_name == "Halle":
				rv = AudioServer.get_bus_effect(idx, i)
		if rv == null:
			rv = AudioEffectReverb.new()
			rv.resource_name = "Halle"
			AudioServer.add_bus_effect(idx, rv)
		rv.room_size = 0.82
		rv.damping = 0.45
		rv.spread = 0.9
		rv.predelay_msec = 38.0
		rv.dry = 1.0
		rv.wet = 0.0
		_reverbs.append(rv)
	if AudioServer.get_bus_index("Oben") < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Oben")
		AudioServer.set_bus_send(i, "Master")
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = 420.0
		AudioServer.add_bus_effect(i, low)
		AudioServer.set_bus_volume_db(i, -13.0)
	var s: Dictionary = st.data["sounds"]
	for p: Array in s["vent"]:
		_loops.append(_make("lueftung", UndergroundStation.vec(p), 26.0, -9.0, true))
	for p: Array in s["tunnel"]:
		_loops.append(_make("luftzug", UndergroundStation.vec(p), 45.0, -7.0, true))
	for d: Dictionary in st.data["banks"]:
		var mid := (UndergroundStation.vec(d["stair_top"]) + UndergroundStation.vec(d["stair_foot"])) * 0.5
		_loops.append(_make("rolltreppe", mid, 18.0, -8.0, true))
	for p: Array in s["gong"]:
		_gongs.append(_make("gong", UndergroundStation.vec(p), 40.0, -8.0, false))
	_roll = _make("fernes_rollen", UndergroundStation.vec(s["tunnel"][0]), 90.0, 0.0, false)


func _make(file: String, pos: Vector3, reach: float, db: float, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var st: AudioStreamWAV = load(DIR % file)
	if loop:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
	p.stream = st
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	p.max_distance = reach
	p.unit_size = reach * 0.22
	p.volume_db = db
	p.attenuation_filter_cutoff_hz = 9000.0
	station.add_child(p)
	p.global_position = pos
	return p


func tick(delta: float, near: bool, below: bool) -> void:
	for r in _reverbs:
		r.wet = move_toward(r.wet, HALL_WET * depth, delta * 0.6)
	for p in _loops:
		if near and not p.playing and Sfx.enabled:
			p.play(_rng.randf() * 3.0)
		elif not near and p.playing:
			p.stop()
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.8
		_muffle_street(depth > 0.5)
	if not below:
		return
	_next_roll -= delta
	if _next_roll <= 0.0:
		_next_roll = _rng.randf_range(ROLL_EVERY.x, ROLL_EVERY.y)
		_roll.global_position = UndergroundStation.vec(station.data["sounds"]["tunnel"][_rng.randi_range(0, 1)])
		_roll.play()
	_next_gong -= delta
	if _next_gong <= 0.0:
		_next_gong = _rng.randf_range(GONG_EVERY.x, GONG_EVERY.y)
		announce(UndergroundTexts.GONGS[gongs % UndergroundTexts.GONGS.size()])


func announce(text: String) -> void:
	gongs += 1
	last_text = text
	for p in _gongs:
		p.play()
	var hud: Variant = game.get("hud")
	if hud is Node and (hud as Node).has_method("toast"):
		(hud as Node).call("toast", "Durchsage: „%s“" % text, "info")


## Alles, was auf der Straße tönt (Verkehr, Bahn, abgestellte Autos), klingt unten dumpf durch die Decke.
func _muffle_street(on: bool) -> void:
	if on:
		for key: String in ["traffic", "tram", "transit"]:
			var sys: Variant = game.systems.get(key)
			if sys is Node:
				for n: AudioStreamPlayer3D in (sys as Node).find_children("*", "AudioStreamPlayer3D", true, false):
					if n.bus != &"Oben":
						_moved[n.get_instance_id()] = n.bus
						n.bus = &"Oben"
	elif not _moved.is_empty():
		for id: int in _moved:
			var n := instance_from_id(id)
			if n is AudioStreamPlayer3D:
				(n as AudioStreamPlayer3D).bus = _moved[id]
		_moved.clear()


func _exit_tree() -> void:
	for r in _reverbs:
		r.wet = 0.0
	_muffle_street(false)
