extends Node
## Straßenleben (Auftrag 55, Strang `life`, Kurzname `life`): Wetter, mehr Menschen am Platz, Tauben und Krähen, Fensterlichter
## und Wind, Autoradio. Beschreibung: docs/leben.md, Stellwerte: life_balance.gd.
##
## Das System kennt nur den Kern (`game.day_night`, `game.peds`, `game.hud`) und redet mit den anderen über Ereignisse und
## öffentliche Felder: `weather_changed` {state, name, rain, cloud, fog, wind, storm, wet, puddle} geht hinaus; zugehört wird
## `cheats_collect` (Testmenü), `shop_entered`/`shop_left` (drinnen kein Regen), `weapon_fired`/`crime` (Tauben); gelesen werden
## `game.current_vehicle` (Radio, Feld `damage`), die Gruppen `traffic_vehicles` und `pedestrians` und `traffic.sim` (Tempo und Dichte).
## Jeder Teil hat einen Schalter in `life_balance.gd` und lässt sich mit Startangaben abschalten:
##   --life=0           ganzes System aus          --weather=klar|bewoelkt|nieselregen|schauer|gewitter|nebel|auto
##   --leute=0          keine Menschen am Platz    --tauben=0 keine Tauben    --leute=zeigen  (Bilder) Musiker und Gruppe sofort
## Läuft das System nicht, bleibt der Kern unverändert (DayNight ohne `weather`, Verkehr ohne `speed_scale`).

const B := preload("res://scripts/life/ambient/life_balance.gd")
const WeatherModel := preload("res://scripts/life/ambient/weather_model.gd")
const RainFx := preload("res://scripts/life/ambient/rain_fx.gd")
const LifeSound := preload("res://scripts/life/ambient/life_sound.gd")
const Umbrellas := preload("res://scripts/life/ambient/umbrellas.gd")
const SAVE_ID := "life"
const ARG_STATES := {
	"klar": "clear", "clear": "clear", "bewoelkt": "cloudy", "cloudy": "cloudy", "nieselregen": "drizzle", "drizzle": "drizzle",
	"schauer": "shower", "shower": "shower", "gewitter": "storm", "storm": "storm", "nebel": "fog", "fog": "fog",
}

var game: Node
var enabled := false
var model                                  # WeatherModel
var rain_fx                                # RainFx
var sound                                  # LifeSound
var umbrellas                              # Umbrellas
var parts := {}                            # Kurzname -> Node, für Prüfungen ("pigeons", "people", "radio" …)
var indoor := false
var stats := {"events": 0, "flashes": 0, "thunders": 0}

var _slow := 0.0
var _last_key := ""
var _event_cd := 0.0
var _traffic_cd := 0.0
var _saved := {}


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	if String(args.get("life", "1")) == "0":
		print("Straßenleben: aus (--life=0)")
		set_process(false)
		return
	enabled = true
	sound = LifeSound.new()
	add_child(sound)
	sound.setup()
	sound.enabled = B.SOUND_ENABLED
	if B.WEATHER_ENABLED:
		_setup_weather(args)
	# weitere Teile (jeder darf fehlen oder aus sein)
	_add_part("pigeons", "res://scripts/life/ambient/pigeons.gd", B.PIGEONS_ENABLED and String(args.get("tauben", "1")) != "0")
	_add_part("people", "res://scripts/life/ambient/street_people.gd", B.STREET_PEOPLE_ENABLED and String(args.get("leute", "1")) != "0")
	_add_part("radio", "res://scripts/life/ambient/car_radio.gd", B.RADIO_ENABLED)
	_add_part("litter", "res://scripts/life/ambient/litter.gd", B.WIND_ENABLED and model != null)
	_add_part("lanterns", "res://scripts/life/ambient/lanterns.gd", B.LANTERN_HUM_ENABLED)
	Events.on("cheats_collect", _on_cheats_collect)
	Events.on("shop_entered", _on_shop_changed)
	Events.on("shop_left", _on_shop_changed)
	Events.on("rain_shelter", _on_rain_shelter)
	Events.on("rain_roofs", _on_rain_roofs)
	Events.on("home_entered", _on_home_in)     # Auftrag 56 (`home`): in der eigenen Wohnung ist es trocken und leiser
	Events.on("home_left", _on_home_out)
	GameState.register_section(SAVE_ID, _save, _load, _reset)
	print("Straßenleben: Wetter %s, Teile %s" % [model.state if model != null else "aus", parts.keys()])


func _add_part(key: String, path: String, wanted: bool) -> void:
	if not wanted or not ResourceLoader.exists(path):
		return
	var script := load(path) as GDScript
	if script == null:
		push_warning("Straßenleben: Teil lässt sich nicht laden: %s" % path)
		return
	var node: Node = script.new()
	node.name = "Teil_%s" % key
	add_child(node)
	parts[key] = node
	if node.has_method("setup"):
		node.call("setup", self)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats_collect)
	Events.off("shop_entered", _on_shop_changed)
	Events.off("shop_left", _on_shop_changed)
	Events.off("home_entered", _on_home_in)
	Events.off("home_left", _on_home_out)
	if umbrellas != null:
		umbrellas.clear_all()
	if game != null and is_instance_valid(game) and game.get("day_night") != null:
		game.day_night.weather = {}
		Mats.set_puddles(0.0, 0.0)
		Mats.set_facade_life(0.55, 0.0, 0.0)
		var traffic_sys: Node = game.systems.get("traffic") if game.get("systems") != null else null
		if traffic_sys != null and traffic_sys.get("sim") != null:
			traffic_sys.sim.set("speed_scale", 1.0)
			traffic_sys.sim.set("enabled_density", 1.0)


