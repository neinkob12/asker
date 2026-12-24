extends SceneTree
## Prüfung des Teils „Natur und Fahrzeuge“ (Auftrag 68, docs/platz/natur.md):
##   godot --headless --path godot --script res://tools/platz/check_natur.gd
## „Aus“ stellt genau den alten Stand her (Sichtweiten, grobe Räder, Glas), Klauen und Umfahren nehmen das feine Modell mit, nichts bleibt übrig.

var bad := 0      # Klassennamen wie `RadPark` stehen hier nicht: Beim Start mit `--script` gibt es die Autoloads noch nicht


func _initialize() -> void:
	_run.call_deferred()


func ok(cond: bool, text: String) -> void:
	print(("  ok   " if cond else "  FEHLER ") + text)
	if not cond:
		bad += 1


func _wait(n: int) -> void:
	for i in n:
		await process_frame


## Die groben Ecken aller Räder am Platz, so wie sie in den Zellen stehen
func _coarse(chunks: Node) -> Array:
	var out := []
	for c: Vector2i in chunks.cells:
		for m: Dictionary in chunks.cells[c]["standing"]:
			var node: MeshInstance3D = chunks.cells[c]["nodes"][m["layer"]]
			if load("res://scripts/platz/natur/rad_park.gd").kind_of(m["key"]) == "" or node == null or not load("res://scripts/platz/natur/baum_look.gd").in_place((m["home"] as Transform3D).origin):
				continue
			var v: PackedVector3Array = (node.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			out.append([c, m, v.slice(int(m["from"]), int(m["from"]) + (load("res://scripts/finds/finds_models.gd").parts[m["key"]]["pos"] as PackedVector3Array).size())])
	return out


## Fahrbares Auto und Auto des Verkehrs: feines Netz an, Tür auf, Beule, aus, Explosion
func _moving(main: Node, part: Node, sys: Node) -> void:
	var at: Vector3 = root.get_camera_3d().global_position
	var v: Node3D = main.spawn_vehicle("kombi", Color(0.2, 0.3, 0.5), Transform3D(Basis.IDENTITY, Vector3(at.x + 4.0, 0.3, at.z + 4.0)))
	v.freeze = true
	await _wait(4)
	var id: int = v.body_mi.get_instance_id()
	ok(part.moving.worn.has(id), "fahrbares Auto trägt das feine Netz")
	if not part.moving.worn.has(id):
		return
	var hidden := func() -> int:
		var n := 0
		for s in v.body_mi.mesh.get_surface_count():
			n += 1 if v.body_mi.get_surface_override_material(s) != null else 0
		return n
	ok(hidden.call() >= 4 and v.wheel_views.all(func(w: Node3D) -> bool: return w.spin_node.mesh != w._spec["mesh"]), "altes Blech versteckt (%d Flächen), feine Räder" % hidden.call())
	var rig: Node = load("res://scripts/panels/panel_rig.gd").of(v)
	rig.swing(["door_l"], true)
	v.take_hit(14.0, v.to_global(Vector3(-0.3, 0.6, -v.size.z * 0.5)))
	await _wait(6)
	var k: RefCounted = part.moving.worn[id]
	ok(k.leaves.has("door_l") and int(k.fine.get_instance_shader_parameter("teile")) & 2 == 2, "offene Tür hängt fein am Blatt und fehlt an der Karosserie")
	var paint: ShaderMaterial = k.fine.get_surface_override_material(range(k.fine.mesh.get_surface_count()).filter(func(s: int) -> bool: return k.fine.mesh.surface_get_name(s) == "paint")[0])
	ok(int(paint.get_shader_parameter("beulen")) == v.car_damage.dents.size() and v.car_damage.dents.size() > 0, "Beulen im Shader: %d" % v.car_damage.dents.size())
	ok(paint != v.car_damage.paints()[0], "verbeultes Auto hat eigene Materialien")
	load("res://scripts/car_fx.gd").burst_tire(v, 1)
	sys.switch(false)
	await _wait(3)
	ok(hidden.call() == 0 and v.find_children("Fein*", "MeshInstance3D", true, false).is_empty() and part.moving.worn.is_empty(), "aus: nichts mehr überschrieben")
	ok(v.wheel_views.all(func(w: Node3D) -> bool: return not String(w.spin_node.mesh.resource_path).contains("natur")), "aus: alte Räder")
	ok(float(v.body_mi.get_instance_shader_parameter("teile")) == 0.0, "aus: Kunststoff wieder ganz")
	sys.switch(true)
	await _wait(4)
	ok(part.moving.worn.has(id), "wieder an")
	v._explode()
	await _wait(3)
	ok(not part.moving.worn.has(id), "explodiert: wieder das alte Netz")
	v.queue_free()
	await _wait(3)
	ok(not part.moving.worn.has(id), "weg: nichts bleibt übrig")
	# Streifenwagen: Folie und Schrift sind am alten Blech gemessen
	var b_c = load("res://scripts/life/traffic/traffic_balance.gd")
	var t = load("res://scripts/life/traffic/traffic_veh.gd").new()
	t.kind = "police"
	t.model = b_c.EM_MODEL["police"]
	t.paint = b_c.EM_PAINT["police"]
	t.show_dir_from = Vector2(0, -1)
	t.show_dir_to = Vector2(0, -1)
	t.show_from = Vector2(at.x + 4.0, at.z + 4.0)
	t.show_to = t.show_from
	var b = load("res://scripts/life/traffic/traffic_body.gd").new()
	main.add_child(b)
	b.build(t, null)
	b.apply_pose(1.0)
	b.set_lod(0)                             # gebaut wird er in der Mitte der Karte, also fern
	var coat: Array = b.get_node("Einsatz").coat
	var xs: Array = coat.map(func(n: Node3D) -> float: return n.position.x)
	await create_timer(0.6).timeout
	ok(part.moving.worn.has(b._body_mi.get_instance_id()) and not coat[0].visible and absf(coat[1].position.x) > absf(xs[1]) + 0.02, "Streifenwagen: Streifen im Lack, Schrift vor dem neuen Blech")
	sys.switch(false)
	await _wait(3)
	ok(coat[0].visible and range(coat.size()).all(func(i: int) -> bool: return is_equal_approx(coat[i].position.x, xs[i])), "aus: Folie und Schrift wie vorher")
	sys.switch(true)
	b.queue_free()
	await _wait(3)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_natur.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "systems": "finds,platz", "platz": "natur", "grafik": "hoch"}
	root.get_viewport().disable_3d = true            # nichts zeichnen: So geht es auch mit echtem Renderer schnell
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var sys: Node = main.systems["platz"]
	var part: Node = sys.parts.get("natur")
	ok(part != null, "Teil natur ist geladen")
	if part == null:
		quit(1)
		return
	main.player.global_position = Vector3(5.0, 0.3, 40.0)
	sys.switch(false)
	var chunks: Node = main.systems["finds"].chunks
	var before := []
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000:            # Zellen entstehen im Hintergrund: in echter Zeit warten
		await _wait(30)
		var now := _coarse(chunks)
		if now.size() >= 5 and now.size() == before.size() and Time.get_ticks_msec() - t0 > 4000:
			break
		before = now
	ok(before.size() >= 5, "abgestellte Räder am Platz: %d" % before.size())
	var old_trees: Array = get_nodes_in_group("platz_alte_baeume")
	ok(not old_trees.is_empty() and (old_trees[0] as Node3D).visible and not part.trees.visible, "aus: alte Bäume, keine neuen")
	ok(part.cars.all(func(c: Dictionary) -> bool: return c["near"].visibility_range_begin == 0.0 and not c["fine"].visible), "aus: alte Autos ab 0 m")
	sys.switch(true)
	await _wait(40)
	ok(part.trees.visible and not (old_trees[0] as Node3D).visible, "an: neue Bäume (%d), alte weg" % part.trees.get_child_count())
	ok(part.cars.all(func(c: Dictionary) -> bool: return c["fine"].visible and c["near"].visibility_range_begin == c["fine"].visibility_range_end), "an: feine Autos bis dorthin, wo die alten anfangen (%d Sammelbilder)" % part.cars.size())
	var n: Array[int] = part.bikes.count()
	var close: Array = before.filter(func(e: Array) -> bool: return (e[1]["xf"] as Transform3D).origin.distance_to(root.get_camera_3d().global_position) < 44.0)
	ok(n[1] >= close.size() and close.size() >= 3, "an: Räder im Umkreis ersetzt (%d, davon sicher nah %d, am Platz %d)" % [n[1], close.size(), before.size()])
	var ids: Array = close.map(func(e: Array) -> String: return e[1]["id"])
	var flat := _coarse(chunks).filter(func(e: Array) -> bool: return ids.has(e[1]["id"])).all(func(e: Array) -> bool: return (e[2] as PackedVector3Array)[0] == Vector3.ZERO and (e[2] as PackedVector3Array)[7] == Vector3.ZERO)
	if DisplayServer.get_name() == "headless":
		print("  --   ohne Renderer ändern sich keine Netze: ob die groben Räder weg sind, zeigt nur der Lauf mit xvfb-run")
	else:
		ok(flat, "an: grobe Räder liegen auf null")
	# Ein Rad wird geklaut, ein anderes verschoben
	if close.size() >= 2:
		chunks.hide_item(close[0][0], close[0][1])
		var xf: Transform3D = close[1][1]["xf"]
		chunks.move_item(close[1][0], close[1][1]["id"], xf.translated(Vector3(0.5, 0, 0)))
		await _wait(3)
		ok(part.bikes.count()[1] == n[1] - 1, "geklautes Rad ist weg, verschobenes noch da")
		chunks.move_item(close[1][0], close[1][1]["id"], xf)
		chunks.move_item(close[0][0], close[0][1]["id"], close[0][1]["home"])
		await _wait(3)
	# Ein Auto fährt weg: das feine Sammelbild steht in derselben Liste
	var cars_ok := true
	for body: StaticBody3D in main.world.parked:
		var info: Dictionary = body.get_meta("parked_car")
		for c: Dictionary in part.cars:
			if info["mmis"][0] == c["near"] and not (info["mmis"] as Array).has(c["fine"]):
				cars_ok = false
	ok(cars_ok, "feine Autos hängen an der Liste der geparkten Wagen")
	await _moving(main, part, sys)
	for q: int in [1, 0, 2]:
		load("res://scripts/platz/platz_look.gd").quality = q
		sys.set_process(false)
		sys._refresh()
		await _wait(3)
		ok(part.trees.visible == (q > 0) and (part.bikes.count()[1] > 0 or q == 0), "Güte %d: neues Bild %s" % [q, "an" if q > 0 else "aus"])
	sys.switch(false)
	await _wait(5)
	var after := _coarse(chunks)
	var same := after.size() == before.size()
	for i in mini(after.size(), before.size()):
		for k in (before[i][2] as PackedVector3Array).size():
			same = same and (after[i][2][k] as Vector3).distance_to(before[i][2][k]) < 0.0005
	ok(same, "wieder aus: grobe Räder stehen genau wie vorher")
	ok(load("res://scripts/life/transit/transit_models.gd").glass().next_pass == null, "wieder aus: altes Glas der Bahn")
	print("check_natur: %s" % ("alles gut" if bad == 0 else "%d Fehler" % bad))
	quit(1 if bad > 0 else 0)
