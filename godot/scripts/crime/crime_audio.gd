class_name CrimeAudio
extends Node
## Klänge für Schüsse, Nachladen, leeres Magazin, Einschläge und Alarm (Auftrag 54). Eigene Player (kein `Sfx`): ein Vorrat
## räumlicher Player auf dem Kanal "Effects". Die Dateien erzeugt `tools/build_crime_audio.py` nach `assets/audio/crime/`.
## `played` merkt sich die letzten Klangnamen (für Prüfskripte); fehlt eine Datei, bleibt der Klang still, ohne Fehler.

const DIR := "res://assets/audio/crime/"
const POOL := 10
const FILES := {
	"pistol": ["pistol_0", "pistol_1", "pistol_2"],
	"reload": ["reload"],
	"dry": ["dry"],
	"impact_world": ["impact_world_0", "impact_world_1", "impact_world_2"],
	"impact_metal": ["impact_metal_0", "impact_metal_1"],
	"alarm": ["alarm"],
}

var played: Array = []
var _streams := {}
var _players: Array[AudioStreamPlayer3D] = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _last := {}


func _ready() -> void:
	_rng.seed = 5150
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
		p.unit_size = 14.0
		p.max_distance = 260.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(p)
		_players.append(p)


func play(key: String, pos: Vector3, volume_db := 0.0, unit_size := 14.0) -> void:
	played.append(key)
	if played.size() > 40:
		played.pop_front()
	if not Sfx.enabled or _players.is_empty():
		return
	var list: Array = _streams.get(key, [])
	if list.is_empty():
		return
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
	p.pitch_scale = _rng.randf_range(0.96, 1.04)
	p.play()


## Schuss einer Waffe (`sound` = Klangfamilie aus `WeaponDefs`).
func shot(sound: String, pos: Vector3) -> void:
	play(sound, pos, 1.0, 22.0)


func reload(pos: Vector3) -> void:
	play("reload", pos, -3.0, 6.0)


func dry(pos: Vector3) -> void:
	play("dry", pos, -2.0, 6.0)


## Einschlag: "world" (Wand, Boden), "metal" (Auto).
func impact(kind: String, pos: Vector3) -> void:
	play("impact_metal" if kind == "metal" else "impact_world", pos, -4.0, 8.0)


func alarm(pos: Vector3) -> void:
	play("alarm", pos, 2.0, 30.0)
