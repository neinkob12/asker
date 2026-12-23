extends SceneTree
## Prüft das Laden nach Bedarf für Akteure (Auftrag 55, Strang `stream2`, godot/docs/leistung.md, Abschnitt „Teil B“): Stufen der Passanten nach
## Abstand mit Hysterese, Handelnde bleiben mindestens mittel, Pool-Rundlauf, Ragdoll-Deckel, Fahrzeugkörper nach Abstand, Innenraum wird
## freigegeben, Speichern und Laden mit Pool. Mit `-- --aus=1` läuft das Spiel mit `--stream=0`: dann muss alles wie vorher sein.
##   godot --headless --path godot --script tools/check_stream2.gd
##   godot --headless --path godot --script tools/check_stream2.gd -- --aus=1
## Ohne Bild; alle Aussagen sind Zahlen.

var main: Node
var GS: Node
var mgr                       # PedManager (ohne Klassennamen: sie ziehen Autoloads nach, die ein Prüfskript noch nicht hat)
var lod: ActorLod
var PedClass
var traffic: Node
var failures := 0
var checks := 0
var off_mode := false
var serial := 0
var made: Array = []


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	RoomPlan.old_way = true               # prüft die alte Art mit Taste E; die Räume im Haus prüft check_shop_doors
	PedClass = load("res://scripts/pedestrian.gd")
	for a in OS.get_cmdline_user_args():
		if String(a) == "--aus=1":
			off_mode = true
	GS = root.get_node("GameState")
	GS.save_path = "user://check_stream2_save.json"
	GS.autosave_enabled = false
	GS.invulnerable = true                 # die Prüfplätze liegen auf der Straße: überfahren hieße Krankenhaus (6 Stunden später, anderer Ort)
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": "13"}
	if off_mode:
		main.args["stream"] = "0"
	var t0 := Time.get_ticks_usec()
	var tp := t0
	var gaps: Array = []
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await process_frame
		var tn := Time.get_ticks_usec()
		gaps.append(float(tn - tp) / 1000.0)
		tp = tn
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	gaps.sort()
	print("  Ladespitzen: Bilder beim Start %d, die größten %s ms, Bilder über 100 ms: %d" % [gaps.size(), str(gaps.slice(maxi(gaps.size() - 3, 0))),
			gaps.filter(func(g): return float(g) > 100.0).size()])
	mgr = main.peds
	lod = mgr.lod
	traffic = main.systems.get("traffic")
	main.player.set_physics_process(false)
	main.hud.visible = false
	main.safety.enabled = false
	main.day_night.running = false
	await _run()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Wartet `sec` Sekunden Wanduhr (Stufen, Pool und Überblenden hängen an der Zeit) und mindestens `min_frames` Bilder.
func _wait(sec: float, min_frames := 4) -> void:
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < min_frames or float(Time.get_ticks_msec() - t0) < sec * 1000.0:
		await process_frame
		await physics_frame
		i += 1


