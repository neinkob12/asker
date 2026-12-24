class_name HauslebenSystem
extends Node
## Häuser und Läden haben einen Tag (Auftrag 69, docs/hausleben.md): Markisen, Rollgitter, Auslagen, Leute an der Tür, Fenster, Balkone, Technik.
## Jeder Teil ist ein Node aus `HauslebenBalance.PARTS` und darf fehlen. Er kann haben:
##   setup(sys: HauslebenSystem)     einmal beim Laden
##   tick(delta: float)              jedes Bild; die Zeit wird je Teil gemessen (`cost`, `peak`, Prüfung `check_hausleben`)
##   clear()                         Neues Spiel und Laden: alles auf den Stand, den Uhr und Wetter vorgeben
##   cheats(add, place)              Knöpfe fürs Testmenü
##   save() -> Dictionary, load_state(d)      eigener Teil im Spielstand (Abschnitt „hausleben“), nur was der Spieler verändert hat
## Abschalten: `-- --hausleben=0` alles, `-- --hausleben=markisen,gitter` nur diese.
## Andere Systeme kennt es nur über `Events`, `game.systems` (darf fehlen) und die Gruppe `shop_fronts`.

const SAVE_ID := "hausleben"

static var current: HauslebenSystem = null

var game: Node
var shops: Node = null                   # System `shops` (Öffnungszeiten, Räume); darf fehlen
var parts := {}                          # Kurzname -> Node
var cost := {}                           # Kurzname -> geglättete Zeit je Bild in µs
var peak := {}                           # Kurzname -> größte Zeit eines Bildes in µs
var rain := 0.0
var wind := 0.12
var cloud := 0.2
var storm := false
var night := 0.0
var jumped := false                      # die Uhr ist in diesem Bild gesprungen (Schlafen, Laden, Testmenü): nichts läuft mehr nach, alles steht gleich richtig
var _ticks: Array = []
var _last_clock := -1.0


func setup(g: Node) -> void:
	game = g
	current = self
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("hausleben", "all"))
	if want == "0":
		set_process(false)
		return
	shops = g.systems.get("shops") if g.get("systems") != null else null
	Events.on("weather_changed", _on_weather)
	Events.on("cheats_collect", _on_cheats_collect)
	for key: String in HauslebenBalance.PARTS:
		var path := String(HauslebenBalance.PARTS[key]["file"])
		if (want != "all" and want != "1" and not want.split(",").has(key)) or not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null:
			push_warning("Hausleben: Teil lässt sich nicht laden: %s" % path)
			continue
		var node: Node = script.new()
		node.name = "Haus_%s" % key
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
		if node.has_method("setup"):
			node.call("setup", self)
		if node.has_method("tick"):
			_ticks.append([key, node])
	GameState.register_section(SAVE_ID, _save, _load, _reset)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)
	Events.off("cheats_collect", _on_cheats_collect)
	if current == self:
		current = null


func part(key: String) -> Node:
	return parts.get(key)


func allowed(key: String) -> bool:
	return DetailsSystem.level() <= int(HauslebenBalance.PARTS[key]["level"])


## Ist die Straße schon voll? Dann kommt niemand Zusätzliches heraus; jede Figur kostet Rechenzeit.
func crowded() -> bool:
	return get_tree().get_node_count_in_group("pedestrians") >= HauslebenBalance.CROWD_MAX


func player_pos() -> Vector3:
	return game.player_pos()


func eye() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else player_pos()


func hour() -> float:
	return float(game.day_night.hour)


## Spielstunden seit Tag 0: So merkt man, dass jemand geschlafen hat.
func clock() -> float:
	return float(GameState.day) * 24.0 + hour()


## Offen in `shift` Stunden (−0,2 = war vor zwölf Minuten offen)? Ohne das System `shops` gelten Feiertage nicht.
func open_at(kind_def: Dictionary, shift := 0.0) -> bool:
	if not ShopBalance.CLOSING_ENABLED:
		return true
	if shops != null and bool(shops.call("is_holiday", GameState.day)) and not bool(kind_def.get("open_on_holiday", false)):
		return false
	var h := hour() + shift
	var day := posmod(GameState.weekday + floori(h / 24.0), 7)
	return ShopKinds.is_open(kind_def, day, fposmod(h, 24.0))


## Fester Wurf aus einer Kennung: 0 bis 1, in jedem Spiel gleich.
static func luck(key: String, salt := 0) -> float:
	return float(absi(hash(key + str(salt))) % 10007) / 10007.0


func _on_weather(d: Dictionary) -> void:
	rain = float(d.get("rain", 0.0))
	wind = float(d.get("wind", 0.12))
	cloud = float(d.get("cloud", 0.2))
	storm = float(d.get("storm", 0.0)) > 0.5


func _process(delta: float) -> void:
	if game == null or game.get("day_night") == null:
		return
	var now := clock()
	jumped = _last_clock < 0.0 or absf(now - _last_clock) > HauslebenBalance.JUMP_HOURS
	_last_clock = now
	night = float(game.day_night.night)
	for t: Array in _ticks:
		if not allowed(t[0]):
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call("tick", delta)
		var us := float(Time.get_ticks_usec() - t0)
		cost[t[0]] = lerpf(float(cost[t[0]]), us, 0.02)
		if not jumped:                             # nach Laden und Zeitsprung darf ein Bild länger dauern
			peak[t[0]] = maxf(float(peak[t[0]]), us)


func _on_cheats_collect(d: Dictionary) -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("cheats"):
			parts[key].call("cheats", d["add"], d["place"])


func _save() -> Dictionary:
	var out := {}
	for key: String in parts:
		if (parts[key] as Node).has_method("save"):
			var d: Dictionary = parts[key].call("save")
			if not d.is_empty():
				out[key] = d
	return out


func _load(d: Dictionary) -> void:
	_reset()
	for key: String in parts:
		if (parts[key] as Node).has_method("load_state"):
			parts[key].call("load_state", d.get(key, {}))


func _reset() -> void:
	_last_clock = -1.0
	for key: String in parts:
		if (parts[key] as Node).has_method("clear"):
			parts[key].call("clear")
