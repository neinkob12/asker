extends Node
## Klänge für Aufprall, Überrollen und Bahn (Auftrag 55, Strang „Wucht“). Eigene Player (kein `Sfx`): ein kleiner Vorrat räumlicher
## Player auf dem Kanal "Effects". Die Dateien erzeugt `tools/build_impact_audio.py` nach `assets/audio/impact/`. `played` merkt sich
## die letzten Klangnamen (für Prüfskripte). Fehlt eine Datei, gibt `play` false zurück, und der Aufrufer nimmt einen Ersatzklang.

const DIR := "res://assets/audio/impact/"
const POOL := 8
const FILES := {
	"body_hit": ["body_hit_0", "body_hit_1", "body_hit_2", "body_hit_3"],
	"body_hit_hard": ["body_hit_hard_0", "body_hit_hard_1"],
	"overrun": ["overrun_0", "overrun_1", "overrun_2"],
	"tram_hit": ["tram_hit_0", "tram_hit_1"],
}

var played: Array = []
var _streams := {}
var _players: Array[AudioStreamPlayer3D] = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _last := {}


func _ready() -> void:
	_rng.seed = 5511
	for key in FILES:
		var list: Array = []
		for f in FILES[key]:
			var path: String = DIR + f + ".wav"
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[key] = list
	var bus := "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		p.unit_size = 12.0
		p.max_distance = 220.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(p)
		_players.append(p)


## Spielt `key` an `pos`. Gibt true zurück, wenn ein Klang (oder bei abgeschaltetem Ton: gar keiner nötig) gespielt wurde, false, wenn
## die Datei fehlt (dann soll der Aufrufer einen Ersatz nehmen).
func play(key: String, pos: Vector3, volume_db := 0.0, unit_size := 12.0) -> bool:
	played.append(key)
	if played.size() > 40:
		played.pop_front()
	var list: Array = _streams.get(key, [])
	if list.is_empty() or _players.is_empty():
		return false
	if not Sfx.enabled:
		return true
	var i := _rng.randi() % list.size()
	if list.size() > 1 and i == int(_last.get(key, -1)):
		i = (i + 1) % list.size()
	_last[key] = i
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = list[i]
	p.global_position = pos
	p.unit_size = unit_size
	p.volume_db = volume_db + _rng.randf_range(-1.0, 1.0)
	p.pitch_scale = _rng.randf_range(0.95, 1.05)
	p.play()
	return true
