extends SceneTree
## Randfälle für das Laden nach Bedarf bei Akteuren (Auftrag 55, Strang `stream2`, Prüfung der Prüfung): Zeugen am Telefon gehen nie in den
## Pool (die Fahndung hält ihre Figur in einer Liste), Sitzende sitzen nach dem Auftauen weiter, ferne Figuren tauen bei Schuss und Drohung
## auf, Neues Spiel mitten im Pool, Pool-Zählung bleibt stimmig. Mit `-- --ohne=1` läuft das Spiel ohne alle Systeme.
##   godot --headless --path godot --script tools/check_stream2_edge.gd
## Ohne Bild; alle Aussagen sind Zahlen.

var main: Node
var GS: Node
var mgr
var lod: ActorLod
var PedClass
var failures := 0
var checks := 0
var serial := 0
var made: Array = []
var no_systems := false


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	PedClass = load("res://scripts/pedestrian.gd")
	for a in OS.get_cmdline_user_args():
		if String(a) == "--ohne=1":
			no_systems = true
	GS = root.get_node("GameState")
	GS.save_path = "user://check_stream2_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none" if no_systems else "all", "new": "1", "hour": "13"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await process_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit (%s)" % ("ohne Systeme" if no_systems else "mit allen Systemen"))
	if not main.game_ready:
		quit(1)
		return
	mgr = main.peds
	lod = mgr.lod
	main.player.set_physics_process(false)
	main.hud.visible = false
	main.safety.enabled = false
	main.day_night.running = false
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _wait(sec: float, min_frames := 4) -> void:
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < min_frames or float(Time.get_ticks_msec() - t0) < sec * 1000.0:
		await process_frame
		await physics_frame
		i += 1


