class_name AlltagAudio
extends Node3D
## Klänge des Alltags (assets/audio/alltag/, gebaut mit tools/build_alltag_audio.py): ein kleiner Vorrat an Spielern im Raum, dazu je eine
## Dauerschleife für das Nächste, was rollt. Gibt es von einem Klang mehrere (`name_0`, `name_1` …), kommt einer davon.

const DIR := "res://assets/audio/alltag/"
const VOICES := 7

var played := {}                         # Zähler für Prüfungen
var _pool: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _loops := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 696
	for i in VOICES:
		_pool.append(_player(22.0))


func _player(reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Effects"
	p.max_distance = reach
	p.unit_size = 3.0
	add_child(p)
	return p


func stream(key: String) -> AudioStream:
	if not _streams.has(key):
		var list: Array = []
		for n: String in [key, key + "_0", key + "_1", key + "_2", key + "_3"]:
			if ResourceLoader.exists(DIR + n + ".wav"):
				list.append(load(DIR + n + ".wav"))
		_streams[key] = list
	var l: Array = _streams[key]
	return l[_rng.randi() % l.size()] if not l.is_empty() else null


func play(key: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	played[key] = int(played.get(key, 0)) + 1
	var s := stream(key)
	if s == null or not Sfx.enabled:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.global_position = pos
			p.volume_db = db
			p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
			p.play()
			return


## Dauerklang: jedes Bild aufrufen, solange er klingt; `amount` 0 bis 1 steuert Lautstärke und Tempo.
func loop(key: String, pos: Vector3, amount: float, db := -6.0) -> void:
	if not _loops.has(key):
		var p := _player(16.0)
		var s := stream(key)
		if s is AudioStreamWAV:
			var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
			p.stream = w
		_loops[key] = p
	var pl: AudioStreamPlayer3D = _loops[key]
	if amount < 0.03 or pl.stream == null or not Sfx.enabled:
		if pl.playing:
			pl.stop()
		return
	pl.global_position = pos
	pl.volume_db = db + linear_to_db(clampf(amount, 0.05, 1.0))
	pl.pitch_scale = 0.8 + 0.35 * amount
	if not pl.playing:
		pl.play()
