extends Node3D
## Klang des Ortes (Auftrag 56): fünf leise Schleifen, gemischt nach dem, was wirklich da ist: Leute in der Nähe, eine Kneipe mit offener
## Tür, Vögel am Morgen, der Rhein, die Nacht. Dazu die Glocke zur vollen Stunde, Musik bei Fahndung (drei Spuren, die mit den Sternen
## dazukommen), Herzschlag und dumpfer Ton am Boden, Handschellen, und Moderationen im Autoradio. Ausgeblendete Schleifen laufen nicht.

const PUBS := ["kneipe", "bar", "club", "restaurant", "pizzeria"]
const STATION_VOICES := ["voice_f_2", "voice_m_2", "voice_m_1"]

var sys: Node
var game: Node
var beds := {}                           # Name -> {player, level, want}
var music: AudioStreamPlayer
var music_on := true                     # Schalter im Pausenmenü
var music_level := [0.0, 0.0, 0.0]
var lowpass: AudioEffectLowPassFilter
var _muffle := 0.0
var _heart: AudioStreamPlayer
var _bell: AudioStreamPlayer3D
var _strokes := 0
var _stroke_in := 0.0
var _hour := -1
var _pubs: Array = []
var _tick := 0.0
var _radio_in := FeelBalance.RADIO_FIRST
var _radio_case := ""
var _radio_last := -1
var _duck := 0.0
var _rng := RandomNumberGenerator.new()


func setup(s: Node) -> void:
	sys = s
	game = s.game
	_rng.seed = 5604
	for key: String in FeelBalance.BED_DB:
		var spatial := key in ["pub", "river"]
		var p: Node
		if spatial:
			var p3 := AudioStreamPlayer3D.new()
			p3.unit_size = 9.0 if key == "pub" else 60.0
			p3.max_distance = 34.0 if key == "pub" else 260.0
			p = p3
		else:
			p = AudioStreamPlayer.new()
		p.set("bus", "Ambience")
		p.set("volume_db", FeelBalance.BED_OFF)
		p.set("stream", sys.stream("bed_" + key, true))
		add_child(p)
		beds[key] = {"player": p, "level": 0.0, "want": 0.0}
	_bell = AudioStreamPlayer3D.new()
	_bell.stream = sys.stream("bell")
	_bell.bus = "Ambience"
	_bell.volume_db = FeelBalance.BELL_DB
	_bell.unit_size = 90.0
	_bell.max_distance = 900.0
	_bell.max_polyphony = 3
	add_child(_bell)
	_bell.global_position = FeelBalance.CHURCH
	_heart = AudioStreamPlayer.new()
	_heart.stream = sys.stream("heartbeat", true)
	_heart.volume_db = -60.0
	add_child(_heart)
	_make_music()
	_read_pubs()
	GameState.arrested.connect(_on_arrested)
	Events.on("vehicle_crashed", _on_crash)
	if game.menus.has_method("add_pause_toggle"):
		game.menus.add_pause_toggle("Musik bei Fahndung", func() -> bool: return music_on, func(on: bool) -> void: music_on = on)


func _exit_tree() -> void:
	Events.off("vehicle_crashed", _on_crash)
	_set_lowpass(20500.0)


func _make_music() -> void:
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 3
	for i in 3:
		sync.set_sync_stream(i, sys.stream("chase_%d" % i, true))
		sync.set_sync_stream_volume(i, -60.0)
	music = AudioStreamPlayer.new()
	music.stream = sync
	add_child(music)


func _read_pubs() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	if data is Dictionary:
		for s: Dictionary in data["shops"]:
			if PUBS.has(String(s["kind"])):
				_pubs.append(Vector3(s["door"][0], 1.6, -float(s["door"][1])))


func _process(delta: float) -> void:
	if not game.game_ready:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_listen()
		_tick_clock()
	_mix(delta)
	_tick_bell(delta)
	_tick_music(delta)
	_tick_body(delta)
	if FeelBalance.RADIO:
		_tick_radio(delta)


# ------------------------------------------------------------------------------------------------ Klangbett

