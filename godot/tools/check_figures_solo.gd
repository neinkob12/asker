extends SceneTree
## Figuren mit wenigen oder ohne andere Systeme (Auftrag 55, Strang figures, Härtung): startet das Spiel nur mit den Systemen aus
## der Umgebungsvariablen FIG_SYSTEMS (`none`, `figures`, `crime,figures` …) und prüft, dass die Figuren leben, Ereignisse
## nichts brechen und "Neues Spiel" (F9) die Galerie wegräumt.
##   FIG_SYSTEMS=none timeout 250 godot --headless --path godot --script tools/check_figures_solo.gd
## Im Protokoll darf kein "SCRIPT ERROR" stehen (das prüft der Aufrufer mit grep, hier zählt der Austrittscode).

var checks := 0
var fails := 0
var main: Node


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if cond:
		print("  ok   %s %s" % [what, detail])
	else:
		fails += 1
		print("  FEHLER %s %s" % [what, detail])


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	var ev: Node = root.get_node("Events")
	var cfg := OS.get_environment("FIG_SYSTEMS")
	if cfg == "":
		cfg = "none"
	print("== Figuren mit Systemen: ", cfg)
	gs.save_path = "user://check_figures_solo_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": cfg, "nocustomers": "1", "hour": "21"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	var wants_figures: bool = cfg == "all" or cfg.split(",").has("figures")
	ok(main.systems.has("figures") == wants_figures, "System figures geladen, wenn gewählt", "(%s)" % [main.systems.keys()])
	await _frames(120)
	# Passanten tragen das Leben auch ohne das System
	var peds := get_nodes_in_group("pedestrians")
	var with_life := 0
	for p in peds:
		if p.get("figure_life") != null:
			with_life += 1
	ok(peds.size() > 0 and with_life == peds.size(), "alle Passanten tragen PersonLife", "(%d von %d)" % [with_life, peds.size()])
	var worst := 0.0
	for p in peds:
		var w := float(p.figure_life.pose.weight) if p.figure_life != null else 0.0
		if not is_finite(w):
			worst = INF
	ok(worst == 0.0, "Haltungs-Gewichte endlich")
	# Ereignisse ohne Zuhörer oder mit anderen Zuhörern
	ev.send("weapon_fired", {"pos": main.player_pos(), "weapon": "pistol", "by": "player", "loudness": 60.0})
	ev.send("rain_changed", {"on": true})
	ev.send("weather_changed", {"wet": 0.5})
	ev.send("cheats_collect", {"add": func(_g, _t, _a, _all := false) -> void: pass, "place": func(_t, _w) -> void: pass})
	await _frames(60)
	ev.send("rain_changed", {"on": false})
	ev.send("weather_changed", {"wet": 0.0})
	ok(true, "Schuss, Regen, Wetter und Testmenü-Ereignis laufen durch")
	# Galerie (nur mit dem System), dann Neues Spiel wie bei F9
	var fs: Node = main.systems.get("figures")
	if fs != null:
		var made: int = fs.spawn_gallery(10, ["civil", "clerk", "officer"])
		await _frames(30)
		ok(made == 10 and fs.spawned.size() == 10, "Galerie steht", "(%d)" % made)
		gs.new_game()
		await _frames(30)
		ok(fs.spawned.is_empty(), "Neues Spiel räumt die Galerie")
		var left := 0
		for p in get_nodes_in_group("pedestrians"):
			if String(p.name).begins_with("Galerie"):
				left += 1
		ok(left == 0, "keine Galerie-Figur bleibt im Baum", "(%d)" % left)
	else:
		gs.new_game()
		await _frames(30)
		ok(true, "Neues Spiel ohne das System läuft durch")
	# Passanten laufen weiter und leben weiter
	await _frames(120)
	var alive_life := 0
	for p in get_nodes_in_group("pedestrians"):
		if p.get("figure_life") != null and is_finite(float(p.figure_life.t)):
			alive_life += 1
	ok(alive_life > 0, "Passanten leben nach Neuem Spiel weiter", "(%d)" % alive_life)
	# Läden: der Verkäufer trägt die Schürze (der Laden bestellt das Aussehen ausdrücklich)
	var shops: Node = main.systems.get("shops")
	if shops != null:
		var place = null
		for p in shops.all_shops():
			if p.is_open():
				place = p
				break
		if place != null:
			shops.enter(place, false)
			var w := 0
			while shops.current_shop() == null and w < 200:
				await physics_frame
				w += 1
			await _frames(10)
			var cl = place.clerk
			ok(cl != null and cl.look["outfit"] == "clerk" and cl.look["layer"] == "apron" and cl.role == "dealer", "Verkäufer im Laden hat die Schürze und die Rolle dealer")
			ok(cl != null and cl.figure_life != null, "Verkäufer trägt PersonLife")
			shops.leave(false)
			await _frames(60)
			ok(shops.current_shop() == null, "Laden wieder verlassen")
		else:
			ok(true, "kein Laden offen (übersprungen)")
	# Speichern und Laden
	gs.save()
	ok(true, "Speichern läuft durch")
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)