# ------------------------------------------------------------------------------------------------ Wetter

func _setup_weather(args: Dictionary) -> void:
	model = WeatherModel.new()
	model.setup(Balance.WORLD_SEED)
	model.state = model.planned_state(GameState.day, GameState.hour)
	model.state_changed.connect(_on_state_changed)
	model.lightning.connect(func(_s: float) -> void: stats["flashes"] += 1)
	model.thunder.connect(func(d: float) -> void:
		stats["thunders"] += 1
		if sound != null:
			sound.thunder(d))
	var want := String(args.get("weather", "auto")).to_lower()
	if ARG_STATES.has(want):
		model.force(ARG_STATES[want])
		model.state = ARG_STATES[want]
		model.snap()
	else:
		model.snap()                                          # beim Start schon im Zustand des Plans (kein Einblenden)
	if B.RAIN_FX_ENABLED:
		rain_fx = RainFx.new()
		add_child(rain_fx)
		rain_fx.setup()
	if B.UMBRELLAS_ENABLED:
		umbrellas = Umbrellas.new()
		add_child(umbrellas)
		umbrellas.setup(game)
	if game.get("day_night") != null:
		game.day_night.set_weather(model.sky_values())


## Zustand von außen setzen (Testmenü, Prüfungen). `immediately`: ohne Übergang.
func set_weather(state_name: String, immediately := true) -> void:
	if model == null or (state_name != "" and not B.STATES.has(state_name)):
		return                                                # unbekannter Name: nichts ändern
	model.force(state_name)
	if immediately and state_name != "":
		model.state = state_name
		model.snap()
		_on_state_changed("", state_name)


func weather_state() -> String:
	return model.state if model != null else "clear"


func rain_amount() -> float:
	return float(model.values["rain"]) if model != null else 0.0


func wind_amount() -> float:
	return model.wind_gust if model != null else 0.0


func _on_state_changed(_old: String, new_state: String) -> void:
	_send_event(true)
	if game != null and game.get("hud") != null and game.hud != null and B.WEATHER_ENABLED and new_state != "":
		pass        # kein Hinweis im Bild: das Wetter kündigt sich selbst an (Himmel, Regen)


func _send_event(force_send: bool) -> void:
	if model == null:
		return
	var d: Dictionary = model.describe()
	var key := "%s|%d|%d|%d" % [d["state"], roundi(float(d["rain"]) * 10.0), roundi(float(d["fog"]) * 10.0), roundi(float(d["cloud"]) * 10.0)]
	if not force_send and (key == _last_key or _event_cd > 0.0):
		return
	_last_key = key
	_event_cd = 0.4
	stats["events"] += 1
	Events.send("weather_changed", d)


## Auftrag 56: Wer die Kamera unter ein Dach stellt (Bahn, Bus, Unterstand), sagt `{on = true}`, dann fällt um sie herum kein Regen
## (der Ton und die Nässe draußen bleiben).
func _on_rain_shelter(p: Dictionary) -> void:
	if rain_fx != null:
		rain_fx.sheltered = bool(p.get("on", false))


## Auftrag 69: Dächer in der Nähe (ausgefahrene Markisen). Darunter fällt kein Regen, und wer dort steht, klappt den Schirm zu.
func _on_rain_roofs(p: Dictionary) -> void:
	if rain_fx != null:
		rain_fx.roofs = p.get("roofs", [])
	if umbrellas != null:
		umbrellas.roofs = p.get("roofs", [])


func _on_home_in(_d: Dictionary) -> void:
	indoor = true


func _on_home_out(_d: Dictionary) -> void:
	indoor = false


func _on_shop_changed(_d: Dictionary) -> void:
	indoor = _inside_shop()


## Laden im Haus (Auftrag 62, Teil B): Draußen vor dem Fenster regnet es weiter, im Raum nicht (das macht der Shader).
func _in_house() -> bool:
	var shops: Node = game.systems.get("shops") if game != null and game.get("systems") != null else null
	return shops != null and shops.has_method("in_house") and bool(shops.call("in_house"))


func _inside_shop() -> bool:
	var shops: Node = game.systems.get("shops") if game != null and game.get("systems") != null else null
	if shops != null and shops.has_method("current_shop"):
		return shops.call("current_shop") != null
	return false


func _cam_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_position
	return game.call("player_pos") if game != null and game.has_method("player_pos") else Vector3.ZERO


# ------------------------------------------------------------------------------------------------ Takt

