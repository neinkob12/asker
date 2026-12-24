class_name LosesAudio
extends Node
## Klänge der losen Dinge (Auftrag 69) aus assets/audio/loses/ (tools/build_loses_audio.py). Fehlt eine Datei, bleibt es still.
## Der Untergrund färbt mit: Auf Wiese und Laub klingt derselbe Aufschlag dumpf und leise.

static var current: LosesAudio            # null, solange das System nicht läuft

const DIR := "res://assets/audio/loses/"
const VOICES := 8

var played: Array = []                   # die letzten Klangnamen (für Prüfskripte)
var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _when := {}
var _loops := {}


func _ready() -> void:
	current = self
	for k: String in LosesBalance.SOUNDS:
		var list: Array = []
		for i in int(LosesBalance.SOUNDS[k][0]):
			var path := "%s%s_%d.wav" % [DIR, k, i]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[k] = list
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		p.unit_size = 4.0
		p.max_distance = 45.0
		add_child(p)
		_pool.append(p)


func _exit_tree() -> void:
	if current == self:
		current = null


## Aufschlag: der Klang des Dings und darunter leiser der des Untergrunds (Blech scheppert, Glas klirrt mit). `speed` in m/s.
func impact(key: String, pos: Vector3, speed: float, surface := "") -> void:
	var db := clampf(-16.0 + speed * 1.5, -16.0, 3.0)
	play_at(key, pos, db, clampf(1.06 - speed * 0.008, 0.85, 1.05), "grass" if surface == "earth" else "")
	var under := ThrowList.echo(surface)
	if under != "" and under != key and speed > 2.0:
		play_at(under, pos, db - 5.0, 0.85)


func stream(key: String) -> AudioStream:
	var list: Array = _streams.get(key, [])
	return null if list.is_empty() else list[0]


## Dieselbe Datei als Schleife (Rollen).
func looped(key: String) -> AudioStream:
	if not _loops.has(key):
		var w := stream(key) as AudioStreamWAV
		if w == null:
			return null
		w = w.duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = floori(w.get_length() * w.mix_rate)
		_loops[key] = w
	return _loops[key]


## `ground`: Belag aus `ground_at` ("grass", "asphalt", "pavement", "metal", "wood" …), leer = egal.
func play_at(key: String, pos: Vector3, volume_db := 0.0, pitch := 1.0, ground := "") -> void:
	var list: Array = _streams.get(key, [])
	if list.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(_when.get(key, -1000)) < 45:
		return
	_when[key] = now
	played.append(key)
	if played.size() > 60:
		played.pop_front()
	if not _on():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = list[randi() % list.size()]
	p.global_position = pos
	p.volume_db = minf(volume_db + float(LosesBalance.SOUNDS[key][1]) - (9.0 if ground == "grass" else 0.0), 5.0)
	p.pitch_scale = pitch * randf_range(0.93, 1.07) * (0.72 if ground == "grass" else 1.0)
	p.attenuation_filter_cutoff_hz = 2200.0 if ground == "grass" else 9000.0
	p.play()


func _on() -> bool:
	var s := get_node_or_null("/root/Sfx")
	return s == null or bool(s.get("enabled"))
