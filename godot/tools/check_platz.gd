extends SceneTree
## Prüfung des Vorzeige-Platzes (Auftrag 68, docs/platz.md): lädt das Spiel, schaltet mehrmals um und zählt übrig gebliebene Knoten.
##   godot --headless --path godot --script res://tools/check_platz.gd
## Jeder Teil prüft sich zusätzlich selbst: `check() -> Array[String]` (leer = gut) in scripts/platz/<teil>.gd.

var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ok(cond: bool, text: String) -> void:
	print(("  ok   " if cond else "  FEHLER ") + text)
	if not cond:
		bad += 1


func _count(n: Node) -> int:
	return n.find_children("*", "", true, false).size()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_platz.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "systems": "life,shops,finds,figures,traffic,platz", "grafik": "hoch"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var sys: Node = main.systems.get("platz")
	ok(sys != null, "System platz ist geladen")
	if sys != null:
		ok(load("res://scripts/platz/platz_look.gd").on(), "Neues Bild ist an")
		print("  Teile: ", sys.parts.keys())
		for i in 30:
			await process_frame
		for i in 2:
			sys.switch(false)
			await process_frame
			sys.switch(true)
			await process_frame
		# nur die eigenen Knoten; ein Leck wächst mit jeder Runde, was noch nachlädt (Fronten, Kleinkram), hört auf
		var counts: Array[int] = [_count(sys)]
		for r in 6:
			for i in 6:
				sys.switch(i % 2 == 1)
				for k in 3:
					await process_frame
			counts.append(_count(sys))
			if counts[-1] <= counts[-2]:
				break
			for k in 60:
				await process_frame
		ok(counts[-1] <= counts[-2], "Umschalten lässt keine Knoten zurück %s" % [counts])
		for key: String in sys.parts:
			if sys.parts[key].has_method("check"):
				for t: String in sys.parts[key].check():
					ok(false, key + ": " + t)
	print("check_platz: %s" % ("alles gut" if bad == 0 else "%d Fehler" % bad))
	quit(1 if bad > 0 else 0)
