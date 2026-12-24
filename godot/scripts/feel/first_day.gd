extends Node
## Der erste Tag (Auftrag 56): eine Mission als Daten, die ein neues Spiel in gut zehn Minuten einmal durch die Stadt führt: Wohnung,
## Büdchen, erster Deal, Kölsch, Bahn, Auto, Ärger, nach Hause. Sie scheitert nie (`fail_on` leer) und lässt sich unter L abbrechen.
## Felder wie in docs/missionen.md, dazu `on_start`: was zu Beginn eines Schritts passiert, `["phone", Text]` (Nachricht von Hein),
## `["say", Wer, Text]` (Untertitel), `["alarm"]` (die Polizei weiß vom Auto).

const HEIN := "s:hein"
const MISSION := {
	"id": "erster_tag",
	"title": "Erster Tag",
	"steps": [
		{"type": "story", "what": "leave", "event": "home_left", "text": "Geh aus der Wohnung",
				"on_start": [["phone", "Morjen. Hein hier. Die Miete zahlt sich nicht von selbst. Komm zum Büdchen am Platz, ich hab was für dich."]]},
		{"type": "goto", "at": "buedchen", "radius": 7.0, "text": "Geh durch den Hof und zum Büdchen am Platz"},
		{"type": "story", "what": "buy", "event": "goods_bought", "at": "buedchen", "text": "Kauf bei Hein am Büdchen Ware ein",
				"on_start": [["say", "Hein", "Da biste ja. Zehn Gramm reichen für den Anfang. Wer aufs Handy guckt und wartet, der will was."]]},
		{"type": "story", "what": "sell", "event": "sale_made", "at": "buedchen", "text": "Verkauf der Person, die da wartet, aber nicht vor der Streife"},
		{"type": "story", "what": "drink", "event": "feel_used", "where": {"what": "koelsch"}, "at": "buedchen", "text": "Trink am Büdchen ein Kölsch auf den ersten Deal",
				"on_start": [["phone", "Hab ich gesehen. Sauber. Komm rum, das erste Kölsch gehört dazu."]]},
		{"type": "story", "what": "board", "event": "transit_boarded", "text": "Warte am Bahnsteig und steig in die Bahn",
				"on_start": [["phone", "Jetzt guck dir das Veedel an. Fahr eine Station mit der Bahn. Und fahr nicht schwarz. Oder doch, mir egal."]]},
		{"type": "story", "what": "ride", "event": "transit_left", "text": "Fahr mit und steig an der nächsten Station aus"},
		{"type": "story", "what": "car", "event": "vehicle_entered", "text": "Besorg dir ein Auto am Straßenrand. Oder lauf nach Hause",
				"on_start": [["phone", "Zurück laufen? Du bist doch kein Tourist. Nimm dir einen Wagen. Aber nicht vor den Augen der Streife."]]},
		{"type": "story", "what": "stars", "text": "Häng die Polizei ab",
				"on_start": [["alarm"], ["say", "Polizeifunk", "An alle: Fahrzeugdiebstahl in der Südstadt, eine Person am Steuer."]]},
		{"type": "goto", "at": "zuhause", "radius": 14.0, "text": "Zurück nach Hause in die Elsaßstraße",
				"on_start": [["phone", "Puh. Das war knapp. Stell die Karre irgendwo ab und geh nach Hause, bevor sie nochmal kommen."]]},
		{"type": "story", "what": "home", "event": "home_entered", "at": "zuhause", "text": "Durch das Tor und den Hof hoch in die Wohnung"},
	],
	"reward": {"dirty": 150.0},
	"fail_on": [],
}

var sys: Node
var game: Node
var told := -1                           # bis zu diesem Schritt ist alles gesagt (nach dem Laden nicht noch einmal)
var hot := false                         # der Wagen ist geklaut, die Polizei weiß davon
var gifts := 0                           # so oft hat Hein ausgeholfen
var _find := {}                          # Marker-Ziele, zweimal je Sekunde neu gesucht: Art -> [Zeit, Ziel]
var _next_customer := 0.0
var _eta := INF
var _eta_at := -10.0
var _start_in := -1.0
var _queue: Array = []                   # [{at, do: Array}]
var _clock := 0.0