func _process(delta: float) -> void:
	if not enabled or game == null:
		return
	var under := WorldDepth.is_below(_cam_pos())             # in der U-Bahn regnet es nicht (Auftrag 62)
	_event_cd = maxf(0.0, _event_cd - delta)
	if model != null:
		model.step(GameState.day, GameState.hour, delta)
		var dn: Node = game.get("day_night")
		if dn != null:
			dn.weather = model.sky_values()
		var rain := float(model.values["rain"])
		if rain_fx != null:
			rain_fx.update(rain, model.wind_gust, _cam_pos(), (indoor and not _in_house()) or under, float(dn.night) if dn != null else 0.0,
					dn.lamp_lights if dn != null else [], delta)
		if sound != null:
			var muffle := B.MUFFLE_INDOOR_DB if indoor or under else (B.MUFFLE_CAR_DB if game.call("player_mode") == "car" else 0.0)
			sound.set_rain(rain, muffle)
			sound.set_wind(model.wind_gust if B.WIND_ENABLED else 0.0, muffle)
		Wiese.set_wind(model.wind_gust)            # Halme und Laub (Auftrag 67)
		if umbrellas != null:
			umbrellas.tick(rain, delta)
		_send_event(false)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.4
		_slow_update()
	_traffic_cd -= delta
	if _traffic_cd <= 0.0:
		_traffic_cd = 1.0
		_update_traffic()


## Boden, Wände und Fenster (Shader-Parameter): ein paar Mal pro Sekunde reicht, die Werte ändern sich langsam.
func _slow_update() -> void:
	var rain: float = float(model.values["rain"]) if model != null else 0.0
	if model != null:
		Mats.set_puddles(model.puddle, clampf(rain * 1.4, 0.0, 1.0) if rain > 0.1 else 0.0)
	var lit: float = _table(B.WINDOW_LIT_BY_HOUR, GameState.hour) if B.WINDOWS_ENABLED else 0.55
	var tv: float = _table(B.TV_FLICKER_BY_HOUR, GameState.hour) if B.WINDOWS_ENABLED else 0.0
	var wet: float = (model.wet * 0.85) if model != null else 0.0
	# Bei Regen sind mehr Fenster hell (dunkler Himmel), bei Gewitter noch mehr
	lit = clampf(lit + rain * 0.18, 0.0, 0.9)
	Mats.set_facade_life(lit, tv, wet)


## Verbundene Tabelle [[Stunde, Wert], …] zur Stunde `h`.
func _table(tab: Array, h: float) -> float:
	for i in range(1, tab.size()):
		if h <= float(tab[i][0]):
			var a: Array = tab[i - 1]
			var b: Array = tab[i]
			var f := (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return lerpf(float(a[1]), float(b[1]), clampf(f, 0.0, 1.0))
	return float(tab[tab.size() - 1][1])


func _update_traffic() -> void:
	if not B.TRAFFIC_WEATHER_ENABLED or model == null or game.get("systems") == null:
		return
	var traffic_sys: Node = game.systems.get("traffic")
	if traffic_sys == null or traffic_sys.get("sim") == null:
		return
	var rain := float(model.values["rain"])
	var fog := float(model.values["fog"])
	traffic_sys.sim.set("speed_scale", (1.0 - (1.0 - B.TRAFFIC_SPEED_RAIN) * rain) * (1.0 - (1.0 - B.TRAFFIC_SPEED_FOG) * fog))
	traffic_sys.sim.set("enabled_density", 1.0 - (1.0 - B.TRAFFIC_DENSITY_RAIN) * rain)


# ------------------------------------------------------------------------------------------------ Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	if model != null:
		for st in B.STATES:
			var s: String = st
			d["add"].call("Wetter", "Wetter: %s" % B.STATE_NAMES[s], func() -> String:
				set_weather(s)
				return "Wetter: %s" % B.STATE_NAMES[s])
		d["add"].call("Wetter", "Wetter: automatisch", func() -> String:
			set_weather("", false)
			return "Wetter nach Tagesplan: %s" % B.STATE_NAMES[model.planned_state(GameState.day, GameState.hour)])
		d["add"].call("Wetter", "Blitz und Donner", func() -> String:
			model.strike()
			return "Blitz!")
	for k in parts:
		var node: Node = parts[k]
		if node.has_method("collect"):
			node.call("collect", d)


# ------------------------------------------------------------------------------------------------ Speichern

func _save() -> Dictionary:
	var out := {}
	for k in parts:
		var node: Node = parts[k]
		if node.has_method("save_state"):
			out[k] = node.call("save_state")
	return out


func _load(data: Dictionary) -> void:
	_saved = data
	for k in parts:
		var node: Node = parts[k]
		if node.has_method("load_state") and data.has(k) and typeof(data[k]) == TYPE_DICTIONARY:
			node.call("load_state", data[k])


func _reset() -> void:
	_saved = {}
	if model != null:
		model.force("")                                       # Neues Spiel: das Wetter folgt wieder dem Tagesplan
	for k in parts:
		var node: Node = parts[k]
		if node.has_method("reset_state"):
			node.call("reset_state")


## Gespeicherter Stand eines Teils (für Teile, die erst nach dem Laden entstehen).
func saved_of(key: String) -> Dictionary:
	var v = _saved.get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}
