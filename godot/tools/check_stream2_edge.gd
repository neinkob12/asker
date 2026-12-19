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
var no_lod := false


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
		if String(a) == "--akteure0=1":
			no_lod = true
	GS = root.get_node("GameState")
	GS.save_path = "user://check_stream2_edge_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none" if no_systems else "all", "new": "1", "hour": "13"}
	if no_lod:
		main.args["akteure"] = "0"                           # nur Teil B aus (Teil A bleibt)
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
	if no_lod:
		await _run_no_lod()
		return
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "Start: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), mgr.total])

	# --- Zeuge am Telefon: bleibt gebaut, auch 400 m vom Betrachter entfernt ---
	print("-- Zeuge am Telefon")
	var w = _calm_manager_ped()
	ok(w != null, "eine ruhige gebaute Figur des Verwalters")
	if w != null:
		w.stand_still(true)                                  # wie die Fahndung: telefoniert
		w.global_position = Vector3(-200.0, 0.14, 200.0)
		ok(lod.is_pinned(w), "telefonierende Figur wird festgehalten (phone_mode %s)" % str(w.phone_mode))
		await _wait(2.5)
		ok(is_instance_valid(w) and mgr.peds.has(w), "telefonierende Figur in 280 m bleibt gebaut (kein Zeiger auf Freigegebenes)")
		w.set_meta("keep_live", true)
		w.stand_still(false)                                 # kein Telefon mehr, aber ausdrücklich festgehalten
		await _wait(2.5)
		ok(is_instance_valid(w) and mgr.peds.has(w), "Figur mit Marke `keep_live` bleibt gebaut")
		ok(lod.is_pinned(w), "und gilt als festgehalten")
		w.remove_meta("keep_live")
		w.global_position = Vector3(0.0, 0.14, -10.0)
		await _wait(1.0)

	# --- Zeuge der Fahndung, Spieler fährt weit weg (Zeugenliste hält die Figur) ---
	var wanted: Node = main.systems.get("wanted")
	if wanted != null and wanted.get("enabled") and w != null:
		print("-- Zeuge der Fahndung, Spieler springt weit weg")
		var wit = _ped(Vector3(0.0, 0.14, -10.0))
		wit.look_yaw = 0.0
		wanted.call("_begin_call", wit, "shots", wit.global_position)
		var listed := false
		for e in wanted.witnesses:
			if e["ped"] == wit:
				listed = true
		ok(listed and wit.phone_mode, "Zeuge steht in der Zeugenliste und telefoniert")
		_put(Vector3(-200.0, 0.4, 200.0))                    # 280 m weiter
		await _wait(2.0)
		ok(is_instance_valid(wit) and wit.is_in_group("pedestrians"), "der Zeuge ist noch da (nicht in den Pool gelegt, ist ja nicht in `peds`)")
		_put(Vector3(0.0, 0.4, 0.0))
		wit.queue_free()                                      # die Figur ist weg, der Eintrag in der Zeugenliste bleibt: kein Skriptfehler, Anruf abgebrochen
		made.erase(wit)
		await _wait(1.0)
		var still := false
		for e in wanted.witnesses:
			if not is_instance_valid(e["ped"]):
				still = true
		ok(not still, "Eintrag einer freigegebenen Figur wird aus der Zeugenliste genommen")
		# und eine Figur des Verwalters, die selbst zum Zeugen wird
		var mp = _calm_manager_ped()
		if mp != null:
			mp.global_position = Vector3(0.0, 0.14, -12.0)
			await _wait(0.5)
			wanted.call("_begin_call", mp, "shots", mp.global_position)
			_put(Vector3(-200.0, 0.4, 200.0))
			await _wait(1.5)
			ok(is_instance_valid(mp) and not mp.is_queued_for_deletion(), "Zeuge aus dem Verwalter-Bestand bleibt gebaut, solange er telefoniert (Zeiger bleibt gültig)")
			for e in wanted.witnesses.duplicate():
				if e["ped"] == mp:
					wanted.witnesses.erase(e)
			_put(Vector3(0.0, 0.4, 0.0))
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

	# --- Schatten: ein Netz fällt weg, die anderen werden trotzdem wieder angeschaltet ---
	print("-- Schatten und freigegebene Netze")
	var sh = _ped(Vector3(0.0, 0.14, -15.0))
	var meshes: Array = sh.model.find_children("*", "MeshInstance3D", true, false)
	var orig: Dictionary = {}
	for m in meshes:
		orig[m.get_instance_id()] = (m as MeshInstance3D).cast_shadow
	sh.set_detail(1)
	var all_off := true
	for m in meshes:
		if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			all_off = false
	ok(meshes.size() > 3 and all_off, "mittlere Stufe: %d Netze werfen keinen Schatten" % meshes.size())
	(meshes[1] as Node).free()                            # wie ein Requisit, das später entfernt wird
	sh.set_detail(0)
	var restored := 0
	var wrong := 0
	for m in meshes:
		if is_instance_valid(m):
			if (m as MeshInstance3D).cast_shadow == int(orig[m.get_instance_id()]):
				restored += 1
			else:
				wrong += 1
	ok(wrong == 0 and restored == meshes.size() - 1, "nah: alle übrigen Netze haben ihre Schatten zurück (%d, falsch %d)" % [restored, wrong])
	sh.queue_free()
	made.erase(sh)

	# --- ferne Figur: Schuss und Bedrohung tauen sofort auf ---
	print("-- Schuss und Drohung an fernen Figuren")
	var f1 = _ped(Vector3(0.0, 0.14, -120.0))
	var f2 = _ped(Vector3(10.0, 0.14, -120.0))
	await _until(func(): return f1.detail == 2 and f2.detail == 2, 15.0)
	ok(f1.detail == 2 and f2.detail == 2, "zwei Figuren in 120 m sind eingefroren (Stufen %d und %d, Abstand %.0f m)" % [f1.detail, f2.detail, f1.global_position.distance_to(lod.viewpoint)])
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

	await _leak_check()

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


