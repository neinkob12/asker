extends Node
## Autoradio (Auftrag 55, Strang `life`): Sitzt der Spieler im Auto, spielt ein Sender (drei Schleifen aus assets/audio/life/, von
## tools/build_life_audio.py erzeugt: ruhiger Beat, Nachrichten-Gemurmel, Klassik-ähnlich). Taste Y wechselt den Sender, dann
## „aus“, dann wieder von vorn. Beschädigtes Auto: ab `RADIO_DAMAGE_MUFFLED` wird der Ton dumpf, ab `RADIO_DAMAGE_OFF` fällt das
## Radio aus. Der Sender wird im Spielstand gemerkt (Abschnitt `life`, Schlüssel `radio`). Kurze Anzeige im Bild beim Wechsel.

const B := preload("res://scripts/life/ambient/life_balance.gd")
const BUS := "Radio"
const ACTION := "radio_next"

var game: Node
var system: Node
var station := 0                            # 0 .. Zahl der Sender−1; Zahl der Sender = aus
var playing := false
var player: AudioStreamPlayer
var lowpass: AudioEffectLowPassFilter
var in_car := false
var broken := false
var stats := {"switches": 0, "starts": 0}
var _streams: Array = []
var _made_bus := false


func setup(sys: Node) -> void:
	system = sys
	game = sys.game
	name = "Radio"
	_streams.clear()
	for st in B.RADIO_STATIONS:
		_streams.append(sys.sound.loop_stream(String(st[1])))
	_make_bus()
	player = AudioStreamPlayer.new()
	player.bus = BUS if AudioServer.get_bus_index(BUS) != -1 else "Master"
	player.volume_db = B.RADIO_VOLUME_DB
	add_child(player)
	if Controls.add_key(ACTION, B.RADIO_KEY, "Y   Radiosender wechseln (im Auto)"):
		# Die Taste mit dem Buchstaben Y, egal auf welchem Tastaturlayout (QWERTZ: dort sitzt sie woanders als bei QWERTY)
		InputMap.action_erase_events(ACTION)
		var ev := InputEventKey.new()
		ev.keycode = B.RADIO_KEY
		InputMap.action_add_event(ACTION, ev)
	elif not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)               # Taste schon an anderes vergeben: das Radio bleibt ohne Taste (Testmenü geht), `_input` fragt aber keine fehlende Aktion ab
	if B.RADIO_START_STATION >= 0:
		station = B.RADIO_START_STATION


func _exit_tree() -> void:
	if player != null and player.playing:
		player.stop()
	# der Bus „Radio“ gehört diesem Teil: ohne das System ist er weg (der Spielstand der Busse bleibt wie vorher)
	var idx := AudioServer.get_bus_index(BUS)
	if idx != -1 and _made_bus:
		AudioServer.remove_bus(idx)


func _make_bus() -> void:
	var idx := AudioServer.get_bus_index(BUS)
	if idx == -1:
		_made_bus = true
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS)
		AudioServer.set_bus_send(idx, "Master")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(idx, lp)
	for i in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, i)
		if fx is AudioEffectLowPassFilter:
			lowpass = fx


func _process(_delta: float) -> void:
	if game == null:
		return
	var v: Variant = game.get("current_vehicle")
	var now_in := v != null and is_instance_valid(v)
	var damage := 0.0
	if now_in:
		var dv: Variant = (v as Object).get("damage")
		if typeof(dv) == TYPE_FLOAT or typeof(dv) == TYPE_INT:
			damage = float(dv)
	broken = damage >= B.RADIO_DAMAGE_OFF
	if now_in != in_car:
		in_car = now_in
		if in_car:
			stats["starts"] += 1
			_announce()
	var want: bool = in_car and station < _streams.size() and not broken and system.sound.enabled
	if want and _streams[station] != null:
		if not playing or player.stream != _streams[station]:
			player.stream = _streams[station]
			player.play()
			playing = true
		if lowpass != null:
			lowpass.cutoff_hz = lerpf(20000.0, 2200.0, clampf((damage - B.RADIO_DAMAGE_MUFFLED) / (B.RADIO_DAMAGE_OFF - B.RADIO_DAMAGE_MUFFLED), 0.0, 1.0))
		player.volume_db = B.RADIO_VOLUME_DB
	elif playing:
		player.stop()
		playing = false


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(ACTION) or game == null or not in_car:
		return
	next_station()
	get_viewport().set_input_as_handled()


func next_station() -> void:
	station = (station + 1) % (_streams.size() + 1)
	stats["switches"] += 1
	_announce()


func station_name() -> String:
	return String(B.RADIO_STATIONS[station][0]) if station < B.RADIO_STATIONS.size() else "Radio aus"


func _announce() -> void:
	if game != null and game.get("hud") != null and game.hud != null and in_car:
		game.hud.toast(("Radio: %s" % station_name()) if not broken else "Das Radio ist hinüber", "info")


## Testmenü.
func collect(d: Dictionary) -> void:
	d["add"].call("Leben", "Radiosender wechseln", func() -> String:
		next_station()
		return "Radio: %s (hört man im Auto)" % station_name())


func save_state() -> Dictionary:
	return {"station": station}


func load_state(data: Dictionary) -> void:
	var v: Variant = data.get("station", station)
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:      # kaputter Spielstand (null, Text): beim alten Wert bleiben
		station = clampi(int(v), 0, B.RADIO_STATIONS.size())


func reset_state() -> void:
	station = 0
