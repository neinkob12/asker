class_name DetailsSystem
extends Node
## Kleine Dinge, die eine Stadt echt machen (Auftrag 67, docs/details.md): brechende Scheiben, Bremsspuren, Wasser, Fontänen, Strom.
## Jeder Teil ist ein Node aus `DetailsBalance.PARTS` und darf fehlen. Er kann haben:
##   setup(sys: DetailsSystem)       einmal beim Laden
##   tick(delta: float)              jedes Bild; die Zeit wird je Teil gemessen (`cost`, F3 und Prüfungen)
##   clear()                         Neues Spiel: alles zurück auf Anfang
##   cheats(add, place)              Knöpfe fürs Testmenü: add.call("Details", "Text", func() -> String: …)
##   save() -> Dictionary, load_state(d: Dictionary)      eigener Teil im Spielstand (Abschnitt „details“)
## Abschalten: `-- --details=0` alles, `-- --details=glass,water` nur diese.

const SAVE_ID := "details"

var game: Node
var parts := {}                          # Kurzname -> Node
var cost := {}                           # Kurzname -> geglättete Zeit je Bild in µs
var peak := {}                           # Kurzname -> größte Zeit eines Bildes in µs
var _ticks: Array = []


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("details", "all"))
	if want == "0":
		return
	for key: String in DetailsBalance.PARTS:
		var path := String(DetailsBalance.PARTS[key]["file"])
		if (want != "all" and want != "1" and not want.split(",").has(key)) or not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null:
			push_warning("Details: Teil lässt sich nicht laden: %s" % path)
			continue
		var node: Node = script.new()
		node.name = "Detail_%s" % key
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
		if node.has_method("setup"):
			node.call("setup", self)
		if node.has_method("tick"):
			_ticks.append([key, node])
	Events.on("cheats_collect", _on_cheats_collect)
	GameState.register_section(SAVE_ID, _save, _load, _reset)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats_collect)


## Grafikstufe: 1 hoch, 2 mittel, 3 niedrig.
static func level() -> int:
	return int(GraphicsLevel.LADDER[GraphicsLevel.current.step]["level"]) if GraphicsLevel.current != null else 1


func allowed(key: String) -> bool:
	return level() <= int(DetailsBalance.PARTS[key]["level"])


func player_pos() -> Vector3:
	return game.player_pos()


## Alle Autos, die es gerade als Körper gibt: fahrbare und die des Verkehrs, ohne Zweiräder.
func cars() -> Array:
	var out: Array = []
	var own: Variant = game.get("vehicles")
	if own is Node:
		out.append_array((own as Node).get_children().filter(func(c: Node) -> bool: return c is Vehicle))
	for c in get_tree().get_nodes_in_group("traffic_vehicles"):
		var v: Variant = c.get("veh")
		if v != null and not v.kind in ["bike", "scooter", "ebike", "moped"]:
			out.append(c)
	return out


func _process(delta: float) -> void:
	for t: Array in _ticks:
		if not allowed(t[0]):
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call("tick", delta)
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