## Was ist hier los? Setzt die Zielwerte (0 bis 1) der Schleifen.
func _listen() -> void:
	var p: Vector3 = game.player_pos()
	var h := GameState.hour
	var inside: bool = sys.indoors()
	var damp := 0.18 if inside else (0.45 if game.player_mode() == "car" else 1.0)
	var people := 0
	for n in get_tree().get_nodes_in_group("pedestrians"):
		if (n as Node3D).global_position.distance_squared_to(p) < 24.0 * 24.0:
			people += 1
	var night := clampf(1.0 - absf(fposmod(h - 2.0 + 12.0, 24.0) - 12.0) / 5.0, 0.0, 1.0)      # um 2 Uhr am stillsten
	var pub := Vector3.INF
	var pub_d := 30.0
	for q: Vector3 in _pubs:
		var d := q.distance_to(p)
		if d < pub_d:
			pub_d = d
			pub = q
	var open := 1.0 if h >= 17.0 or h < 2.0 else (0.35 if h >= 11.0 else 0.0)
	_want("voices", clampf(float(people) / 9.0, 0.0, 1.0) * damp)
	_want("pub", open * damp if pub != Vector3.INF else 0.0)
	if pub != Vector3.INF:
		(beds["pub"]["player"] as Node3D).global_position = pub
	var river_d := maxf(FeelBalance.RIVER_X - p.x, 0.0)
	_want("river", clampf(1.2 - river_d / FeelBalance.RIVER_HEAR, 0.0, 1.0) * damp)
	(beds["river"]["player"] as Node3D).global_position = Vector3(FeelBalance.RIVER_X + 8.0, 0.0, p.z)
	var dawn := smoothstep(4.5, 6.0, h) * (1.0 - smoothstep(9.0, 12.0, h) * 0.65) * (1.0 - smoothstep(17.0, 19.0, h))
	_want("birds", dawn * (1.0 - clampf(sys.rain() * 1.6, 0.0, 1.0)) * (1.0 - clampf(float(people) / 14.0, 0.0, 0.7)) * damp)
	_want("night", night * (1.0 - clampf(float(people) / 8.0, 0.0, 0.8)) * damp)


func _want(key: String, v: float) -> void:
	beds[key]["want"] = v


func _mix(delta: float) -> void:
	var on: bool = Sfx.enabled and Sfx.ambience_enabled
	for key: String in beds:
		var b: Dictionary = beds[key]
		var want := float(b["want"]) if on else 0.0
		var level := float(b["level"])
		if level == want and level == 0.0:
			continue
		level = move_toward(level, want, delta / FeelBalance.BED_FADE)
		b["level"] = level
		var p: Node = b["player"]
		if level < 0.01:
			if bool(p.get("playing")):
				p.call("stop")
			continue
		if not bool(p.get("playing")) and p.get("stream") != null:
			p.call("play", _rng.randf() * 5.0)
		p.set("volume_db", float(FeelBalance.BED_DB[key]) + linear_to_db(level))


# ------------------------------------------------------------------------------------------------ Glocke

func _tick_clock() -> void:
	var h := int(GameState.hour)
	if _hour >= 0 and h == (_hour + 1) % 24 and h >= 7 and h <= 22:
		_strokes = (h - 1) % 12 + 1
		_stroke_in = 0.0
	_hour = h


func _tick_bell(delta: float) -> void:
	if _strokes <= 0:
		return
	_stroke_in -= delta
	if _stroke_in <= 0.0:
		_strokes -= 1
		_stroke_in = 2.3
		if Sfx.enabled and Sfx.ambience_enabled and not sys.indoors():
			_bell.play()


# ------------------------------------------------------------------------------------------------ Musik bei Fahndung

func _tick_music(delta: float) -> void:
	var stars: int = sys.stars()
	if GameState.down or not music_on or not Sfx.enabled:
		stars = 0
	if stars == 0 and not music.playing:
		return
	if not music.playing:
		music.play()
	var sum := 0.0
	var sync := music.stream as AudioStreamSynchronized
	for i in 3:
		music_level[i] = move_toward(float(music_level[i]), 1.0 if stars >= int(FeelBalance.MUSIC_FROM[i]) else 0.0, delta / FeelBalance.MUSIC_FADE)
		sum += float(music_level[i])
		sync.set_sync_stream_volume(i, float(FeelBalance.MUSIC_DB[i]) + linear_to_db(maxf(float(music_level[i]), 0.001)))
	if stars == 0 and sum <= 0.0:
		music.stop()


# ------------------------------------------------------------------------------------------------ Am Boden, Verhaftung

func _tick_body(delta: float) -> void:
	var hurt := 0.0
	if GameState.down:
		hurt = 1.0
	elif GameState.health < 30.0:
		hurt = clampf((30.0 - GameState.health) / 30.0, 0.0, 0.8)
	var before := _muffle
	_muffle = move_toward(_muffle, 1.0 if GameState.down else 0.0, delta / 1.2)
	if _muffle != before:
		_set_lowpass(lerpf(20500.0, FeelBalance.DEATH_CUTOFF, smoothstep(0.0, 1.0, sqrt(_muffle))))
	if hurt <= 0.0 or not Sfx.enabled:
		if _heart.playing:
			_heart.stop()
		return
	if not _heart.playing:
		_heart.play()
	_heart.volume_db = lerpf(-22.0, -7.0, hurt)


