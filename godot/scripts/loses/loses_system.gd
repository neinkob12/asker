class_name LosesSystem
extends Node
## Lose Dinge (Auftrag 69, docs/loses.md): Papier im Wind und im Fahrtsog, Haufen, Flyer, Plakate, Kleckse, Rollendes. Aufbau wie `DetailsSystem`:
## Jeder Teil ist ein Node aus `LosesBalance.PARTS` und darf fehlen. Er kann haben:
##   setup(sys)  tick(delta) jedes Bild  step(delta) jeden Physikschritt (nur dort Strahlen)  clear()  cheats(add, place)
##   save() -> Dictionary, load_state(d)
## Abschalten: `-- --loses=0` alles, `-- --loses=air,papers` nur diese.

const SAVE_ID := "loses"

var game: Node
var audio: LosesAudio
var parts := {}                          # Kurzname -> Node
var cost := {}                           # Kurzname -> geglättete Zeit je Bild in µs (Bild und Physikschritt zusammen)
var peak := {}                           # Kurzname -> größte Zeit in µs
var _ticks: Array = []
var _steps: Array = []


func setup(g: Node) -> void:
	game = g
	add_to_group("loses")
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("loses", "all"))
	if want == "0":
		return
	audio = LosesAudio.new()
	audio.name = "Klang"
	add_child(audio)
	for key: String in LosesBalance.PARTS:
		var path := String(LosesBalance.PARTS[key]["file"])
		if (want != "all" and want != "1" and not want.split(",").has(key)) or not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null:
			push_warning("Loses: Teil lässt sich nicht laden: %s" % path)
			continue
		var node: Node = script.new()
		node.name = "Lose_%s" % key
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
		if node.has_method("setup"):
			node.call("setup", self)
		if node.has_method("tick"):
			_ticks.append([key, node])
		if node.has_method("step"):
			_steps.append([key, node])
	_events().call("on", "cheats_collect", _on_cheats_collect)
	_state().call("register_section", SAVE_ID, _save, _load, _reset)


## Autoloads nie beim Namen: So laufen Teile auch in Bildskripten ohne Stadt.
func _events() -> Node:
	return get_node("/root/Events")


func _state() -> Node:
	return get_node("/root/GameState")


func _exit_tree() -> void:
	_events().call("off", "cheats_collect", _on_cheats_collect)


## Grafikstufe: 1 hoch, 2 mittel, 3 niedrig.
static func level() -> int:
	return DetailsSystem.level()


func allowed(key: String) -> bool:
	return level() <= int(LosesBalance.PARTS[key]["level"])


func player_pos() -> Vector3:
	return game.call("player_pos")


## Ist der Spieler in einem Haus oder unter der Erde? Dann ruht draußen alles.
func hidden_away() -> bool:
	return player_pos().y < -3.0


## Ding des Spielers in der Hand und Stapel (System `actions`), oder null.
func throwing() -> Node:
	var systems: Variant = game.get("systems")
	var a: Variant = (systems as Dictionary).get("actions") if systems is Dictionary else null
	return a.get("throwing") if a != null else null


## Lose Teilstücke fliegen lassen, falls der Teil läuft: überall gebraucht, deshalb hier.
func scatter(kind: String, at: Vector3, vel: Vector3, count := 1, spread := 1.5) -> void:
	if parts.has("papers"):
		parts["papers"].call("scatter", kind, at, vel, count, spread)


func _process(delta: float) -> void:
	_run(_ticks, "tick", delta)


func _physics_process(delta: float) -> void:
	_run(_steps, "step", delta)


func _run(list: Array, what: String, delta: float) -> void:
	for t: Array in list:
		if not allowed(t[0]):
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call(what, delta)
		var us := float(Time.get_ticks_usec() - t0)
		cost[t[0]] = lerpf(float(cost[t[0]]), us, 0.02)
		peak[t[0]] = maxf(float(peak[t[0]]), us)


func _on_cheats_collect(d: Dictionary) -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("cheats"):
			parts[key].call("cheats", d["add"], d["place"])


func _save() -> Dictionary:
	var out := {}
	for key: String in parts:
		if (parts[key] as Node).has_method("save"):
			out[key] = parts[key].call("save")
	return out


func _load(d: Dictionary) -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("load_state"):
			parts[key].call("load_state", d.get(key, {}))


func _reset() -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("clear"):
			parts[key].call("clear")
