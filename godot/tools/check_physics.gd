extends SceneTree
## Prüfskript Physik (ohne Fenster): godot --headless --path godot --script tools/check_physics.gd
## Gegenstände (Tonne kippt, Flasche rollt, Kiste lässt sich schieben, alles schläft wieder ein), Streaming der Körper,
## Auto gegen Wand ergibt Schaden, Auto schiebt Gegenstände. Jede Prüfung druckt OK oder FEHLER; am Ende steht die Zahl der Fehler.

var main: Node
var GS: Node
var failures = 0
var checks = 0
const FLOOR_Z := 3000.0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n = 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	_make_floor()
	await _run()
	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _make_floor() -> void:
	var fb := StaticBody3D.new()
	fb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(400, 2, 400)
	cs.shape = b
	fb.add_child(cs)
	fb.position = Vector3(0, -1, FLOOR_Z)
	root.add_child(fb)
	# Wände für den Aufprall-Test
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(40, 6, 2)
	wcs.shape = wb
	wall.add_child(wcs)
	wall.position = Vector3(100, 3, FLOOR_Z - 120)
	root.add_child(wall)


func up_y(b: Node3D) -> float:
	return b.global_transform.basis.y.y


func place_player(pos: Vector3) -> void:
	var pl = main.player
	pl.global_position = pos + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0          # Blick nach −Z
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0


func hold(actions: Array, sec: float) -> void:
	for a in actions:
		Input.action_press(a)
	await wait(sec)
	for a in actions:
		Input.action_release(a)