## Tiefpass auf den Effekten und der Umgebung; der Herzschlag läuft daran vorbei (Bus „Master“).
func _set_lowpass(hz: float) -> void:
	for bus_name in ["Effects", "Ambience"]:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			continue
		var found := -1
		for i in AudioServer.get_bus_effect_count(idx):
			if AudioServer.get_bus_effect(idx, i) is AudioEffectLowPassFilter:
				found = i
		if hz >= 20000.0:
			if found >= 0:
				AudioServer.remove_bus_effect(idx, found)
			continue
		if found < 0:
			AudioServer.add_bus_effect(idx, AudioEffectLowPassFilter.new())
			found = AudioServer.get_bus_effect_count(idx) - 1
		(AudioServer.get_bus_effect(idx, found) as AudioEffectLowPassFilter).cutoff_hz = hz


func _on_arrested(_g: int, _m: float) -> void:
	sys.sound_here("handcuffs", -3.0)


# ------------------------------------------------------------------------------------------------ Radio

func _on_crash(_d: Dictionary) -> void:
	_radio_case = "crash"


func _radio() -> Node:
	var life: Variant = game.systems.get("life")
	return (life.get("parts") as Dictionary).get("radio") if life != null else null


func _tick_radio(delta: float) -> void:
	if _duck > 0.0:
		_duck -= delta
		var idx := AudioServer.get_bus_index("Radio")
		if idx != -1:
			AudioServer.set_bus_volume_db(idx, move_toward(AudioServer.get_bus_volume_db(idx), -9.0 if _duck > 0.6 else 0.0, delta * 24.0))
	var r := _radio()
	if r == null or not bool(r.get("playing")):
		_radio_in = FeelBalance.RADIO_FIRST
		return
	var station := int(r.get("station"))
	if station != _radio_last:
		_radio_last = station
		_radio_in = FeelBalance.RADIO_FIRST
	_radio_in -= delta
	if _radio_in <= 0.0:
		_radio_in = _rng.randf_range(FeelBalance.RADIO_EVERY[0], FeelBalance.RADIO_EVERY[1]) if announce(station) else 4.0


## Was der Sender jetzt sagt: erst die Lage (Fahndung, Unfall, Regen, Nacht, Ruf), sonst etwas aus der Liste.
func radio_text(station: int) -> String:
	var cases: Array = []
	if sys.stars() > 0:
		cases.append("wanted")
	if _radio_case != "":
		cases.append(_radio_case)
		_radio_case = ""
	if sys.rain() > 0.3 and _rng.randf() < 0.5:
		cases.append("rain")
	if (GameState.hour >= 22.0 or GameState.hour < 5.0) and _rng.randf() < 0.4:
		cases.append("night")
	if GameState.reputation >= 25.0 and _rng.randf() < 0.25:
		cases.append("famous")
	for c: String in cases:
		var by: Dictionary = FeelLines.RADIO_CASE[c]
		if by.has(station):
			var car: Variant = game.current_vehicle
			return String(by[station]).replace("{was}", "sitzt am Steuer (%s)" % String(car.get("model_name")).capitalize() if car != null else "unauffällig")
	if not FeelLines.RADIO.has(station):
		return ""
	var list: Array = FeelLines.RADIO[station]["any"]
	return String(list[_rng.randi() % list.size()])


func announce(station: int) -> bool:
	if not sys.quiet():
		return false
	var text := radio_text(station)
	if text == "":
		return true
	sys.sound_here("radio_jingle", -14.0)
	var hold := clampf(1.8 + text.length() * 0.055, 3.0, 9.0)
	_duck = hold + 1.0
	get_tree().create_timer(0.9).timeout.connect(func() -> void:
		sys.say(String(FeelLines.RADIO[station]["who"]), text, null, Vector3.INF, hold)
		sys.sound_here(STATION_VOICES[station], -13.0))
	return true


func save_state() -> Dictionary:
	return {"music": music_on}


func load_state(d: Dictionary) -> void:
	music_on = bool(d.get("music", true))
	_strokes = 0
	_hour = -1


func reset_state() -> void:
	_strokes = 0
	_hour = -1


func collect(add: Callable) -> void:
	add.call("Gefühl", "Glocke schlägt", func() -> String:
		_strokes = 3
		_stroke_in = 0.0
		return "Drei Uhr.")
