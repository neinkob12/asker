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
		{"type": "event", "event": "home_left", "text": "Geh aus der Wohnung",
				"on_start": [["phone", "Morjen. Hein hier. Die Miete zahlt sich nicht von selbst. Komm zum Büdchen am Platz, ich hab was für dich."]]},
		{"type": "goto", "at": "buedchen", "radius": 7.0, "text": "Geh durch den Hof und zum Büdchen am Platz"},
		{"type": "event", "event": "goods_bought", "at": "buedchen", "text": "Kauf bei Hein Ware ein",
				"on_start": [["say", "Hein", "Da biste ja. Zehn Gramm reichen für den Anfang. Wer aufs Handy guckt und wartet, der will was."]]},
		{"type": "sell", "count": 1, "text": "Verkauf an jemanden, der wartet: Kunden stehen am Platz"},
		{"type": "event", "event": "feel_used", "where": {"what": "koelsch"}, "at": "buedchen", "text": "Trink am Büdchen ein Kölsch auf den ersten Deal",
				"on_start": [["phone", "Hab ich gesehen. Sauber. Komm rum, das erste Kölsch gehört dazu."]]},
		{"type": "event", "event": "transit_boarded", "at": "haltestelle", "text": "Steig in die Bahn oder den Bus",
				"on_start": [["phone", "Jetzt guck dir das Veedel an. Fahr eine Station mit der Bahn. Und fahr nicht schwarz. Oder doch, mir egal."]]},
		{"type": "event", "event": "transit_left", "text": "Fahr mit und steig an der nächsten Station aus"},
		{"type": "enter_vehicle", "source": "stolen", "text": "Besorg dir ein Auto: eins am Straßenrand tut es",
				"on_start": [["phone", "Zurück laufen? Du bist doch kein Tourist. Nimm dir einen Wagen. Aber nicht vor den Augen der Streife."]]},
		{"type": "lose_stars", "text": "Häng die Polizei ab",
				"on_start": [["alarm"], ["say", "Polizeifunk", "An alle: Fahrzeugdiebstahl in der Südstadt, eine Person am Steuer."]]},
		{"type": "goto", "at": "zuhause", "radius": 14.0, "text": "Fahr nach Hause in die Elsaßstraße",
				"on_start": [["phone", "Puh. Das war knapp. Stell die Karre irgendwo ab und geh nach Hause, bevor sie nochmal kommen."]]},
		{"type": "event", "event": "home_entered", "at": "zuhause", "text": "Geh hoch in die Wohnung"},
	],
	"reward": {"dirty": 150.0},
	"fail_on": [],
}

var sys: Node
var game: Node
var told := -1                           # bis zu diesem Schritt ist alles gesagt (nach dem Laden nicht noch einmal)
var _start_in := -1.0
var _queue: Array = []                   # [{at, do: Array}]
var _clock := 0.0


## Schritt „Polizei abhängen“: erledigt, wenn alle Sterne weg sind.
class LoseStars extends StepType:
	var feel: Node

	func start(_sys: Node, _step: Dictionary, st: Dictionary) -> void:
		st["t"] = 0.0
		st["wait"] = 8.0                # so lange hat die Fahndung Zeit anzufangen

	func tick(_sys: Node, _step: Dictionary, st: Dictionary, dt: float) -> bool:
		st["wait"] = float(st["wait"]) - dt
		st["t"] = float(st["t"]) + dt if int(feel.call("stars")) == 0 else 0.0
		return float(st["wait"]) <= 0.0 and float(st["t"]) >= 2.0

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Häng die Polizei ab"))


func setup(s: Node) -> void:
	sys = s
	game = s.game
	var type := LoseStars.new()
	type.feel = s
	StepTypes.register("lose_stars", type)
	Events.on("game_ready", _on_ready)
	Events.on("mission_step", _on_step)
	Events.on("home_entered", _on_home)


func _exit_tree() -> void:
	Events.off("game_ready", _on_ready)
	Events.off("mission_step", _on_step)
	Events.off("home_entered", _on_home)


## Die Orte hängen an Büdchen, Wohnung und Haltestelle, deshalb erst, wenn alles steht. Ohne eins davon gibt es die Mission nicht.
func register_mission() -> bool:
	var m: Variant = game.systems.get("game")
	if m == null or game.systems.get("home") == null or game.systems.get("deal") == null:
		return false
	var home: Node = game.systems["home"]
	var gate: Vector3 = home.to_world(Vector3(float(home.home["gate_x"]) - 3.0, 0.0, 2.6))
	m.add_place("buedchen", "dem Büdchen", game.respawn_point.x, game.respawn_point.z)
	m.add_place("zuhause", "deiner Haustür", gate.x, gate.z)
	m.add_place("haltestelle", "der Haltestelle", 62.0, 74.0)
	if not m.defs.has("erster_tag"):
		var errors: Array = m.add_mission(MISSION.duplicate(true))
		if not errors.is_empty():
			push_warning("Mission erster_tag: %s" % "; ".join(errors))
			return false
	return true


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
	if not _queue.is_empty() and _clock >= float(_queue[0]["at"]):
		_run(_queue.pop_front()["do"])


func _on_step(d: Dictionary) -> void:
	if String(d.get("id", "")) != "erster_tag":
		return
	var i := int(d.get("step", 0))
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
			if w != null and int(w.level) == 0:
				w.set_level(1)
				w.set_heat(43.0)                 # knapp unter zwei Sternen: rund eine Viertelminute Druck, ohne dass es ernst wird


func save_state() -> Dictionary:
	return {"told": told}


func load_state(d: Dictionary) -> void:
	told = int(d.get("told", -1))
	_queue.clear()
	_start_in = -1.0


func reset_state() -> void:
	told = -1
	_queue.clear()
	_start_in = -1.0


func collect(add: Callable) -> void:
	add.call("Gefühl", "Mission „Erster Tag“ starten", func() -> String:
		return "Läuft." if start() else "Geht gerade nicht (Mission läuft oder schon erledigt).")
