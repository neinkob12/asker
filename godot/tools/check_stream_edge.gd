extends SceneTree
## Randfälle des Ladens nach Bedarf (Auftrag 55, Strang `stream`, Härtung): Dinge, die andere Systeme abschalten, kommen nicht als
## Wand oder Geist zurück; Sichtweiten reichen über den Schnitt der Zellen hinaus (nichts poppt); Listen wachsen nicht;
## Figuren, die während des Abschaltens verschwinden; Lauf mit weniger Systemen und ohne Streaming.
##   godot --headless --path godot --script tools/check_stream_edge.gd [-- --systems=none|a,b|all] [--stream=0]
## Ohne Bild; alle Aussagen sind Zahlen.

var main: Node
var GS: Node
var failures := 0
var checks := 0
var systems := "all"
var stream_arg := "1"


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--systems="):
			systems = a.substr(10)
		elif a.begins_with("--stream="):
			stream_arg = a.substr(9)
	GS = root.get_node("GameState")
	GS.save_path = "user://check_stream_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": systems, "new": "1", "hour": "13", "stream": stream_arg}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit (Systeme: %s, Streaming: %s)" % [systems, stream_arg])
	if not main.game_ready:
		quit(1)
		return
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < count or float(Time.get_ticks_msec() - t0) < float(count) * 25.0:
		await process_frame
		i += 1