func _until(cond: Callable, max_sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and float(Time.get_ticks_msec() - t0) < max_sec * 1000.0:
		await physics_frame


func _put(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO
	main.player.rotation.y = 0.0
	main.player.pitch = 0.0
	main.player.head.rotation.x = 0.0


func _ped(at: Vector3, role := "civil"):
	serial += 1
	var p = PedClass.new()
	main.peds.add_child(p)
	p.setup(9900 + serial, {}, role)
	p.global_position = at
	p.stand_still(false)
	made.append(p)
	return p


func _calm_manager_ped():
	for p in mgr.peds:
		if p.state in [PedClass.State.WANDER, PedClass.State.PAUSE, PedClass.State.STAND] and p.role == "civil":
			return p
	return null


func _run() -> void:
	_put(Vector3(0.0, 0.4, 0.0))
	await _wait(1.5)
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "Start: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), mgr.total])

	# --- Zeuge am Telefon: bleibt gebaut, auch 400 m vom Betrachter entfernt ---
	print("-- Zeuge am Telefon")
	var w = _calm_manager_ped()
	ok(w != null, "eine ruhige gebaute Figur des Verwalters")
	if w != null:
		w.stand_still(true)                                  # wie die Fahndung: telefoniert
		w.global_position = Vector3(-200.0, 0.14, 200.0)
		ok(lod.is_acting(w), "telefonierende Figur zählt als handelnd (phone_mode %s)" % str(w.phone_mode))
		await _wait(2.5)
		ok(is_instance_valid(w) and mgr.peds.has(w), "telefonierende Figur in 280 m bleibt gebaut (kein Zeiger auf Freigegebenes)")
		w.set_meta("keep_live", true)
		w.stand_still(false)                                 # kein Telefon mehr, aber ausdrücklich festgehalten
		await _wait(2.5)
		ok(is_instance_valid(w) and mgr.peds.has(w), "Figur mit Marke `keep_live` bleibt gebaut")
		ok(w.detail <= 1, "und mindestens mittel (Stufe %d)" % w.detail)
		w.remove_meta("keep_live")
		w.global_position = Vector3(0.0, 0.14, -10.0)
		await _wait(1.0)

	# --- Sitzende nach dem Auftauen ---
	print("-- Sitzen und Auftauen")
	var s = _ped(Vector3(0.0, 0.14, -120.0))
	s.seat = {"front": Vector3(0, 0, 1), "pos": Vector3(0.0, 0.5, -120.0), "face": 0.0, "taken": true}
	s._begin_sit()
	await _until(func(): return s.detail == 2, 15.0)
	var pb = s.anim_tree.get("parameters/Posture/playback")
	ok(s.state == PedClass.State.SIT and s.detail == 2 and not s.anim_tree.active, "Figur sitzt und ist eingefroren (Zustand %d, Stufe %d)" % [s.state, s.detail])
	_put(Vector3(0.0, 0.4, -100.0))                       # 20 m davor: taut auf
	await _until(func(): return s.detail == 0, 15.0)
	await _wait(0.6)
	pb = s.anim_tree.get("parameters/Posture/playback")
	var node_name := String(pb.get_current_node())
	ok(s.detail == 0 and s.anim_tree.active and s.state == PedClass.State.SIT, "wieder aufgetaut, Zustand weiter SIT")
	ok(node_name.begins_with("Sit"), "und sie sitzt weiter (Haltung %s), springt nicht auf" % node_name)
	_put(Vector3(0.0, 0.4, 0.0))
	s.queue_free()
	made.erase(s)

	# --- ferne Figur: Schuss und Bedrohung tauen sofort auf ---
	print("-- Schuss und Drohung an fernen Figuren")
	var f1 = _ped(Vector3(0.0, 0.14, -120.0))
	var f2 = _ped(Vector3(10.0, 0.14, -120.0))
	await _until(func(): return f1.detail == 2 and f2.detail == 2, 15.0)
	ok(f1.detail == 2 and f2.detail == 2, "zwei Figuren in 120 m sind eingefroren")
	f2.threaten(Vector3(0.0, 0.0, 0.0))
	f1.take_shot(Vector3(0, 0, 1), 9999.0, Vector3(0, 1, 0), f1.global_position + Vector3(0, 1.0, 0))
	await _wait(0.6)
	ok(f2.state == PedClass.State.THREAT and f2.detail <= 1 and f2.anim_tree.active, "bedrohte Figur: Hände hoch, aufgetaut (Stufe %d)" % f2.detail)
	ok(f1.dead and f1.detail <= 1, "erschossene Figur: tot und aufgetaut (Stufe %d)" % f1.detail)
	for p in [f1, f2]:
		ok(p.global_position.y > -1.0 and is_finite(p.global_position.y), "liegt/steht auf dem Boden (y %.2f)" % p.global_position.y)

	# --- Zähler und Listen sind stimmig, nichts Ungültiges in den Listen ---
	print("-- Listen")
	var bad := 0
	for p in mgr.peds:
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			bad += 1
	ok(bad == 0, "Liste der gebauten Figuren enthält nichts Freigegebenes (%d)" % bad)
	var dup := 0
	var seen := {}
	for r in mgr.pool:
		var k := int(r["i"])
		if seen.has(k):
			dup += 1
		seen[k] = true
	for p in mgr.peds:
		if p.has_meta("pool_rec"):
			var k2 := int((p.get_meta("pool_rec") as Dictionary)["i"])
			if seen.has(k2):
				dup += 1
			seen[k2] = true
	ok(dup == 0 and seen.size() == mgr.total, "jede Figur steht genau einmal da, gebaut oder im Pool (%d von %d, Doppelte %d)" % [seen.size(), mgr.total, dup])
	var nan_bad := 0
	for r in mgr.pool:
		var v: Vector3 = r["pos"]
		if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
			nan_bad += 1
	ok(nan_bad == 0, "keine ungültigen Zahlen in den Datensätzen")

	# --- Neues Spiel mitten im Pool ---
	print("-- Neues Spiel (F9)")
	_put(Vector3(-200.0, 0.4, 200.0))
	await _wait(2.0)
	var pooled_before: int = mgr.pooled_count()
	GS.new_game()
	await _wait(2.5)
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "nach Neues Spiel: gebaut %d + Pool %d = %d (vorher Pool %d)" % [mgr.live_count(), mgr.pooled_count(), mgr.total, pooled_before])
	ok(mgr.live_count() >= ActorBalance.MIN_LIVE, "mindestens %d gebaut" % ActorBalance.MIN_LIVE)
	ok(is_finite(main.player.global_position.x) and absf(main.player.global_position.x) < 400.0, "Spieler steht in der Welt (%.0f, %.0f)" % [main.player.global_position.x, main.player.global_position.z])
	await _until(func(): return mgr.pooled_count() > 0, 15.0)
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "und weiter stimmig, Pool %d" % mgr.pooled_count())

	# --- Teil B aus und an mitten im Betrieb ---
	print("-- Aus und an")
	lod.set_enabled(false)
	await _wait(0.5)
	ok(mgr.pooled_count() == 0 and mgr.live_count() == mgr.total, "aus: alle gebaut")
	lod.set_enabled(true)
	await _wait(3.0)
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "wieder an: gebaut %d + Pool %d" % [mgr.live_count(), mgr.pooled_count()])
	for p in made:
		if is_instance_valid(p):
			p.queue_free()
	made.clear()
