class_name CrimeAudio
extends Node
## Klänge für Schüsse, Nachladen, leeres Magazin, Einschläge, Nahkampf und Alarm (Auftrag 54, Auftrag 55). Eigene Player (kein `Sfx`): ein Vorrat
## räumlicher Player auf dem Kanal "Effects". Die Dateien erzeugt `tools/build_crime_audio.py` nach `assets/audio/crime/`.
## `played` merkt sich die letzten Klangnamen (für Prüfskripte); fehlt eine Datei, bleibt der Klang still, ohne Fehler.

const DIR := "res://assets/audio/crime/"
const POOL := 22                          # die MP braucht im Dauerfeuer rund zwölf zugleich (Knall, Einschlag, Hülse)
const FILES := {
	"pistol": ["pistol_0", "pistol_1", "pistol_2", "pistol_3", "pistol_4"],
	"revolver": ["revolver_0", "revolver_1", "revolver_2", "revolver_3", "revolver_4"],
	"shotgun": ["shotgun_0", "shotgun_1", "shotgun_2", "shotgun_3", "shotgun_4"],
	"smg": ["smg_0", "smg_1", "smg_2", "smg_3", "smg_4", "smg_5"],
	"tail_street": ["tail_street_0", "tail_street_1"],
	"tail_alley": ["tail_alley_0", "tail_alley_1"],
	"tail_room": ["tail_room_0", "tail_room_1"],
	"tail_station": ["tail_station_0", "tail_station_1"],
	"casing": ["casing_0", "casing_1", "casing_2", "casing_3"],
	"casing_shot": ["casing_shot_0", "casing_shot_1"],
	"till": ["till_open"],
	"note": ["note_0", "note_1", "note_2"],
	"pump": ["pump"],
	"hammer": ["hammer"],
	"shell": ["shell"],
	"reload": ["reload"],
	"reload_revolver": ["reload_revolver"],
	"reload_smg": ["reload_smg"],
	"reload_neu": ["reload_neu"],
	"reload_revolver_neu": ["reload_revolver_neu"],
	"reload_smg_neu": ["reload_smg_neu"],
	"shell_neu": ["shell_neu"],
	"swing_bat": ["swing_bat_0", "swing_bat_1"],
	"swing_knife": ["swing_knife_0", "swing_knife_1"],
	"thud_body": ["thud_body_0", "thud_body_1", "thud_body_2"],
	"stab": ["stab_0", "stab_1"],
	"dry": ["dry"],
	"impact_world": ["impact_world_0", "impact_world_1", "impact_world_2"],
	"impact_metal": ["impact_metal_0", "impact_metal_1", "impact_metal_2"],
	"impact_glass": ["impact_glass_0", "impact_glass_1", "impact_glass_2"],
	"impact_wood": ["impact_wood_0", "impact_wood_1"],
	"impact_earth": ["impact_earth_0", "impact_earth_1"],
	"impact_asphalt": ["impact_asphalt_0", "impact_asphalt_1"],
	"alarm": ["alarm"],
}

var played: Array = []
var _streams := {}
var _players: Array[AudioStreamPlayer3D] = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _last := {}
var place := "street"                      # wo der letzte Hall herkam (`GunPlace`)
var _tail_at := -1000
var _place_at := -10000
var _place_pos := Vector3.ZERO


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


## Lautstärke und Hörweite (unit_size) je Waffe: Schrot und Revolver tragen weiter als die Maschinenpistole.
const SHOT_LOOK := {"pistol": [1.0, 22.0], "revolver": [2.0, 30.0], "shotgun": [3.0, 36.0], "smg": [-3.0, 20.0]}


## Schuss einer Waffe (`sound` = Klangfamilie aus `WeaponDefs`).
func shot(sound: String, pos: Vector3) -> void:
	var look: Array = SHOT_LOOK.get(sound, [1.0, 22.0])
	play(sound, pos, float(look[0]), float(look[1]))
	_tail(sound, pos)


## Der Hall nach dem Knall hängt vom Ort ab: offene Straße, Gasse, Raum oder U-Bahn. Im Dauerfeuer kommt er höchstens alle 0,22 s,
## sonst wird er ein Brei.
func _tail(sound: String, pos: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - _tail_at < 220 or not is_inside_tree():
		return
	_tail_at = now
	if now - _place_at > 700 or pos.distance_to(_place_pos) > 4.0:
		place = GunPlace.at(get_viewport().world_3d, pos)
		_place_at = now
		_place_pos = pos
	var look: Array = SHOT_LOOK.get(sound, [1.0, 22.0])
	play("tail_" + place, pos, float(look[0]) - 6.0, float(look[1]) * 1.3)


## Eine Hülse schlägt auf (`red` = Schrot).
func casing(pos: Vector3, red := false) -> void:
	play("casing_shot" if red else "casing", pos, -9.0, 3.0)


## Laden-Überfall: "till" (die Lade springt auf), "note" (ein Bündel landet auf der Theke).
func robbery(what: String, pos: Vector3) -> void:
	play(what, pos, 0.0 if what == "till" else -7.0, 4.0)


## Nachladen; `kind` ist der Klang aus `WeaponDefs` (`reload`, `reload_revolver`, `reload_smg`, `shell`).
func reload(pos: Vector3, kind := "reload") -> void:
	var fresh := kind + "_neu"            # Auftrag 59: Klicks passend zur neuen Nachlade-Bewegung
	play(fresh if HandFight.neu and not (_streams.get(fresh, []) as Array).is_empty() else kind, pos, -3.0, 6.0)


## Schwung einer Nahkampfwaffe (`sound` = `bat` oder `knife`).
func swing(sound: String, pos: Vector3) -> void:
	play("swing_knife" if sound == "knife" else "swing_bat", pos, -2.0, 5.0)


## Nahkampftreffer: "body" (Schlag auf den Körper), "stab" (Messer), "world", "metal".
func melee_hit(kind: String, pos: Vector3) -> void:
	match kind:
		"body":
			play("thud_body", pos, 0.0, 8.0)
		"stab":
			play("stab", pos, -1.0, 6.0)
		"metal":
			impact("metal", pos)
		_:
			impact("world", pos)


func dry(pos: Vector3) -> void:
	play("dry", pos, -2.0, 6.0)


## Einschlag: "world" (Wand, Boden), "metal" (Auto), "glass", "wood", "earth", "asphalt".
func impact(kind: String, pos: Vector3) -> void:
	play("impact_" + kind if FILES.has("impact_" + kind) else "impact_world", pos, -4.0, 8.0)


func alarm(pos: Vector3) -> void:
	play("alarm", pos, 2.0, 30.0)
