extends Node
## Töne des Straßenlebens (Auftrag 55, Strang `life`): Regenschleifen, Donner, Wind, Tauben, Krähen. Die Dateien stehen in
## assets/audio/life/ (erzeugt von tools/build_life_audio.py). Fehlt eine Datei, bleibt der Ton still (kein Fehler).
## Läuft auf den Bussen `Ambience` und `Effects`, die `Sfx` anlegt.

const B := preload("res://scripts/life/ambient/life_balance.gd")
const DIR := "res://assets/audio/life/"

var enabled := true:
	set(v):
		enabled = v
		if not v:
			_silence()
var rain_light: AudioStreamPlayer
var rain_heavy: AudioStreamPlayer
var wind_loop: AudioStreamPlayer
var _streams := {}
var _thunder_player: AudioStreamPlayer
var _last_thunder := -1
var _rng := RandomNumberGenerator.new()
var thunders_played := 0
var last_volume := {"light": -80.0, "heavy": -80.0, "wind": -80.0}


func setup() -> void:
	name = "Wettertoene"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.seed = 5515
	rain_light = _loop("rain_light")
	rain_heavy = _loop("rain_heavy")
	wind_loop = _loop("wind")
	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.bus = _bus("Effects")
	add_child(_thunder_player)


func _bus(preferred: String) -> String:
	return preferred if AudioServer.get_bus_index(preferred) != -1 else "Master"


## Lädt eine Datei (wav oder ogg) oder gibt null zurück.
func load_stream(base: String) -> AudioStream:
	if _streams.has(base):
		return _streams[base]
	var s: AudioStream = null
	for ext in [".wav", ".ogg"]:
		var path: String = DIR + base + ext
		if ResourceLoader.exists(path):
			s = load(path) as AudioStream
			break
	_streams[base] = s
	return s


## Schleife aus einer WAV-Datei (Kopie, damit die Schleifenmarken die geteilte Ressource nicht ändern).
func loop_stream(base: String) -> AudioStream:
	var s := load_stream(base)
	if s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = floori(w.data.size() / float((2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if w.stereo else 1)))
		return w
	return s


func _loop(base: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = _bus("Ambience")
	p.stream = loop_stream(base)
	p.volume_db = -80.0
	add_child(p)
	return p


## Regenton nach Stärke. `muffle_db` zieht ab (im Laden, im Auto).
func set_rain(rain: float, muffle_db := 0.0) -> void:
	if rain_light == null:
		return
	# Leise Schleife bei schwachem Regen, kräftige dazu bei Schauer und Gewitter (Überblendung nach Stärke)
	var w_light := smoothstep(0.03, 0.22, rain) * (1.0 - smoothstep(0.55, 0.95, rain) * 0.85)
	var w_heavy := smoothstep(0.42, 0.95, rain)
	_set_player(rain_light, w_light, B.RAIN_LIGHT_DB + muffle_db, "light")
	_set_player(rain_heavy, w_heavy, B.RAIN_HEAVY_DB + muffle_db, "heavy")


## Wind (0 bis 1): leise Schleife, ab `WIND_SOUND_MIN`; drinnen und im Auto gedämpft.
func set_wind(wind: float, muffle_db := 0.0) -> void:
	if wind_loop == null:
		return
	_set_player(wind_loop, smoothstep(B.WIND_SOUND_MIN, 0.8, wind), B.WIND_SOUND_DB + muffle_db, "wind")


func _set_player(p: AudioStreamPlayer, weight: float, base_db: float, key: String) -> void:
	var on := enabled and weight > 0.01 and p.stream != null
	if on:
		p.volume_db = base_db + linear_to_db(weight)
		last_volume[key] = p.volume_db
		if not p.playing:
			p.play()
	else:
		last_volume[key] = -80.0
		if p.playing:
			p.stop()


func thunder(distance_factor: float) -> void:
	if not enabled or _thunder_player == null:
		return
	var list := []
	for n in ["thunder_0", "thunder_1", "thunder_2"]:
		var s := load_stream(n)
		if s != null:
			list.append(s)
	if list.is_empty():
		return
	var i := _rng.randi() % list.size()
	if list.size() > 1 and i == _last_thunder:
		i = (i + 1) % list.size()
	_last_thunder = i
	_thunder_player.stream = list[i]
	_thunder_player.pitch_scale = lerpf(1.0, 0.8, distance_factor) * _rng.randf_range(0.95, 1.05)
	_thunder_player.volume_db = B.THUNDER_VOLUME_DB - distance_factor * 9.0
	_thunder_player.play()
	thunders_played += 1


## Einmaliger Klang an einem Ort (Taube, Krähe, Flügelschlag); `volume_db` relativ.
func play_at(base: String, where: Vector3, volume_db := 0.0, pitch := 1.0, max_distance := 40.0) -> AudioStreamPlayer3D:
	if not enabled:
		return null
	var s := load_stream(base)
	if s == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = _bus("Effects")
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_distance
	p.unit_size = 5.0
	add_child(p)
	p.global_position = where
	p.finished.connect(p.queue_free)
	p.play()
	return p


func _silence() -> void:
	for p in [rain_light, rain_heavy, wind_loop, _thunder_player]:
		if p != null and p.playing:
			p.stop()
