extends SceneTree
## Prüft die Messfahrt (Auftrag 67):  godot --headless --path godot --script tools/check_messfahrt.gd
## Seite im Pausenmenü, ganzer Ablauf mit gekürzten Orten, Auswertung, danach alles wie vorher (Ort, Uhr, Wetter, Speichern), Abbruch, Sperren.

var main: Node
var GS: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	print("  OK     " if cond else "  FEHLER ", what)
	if not cond:
		failures += 1


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_messfahrt_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": "10.0"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	for i in 60:
		await physics_frame
	var sys: Node = main.systems.get("messfahrt")
	var life: Node = main.systems["life"]
	life.set_weather("fog")
	main.menus.open_pause()
	var found := false
	for pg in main.menus.pause_pages:
		if pg["label"] == "Messfahrt":
			found = true
			main.menus._open_pause_page(pg)
	ok(found and main.menus.kind == "page", "Seite „Messfahrt“ im Pausenmenü")
	main.menus.close()
	for i in 5:
		await process_frame
	GS.autosave_enabled = true
	var at: Vector3 = main.player.global_position
	var hour: float = main.day_night.hour
	sys.time_scale = 0.15
	var done: bool = await sys.run(true)
	GS.autosave_enabled = false
	ok(done and sys.results.size() == sys.STAGES.size() * 3, "%d Messungen (vier Orte, drei Stufen)" % sys.results.size())
	ok(FileAccess.file_exists("user://messfahrt.txt") and sys.report.contains("Bilder je Sekunde"), "Auswertung geschrieben")
	print(sys.report)
	ok(main.player.global_position.distance_to(at) < 0.3, "Spieler steht wieder, wo er war")
	ok(absf(main.day_night.hour - hour) < 0.2 and life.model.forced == "fog", "Uhr %.1f und Wetter %s wie vorher" % [main.day_night.hour, life.model.forced])
	ok(not GS.invulnerable and not main.busy_scene and not sys.running, "nichts bleibt gesperrt")
	ok(main.menus.kind == "page", "die Auswertung steht offen")
	main.menus.close()
	for i in 5:
		await process_frame
	ok(main.player.input_enabled, "der Spieler ist wieder frei")
	# Abbruch
	create_timer(1.5).timeout.connect(func() -> void: sys._abort = true)
	sys.time_scale = 1.0
	done = await sys.run()
	ok(not done and not sys.running and main.player.global_position.distance_to(at) < 0.3, "Abbruch bringt alles zurück")
	main.busy_scene = true
	ok(sys.blocked() != "" and not await sys.run(), "geht nicht mitten in einer Szene")
	main.busy_scene = false
	# Rechnung
	var t := PackedFloat32Array()
	t.resize(200)
	t.fill(10.0)
	t[50] = 80.0
	var r: Dictionary = sys.summary(t)
	ok(is_equal_approx(r["mean"], 10.35) and r["hitches"] == 1 and is_equal_approx(r["low"], 45.0) and r["worst"] == 80.0, "Mittel, langsamstes Prozent, längstes Bild, Ruckler")
	# Vor dem Wechsel der Grafikstufe wartet der Hauptfaden auf Aufträge, die Netze anlegen (sonst blieb das Bild für immer stehen)
	var pool: GDScript = load("res://scripts/pool_wait.gd")
	var made := [0]
	for k in 3:
		pool.add(func() -> void:
			for i in 40:
				var m := ArrayMesh.new()
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
				OS.delay_msec(1)
			made[0] += 1, "Prüfung")
	pool.quiet()
	ok(made[0] == 3, "PoolWait.quiet wartet auf alle offenen Aufträge (%d von 3)" % made[0])
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)
