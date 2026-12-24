class_name HauslebenSystem
extends Node
## Häuser und Läden haben einen Tag (Auftrag 69, docs/hausleben.md): Markisen, Rollgitter, Auslagen, Leute an der Tür, Fenster, Balkone, Technik.
## Jeder Teil ist ein Node aus `HauslebenBalance.PARTS` und darf fehlen. Er kann haben:
##   setup(sys: HauslebenSystem)     einmal beim Laden
##   tick(delta: float)              jedes Bild; die Zeit wird je Teil gemessen (`cost`, `peak`, Prüfung `check_hausleben`)
##   rest()                          die Grafikstufe ist gefallen, der Teil wird nicht mehr gerechnet: alles wegräumen (ohne `rest` läuft `clear`)
##   pace() -> int                   erst in so vielen Bildern wieder (mit der Zeit dazwischen): Wer gerade nichts bewegt, rechnet seltener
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
var spent := {}                          # Kurzname -> Zeit seit dem Laden in µs (tools/measure_hausleben.gd)
var rain := 0.0
var wet := 0.0                           # wie nass der Boden ist (hinkt dem Regen hinterher)
var wind := 0.12
var cloud := 0.2
var storm := false
var night := 0.0
var jumped := false                      # die Uhr ist in diesem Bild gesprungen (Schlafen, Laden, Testmenü): nichts läuft mehr nach, alles steht gleich richtig
var _ticks: Array = []
var _last_clock := -1.0
var lent: Array[Dictionary] = []          # Passanten, die gerade pausieren, weil jemand anderes auf der Straße ist: {ped, guest, tour}
var _lent_t := 0.0
var _resting := {}                       # Teile, die auf dieser Grafikstufe aus sind


func setup(g: Node) -> void:
	game = g
	current = self
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("hausleben", "all"))
	if want == "0":
		set_process(false)
		return
	shops = g.systems.get("shops") if g.get("systems") != null else null
	HausTon.warm()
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
			_ticks.append([key, node, 0.0, _ticks.size(), node.has_method("pace")])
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


## `laden_offen {shop, open, pos, jumped}`: Jemand schließt auf oder zu. Wer etwas vor den Laden stellt (System `loses`), räumt es damit weg.
var _shops_open := {}
var _shop_turn := 0

func _tell_shops() -> void:
	var helfer := part("helfer")
	if helfer == null or helfer.places.is_empty():
		return
	var ids: Array = helfer.places.keys() if jumped or _shop_turn == 0 else _shop_ids
	_shop_ids = ids
	for i in (ids.size() if jumped else 24):
		var id: String = ids[(_shop_turn + i) % ids.size()]
		var p: Dictionary = helfer.places[id]
		var on := open_at(p["def"])
		if _shops_open.get(id) != on:
			_shops_open[id] = on
			Events.send("laden_offen", {"shop": id, "open": on, "pos": (p["xf"] as Transform3D).origin, "jumped": jumped})
	_shop_turn = 0 if _shop_turn + 24 >= ids.size() else _shop_turn + 24


var _shop_ids: Array = []


# --- Tausch: Niemand kommt zusätzlich -----------------------------------------------------------------------------------------------------------

## `guest` (jemand aus einem Laden oder Haus) ist auf die Straße getreten: Dafür pausiert ein Passant, den gerade niemand sieht. So sind nie mehr
## Leute unterwegs als ohne dieses System; jede Figur kostet Rechenzeit. Kommt `guest` in den Vorrat zurück oder verschwindet, ist auch der Passant wieder da.
func trade(guest: Pedestrian) -> void:
	var mgr: Variant = game.get("peds")
	var cam := get_viewport().get_camera_3d()
	if not mgr is PedManager or cam == null:
		return
	var best: Pedestrian = null
	var least := INF
	for p: Pedestrian in (mgr as PedManager).peds:
		if not is_instance_valid(p) or p == guest or p.role != "civil" or not p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE] or not p.is_in_group("pedestrians"):
			continue
		if p.get_meta_list().any(func(m: StringName) -> bool: return not m in PLAIN):       # trägt etwas, hat einen Hund, gehört zu einer Szene
			continue
		var d := p.global_position.distance_to(cam.global_position)
		if d > 9.0 and d < least and not _sees(cam, p.global_position):
			best = p
			least = d
	if best == null:
		return
	best.remove_from_group("pedestrians")
	best.visible = false
	best.process_mode = Node.PROCESS_MODE_DISABLED
	best.agent.avoidance_enabled = false
	lent.append({"ped": best, "guest": guest.get_instance_id(), "tour": guest.get_meta("tour", 0)})


const PLAIN := [&"pool_rec", &"seed", &"cid", &"contact_id", &"contact_kind", &"tour", &"life_walk", &"walk_side", &"walk_side_until", &"walk_from", &"walk_from_at"]


static func _sees(cam: Camera3D, at: Vector3) -> bool:
	return cam.is_position_in_frustum(at + Vector3(0, 0.3, 0)) or cam.is_position_in_frustum(at + Vector3(0, 1.7, 0))


func _tick_lent(all := false) -> void:
	for e: Dictionary in lent.duplicate():
		var g: Variant = instance_from_id(e["guest"])
		if not all and is_instance_valid(g) and not (g as Node).is_queued_for_deletion() and (g as Node).is_in_group("pedestrians") and int((g as Node).get_meta("tour", 0)) == int(e["tour"]):
			continue
		var ped: Variant = e["ped"]
		if not is_instance_valid(ped):
			lent.erase(e)
			continue
		var p := ped as Pedestrian
		var cam := get_viewport().get_camera_3d()
		if cam != null and (_sees(cam, p.global_position) or p.global_position.distance_to(cam.global_position) > 120.0):       # dort stünde plötzlich jemand
			var at := NavPoints.random_point_near(p.get_world_3d().navigation_map, player_pos(), 45.0, 110.0)
			if _sees(cam, at) and not all:
				continue                       # nächstes Mal
			p.global_position = at
			p.reset_physics_interpolation()
		lent.erase(e)
		p.process_mode = Node.PROCESS_MODE_INHERIT
		p.agent.avoidance_enabled = true
		p.visible = true
		p.add_to_group("pedestrians")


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
	wet = float(d.get("wet", rain))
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
	_lent_t -= delta
	if _lent_t <= 0.0:
		_lent_t = 0.5
		_tick_lent()
	if jumped or Engine.get_process_frames() % 16 == 0:
		_tell_shops()
	for t: Array in _ticks:
		if not allowed(t[0]):
			if not _resting.has(t[0]):          # sonst stünde, wer gerade am Fenster lehnt, dort für immer still
				_resting[t[0]] = true
				var node := t[1] as Node
				if node.has_method("rest"):
					node.call("rest")
				elif node.has_method("clear"):
					node.call("clear")
			continue
		_resting.erase(t[0])
		t[2] = float(t[2]) + delta
		t[3] = int(t[3]) - 1
		if int(t[3]) > 0 and not jumped:
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call("tick", t[2])
		t[2] = 0.0
		t[3] = int((t[1] as Node).call("pace")) if t[4] else 1
		var us := float(Time.get_ticks_usec() - t0)
		spent[t[0]] = float(spent.get(t[0], 0.0)) + us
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
	_tick_lent(true)
	_last_clock = -1.0
	_shops_open.clear()
	for key: String in parts:
		if (parts[key] as Node).has_method("clear"):
			parts[key].call("clear")