func _put(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO


func _run() -> void:
	var world: Node = main.world
	var stream: StreamCells = world.stream
	var lamps: StreamLights = world.lamp_budget
	main.player.set_physics_process(false)
	main.hud.visible = false
	main.safety.enabled = false
	ok(stream != null and lamps != null, "Streamer und Laternenbudget sind da")
	if stream_arg == "0":
		ok(not stream.enabled and not lamps.enabled, "Startargument --stream=0: Streamer und Lichtbudget aus")
		ok(not main.peds.actors.enabled, "Startargument --stream=0: Akteure-Streamer aus")
		await _frames(20)
		var c0 := stream.census()
		ok(c0["shapes_off"] == 0 and c0["vis_nodes_off"] == 0, "aus: alles sichtbar, alle Formen an")
		return

	# --- Regeln der Stellwerte ---
	print("-- Stellwerte")
	ok(is_zero_approx(fposmod(StreamBalance.CELL, StreamBalance.CAR_CELL)), "Autozellen teilen die Zellen ohne Rest (%d | %d)" % [int(StreamBalance.CAR_CELL), int(StreamBalance.CELL)])
	# (die Klasse des Weltbaus nicht im Text nennen: sie zöge Autoloads nach, die beim Übersetzen dieses Skripts noch fehlen)
	var kit_cell := float((world.get_script() as GDScript).get_script_constant_map().get("KIT_CELL", 0.0))
	ok(kit_cell > 0.0 and is_zero_approx(fposmod(StreamBalance.CELL, kit_cell)), "Zellen der Fassadenteile teilen die Zellen ohne Rest (%d | %d)" % [int(kit_cell), int(StreamBalance.CELL)])
	stream.enabled = false                # alle Teile bauen lassen (Auftrag 56: ferne Zellen entstehen sonst erst in der Nähe)
	stream.enabled = true
	var night_r := StreamBalance.night_radius()
	var unranged := 0
	var too_far := 0
	var straddle := 0
	var worst_reach := 0.0
	var mm_nodes := 0
	var offenders := {}
	for key in stream.cells:
		var c: Dictionary = stream.cells[key]
		for n in c["vis"]:
			var g := n as GeometryInstance3D
			if g == null:
				continue
			if g.visibility_range_end <= 0.0:
				unranged += 1
				continue
			# Wie weit können Instanzen außerhalb der Zelle liegen, in der das Teil angemeldet ist? Ohne Bildschirm lesen sich die
			# Lagen eines MultiMesh nicht zurück (die Engine liefert Nullen); darum gilt die Regel der Aufteilung: alles ist in
			# Zellen der Größe CELL gruppiert (Überstand 0), nur die Ladenfronten in 48-m-Zellen (Überstand bis 48 m).
			var overshoot := 0.0
			if n.get_parent() != null and n.get_parent().name == "Ladenfronten":
				overshoot = 48.0
			if n is MultiMeshInstance3D:
				mm_nodes += 1
			if overshoot > 0.5:
				straddle += 1
			var reach := g.visibility_range_end + g.visibility_range_end_margin + overshoot
			worst_reach = maxf(worst_reach, reach)
			if reach > night_r:
				too_far += 1
				var nm := String(n.name).rstrip("0123456789_")
				offenders[nm] = int(offenders.get(nm, 0)) + 1
				if offenders[nm] == 1:
					print("         zu weit: %s  Sichtweite %.0f + %.0f, Überstand %.0f, Zelle %s" % [n.name, g.visibility_range_end, g.visibility_range_end_margin, overshoot, key])
	print("         Mehrfachnetze geprüft: %d, größte Reichweite samt Überstand %.0f m, nächtlicher Zellradius %.0f m" % [mm_nodes, worst_reach, night_r])
	ok(too_far == 0, "jede Sichtweite samt Überblenden und Überstand liegt unter dem nächtlichen Zellradius (zu weit: %d, über Zellgrenzen: %d)" % [too_far, straddle])
	ok(unranged == 0, "jedes Anzeigeteil in Zellen hat eine Sichtweite (ohne: %d)" % unranged)

	# --- Was andere abschalten, bleibt aus ---
	print("-- Fremde Schalter")
	_put(Vector3(-4.0, 0.4, 31.5))
	await _frames(30)
	var focus: StreamCells = stream
	var near_key: Vector2i = StreamCells.key_of(main.player.global_position)
	var cell: Dictionary = focus.cells.get(near_key, {})
	ok(not cell.is_empty() and (cell["shapes"] as Array).size() >= 2, "Zelle am Platz hat Formen (%d)" % (cell["shapes"] as Array).size() if not cell.is_empty() else 0)
	var foreign: CollisionShape3D = (cell["shapes"] as Array)[0]
	var normal: CollisionShape3D = (cell["shapes"] as Array)[1]
	foreign.disabled = true                       # ein anderes System schaltet die Form bewusst ab
	var vis_nodes: Array = cell["vis"]
	var hidden_by_other: Node3D = vis_nodes[0]
	hidden_by_other.visible = false               # ... und versteckt ein Teil
	_put(Vector3(-205.0, 0.4, 205.0))
	await _frames(30)
	ok(normal.disabled and not bool(cell["col_on"]), "weit weg: gewöhnliche Form aus")
	_put(Vector3(-4.0, 0.4, 31.5))
	await _frames(30)
	ok(bool(cell["col_on"]) and not normal.disabled, "zurück: gewöhnliche Form wieder an")
	ok(foreign.disabled, "zurück: die fremd abgeschaltete Form bleibt aus (keine unsichtbare Wand)")
	ok(not hidden_by_other.visible, "zurück: das fremd versteckte Teil bleibt versteckt")
	# Streaming ganz aus und wieder an: dasselbe
	stream.set_streaming(false)
	await _frames(20)
	ok(foreign.disabled and not hidden_by_other.visible, "Streaming aus: Fremdes bleibt abgeschaltet")
	ok(not normal.disabled, "Streaming aus: gewöhnliche Form an")
	stream.set_streaming(true)
	await _frames(20)
	foreign.disabled = false
	hidden_by_other.visible = true

	# --- Scheinwerfer-Liste wächst nicht ---
	print("-- Scheinwerfer")
	var base_n := lamps._spots.size()
	var made: Array = []
	for i in 40:
		var s := SpotLight3D.new()
		main.add_child(s)
		made.append(s)
	await process_frame
	ok(lamps._spots.size() >= base_n + 40, "neue Scheinwerfer bekommen den Abstandsfaden (%d → %d)" % [base_n, lamps._spots.size()])
	for s in made:
		s.queue_free()
	await _frames(24)
	ok(lamps._spots.size() <= base_n, "freigegebene Scheinwerfer verlassen die Liste wieder (%d, vorher %d)" % [lamps._spots.size(), base_n])

	# --- Figuren, die während des Abschaltens verschwinden ---
	print("-- Passanten")
	var actors: ActorStream = main.peds.actors
	_put(Vector3(-205.0, 0.4, 205.0))
	await _frames(40)
	var far_ped: Node3D = null
	var far_d := 0.0
	for p in main.peds.peds:
		if not is_instance_valid(p):
			continue
		var d := Vector2(p.global_position.x - main.player.global_position.x, p.global_position.z - main.player.global_position.z).length()
		if d > far_d:
			far_d = d
			far_ped = p
	ok(far_ped != null and actors.entries.has(far_ped.get_instance_id()), "ferner Passant ist erfasst")
	far_ped.set_meta("keep_live", true)          # Auftrag 56: sonst legt ihn der Pool während der Prüfung weg und gibt ihn frei
	var id := far_ped.get_instance_id()
	var was_off := bool(actors.entries[id]["off"])
	ok(was_off, "ferner Passant: Knochenformen aus")
	# Ein Schuss auf einen fernen Passanten: Knochenformen sind aus, der Körper stirbt, die Knochen bleiben heil (endlich, nicht unter dem Boden)
	var victim: Node3D = null
	var victim_d := 0.0
	for p in main.peds.peds:
		if not is_instance_valid(p) or p == far_ped:
			continue
		var dd := Vector2(p.global_position.x - main.player.global_position.x, p.global_position.z - main.player.global_position.z).length()
		if dd > victim_d and dd > StreamBalance.BONE_RADIUS + StreamBalance.BONE_HYSTERESIS + 5.0:
			victim_d = dd
			victim = p
	ok(victim != null, "zweiter ferner Passant gefunden (%d m)" % int(victim_d))
	if victim != null:
		victim.set_meta("keep_live", true)
		var ve: Dictionary = actors.entries.get(victim.get_instance_id(), {})
		ok(not ve.is_empty() and bool(ve["off"]), "zweiter Passant: Knochenformen aus")
		victim.take_shot(Vector3(1, 0, 0), 5000.0, victim.global_position + Vector3(-30.0, 1.5, 0.0), victim.global_position + Vector3(0.0, 1.4, 0.0), {})
		for i in 100:
			await physics_frame
		ok(bool(victim.get("dead")), "ferner Passant ist nach dem Schuss tot")
		var sane := true
		var bones := 0
		var sim = victim.get("ragdoll")
		if sim != null:
			for b in (sim as Node).get_children():
				if b is PhysicalBone3D:
					bones += 1
					var gp: Vector3 = (b as PhysicalBone3D).global_position
					if not gp.is_finite() or gp.y < -1.5 or gp.y > 6.0:
						sane = false
						print("         Knochen %s liegt bei %s" % [b.name, gp])
		ok(bones >= 8 and sane, "Knochen des getöteten fernen Passanten heil (%d Knochen, alle endlich, über dem Boden)" % bones)
		ok(not bool(actors.entries[victim.get_instance_id()]["off"]), "getöteter Passant behält seine Knochenformen (Toter liegt)")
	far_ped.queue_free()
	await _frames(24)
	ok(not actors.entries.has(id), "freigegebener Passant verlässt die Liste")
	var live := 0
	for e in actors.entries.values():
		if is_instance_valid(e["ped"]):
			live += 1
	ok(live == actors.entries.size(), "alle erfassten Passanten sind noch da (%d)" % live)
	# Ohne Zustandswerte (Skript unlesbar) bleiben Formen an: `_needs` leer → nichts wird abgeschaltet
	var saved_needs: Array = actors._needs.duplicate()
	actors._needs.clear()
	await _frames(24)
	var off_n := 0
	for e in actors.entries.values():
		if bool(e["off"]):
			off_n += 1
	ok(off_n == 0, "ohne bekannte Zustände schaltet der Streamer nichts ab (%d aus)" % off_n)
	actors._needs = saved_needs
	await _frames(24)

	# --- Versetzen mitten im Planen, mehrmals hintereinander ---
	print("-- Wechsel")
	for i in 12:
		_put(Vector3(-205.0 + float(i % 4) * 140.0, 0.4, -205.0 + float(floori(float(i) / 4.0)) * 205.0))
		await process_frame
	await _frames(20)
	var key_now := StreamCells.key_of(main.player.global_position)
	var ring_ok := true
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := key_now + Vector2i(dx, dz)
			if stream.cells.has(k) and not (bool(stream.cells[k]["vis_on"]) and bool(stream.cells[k]["col_on"])):
				ring_ok = false
	ok(ring_ok, "nach schnellem Versetzen: Zelle des Spielers und Nachbarn sind an")
	# Ladentür: die Kamera springt 3 000 m weit, alles aus, zurück: alles am Ort wieder an
	_put(Vector3(3000.0, 0.4, 0.0))
	await _frames(20)
	ok(int(StreamCells.stats["vis_on"]) == 0, "Innenraum 3 000 m weg: keine Weltzelle sichtbar (%d)" % StreamCells.stats["vis_on"])
	_put(Vector3(-4.0, 0.4, 31.5))
	await process_frame
	await process_frame
	var near_key2 := StreamCells.key_of(main.player.global_position)
	var back_cell: Dictionary = stream.cells.get(near_key2, {})
	ok(not back_cell.is_empty() and bool(back_cell["vis_on"]) and bool(back_cell["col_on"]), "zurück aus dem Innenraum: Zelle sofort wieder an")
	print("%d Zellen, %d Umschaltungen" % [stream.cell_count(), stream.toggles])