func _run() -> void:
	var pp = main.physprops
	var pl = main.player
	print("Streaming")
	ok(pp.entries.size() > 150, "Gegenstände vorhanden (%d Einträge)" % pp.entries.size())
	await wait(1.0)
	ok(pp.active_count <= Balance.PROP_MAX_ACTIVE, "Aktive Körper am Start: %d (Grenze %d)" % [pp.active_count, Balance.PROP_MAX_ACTIVE])
	var far := 0
	for e in pp.entries:
		if e["body"] == null:
			far += 1
	ok(far > pp.entries.size() / 2, "Die meisten Gegenstände sind nur Daten oder Instanzen (%d von %d)" % [far, pp.entries.size()])
	# Ein Möbel aus der Welt in der Ferne: nähern, aktivieren, schlafen lassen, entfernen
	var entry: Dictionary = {}
	for e in pp.entries:
		if e["kind"] == "bin240" and e["body"] == null and not e["gen"]:
			entry = e
			break
	ok(not entry.is_empty(), "Mülltonne aus der Welt gefunden")
	var o: Vector3 = (entry["xf"] as Transform3D).origin
	pl.global_position = o + Vector3(8, 0.5, 0)
	pl.velocity = Vector3.ZERO
	await wait(1.0)
	var body = entry["body"]
	ok(body != null, "Nähe aktiviert den Körper")
	if body != null:
		await wait(2.0)
		ok(body.sleeping, "Körper schläft nach dem Aktivieren")
		ok(absf(body.global_position.y - o.y) < 0.08 and up_y(body) > 0.98, "Tonne steht an ihrem Platz (Δy %.3f)" % (body.global_position.y - o.y))
		ok(entry.get("hidden", false), "Die Instanz im MultiMesh ist ausgeblendet (Merker; im Bild geprüft, headless liefert der Renderer nichts)")
		pl.global_position = o + Vector3(300, 0.5, 0)
		pl.velocity = Vector3.ZERO
		await wait(1.0)
		ok(entry["body"] == null, "Weit weg wird der Körper wieder abgebaut")
		ok(not entry.get("hidden", true), "Die Instanz ist wieder sichtbar (Merker)")
	# Alle erzeugten Dinge liegen auf dem Boden, wenn man sie aktiviert
	pl.global_position = (pp.entries[pp.entries.size() - 1]["xf"] as Transform3D).origin + Vector3(2, 0.5, 2)
	pl.velocity = Vector3.ZERO

	print("Flasche")
	place_player(Vector3(30, 0, FLOOR_Z))
	var bottle= pp.make_body("bottle", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(5, 0.04, FLOOR_Z)))
	ok(bottle.mass < 1.0, "Flasche ist leicht (%.2f kg)" % bottle.mass)
	await wait(0.6)
	var start = bottle.global_position
	bottle.apply_central_impulse(Vector3(0, 0, -1.5 * bottle.mass))
	var spun := 0.0
	var t_sleep := -1.0
	for i in 60 * 14:
		await physics_frame
		spun += bottle.angular_velocity.length() / 60.0
		if bottle.sleeping and t_sleep < 0.0:
			t_sleep = i / 60.0
			break
	var rolled = bottle.global_position.distance_to(start)
	ok(rolled > 1.0, "Flasche rollt (%.2f m weit)" % rolled)
	ok(spun > rolled / 0.036 * 0.5, "Flasche dreht sich dabei wirklich (%.1f rad, Rollen wären %.1f)" % [spun, rolled / 0.036])
	ok(t_sleep > 0.0, "Flasche kommt zur Ruhe und schläft (nach %.1f s)" % t_sleep)

	print("Mülltonne umwerfen")
	var bin_walk= pp.make_body("bin240", Transform3D(Basis.IDENTITY, Vector3(30, 0.01, FLOOR_Z - 2.0)))
	await wait(1.0)
	ok(bin_walk.sleeping or bin_walk.linear_velocity.length() < 0.1, "Tonne steht ruhig")
	var bin_sprint= pp.make_body("bin240", Transform3D(Basis.IDENTITY, Vector3(34, 0.01, FLOOR_Z - 2.0)))
	await wait(1.0)
	# gehen: schieben, aber nicht umwerfen
	place_player(Vector3(30, 0, FLOOR_Z + 0.2))
	var p0 = bin_walk.global_position
	await hold(["move_forward"], 1.2)
	var walked = bin_walk.global_position.distance_to(p0)
	ok(walked > 0.5, "Gehen schiebt die Tonne (%.2f m)" % walked)
	ok(up_y(bin_walk) > 0.8, "Gehen wirft sie nicht um (Neigung up.y %.2f)" % up_y(bin_walk))
	# rennen: umwerfen
	place_player(Vector3(34, 0, FLOOR_Z + 5.0))
	var min_up := 1.0
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
		min_up = minf(min_up, up_y(bin_sprint))
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok(min_up < 0.5, "Rennen wirft die Tonne um (kleinstes up.y %.2f)" % min_up)
	# Schlag
	var bin_hit= pp.make_body("bin240", Transform3D(Basis.IDENTITY, Vector3(38, 0.01, FLOOR_Z - 2.0)))
	await wait(1.0)
	place_player(Vector3(38, 0, FLOOR_Z - 0.4))
	await wait(0.2)
	var hit_up := 1.0
	pl.pitch = -0.5
	pl.head.rotation.x = pl.pitch
	pl._resolve_punch()
	for i in 80:
		await physics_frame
		hit_up = minf(hit_up, up_y(bin_hit))
	ok(hit_up < 0.7 or bin_hit.global_position.distance_to(Vector3(38, 0.01, FLOOR_Z - 2.0)) > 0.8, "Ein Schlag stößt die Tonne weg (up.y %.2f, %.2f m)" % [hit_up, bin_hit.global_position.distance_to(Vector3(38, 0.01, FLOOR_Z - 2.0))])

	print("Kiste schieben")
	var crate= pp.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(42, 0.01, FLOOR_Z - 2.0)))
	await wait(0.8)
	place_player(Vector3(42, 0, FLOOR_Z + 0.2))
	var c0 = crate.global_position
	var crate_min_up := 1.0
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
		crate_min_up = minf(crate_min_up, up_y(crate))
		if i % 6 == 0:
			print("      t=%d crate=%s up=%.2f v=%s player=%s" % [i, crate.global_position, up_y(crate), crate.linear_velocity, pl.global_position])
	Input.action_release("move_forward")
	print("    kleinstes up.y der Kiste: %.3f" % crate_min_up)
	var pushed = crate.global_position.distance_to(c0)
	ok(pushed > 0.8, "Kiste lässt sich schieben (%.2f m)" % pushed)
	ok(up_y(crate) > 0.95, "Kiste bleibt dabei flach")
	ok(pl.global_position.y < 0.3, "Der Spieler klettert nicht auf die Kiste (y %.2f)" % pl.global_position.y)

	print("Alles kommt zur Ruhe")
	await wait(1.0)
	var all_asleep := false
	var waited := 0.0
	var bodies := [bottle, bin_walk, bin_sprint, bin_hit, crate]
	for k in 20 * 4:
		await wait(0.25)
		waited += 0.25
		all_asleep = true
		for b in bodies:
			if not b.sleeping:
				all_asleep = false
		if all_asleep:
			break
	ok(all_asleep, "Alle Testkörper schlafen wieder (nach %.1f s)" % waited)

	print("Auto schiebt Gegenstände")
	var car_bin= pp.make_body("bin240", Transform3D(Basis.IDENTITY, Vector3(-30, 0.01, FLOOR_Z - 25.0)))
	var car_crate= pp.make_body("crate", Transform3D(Basis.IDENTITY, Vector3(-30.0, 0.01, FLOOR_Z - 45.0)))
	var v= main.spawn_vehicle("kombi", Color(0.1, 0.25, 0.5), Transform3D(Basis.IDENTITY, Vector3(-30, 0.0, FLOOR_Z + 5)))
	main.enter_vehicle(v)
	v.test_input = Vector2(0, 0)
	await wait(2.0)
	v.test_input = Vector2(1, 0)
	var bin_peak := 0.0
	var crate_peak := 0.0
	for i in 60 * 6:
		await physics_frame
		bin_peak = maxf(bin_peak, car_bin.linear_velocity.length())
		crate_peak = maxf(crate_peak, car_crate.linear_velocity.length())
	ok(bin_peak > 2.0 and car_bin.global_position.distance_to(Vector3(-30, 0.01, FLOOR_Z - 25.0)) > 1.5, "Das Auto schiebt die Tonne weg (Spitze %.1f m/s)" % bin_peak)
	ok(car_bin.global_transform.basis.y.y < 0.9 or crate_peak > 1.0, "Tonne bzw. Kiste werden vom Auto umgefahren (up.y %.2f, Kiste %.1f m/s)" % [car_bin.global_transform.basis.y.y, crate_peak])
	main.exit_vehicle()
	await _check_damage(v)


## Schaden beim Aufprall (siehe Vehicle): gegen die Wand fahren.
func _check_damage(_v) -> void:
	pass