## `-- --akteure0=1`: Teil B aus. Alle Figuren und Fahrzeuge sind voll da, nichts geht in den Pool, auch nicht nach einem Sprung.
func _run_no_lod() -> void:
	print("-- Teil B aus (--akteure=0)")
	ok(not lod.enabled and not lod.pooling, "Stufenleiter ist aus")
	ok(mgr.pooled_count() == 0 and mgr.live_count() == mgr.total, "alle %d Figuren gebaut, Pool leer" % mgr.total)
	_put(Vector3(-200.0, 0.4, 200.0))
	await _wait(3.0)
	ok(mgr.pooled_count() == 0 and mgr.live_count() == mgr.total, "auch nach einem Sprung in die Ecke: Pool leer, alle gebaut")
	var all_zero := true
	for p in mgr.peds:
		if p.detail != 0:
			all_zero = false
	ok(all_zero, "alle Figuren voll (Stufe 0)")
	var traffic: Node = main.systems.get("traffic")
	if traffic != null and traffic.get("enabled"):
		var missing := 0
		for v in traffic.sim.vehicles:
			if v.node == null or not is_instance_valid(v.node):
				missing += 1
		ok(missing == 0 and not traffic.body_streaming, "alle %d Fahrzeuge haben einen Körper" % traffic.sim.vehicles.size())


func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c


## Pool-Läufe verlieren weder Knoten noch Waisen.
func _leak_check() -> void:
	print("-- Pool-Läufe: Knoten und Waisen")
	await _wait(1.0)
	var pick: Array = []
	for p in mgr.peds:
		if p.role == "civil" and p.state in [PedClass.State.WANDER, PedClass.State.PAUSE, PedClass.State.STAND] and pick.size() < 5:
			pick.append(p)
	ok(pick.size() >= 3, "genug ruhige Figuren für den Lauf (%d)" % pick.size())
	if pick.size() < 3:
		return
	lod.pooling = false                                      # der Takt soll nicht dazwischenfunken
	var ids: Array = []
	for p in pick:
		ids.append((p.get_meta("pool_rec") as Dictionary)["i"])
	# eine Runde zum Warmlaufen (Zwischenspeicher füllen), dann zählen
	for k in 2:
		var recs: Array = []
		for p in pick:
			if is_instance_valid(p) and mgr.pool_ped(p):
				recs.append(p.get_meta("pool_rec"))
		await _wait(0.5)
		pick.clear()
		for r in recs:
			if mgr.wake_record(r):
				pick.append(mgr.peds[mgr.peds.size() - 1])
		await _wait(0.5)
	var nodes0 := _count(mgr)
	var orph0 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for round in 6:
		var recs2: Array = []
		for p in pick:
			if is_instance_valid(p) and mgr.pool_ped(p):
				recs2.append(p.get_meta("pool_rec"))
		await _wait(0.4)
		pick.clear()
		for r in recs2:
			if mgr.wake_record(r):
				pick.append(mgr.peds[mgr.peds.size() - 1])
		await _wait(0.4)
	var nodes1 := _count(mgr)
	var orph1 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	ok(absi(nodes1 - nodes0) <= 300, "nach 6 Runden Pool und Aufbau (je %d Figuren): Knoten unter dem Verwalter %d -> %d" % [ids.size(), nodes0, nodes1])
	ok(orph1 - orph0 <= 5, "keine Waisen sammeln sich (%d -> %d)" % [orph0, orph1])
	ok(mgr.live_count() + mgr.pooled_count() == mgr.total, "Zählung stimmt: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), mgr.total])
	lod.pooling = true