## Wartet, bis `cond` wahr ist, höchstens `max_sec` Sekunden (unter Last laufen die Bilder langsam; Zeit im Spiel vergeht dann langsamer als an der Wand).
func _until(cond: Callable, max_sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and float(Time.get_ticks_msec() - t0) < max_sec * 1000.0:
		await physics_frame


func _put(p: Vector3, yaw := 0.0) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO
	main.player.rotation.y = yaw
	main.player.pitch = 0.0
	main.player.head.rotation.x = 0.0


## Ein Passant für die Prüfung (nicht in `mgr.peds`: gehört nie in den Pool), steht still.
## Zahl der Läufe, in denen das Skelett der Figur gerechnet wurde (Auftrag 56: die Aufsätze laufen im Takt der Animation, der Modus sagt nichts mehr).
func _skeleton_updates(p, frames := 16) -> int:
	var n := [0]
	var count := func() -> void: n[0] += 1
	p.skeleton.skeleton_updated.connect(count)
	for i in frames:
		await process_frame
	p.skeleton.skeleton_updated.disconnect(count)
	return n[0]


## Knoten unterhalb von `node`: zählt nur den Laden, nicht die Straße, die nebenher nachlädt.
func _node_count(node: Node) -> int:
	var n := 1
	for ch in node.get_children(true):
		n += _node_count(ch)
	return n


## Steht wirklich nur da: ohne das sucht sich die Figur eine Wand zum Anlehnen oder eine Bank (Auftrag 56).
func _just_stand(p) -> void:
	p.stand_still(false)
	p.act_pending = ""
	p.state = PedClass.State.STAND
	p.act = "warten"
	p.act_time = 9999.0
	p.phone_mode = false                   # `stand_still` würfelt eine Haltung aus; mit Handy bliebe die Figur für immer gebaut


## Wer ist gebaut, wer im Pool, und wie weit weg (Datensatz -> [gebaut, Abstand])? Auch im Raum gehen draußen alle weiter: Wer dabei selbst
## über den Rand des Pools läuft, darf wechseln. Der Raum selbst (x > 1000) darf nichts umschalten.
func _ring_of_people() -> Dictionary:
	var out := {}
	for p in mgr.peds:
		if is_instance_valid(p) and p.has_meta("pool_rec"):
			out[int((p.get_meta("pool_rec") as Dictionary)["i"])] = [true, p.global_position.distance_to(lod.viewpoint)]
	for rec in mgr.pool:
		out[int(rec["i"])] = [false, (rec["pos"] as Vector3).distance_to(lod.viewpoint)]
	return out


func _switched_inside(before: Dictionary) -> int:
	var now := _ring_of_people()
	var n := 0
	for id: int in now:
		if before.has(id) and bool(before[id][0]) != bool(now[id][0]):
			var d: float = before[id][1]
			if (bool(before[id][0]) and d < ActorBalance.POOL_OUT - 12.0) or (not bool(before[id][0]) and d > ActorBalance.POOL_IN + 12.0):
				n += 1
	return n


func _ped(at: Vector3, role := "civil"):
	serial += 1
	var p = PedClass.new()
	main.peds.add_child(p)
	p.setup(9800 + serial, {}, role)
	p.global_position = at
	_just_stand(p)
	made.append(p)
	return p


func _cleanup_made() -> void:
	for p in made:
		if is_instance_valid(p):
			p.queue_free()
	made.clear()


func _view() -> Vector3:
	return lod.viewpoint


## Gebaute, ruhige Figuren weit jenseits des Pool-Rands (sollten im Pool sein).
func _far_live() -> int:
	var n := 0
	for p in mgr.peds:
		var off2: Vector3 = p.global_position - _view()
		off2.y = 0.0
		if off2.length() > ActorBalance.POOL_OUT + 20.0 and mgr.live_count() > ActorBalance.MIN_LIVE and lod.is_acting(p) == false:
			n += 1
	return n


func _run() -> void:
	var total: int = mgr.total
	# --- Aufbau ---
	print("-- Aufbau")
	ok(lod != null, "Stufenleiter (ActorLod) hängt am Passanten-Verwalter")
	ok(total == 30, "Passanten des Verwalters: %d" % total)
	ok(mgr.live_count() + mgr.pooled_count() == total, "gebaut %d + Pool %d = alle %d" % [mgr.live_count(), mgr.pooled_count(), total])
	ok(lod.is_in_group("stream_actors"), "Knoten liegt in der Gruppe der Streaming-Schalter (Testmenü)")
	if off_mode:
		await _run_off()
		return
	ok(lod.enabled and lod.pooling, "Teil B ist an (Standard)")
	ok(mgr.pooled_count() > 0, "beim Start sind ferne Figuren im Pool: %d von %d" % [mgr.pooled_count(), total])
	ok(mgr.live_count() >= ActorBalance.MIN_LIVE, "mindestens %d Figuren bleiben gebaut: %d" % [ActorBalance.MIN_LIVE, mgr.live_count()])
	ok(mgr.peds.size() == mgr.live_count(), "Liste der gebauten Figuren stimmt")
	if traffic != null and traffic.get("enabled"):
		var veh_total: int = traffic.sim.vehicles.size()
		var bodies: int = traffic.bodies.size()
		ok(bodies >= ActorBalance.TRAFFIC_MIN_BODIES, "Fahrzeugkörper beim Start: %d von %d Fahrzeugen" % [bodies, veh_total])

	# --- Stufen als reine Funktion (Hysterese) ---
	print("-- Stufen und Hysterese (reine Funktion)")
	ok(ActorLod.tier_for(20.0, 0) == 0, "20 m: nah")
	ok(ActorLod.tier_for(41.0, 0) == 0, "41 m, vorher nah: bleibt nah (Hysterese)")
	ok(ActorLod.tier_for(53.0, 0) == 1, "53 m, vorher nah: mittel")
	ok(ActorLod.tier_for(45.0, 1) == 1, "45 m, vorher mittel: bleibt mittel (kein Flattern)")
	ok(ActorLod.tier_for(39.0, 1) == 0, "39 m, vorher mittel: wieder nah")
	ok(ActorLod.tier_for(100.0, 1) == 1, "100 m, vorher mittel: bleibt mittel")
	ok(ActorLod.tier_for(103.0, 1) == 2, "103 m, vorher mittel: fern")
	ok(ActorLod.tier_for(85.0, 2) == 1, "85 m, vorher fern: wieder mittel")
	ok(ActorLod.tier_for(95.0, 2) == 2, "95 m, vorher fern: bleibt fern")

	# --- Stufen nach Abstand an echten Figuren ---
	print("-- Stufen nach Abstand")
	_put(Vector3(0.0, 0.4, 0.0))
	await _wait(1.5)
	var cam := main.get_viewport().get_camera_3d()
	ok(cam != null and (-cam.global_transform.basis.z).z < -0.9, "Kamera schaut nach Norden (−Z)")
	var base := Vector3(0.0, 0.14, 0.0)
	var a = _ped(base + Vector3(0, 0, -20.0))
	var b = _ped(base + Vector3(0, 0, -60.0))
	var c = _ped(base + Vector3(0, 0, -120.0))
	var d = _ped(base + Vector3(0, 0, -120.0), "dealer")
	var e = _ped(base + Vector3(0, 0, 100.0))
	var f = _ped(base + Vector3(10, 0, -120.0))
	f.watch_player = true
	f.gawk_left = 9999.0
	var g = _ped(base + Vector3(-10, 0, -100.0))
	ok(a.is_in_group("pedestrians"), "Prüf-Figuren sind in der Gruppe der Passanten")
	await _wait(1.6)
	await _until(func(): return a.detail == 0 and b.detail == 1 and c.detail == 2 and e.detail == 2 and g.detail == 1, 15.0)
	ok(a.detail == 0, "20 m voraus: nah (Stufe %d)" % a.detail)
	ok(b.detail == 1, "60 m voraus: mittel (Stufe %d)" % b.detail)
	ok(c.detail == 2, "120 m voraus: fern (Stufe %d)" % c.detail)
	ok(d.detail <= 1, "120 m voraus, aber Dealer (handelt): mindestens mittel (Stufe %d)" % d.detail)
	ok(f.detail <= 1, "120 m voraus, schaut dem Spieler nach: mindestens mittel (Stufe %d)" % f.detail)
	ok(e.detail == 2, "100 m HINTER der Kamera: fern (Zuschlag %.0f m, Stufe %d)" % [ActorBalance.BEHIND_BONUS, e.detail])
	ok(g.detail == 1, "100 m voraus: noch mittel (Stufe %d)" % g.detail)
	ok(not c.anim_tree.active, "ferne Figur: AnimationTree aus")
	ok(await _skeleton_updates(c) == 0, "ferne Figur: Skelett wird nicht aktualisiert")
	ok(c.agent == null or not c.agent.avoidance_enabled, "ferne Figur: keine Ausweichrechnung")
	ok(a.anim_tree.active and b.anim_tree.active, "nahe und mittlere Figur: AnimationTree an")
	var shadow_off := true
	for m in b.model.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_off = false
	ok(shadow_off, "mittlere Figur: wirft keinen Schatten")
	var shadow_on := 0
	for m in a.model.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_on += 1
	ok(shadow_on > 0, "nahe Figur: wirft Schatten (%d Netze)" % shadow_on)
	ok(c.global_position.y > -0.3 and c.global_position.y < 1.0, "ferne Figur steht auf dem Boden (y %.2f), kein Fall durch fehlende Kollision" % c.global_position.y)
	ok(ActorLod.stats["tier2"] >= 2 and ActorLod.stats["tier0"] >= 1, "Zählwerk: nah %d, mittel %d, fern %d" % [ActorLod.stats["tier0"], ActorLod.stats["tier1"], ActorLod.stats["tier2"]])

	# Hysterese an einer echten Figur: 45 m (nah bleibt nah), 55 m (mittel), zurück auf 45 m (bleibt mittel), 38 m (nah)
	a.global_position = base + Vector3(0, 0, -45.0)
	await _wait(0.8)
	ok(a.detail == 0, "45 m, vorher nah: bleibt nah")
	a.global_position = base + Vector3(0, 0, -55.0)
	await _wait(0.8)
	ok(a.detail == 1, "55 m: mittel")
	a.global_position = base + Vector3(0, 0, -45.0)
	await _wait(0.8)
	ok(a.detail == 1, "zurück auf 45 m: bleibt mittel (Hysterese)")
	a.global_position = base + Vector3(0, 0, -38.0)
	await _until(func(): return a.detail == 0, 12.0)
	ok(a.detail == 0, "38 m: wieder nah")

	# Auftauen: eine eingefrorene Figur, die nahe steht (so, wie wenn sie herankommt), taut beim nächsten Takt auf
	var h = _ped(base + Vector3(4.0, 0, -15.0))
	await _wait(0.6)
	h.set_detail(2)
	ok(h.detail == 2 and not h.anim_tree.active, "Figur in 15 m von Hand eingefroren")
	await _until(func(): return h.detail == 0, 12.0)
	ok(h.detail == 0 and h.anim_tree.active, "Figur in 15 m taut auf (Stufe %d, AnimationTree an)" % h.detail)
	ok(await _skeleton_updates(h) > 0, "und das Skelett wird wieder aktualisiert")
	ok(h.agent == null or h.agent.avoidance_enabled, "und die Ausweichrechnung läuft wieder")

	# Treffer an einer fernen, eingefrorenen Figur: taut sofort auf, fällt als Ragdoll
	var far = _ped(base + Vector3(0, 0, -125.0))
	await _wait(1.3)
	ok(far.detail == 2, "neue ferne Figur ist eingefroren")
	far.start_ragdoll(Vector3(0, 1.5, -1.0))
	ok(far.detail <= 1 and far.state == PedClass.State.RAGDOLL, "Treffer an eingefrorener Figur: aufgetaut (Stufe %d) und im Sturz" % far.detail)
	await _wait(0.5)
	ok(far.global_position.y > -1.0, "Sturz der fernen Figur bleibt auf dem Boden (y %.2f)" % far.global_position.y)

	# --- Ragdoll-Budget ---
	print("-- Ragdoll-Budget")
	_cleanup_made()
	await _wait(0.5)
	var cut0: int = ActorLod.stats["ragdoll_cut"]
	var fallers: Array = []
	for i in 10:
		var p = _ped(base + Vector3(-9.0 + float(i) * 2.0, 0, -12.0 - float(i % 3)))
		fallers.append(p)
	await _wait(0.4)
	for p in fallers:
		p.start_ragdoll(Vector3(0, 1.0, -1.0))
	var peak := 0
	for i in 4:
		await physics_frame
		var cnt := 0
		for p in fallers:
			if p.state == PedClass.State.RAGDOLL:
				cnt += 1
		peak = maxi(peak, cnt)
	ok(peak <= ActorBalance.RAGDOLL_MAX + 10 and peak > 0, "alle zehn fallen zugleich: erster Schritt zeigt %d" % peak)
	var still := 0
	for p in fallers:
		if p.state == PedClass.State.RAGDOLL:
			still += 1
	ok(still <= ActorBalance.RAGDOLL_MAX, "nach 4 Physikschritten simulieren höchstens %d Ragdolls: %d" % [ActorBalance.RAGDOLL_MAX, still])
	ok(int(ActorLod.stats["ragdoll_cut"]) - cut0 >= 10 - ActorBalance.RAGDOLL_MAX, "Zählwerk: %d Ragdolls abgeschnitten" % (int(ActorLod.stats["ragdoll_cut"]) - cut0))
	await _wait(1.0)
	var y_min := 1.0
	for p in fallers:
		y_min = minf(y_min, p.global_position.y)
	# Ein Haufen aus zehn Ragdolls lässt auch mit Teil B aus manchmal eine Figur durch den Boden fallen (gemessen, vor und nach dem Umbau gleich
	# häufig); darum nur eine Zahl zum Nachsehen, keine Prüfung.
	print("  Ragdoll-Haufen: tiefstes y %.2f" % y_min)
	_cleanup_made()
	await _wait(0.4)
	# Ferner Sturz: sofort liegen
	var far_fall = _ped(base + Vector3(0, 0, -110.0))
	await _wait(0.3)
	var cut1: int = ActorLod.stats["ragdoll_cut"]
	far_fall.start_ragdoll(Vector3(0, 1.0, -1.0))
	for i in 3:
		await physics_frame
	ok(far_fall.state != PedClass.State.RAGDOLL and int(ActorLod.stats["ragdoll_cut"]) > cut1, "Sturz in 110 m Entfernung (> %.0f m): liegt sofort, keine Simulation" % ActorBalance.RAGDOLL_FAR_STOP)

	# --- Liegende weit weg verschwinden ---
	print("-- Liegende weit weg")
	var lying = _ped(base + Vector3(0, 0, -105.0))
	await _wait(0.3)
	var rem0: int = ActorLod.stats["lying_removed"]
	lying.state = PedClass.State.KO
	lying.state_time = 0.0
	lying.crawling = false
	lying.bleeding = false
	await _wait(ActorBalance.LIE_FAR_REMOVE + 2.0)
	await _until(func(): return int(ActorLod.stats["lying_removed"]) > rem0, 20.0)
	ok(int(ActorLod.stats["lying_removed"]) > rem0, "K. o. in 105 m: nach %.0f s weggeräumt (Zählwerk %d)" % [ActorBalance.LIE_FAR_REMOVE, int(ActorLod.stats["lying_removed"]) - rem0])
	await _until(func(): return not is_instance_valid(lying) or lying.state != PedClass.State.KO, 20.0)
	ok(not is_instance_valid(lying) or lying.state != PedClass.State.KO, "und die Figur liegt nicht mehr")
	_cleanup_made()

	# --- Pool-Rundlauf ---
	print("-- Pool")
	await _wait(0.5)
	_put(Vector3(-200.0, 0.4, 200.0))
	await _wait(4.0)
	ok(mgr.live_count() + mgr.pooled_count() == total, "Südwest-Ecke: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), total])
	ok(mgr.live_count() >= ActorBalance.MIN_LIVE, "mindestens %d bleiben gebaut" % ActorBalance.MIN_LIVE)
	var near_pool := 0
	for r in mgr.pooled_records():
		var off := (r["pos"] as Vector3) - _view()
		off.y = 0.0
		if off.length() < ActorBalance.POOL_IN - 1.0:
			near_pool += 1
	ok(near_pool == 0, "kein Datensatz im Pool liegt näher als %.0f m (nahe sind aufgebaut): %d" % [ActorBalance.POOL_IN, near_pool])
	await _until(func(): return _far_live() <= 1, 20.0)
	var far_live := _far_live()
	ok(far_live <= 1, "gebaute Figuren weit jenseits des Pool-Rands (ohne Handelnde): %d" % far_live)
	var wakes0: int = ActorLod.stats["wake_events"]
	var pools0: int = ActorLod.stats["pool_events"]
	_put(Vector3(200.0, 0.4, -200.0))
	await _wait(5.0)
	ok(mgr.live_count() + mgr.pooled_count() == total, "Nordost-Ecke: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), total])
	ok(int(ActorLod.stats["wake_events"]) + int(ActorLod.stats["pool_events"]) > wakes0 + pools0, "Sprung über die Karte: Figuren gingen in den Pool oder wurden aufgebaut (%d Aufbauten, %d Pool-Läufe)" % [
			int(ActorLod.stats["wake_events"]) - wakes0, int(ActorLod.stats["pool_events"]) - pools0])
	print("  Zählwerk: letzter Aufbau %.1f ms, größter %.1f ms" % [float(ActorLod.stats["last_wake_ms"]), float(ActorLod.stats["max_wake_ms"])])
	# Rundlauf eines Datensatzes: Look-Seed, Ort und Blickrichtung bleiben
	lod.set_process(false)
	lod.set_physics_process(false)
	var rec: Dictionary = {}
	if mgr.pooled_count() > 0:
		rec = mgr.pool[0]
	ok(not rec.is_empty(), "ein Datensatz im Pool zum Rundlauf")
	if not rec.is_empty():
		var seed_v := int(rec["seed"])
		var pos_v: Vector3 = rec["pos"]
		var before: int = mgr.live_count()
		ok(mgr.wake_record(rec), "Datensatz wird aufgebaut")
		var woken = mgr.peds[mgr.peds.size() - 1]
		ok(mgr.live_count() == before + 1 and mgr.peds.has(woken), "gebaute Figuren: %d -> %d" % [before, mgr.live_count()])
		ok(woken.look == load("res://scripts/person_look.gd").roll(seed_v, "civil"), "gleiches Aussehen (Look-Seed %d)" % seed_v)
		var dxz := Vector2(woken.global_position.x - pos_v.x, woken.global_position.z - pos_v.z).length()
		ok(dxz < 0.05, "gleicher Ort (Abweichung %.3f m)" % dxz)
		await _wait(0.2)
		ok(is_instance_valid(woken) and woken.is_in_group("pedestrians"), "Figur ist in der Gruppe der Passanten")
		ok(mgr.pool_ped(woken), "und geht wieder in den Pool")
		ok(not woken.is_in_group("pedestrians"), "sofort aus der Gruppe der Passanten (andere Systeme sehen sie nicht mehr)")
		ok(mgr.pool.has(rec), "Datensatz liegt wieder im Pool")
		var dxz2 := Vector2((rec["pos"] as Vector3).x - pos_v.x, (rec["pos"] as Vector3).z - pos_v.z).length()
		ok(dxz2 < 0.3, "Ort im Datensatz bleibt (%.3f m)" % dxz2)
	# Wer handelt, geht nie in den Pool; danach schon
	if mgr.live_count() > ActorBalance.MIN_LIVE + 1:
		var x = null
		for p in mgr.peds:
			if p.state in [PedClass.State.WANDER, PedClass.State.PAUSE, PedClass.State.STAND] and not lod.is_pinned(p):     # Handy-Figuren bleiben immer
				x = p
				break
		ok(x != null, "eine ruhige gebaute Figur für den Handelnden-Test")
		if x != null:
			_just_stand(x)
			x.global_position = Vector3(-200.0, 0.14, 200.0)
			x.role = "dealer"
			lod.set_process(true)
			lod.set_physics_process(true)
			await _wait(1.5)
			ok(is_instance_valid(x) and mgr.peds.has(x), "Dealer (handelt) in 565 m Abstand bleibt gebaut (Stufe %d)" % x.detail)
			ok(x.detail <= 1, "und mindestens mittel")
			x.role = "civil"
			var x_id: int = x.get_instance_id()              # die Nummer statt der Figur: sie wird während des Wartens freigegeben
			await _until(func(): return not is_instance_id_valid(x_id), 10.0)
			ok(not is_instance_valid(x) or x.is_queued_for_deletion() or not mgr.peds.has(x), "als Zivilist ohne Tätigkeit geht sie in den Pool")
	lod.set_process(true)
	lod.set_physics_process(true)

	# --- Fahrzeugkörper nach Abstand ---
	print("-- Fahrzeugkörper")
	if traffic != null and traffic.get("enabled"):
		_put(Vector3(-200.0, 0.4, 200.0))
		await _wait(3.0)
		var me := Vector2(-200.0, 200.0)
		var missing_near := 0
		var far_with_body := 0
		var far_total := 0
		var n_bodies := 0
		for v in traffic.sim.vehicles:
			var has: bool = v.node != null and is_instance_valid(v.node)
			if has:
				n_bodies += 1
			var dist: float = v.pos.distance_to(me)
			if dist <= ActorBalance.TRAFFIC_BODY_RADIUS - 5.0 and not has:
				missing_near += 1
			if dist > ActorBalance.TRAFFIC_BODY_RADIUS + ActorBalance.TRAFFIC_BODY_HYST + 1.0 and not v.is_emergency():
				far_total += 1
				if has:
					far_with_body += 1
		var veh_total2: int = traffic.sim.vehicles.size()
		ok(missing_near == 0, "alle Fahrzeuge im Radius %.0f m haben einen Körper (es fehlen %d)" % [ActorBalance.TRAFFIC_BODY_RADIUS, missing_near])
		ok(far_with_body <= maxi(ActorBalance.TRAFFIC_MIN_BODIES - (veh_total2 - far_total), 0) + 1, "Fahrzeuge weiter als %.0f m ohne Körper: %d von %d haben einen (Mindestzahl %d)" % [
				ActorBalance.TRAFFIC_BODY_RADIUS + ActorBalance.TRAFFIC_BODY_HYST, far_with_body, far_total, ActorBalance.TRAFFIC_MIN_BODIES])
		ok(n_bodies < veh_total2 or far_total == 0, "Körper %d von %d Fahrzeugen (der Rest ist nur Rechnung)" % [n_bodies, veh_total2])
		ok(traffic.bodies.size() == n_bodies, "Wörterbuch der Körper stimmt (%d)" % traffic.bodies.size())
		ok(int(traffic.bodies_dropped) > 0, "Körper wurden freigegeben: %d" % int(traffic.bodies_dropped))
	else:
		print("  (Verkehr aus: übersprungen)")

	# --- Innenraum ---
	print("-- Innenraum")
	_put(Vector3(0.0, 0.4, 0.0))
	await _wait(2.5)
	await _run_shop()

	# --- Speichern und Laden mit Pool ---
	print("-- Speichern und Laden mit Pool")
	_put(Vector3(-200.0, 0.4, 200.0))
	await _wait(3.0)
	var pooled_now: int = mgr.pooled_count()
	GS.position = main.player.global_position
	GS.yaw = main.player.rotation.y
	GS.has_position = true
	ok(GS.save(), "Speichern mit %d Figuren im Pool" % pooled_now)
	ok(GS.load_game(), "Laden")
	await _wait(1.0)
	ok(mgr.live_count() + mgr.pooled_count() == total, "nach dem Laden: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), total])
	_put(Vector3(150.0, 0.4, -150.0))
	await _wait(4.0)
	ok(mgr.live_count() + mgr.pooled_count() == total, "Sprung nach dem Laden: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), total])
	GS.delete_save()

	# --- Aus und an zur Laufzeit ---
	print("-- Teil B aus und an")
	lod.set_enabled(false)
	await _wait(0.5)
	ok(mgr.pooled_count() == 0 and mgr.live_count() == total, "aus: alle %d Figuren gebaut, Pool leer" % total)
	var all_zero := true
	for p in get_nodes_in_group("pedestrians"):
		if p.get("detail") != null and int(p.get("detail")) != 0 and p.get_parent() == mgr:
			all_zero = false
	ok(all_zero, "aus: alle Stufen null")
	await _wait(1.0)
	ok(mgr.pooled_count() == 0, "aus: es geht niemand in den Pool")
	lod.set_enabled(true)
	await _wait(1.0)
	ok(mgr.live_count() + mgr.pooled_count() == total, "wieder an: gebaut %d + Pool %d = %d" % [mgr.live_count(), mgr.pooled_count(), total])

	# --- Nichts hängt an Knochenformen (Auftrag 55, Teil A, Punkt „zu beachten“) ---
	print("-- Treffer brauchen keine Knochenformen")
	var offenders := _scan_for_bone_use(["res://scripts/impact", "res://scripts/riders", "res://scripts/carjack", "res://scripts/crime", "res://scripts/weapons", "res://scripts/shops", "res://scripts/wanted"])
	ok(offenders.is_empty(), "impact, riders, carjack, crime, weapons, shops, wanted lesen keine PhysicalBone3D %s" % str(offenders))


## Teil B aus (`--stream=0`): alles wie vorher.
func _run_off() -> void:
	print("-- Teil B aus (--stream=0)")
	ok(not lod.enabled and not lod.pooling, "Stufenleiter ist aus")
	ok(mgr.pooled_count() == 0 and mgr.live_count() == mgr.total, "alle %d Figuren gebaut, Pool leer" % mgr.total)
	if traffic != null and traffic.get("enabled"):
		var missing := 0
		for v in traffic.sim.vehicles:
			if v.node == null or not is_instance_valid(v.node):
				missing += 1
		ok(missing == 0 and not traffic.body_streaming, "alle %d Fahrzeuge haben einen Körper" % traffic.sim.vehicles.size())
	_put(Vector3(-200.0, 0.4, 200.0))
	await _wait(3.0)
	ok(mgr.pooled_count() == 0, "auch nach einem Sprung in die Ecke: kein Pool")
	var all_zero := true
	for p in mgr.peds:
		if p.detail != 0:
			all_zero = false
	ok(all_zero, "alle Figuren voll (Stufe 0)")


func _run_shop() -> void:
	var shops: Node = main.systems.get("shops")
	if shops == null:
		print("  (Läden aus: übersprungen)")
		return
	main.day_night.hour = 12.0
	main.day_night.target_hour = 12.0
	GS.weekday = 2
	var place: Node = null
	for p in shops.all_shops():
		if shops.open_now(p):
			place = p
			break
	ok(place != null, "ein offener Laden zum Betreten")
	if place == null:
		return
	# Erst warten, bis Pool und Aufbau zur Ruhe gekommen sind (nach dem Wiedereinschalten von Teil B rechnet der Takt noch; unter Last dauert es länger)
	var calm_since := Time.get_ticks_msec()
	var last_state := [-1, -1]
	var t_limit := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < t_limit and Time.get_ticks_msec() - calm_since < 3000:
		await physics_frame
		var now_state := [mgr.live_count(), mgr.pooled_count()]
		if now_state != last_state:
			last_state = now_state
			calm_since = Time.get_ticks_msec()
	var nodes_before := _node_count(shops)
	var mem_before := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var ring_before := _ring_of_people()
	var bodies_before: int = traffic.bodies.size() if traffic != null and traffic.get("enabled") else 0
	var t0 := Time.get_ticks_usec()
	await shops.enter(place, false)
	var enter_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	await _wait(2.0)
	var nodes_in := _node_count(shops)
	var mem_in := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	ok(shops.current_shop() == place and main.player.global_position.x > 1000.0, "Spieler steht im Innenraum (x %.0f)" % main.player.global_position.x)
	ok(absf(lod.viewpoint.x) < ActorBalance.VIEW_LIMIT and absf(lod.viewpoint.z) < ActorBalance.VIEW_LIMIT, "Betrachter der Stufen bleibt in der Welt (%.0f, %.0f), nichts wird umgeschaltet" % [lod.viewpoint.x, lod.viewpoint.z])
	var switched := _switched_inside(ring_before)
	ok(switched == 0 and _ring_of_people().size() == ring_before.size() and ring_before.size() > 10, "im Raum: gebaute Figuren %d und Pool %d, niemand umgeschaltet, der nicht selbst über den Rand lief (%d)" % [mgr.live_count(), mgr.pooled_count(), switched])
	if traffic != null and traffic.get("enabled"):
		ok(traffic.bodies.size() == bodies_before, "im Raum: Fahrzeugkörper unverändert (%d)" % traffic.bodies.size())
	print("  Bauzeit des Raums samt zwei Physikschritten: %.1f ms  |  Knoten %d -> %d (+%d)  |  Speicher %.0f -> %.0f MB" % [enter_ms, nodes_before, nodes_in, nodes_in - nodes_before, mem_before, mem_in])
	ok(nodes_in - nodes_before > 50, "der Raum hat Knoten (+%d)" % (nodes_in - nodes_before))
	await shops.leave(false)
	await _wait(1.5)
	var nodes_after := _node_count(shops)
	var mem_after := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	ok(shops.get("_room") == null, "nach dem Verlassen ist der Raum freigegeben")
	ok(nodes_after < nodes_in - 50, "Knotenzahl sinkt nach dem Verlassen: %d -> %d" % [nodes_in, nodes_after])
	ok(nodes_after <= nodes_before + 60, "und liegt wieder nahe am Stand davor (%d, vorher %d)" % [nodes_after, nodes_before])
	print("  Speicher nach dem Verlassen %.0f MB" % mem_after)
	ok(main.player.global_position.x < 300.0, "Spieler steht wieder auf der Karte")
	var t1 := Time.get_ticks_usec()
	await shops.enter(place, false)
	var again_ms := float(Time.get_ticks_usec() - t1) / 1000.0
	print("  Wiedereintritt: %.1f ms" % again_ms)
	await shops.leave(false)
	await _wait(0.8)


## Sucht in den Skripten der Ordner nach `PhysicalBone3D` (Treffer sollen die Kapsel nutzen, nicht die Knochenformen).
func _scan_for_bone_use(dirs: Array) -> Array:
	var out: Array = []
	for d in dirs:
		_scan_dir(String(d), out)
	return out


func _scan_dir(path: String, out: Array) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	for f in da.get_files():
		if f.ends_with(".gd"):
			var fa := FileAccess.open(path + "/" + f, FileAccess.READ)
			if fa != null:
				var txt := fa.get_as_text()
				# Kommentare zählen nicht
				for line in txt.split("\n"):
					var code := line.split("##")[0].split("#")[0]
					if code.contains("PhysicalBone3D") or code.contains("physical_bones"):
						out.append(path + "/" + f)
						break
	for sub in da.get_directories():
		_scan_dir(path + "/" + sub, out)
