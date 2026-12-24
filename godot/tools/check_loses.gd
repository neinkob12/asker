extends SceneTree
## Prüfung von Auftrag 69, Strang F (docs/loses.md): Papier, Wurfliste, Treten und Rollen. Läuft ohne Bild:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_loses.gd -- [--nur=papier,liste,wurf,rollen,flyer,plakat,haufen,geld]

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var sent := {}
var only := ""


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func frames(n: int) -> void:
	var goal := Engine.get_physics_frames() + n
	while Engine.get_physics_frames() < goal:
		await process_frame


func want(part: String) -> bool:
	return only == "" or only.split(",").has(part)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_loses_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "loses,finds,actions,shops,life,crime,obstacles,details", "new": "1", "hour": "12", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["loses"]
	ev.on("crime", func(d: Dictionary) -> void: sent["crime"] = int(sent.get("crime", 0)) + 1)
	ok(sys.parts.size() == _balance().PARTS.keys().filter(func(k: String) -> bool: return ResourceLoader.exists(_balance().PARTS[k]["file"])).size(), "alle Teile geladen: %s" % [sys.parts.keys()])
	for part: String in ["papier", "liste", "wurf", "rollen", "flyer", "plakat", "haufen", "geld"]:
		if want(part) and has_method("_" + part):
			print(part.capitalize())
			await call("_" + part)
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("loses: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _balance() -> Object:
	return load("res://scripts/loses/loses_balance.gd")


func _wind(v: float) -> void:
	main.systems["life"].set_process(false)
	sys.parts["air"].wind = v


# ------------------------------------------------------------------------------------------------ Papier

func _papier() -> void:
	var p: Node = sys.parts["papers"]
	var air: Node = sys.parts["air"]
	_wind(0.0)
	await frames(200)
	print("  Spitze beim ersten Verteilen: %.0f µs" % sys.peak["papers"])
	sys.peak["papers"] = 0.0
	ok(p.sheets.size() > 50, "um den Spieler liegen Bögen (%d)" % p.sheets.size())
	var kinds := {}
	var low := 0
	for s in p.sheets:
		kinds[s.kind] = true
		if absf(s.pos.y - main.player.global_position.y) > 1.5:
			low += 1
	ok(kinds.size() >= 8, "verschiedene Arten (%d)" % kinds.size())
	ok(low == 0, "alle liegen auf der Straße, keiner auf einem Dach (%d daneben)" % low)
	var lie: int = p.awake.size()
	ok(lie <= 3, "bei Windstille ruht fast alles (%d wach)" % lie)
	ok(main.systems["life"].get_node_or_null("Papier") == null or not main.systems["life"].get_node("Papier").active, "die alten Papier-Teilchen sind aus")
	# Bö
	var before: int = p.stats["lifted"]
	_wind(0.85)
	await frames(240)
	ok(p.stats["lifted"] - before > 25, "im Sturm heben viele ab (%d)" % (p.stats["lifted"] - before))
	ok(p.awake.size() <= int(_balance().AWAKE_MAX[0]) + 40, "die Zahl der Wachen ist begrenzt (%d)" % p.awake.size())
	ok(p.stats["hung"] > 0, "manche bleiben an Wänden und Zäunen hängen (%d)" % p.stats["hung"])
	var bad := 0
	for s in p.sheets:
		if not s.pos.is_finite() or s.pos.y > 40.0 or s.pos.y < -10.0:
			bad += 1
	ok(bad == 0, "keiner ist im Nirgendwo")
	_wind(0.0)
	await frames(500)
	ok(p.awake.size() < 25, "danach kommt es zur Ruhe (%d wach)" % p.awake.size())
	print("  Spitze im Sturm: %.0f µs" % sys.peak["papers"])
	# Regen klebt fest
	for s in p.sheets:
		s.wet = 1.0
	air.wet = 1.0
	air.rain = 0.8
	before = p.stats["lifted"]
	_wind(0.85)
	await frames(120)
	ok(p.stats["lifted"] - before <= 2, "nasses Papier klebt auch im Sturm (%d hoben ab)" % (p.stats["lifted"] - before))
	air.rain = 0.0
	air.wet = 0.0
	_wind(0.0)
	# Druckwelle
	p.clear()
	await frames(120)
	for s in p.sheets:
		s.wet = 0.0
	before = p.stats["lifted"]
	air.blast(main.player.global_position + Vector3(4, 0.4, 0), 1.0)
	await frames(40)
	ok(p.stats["lifted"] - before >= 3, "eine Explosion wirbelt Papier auf (%d)" % (p.stats["lifted"] - before))
	# Fahrtsog und Mitfahren
	var body := AnimatableBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.2)
	cs.shape = box
	cs.position.y = 0.9
	body.add_child(cs)
	main.add_child(body)
	body.global_position = main.player.global_position + Vector3(0, 0, -3)
	var sheet: Object = p.scatter("flyer", body.global_position + Vector3(0, 2.2, 0), Vector3.ZERO, 1, 0.0)[0]
	sheet.age = 1.0
	p._board(sheet, body, Vector3.UP)
	for i in 60:
		body.global_position.x += 0.1
		await physics_frame
	await process_frame
	ok(sheet.state == 4 and absf(sheet.pos.x - body.global_position.x) < 0.6, "ein Blatt auf dem Auto fährt mit")
	sheet.left = 0.0
	await frames(3)
	ok(sheet.state == 1, "und wird irgendwann heruntergeweht")
	body.queue_free()
	await frames(5)
	# Straße gekehrt
	var at: Vector3 = p.sheets[0].pos
	ev.send("street_swept", {"pos": at, "radius": 3.0})
	ok(p.nearest(at, 1.0) == null, "gekehrte Straße ist leer")
	ok(sys.cost["papers"] < 300.0, "Papier kostet unter 0,3 ms (%.0f µs)" % sys.cost["papers"])
	gs.reset_all() if gs.has_method("reset_all") else p.clear()
	await frames(100)
	ok(p.sheets.size() > 30, "nach „Neues Spiel“ liegt wieder Papier (%d)" % p.sheets.size())
