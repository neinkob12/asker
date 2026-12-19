extends SceneTree
## Randfälle der festgefahrenen Fahrgäste (Auftrag 55, Fund des Zufallslaufs `check_monkey` Samen 2): Wer auf dem Bahnsteig gegen einen Mast
## oder die Wand des Wartehäuschens läuft, blieb für immer im Zustand ORDER: der Auftrag endet nach 30 s von selbst und wurde sofort
## wieder gegeben (Zeitzähler und Weg zurückgesetzt). Jetzt misst `TramPassengers._watch_progress` den Fortschritt und setzt Festgefahrene um.
##   godot --headless --path godot --script tools/check_streamfix.gd [-- --stream=0]
## Ohne Bild; alle Aussagen sind Zahlen. Die Ursache liegt nicht im Laden nach Bedarf (der Fund trat mit `--stream=0` genauso auf).

const B = preload("res://scripts/life/tram/tram_balance.gd")

var main: Node
var GS: Node
var failures := 0
var checks := 0
var stream_arg := "1"
var PedC


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stream="):
			stream_arg = a.substr(9)
	GS = root.get_node("GameState")
	PedC = load("res://scripts/pedestrian.gd")      # erst zur Laufzeit: das Skript des Passanten braucht die Autoloads
	GS.save_path = "user://check_streamfix_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "tram", "new": "1", "hour": "12", "stream": stream_arg}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit (Streaming: %s)" % stream_arg)
	if not main.game_ready:
		quit(1)
		return
	main.player.set_physics_process(false)
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	var tram = main.systems.get("tram")
	ok(tram != null, "Bahn-System da")
	var pax = tram.passengers
	var n := 0
	while not pax._inited and n < 900:
		await physics_frame
		n += 1
	ok(pax._inited and pax.enabled, "Fahrgäste sind aufgebaut")
	if not pax._inited:
		return
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state

	# --- Warteplätze: für eine Person frei ---
	var spot_n := 0
	var blocked_n := 0
	for i in pax.spots.size():
		for sp in pax.spots[i]:
			spot_n += 1
			if pax._blocked(space, sp["pos"]):
				blocked_n += 1
	ok(spot_n >= 20, "es gibt Warteplätze (%d)" % spot_n)
	ok(blocked_n == 0, "kein Warteplatz ist für eine Person versperrt (%d von %d)" % [blocked_n, spot_n])
	ok(B.PAX_STUCK_TIME + 2.0 < 30.0, "festgefahrene Fahrgäste werden vor dem Ablauf des Auftrags (30 s) umgesetzt (%.0f s)" % (B.PAX_STUCK_TIME + 2.0))

	# --- Platz, den man nicht erreicht (Mauerring um den Platz) ---
	pax.enabled = false          # eigener Ablauf: nichts anderes bewegt die Figuren
	var track := -1
	for i in pax.spots.size():
		if (pax.spots[i] as Array).size() > 18:
			track = i
			break
	ok(track >= 0, "ein Gleis mit Warteplätzen")
	var sp: Dictionary = pax.spots[track][4]
	var spot: Vector3 = sp["pos"]
	var wall := _ring(spot, 1.3)
	var start: Vector3 = (pax.spots[track][8]["pos"] as Vector3)
	var ped = pax._make(start, 0.0)
	var rec: Dictionary = pax._add(ped, track, "walk_in")
	rec["spot"] = spot
	rec["goal"] = spot
	pax._walk(ped, PackedVector3Array([spot]))
	pax.enabled = true
	var order_run := 0.0
	var order_max := 0.0
	var seen_wait := -1.0
	var t := 0.0
	while t < 40.0:
		await physics_frame
		t += 1.0 / 60.0
		if not is_instance_valid(ped):
			break
		if int(ped.state) == PedC.State.ORDER:
			order_run += 1.0 / 60.0
		else:
			order_run = 0.0
		order_max = maxf(order_max, order_run)
		if seen_wait < 0.0 and String(rec["mode"]) == "wait":
			seen_wait = t
	ok(seen_wait > 0.0, "der Fahrgast hinter der Mauer wartet am Ende am Platz (nach %.1f s)" % seen_wait)
	ok(seen_wait > 0.0 and seen_wait < 25.0, "… und zwar vor dem Ablauf des alten Auftrags (30 s)")
	ok(order_max < 25.0, "er steht nie länger als 25 s am Stück im Zustand ORDER (%.1f s)" % order_max)
	ok(int(pax.stats["unblocked"]) >= 1, "die Umsetzung wurde gezählt (%d)" % int(pax.stats["unblocked"]))
	ok(is_instance_valid(ped) and Vector2(ped.global_position.x - spot.x, ped.global_position.z - spot.z).length() < 1.0 or int(pax.stats["teleported"]) >= 1,
			"er steht am Platz (oder wurde dorthin gesetzt)")
	ok(ped.global_position.y > -1.0 and ped.global_position.y < 3.0, "und liegt nicht unter dem Boden (y %.1f)" % ped.global_position.y)

	# --- Dauerschleife: derselbe Auftrag darf nicht ohne Ende neu gegeben werden ---
	pax._remove(rec)
	var ped2 = pax._make(start, 0.0)
	var rec2: Dictionary = pax._add(ped2, track, "back")
	rec2["spot"] = spot
	rec2["goal"] = spot
	pax._walk(ped2, PackedVector3Array([spot]))
	# der Platz ist nur noch durch die Mauer erreichbar: kein Teleport, wenn die Zeit zu knapp ist? Nein: spätestens nach LOST_MAX Sekunden
	var total := 0.0
	var wait_at := -1.0
	while total < B.PAX_LOST_MAX + 5.0:
		await physics_frame
		total += 1.0 / 60.0
		if String(rec2["mode"]) == "wait":
			wait_at = total
			break
	ok(wait_at > 0.0 and wait_at <= B.PAX_LOST_MAX, "Rückweg hinter der Mauer endet spätestens nach %.0f s mit Warten (%.1f s)" % [B.PAX_LOST_MAX, wait_at])

	# --- Aussteigender, dessen Ausgang verbaut ist: wird zum Passanten ---
	pax._remove(rec2)
	var goal: Vector3 = (pax.spots[track][12]["pos"] as Vector3)
	var wall2 := _ring(goal, 1.3)
	var ped3 = pax._make((pax.spots[track][16]["pos"] as Vector3), 0.0)
	var rec3: Dictionary = pax._add(ped3, track, "alight")
	rec3["goal"] = goal
	pax._walk(ped3, PackedVector3Array([goal]))
	var stray_at := -1.0
	total = 0.0
	while total < 40.0:
		await physics_frame
		total += 1.0 / 60.0
		if String(rec3["mode"]) == "stray":
			stray_at = total
			break
	ok(stray_at > 0.0 and stray_at < 25.0, "Aussteigender hinter der Mauer wird nach der Wartezeit zum Passanten (%.1f s)" % stray_at)

	# --- Fortschritt zählt: wer läuft, wird nie umgesetzt ---
	pax._remove(rec3)
	wall.queue_free()
	wall2.queue_free()
	await _frames(3)
	var before := int(pax.stats["unblocked"])
	var ped4 = pax._make((pax.spots[track][2]["pos"] as Vector3), 0.0)
	var rec4: Dictionary = pax._add(ped4, track, "walk_in")
	rec4["spot"] = pax.spots[track][10]["pos"]
	rec4["goal"] = rec4["spot"]
	pax._walk(ped4, PackedVector3Array([rec4["spot"]]))
	total = 0.0
	while total < 12.0 and String(rec4["mode"]) != "wait":
		await physics_frame
		total += 1.0 / 60.0
	ok(int(pax.stats["unblocked"]) == before, "freier Weg: niemand wird umgesetzt (%d neu)" % (int(pax.stats["unblocked"]) - before))
	ok(String(rec4["mode"]) == "wait" or is_instance_valid(ped4), "freier Weg: er kommt an oder ist noch unterwegs")
	pax._remove(rec4)


## Vier Wände im Abstand `r` um den Punkt (Ebene 1, wie alle festen Teile), 2 m hoch.
func _ring(c: Vector3, r: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for d in [Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.3, 2.0, 2.0 * r + 0.3) if absf((d as Vector3).x) > 0.1 else Vector3(2.0 * r + 0.3, 2.0, 0.3)
		cs.shape = box
		cs.position = d + Vector3(0, 1.0, 0)
		body.add_child(cs)
	main.add_child(body)
	body.global_position = c
	return body
