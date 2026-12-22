class_name FindsAudio
extends Node
## Klänge des Kleinlebens (Auftrag 56) aus assets/audio/finds/ (tools/build_finds_audio.py). Fehlt eine Datei, bleibt es still.

const DIR := "res://assets/audio/finds/"
const FILES := {"coin": 3, "note": 2, "can": 4, "glass": 3, "bag": 3}

var played: Array = []                   # die letzten Klangnamen (für Prüfskripte)
var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0


func _ready() -> void:
	for k in FILES:
		var list: Array = []
		for i in FILES[k]:
			var path: String = "%s%s_%d.wav" % [DIR, k, i]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[k] = list
	for i in 5:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		p.unit_size = 4.0
		p.max_distance = 45.0
		add_child(p)
		_pool.append(p)


func play_at(key: String, pos: Vector3, volume_db := 0.0) -> void:
	played.append(key)
	if played.size() > 30:
		played.pop_front()
	var list: Array = _streams.get(key, [])
	if list.is_empty() or not Sfx.enabled:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = list[randi() % list.size()]
	p.global_position = pos
	p.volume_db = minf(volume_db, 4.0)
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()