## Ein Schritt des ersten Tages: wartet auf sein Ereignis, sieht aber auch am Zustand, ob er erledigt ist. So gibt es keine Sackgasse,
## wenn der Spieler vorgreift, stirbt, verhaftet wird, mittendrin lädt, ohne Ware dasteht oder kein Auto klauen will.
class Story extends StepType:
	var day: Node                       # first_day.gd

	func required() -> Array:
		return ["what"]

	func events_for(step: Dictionary) -> Array:
		return [String(step["event"])] if step.has("event") else []

	func on_event(sys: Node, step: Dictionary, st: Dictionary, _event: StringName, data: Dictionary) -> bool:
		if String(step["what"]) == "ride":
			return rode(sys, st)
		if String(step["what"]) == "car":
			day.hot = String(data.get("source", "")) in ["parked", "traffic"]
		return StepTypes.matches(step.get("where", {}), data)

	func skip(_sys: Node, step: Dictionary) -> bool:
		match String(step["what"]):
			"sell":
				return GameState.sales_count > 0
			"drink":
				return not (day.sys.parts["touch"].koelsch as Array).is_empty()
			"stars":
				return not day.hot and int(day.sys.stars()) == 0
		return is_done(step)

	func is_done(step: Dictionary) -> bool:
		match String(step["what"]):
			"leave":
				return not bool(day.home().inside)
			"home":
				return bool(day.home().inside)
			"board":
				return day.aboard()
			"car":
				return String(day.game.player_mode()) == "car"
		return false

	## Mitgefahren ist, wer woanders steht als beim Einsteigen (nur kurz hinein und wieder hinaus zählt nicht).
	func rode(sys: Node, st: Dictionary) -> bool:
		return StepTypes.flat_distance(sys.player_pos(), st["from"]) > 90.0

	func start(sys: Node, _step: Dictionary, st: Dictionary) -> void:
		st["from"] = sys.player_pos()
		st["t"] = 0.0
		st["wait"] = 8.0                # so lange hat die Fahndung Zeit anzufangen
		st["away"] = 0

	func tick(sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		var what := String(step["what"])
		if what == "stars":
			st["wait"] = float(st["wait"]) - dt
			st["t"] = float(st["t"]) + dt if int(day.sys.stars()) == 0 else 0.0
			return float(st["wait"]) <= 0.0 and float(st["t"]) >= 2.0
		if what == "ride":
			return not day.aboard() and not day.game.busy_scene and rode(sys, st)
		if what in ["buy", "sell"]:
			day.help_out(what)
			day.need_customer()
		if what == "car":
			# Wer nicht klauen will, geht zu Fuß heim: auch gut. Nach dem Aufwachen im Bett zählt das nicht
			var d := StepTypes.flat_distance(sys.player_pos(), sys.resolve({"at": "zuhause"}))
			if day.game.busy_scene or GameState.down:
				st["away"] = 0
			elif d > 60.0:
				st["away"] = 1
			elif d < 14.0 and int(st["away"]) == 1:
				return true
		st["t"] = float(st["t"]) + dt if is_done(step) else 0.0
		return float(st["t"]) >= 0.3

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		if String(step["what"]) == "sell" and GameState.total_grams() == 0:
			return "Die Ware ist weg. Geh zu Hein, er hilft dir aus" if GameState.dirty < FeelBalance.HELP_BELOW else "Die Ware ist weg. Kauf bei Hein neue ein"
		if String(step["what"]) == "ride" and not day.aboard():
			return "Steig wieder ein und fahr eine Station mit"
		return String(step["text"])

	func counter(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		if String(step["what"]) == "board" or String(step["what"]) == "ride" and not day.aboard():
			return day.next_tram()
		return ""

	func target(sys: Node, step: Dictionary, _st: Dictionary) -> Variant:
		match String(step["what"]):
			"sell":
				if GameState.total_grams() > 0:
					var c: Variant = day.waiting_customer()
					if c != null:
						return c
			"drink":
				return day.tap_point()
			"board":
				return day.nearest_stop()
			"ride":
				return null if day.aboard() else day.nearest_stop()
			"car":
				return day.nearest_car()
		return sys.resolve(step) if step.has("at") else null


func setup(s: Node) -> void:
	sys = s
	game = s.game
	var type := Story.new()
	type.day = self
	StepTypes.register("story", type)
	Events.on("game_ready", _on_ready)
	Events.on("mission_step", _on_step)
	Events.on("home_entered", _on_home)
	Events.on("mission_finished", _on_end)


func _exit_tree() -> void:
	Events.off("game_ready", _on_ready)
	Events.off("mission_step", _on_step)
	Events.off("home_entered", _on_home)
	Events.off("mission_finished", _on_end)


## Die Orte hängen an Büdchen, Wohnung und Haltestelle, deshalb erst, wenn alles steht. Ohne eins davon gibt es die Mission nicht.
func register_mission() -> bool:
	var m: Variant = game.systems.get("game")
	if m == null or game.systems.get("home") == null or game.systems.get("deal") == null:
		return false
	var flat: Node = home()
	var gate: Vector3 = flat.to_world(Vector3(float(flat.home["gate_x"]) - 3.0, 0.0, flat.foot_z()))
	m.add_place("buedchen", "dem Büdchen", game.respawn_point.x, game.respawn_point.z)
	m.add_place("zuhause", "deiner Haustür", gate.x, gate.z)
	if not m.defs.has("erster_tag"):
		var errors: Array = m.add_mission(MISSION.duplicate(true))
		if not errors.is_empty():
			push_warning("Mission erster_tag: %s" % "; ".join(errors))
			return false
	return true


## Wartet die Mission gerade auf diesen Schritt?
func wants(what: String) -> bool:
	var m: Variant = game.systems.get("game")
	return m != null and m.runner.active_id == "erster_tag" and String(m.runner.current_step().get("what", "")) == what


func home() -> Node:
	return game.systems["home"]


func aboard() -> bool:
	return game.player_mode() == "ride"


## Sucht höchstens zweimal je Sekunde neu, damit der Marker nicht flackert und nichts kostet.
func _cached(key: String, pick: Callable) -> Variant:
	var e: Array = _find.get(key, [])
	if not e.is_empty() and _clock - float(e[0]) < 0.5 and (not (e[1] is Object) or is_instance_valid(e[1])):
		return e[1]
	var found: Variant = pick.call()
	_find[key] = [_clock, found]
	return found


## Wer wartet, steht am nächsten und ist noch zu haben. Wer schon Ziel ist, bleibt es, solange das gilt.
func waiting_customer() -> Variant:
	return _cached("kunde", func() -> Variant:
		var here: Vector3 = game.player_pos()
		var best: Node3D = null
		var bd := 130.0
		for c: Variant in game.customers.active:
			if not is_instance_valid(c) or c.has_meta("leaving") or c.has_meta("order") or c.state not in [Pedestrian.State.STAND, Pedestrian.State.ORDER]:
				continue
			var d: float = here.distance_to(c.global_position) + (0.0 if c.state == Pedestrian.State.STAND else 40.0)
			if d < bd:
				bd = d
				best = c
		return best)


## Wer von zu Hause kommt, findet den Platz sonst leer vor: Solange die Mission Kundschaft braucht, ist jemand da oder unterwegs.
func need_customer(ready_made := false) -> void:
	if _clock < _next_customer:
		return
	_next_customer = _clock + 6.0
	if waiting_customer() == null:
		game.customers.spawn_customer(ready_made, game.respawn_point)


func tap_point() -> Vector3:
	for p: Dictionary in sys.parts["touch"].points:
		if p["kind"] == "koelsch":
			return p["pos"]
	return game.respawn_point


## Mitte des nächsten Bahnsteigs.
func nearest_stop() -> Variant:
	return _cached("halt", func() -> Variant:
		var tram: Variant = game.systems.get("tram")
		var best: Variant = null
		if tram == null:
			return best
		var here: Vector3 = game.player_pos()
		for rail: Object in tram.rails:
			for stop: Dictionary in rail.stops:
				var s := (float(stop["a"]) + float(stop["b"])) * 0.5
				var d: Vector3 = rail.dir_at(s)
				# auf den Bahnsteig, neben das Wartehäuschen in der Mitte
				var p: Vector3 = rail.pos_at(s) + Vector3(-d.z, 0.0, d.x) * float(stop["side"]) * 2.5 + d.normalized() * 11.0 + Vector3(0, 0.60, 0)
				if best == null or here.distance_to(p) < here.distance_to(best):
					best = p
		return best)


## Wann die nächste Bahn kommt, sobald man in der Nähe wartet: „in 0:42“.
func next_tram() -> String:
	var at: Variant = nearest_stop()
	if at == null or StepTypes.flat_distance(game.player_pos(), at) > 40.0:
		return ""
	var tram: Node = game.systems["tram"]
	if _clock - _eta_at > 1.0:
		_eta_at = _clock
		_eta = INF
		for i in tram.rails.size():
			for k in tram.rails[i].stops.size():
				var stop: Dictionary = tram.rails[i].stops[k]
				if StepTypes.flat_distance(tram.rails[i].pos_at((float(stop["a"]) + float(stop["b"])) * 0.5), at) > 45.0:
					continue
				for e: Dictionary in tram.upcoming(i, 1, k):
					_eta = minf(_eta, float(e["eta"]))
	if _eta == INF:
		return ""
	var left := _eta - (_clock - _eta_at)
	return "Bahn ist da" if left < 1.0 else "Bahn in " + StepTypes.clock(left)


func nearest_car() -> Variant:
	return _cached("wagen", func() -> Variant:
		var here: Vector3 = game.player_pos()
		var best: Node3D = null
		var bd := 120.0
		for c: Variant in game.world.parked:
			if is_instance_valid(c) and here.distance_to(c.global_position) < bd:
				bd = here.distance_to(c.global_position)
				best = c
		return best)


## Pleite oder ohne Ware (verkauft, verloren, beschlagnahmt): Hein streckt etwas vor, statt dass die Mission stehen bleibt.
func help_out(what: String) -> void:
	if gifts >= 3 or game.menus.is_open() or GameState.down or game.busy_scene:
		return
	var broke := GameState.dirty < FeelBalance.HELP_BELOW
	if not broke or (what == "sell" and GameState.total_grams() > 0):
		return
	if StepTypes.flat_distance(game.player_pos(), game.respawn_point) > 5.0:
		return
	gifts += 1
	GameState.add_grams(Balance.PRODUCT, FeelBalance.HELP_GRAMS)
	sys.say("Hein", "Nix mehr in der Tasche? Hier, fünf Gramm auf Vorschuss. Mach was draus.", null, game.hein.global_position + Vector3(0, 1.5, 0))
	game.hud.toast("+%d g von Hein" % FeelBalance.HELP_GRAMS, "gain")
	if what == "buy":
		Events.send("goods_bought", {"supplier": "hein", "grams": FeelBalance.HELP_GRAMS, "total": 0.0})


func _on_ready(_d: Dictionary) -> void:
	register_mission()


## Ein neues Spiel fängt zu Hause an (`HomeSystem.begin_at_home`): kurz nach dem Aufwachen meldet sich Hein.
func _on_home(_d: Dictionary) -> void:
	if GameState.day == 0 and GameState.sales_count == 0 and GameState.tips_enabled and _start_in < 0.0 and told < 0 and not _done():
		_start_in = 4.5


func _done() -> bool:
	var m: Variant = game.systems.get("game")
	return m == null or m.is_done("erster_tag") or m.runner.is_active()


func start() -> bool:
	if not register_mission() or _done():
		return false
	told = -1
	game.tip_step = -1                    # die alten drei Hinweise führt jetzt die Mission
	game.hud.hide_tip()
	return game.systems["game"].start_mission("erster_tag")


func _process(delta: float) -> void:
	if not game.game_ready:
		return
	_clock += delta
	if _start_in > 0.0 and not game.busy_scene and not game.menus.is_open():
		_start_in -= delta
		if _start_in <= 0.0:
			_start_in = -1.0
			start()
	if told == 1 and not game.busy_scene:            # auf dem Weg zum Platz: dort steht schon jemand, bevor man ihn sieht
		var far := StepTypes.flat_distance(game.player_pos(), game.respawn_point)
		if far > 60.0 and far < 110.0:
			need_customer(true)
	if not _queue.is_empty() and _clock >= float(_queue[0]["at"]):
		_run(_queue.pop_front()["do"])


func _on_end(_d: Dictionary) -> void:
	game.patrol.mercy = false


func _on_step(d: Dictionary) -> void:
	if String(d.get("id", "")) != "erster_tag":
		return
	var i := int(d.get("step", 0))
	game.patrol.mercy = String((MISSION["steps"][i] as Dictionary).get("what", "")) == "sell"
	if i <= told:
		return
	told = i
	var at := _clock + 1.4
	for a: Array in (MISSION["steps"][i] as Dictionary).get("on_start", []):
		_queue.append({"at": at, "do": a})
		at += 2.2


func _run(a: Array) -> void:
	match String(a[0]):
		"phone":
			var deal: Variant = game.systems.get("deal")
			if deal != null:
				deal.orders.say(HEIN, String(a[1]))
		"say":
			sys.say(String(a[1]), String(a[2]), null, game.hein.global_position + Vector3(0, 1.5, 0) if String(a[1]) == "Hein" else Vector3.INF)
		"alarm":
			var w: Variant = game.systems.get("wanted")
			if hot and w != null and int(w.level) == 0:
				w.set_level(1)
				w.set_heat(43.0)                 # knapp unter zwei Sternen: rund eine Viertelminute Druck, ohne dass es ernst wird


func save_state() -> Dictionary:
	return {"told": told, "hot": hot, "gifts": gifts}


func load_state(d: Dictionary) -> void:
	told = int(d.get("told", -1))
	hot = bool(d.get("hot", false))
	gifts = int(d.get("gifts", 0))
	_find.clear()
	_queue.clear()
	_start_in = -1.0


func reset_state() -> void:
	told = -1
	hot = false
	game.patrol.mercy = false
	gifts = 0
	_find.clear()
	_queue.clear()
	_start_in = -1.0


func collect(add: Callable) -> void:
	add.call("Gefühl", "Mission „Erster Tag“ starten", func() -> String:
		return "Läuft." if start() else "Geht gerade nicht (Mission läuft oder schon erledigt).")
