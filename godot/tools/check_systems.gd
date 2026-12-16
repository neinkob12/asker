extends SceneTree
## Prüft die Andockstellen für Systeme (Auftrag 54): Ereignisse, Abschnitte im Spielstand, Ansprechbares, Fahrzeuge mit
## `hijack()`, eigene Fenster, Tastenanmeldung.   godot --headless --path godot --script tools/check_systems.gd
## Zugleich das kürzeste Beispiel, wie ein System diese Stellen benutzt.

var main: Node
var GS: Node
var EV: Node
var CT: Node
var failures = 0
var checks = 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


## Ein Ding zum Ansprechen: fester Körper mit den beiden Methoden.
class Thing extends StaticBody3D:
	var used := 0
	var hint := "E  Probe"

	func _init() -> void:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.8, 1.8, 0.8)
		cs.shape = box
		cs.position.y = 0.9
		add_child(cs)

	func interact_hint(_player: Node) -> String:
		return hint

	func interact(_player: Node) -> void:
		used += 1


## Ein Fahrzeug des Verkehrs: gibt sich mit `hijack()` an den Spieler ab.
class FakeTraffic extends StaticBody3D:
	var flag := {}                 # das Skript liest hier nach, ob hijack() lief (der Knoten selbst ist dann schon weg)

	func _init() -> void:
		collision_layer = 4
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.8, 1.4, 4.2)
		cs.shape = box
		cs.position.y = 0.7
		add_child(cs)

	func hijack() -> Dictionary:
		flag["taken"] = true
		var t := global_transform
		queue_free()
		return {"model": "klein", "paint": Color(0.2, 0.3, 0.6), "transform": t, "velocity": Vector3.ZERO}


func press(action: String) -> void:
	var ev = InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	await physics_frame
	var up = InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _in_front(node: Node3D, dist: float) -> void:
	var pl = main.player
	node.global_position = pl.global_position + pl.global_transform.basis * Vector3(0, 0, -dist)
	node.global_position.y = pl.global_position.y
	pl.pitch = -0.25
	pl.head.rotation.x = pl.pitch


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	CT = root.get_node("Controls")
	GS.save_path = "user://check_systems_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	ok(EV.count("game_ready") == 1, "Ereignis game_ready kam einmal")

	print("Ereignisse")
	var got := []
	var cb := func(d: Dictionary) -> void: got.append(d)
	EV.on("probe", cb)
	EV.send("probe", {"a": 1})
	ok(got.size() == 1 and int(got[0]["a"]) == 1, "Zuhörer bekommt das Ereignis mit Daten")
	EV.off("probe", cb)
	EV.send("probe", {"a": 2})
	ok(got.size() == 1, "nach off kommt nichts mehr")

	print("Abschnitte im Spielstand")
	var store := {"coins": 7}
	GS.register_section("probe", func() -> Dictionary: return store.duplicate(),
			func(d: Dictionary) -> void: store["coins"] = int(d.get("coins", 0)),
			func() -> void: store["coins"] = 0)
	ok(GS.save(), "Speichern gelingt")
	store["coins"] = 99
	ok(GS.load_game() and int(store["coins"]) == 7, "Laden stellt den Abschnitt wieder her (7)")
	GS.new_game()
	ok(int(store["coins"]) == 0, "Neues Spiel setzt den Abschnitt zurück")
	store["coins"] = 5
	GS.save()
	var late := {"v": 0}
	GS.load_game()
	GS.register_section("probe", func() -> Dictionary: return {"coins": late["v"]},
			func(d: Dictionary) -> void: late["v"] = int(d.get("coins", 0)))
	ok(int(late["v"]) == 5, "Spät angemeldeter Abschnitt bekommt den geladenen Stand sofort")
	GS.delete_save()

	print("Ansprechbares")
	var pl = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	await physics_frame
	var thing := Thing.new()
	main.add_child(thing)
	_in_front(thing, 2.0)
	for i in 6:
		await physics_frame
	ok(pl.focus == "E  Probe", "Hinweis des Dings steht im Fokus (%s)" % pl.focus)
	await press("interact")
	for i in 4:
		await physics_frame
	ok(thing.used == 1, "E ruft interact() (%d)" % thing.used)
	thing.hint = ""
	for i in 4:
		await physics_frame
	ok(pl.focus == "", "leerer Hinweis = nicht ansprechbar")
	# Fremder Knoten über Meta
	var plain := StaticBody3D.new()
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.8, 1.8, 0.8)
	pcs.shape = pbox
	pcs.position.y = 0.9
	plain.add_child(pcs)
	main.add_child(plain)
	thing.queue_free()
	await physics_frame
	var handler := Thing.new()          # nur als Objekt mit den Methoden, nicht im Baum
	handler.hint = "E  Über Meta"
	plain.set_meta("interactable", handler)
	_in_front(plain, 2.0)
	for i in 6:
		await physics_frame
	ok(pl.focus == "E  Über Meta", "Meta interactable macht einen fremden Knoten ansprechbar (%s)" % pl.focus)
	await press("interact")
	for i in 4:
		await physics_frame
	ok(handler.used == 1, "E ruft interact() des Meta-Objekts")
	plain.queue_free()
	handler.free()
	await physics_frame

	print("Fahrzeug des Verkehrs")
	var car := FakeTraffic.new()
	var car_flag := {"taken": false}
	car.flag = car_flag
	main.add_child(car)
	_in_front(car, 2.6)
	for i in 6:
		await physics_frame
	ok(pl.focus == "E  Auto nehmen", "Fahrzeug mit hijack() zeigt den Hinweis (%s)" % pl.focus)
	EV.clear_history()
	await press("interact")
	for i in 6:
		await physics_frame
	ok(bool(car_flag["taken"]) and main.current_vehicle != null, "E übernimmt das Fahrzeug, der Spieler sitzt drin")
	var entered := false
	for h in EV.history:
		if h[0] == &"vehicle_entered" and String(h[1]["source"]) == "traffic":
			entered = true
	ok(entered, "Ereignis vehicle_entered mit source traffic")
	ok(main.player_mode() == "car", "player_mode ist car")
	main.exit_vehicle()
	for i in 4:
		await physics_frame
	ok(EV.count("vehicle_exited") == 1 and main.player_mode() == "", "Aussteigen meldet vehicle_exited")

	print("Fenster und Tasten")
	var box := VBoxContainer.new()
	ok(main.menus.open_custom("probe", box, 300.0), "open_custom öffnet ein Fenster")
	ok(main.menus.is_open() and paused, "Spiel hält an")
	main.menus.close()
	await process_frame
	await process_frame
	ok(not main.menus.is_open() and not paused, "Schließen lässt das Spiel weiterlaufen")
	ok(CT.add_key("probe_action", KEY_F12, "F12   Probe"), "Taste anmelden")
	ok(InputMap.has_action("probe_action") and CT.help_lines.has("F12   Probe"), "Aktion und Hilfezeile sind da")
	ok(not CT.add_key("probe_other", KEY_E), "belegte Taste (E) wird abgelehnt")

	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)
