extends SceneTree
## Prüft Blut, Wunden und Trefferreaktionen (Auftrag 55, Strang „gore“), ohne Bild, mit Zahlen:
##   godot --headless --path godot --script tools/check_gore.gd
## Stufen aus/wenig/viel, Obergrenzen der Pools, Lachen (Wachsen, Trocknen, Verblassen), Tropfspur, Fußabdrücke, Spritzer an Wand und
## Fahrzeug, Wundmasken, Zonen → Reaktion (Kopf, Arm, Bein, Rumpf), Humpeln, Kriechen, Verbluten, Hilfe, Spielstand, Speicherstabilität
## und Kosten des Takts. Läuft nur mit dem System `crime`. Endet immer mit quit().

var main: Node
var GS: Node
var EV: Node
var sys: Node
var gore
var PedClass
var ShotClass
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func ahead(dist: float, side := 0.0) -> Vector3:
	var pl = main.player
	return pl.global_position + pl.global_transform.basis * Vector3(side, 0, -dist)


func clear_area() -> void:
	for pp in main.get_tree().get_nodes_in_group("pedestrians"):
		if pp != null and pp.global_position.distance_to(main.player.global_position) < 30.0:
			pp.global_position = ahead(95.0, 95.0)


## Ein Passant mit festem Samen 6 m vor dem Spieler, ruhig stehend.
func spawn_ped(dist := 6.0, seed_value := 7100, side := 0.0):
	var p = PedClass.new()
	main.add_child(p)
	p.setup(seed_value, {}, "civil")
	p.global_position = ahead(dist, side)
	p.stand_still(false)
	return p


## Schuss genau auf einen Knochen der Figur (egal, in welcher Haltung sie gerade ist).
func shoot_bone(ped, bone: String, dmg := 28.0) -> Dictionary:
	var pl = main.player
	var sk: Skeleton3D = ped.skeleton
	var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
	var dir: Vector3 = (at - pl.global_position)
	dir.y = 0.0
	dir = dir.normalized()
	var def: Dictionary = WeaponDefs.get_def("pistol").duplicate()
	def["damage"] = dmg
	var hit := {"collider": ped, "position": at - dir * 0.04, "normal": -dir}
	return ShotClass.apply(hit, dir, def, pl.global_position, gore)


## Schuss auf die Stelle `y` (m über dem Boden, `lateral` zur Seite) der Figur, genau wie `Shot.apply` es tut.
func shoot(ped, y: float, lateral := 0.0, dmg := 28.0) -> Dictionary:
	var pl = main.player
	var dir: Vector3 = (ped.global_position - pl.global_position)
	dir.y = 0.0
	dir = dir.normalized()
	# Seit Auftrag 65 zählt das gezeichnete Körperteil, nicht die Höhe an der Kapsel: Kopf, Brust, Oberarm oder Oberschenkel
	var group := 4 if y > 1.5 else (11 if y < 0.8 else (8 if lateral != 0.0 else 2))
	var hit_pos: Vector3 = ped.skeleton.global_transform * BodyHit.pose(ped.skeleton, ped.ragdoll if ped.state == PedClass.State.RAGDOLL else null)[group] \
			* (BodyHit.hulls(ped.look)[group * BodyHit.SLICES + 1]["mid"] as Vector3)
	var def: Dictionary = WeaponDefs.get_def("pistol").duplicate()
	def["damage"] = dmg
	var hit := {"collider": ped, "position": hit_pos, "normal": -dir}
	return ShotClass.apply(hit, dir, def, pl.global_position, gore)


func wait_state(ped, st: int, max_frames := 900) -> bool:
	var n := 0
	while ped.state != st and n < max_frames:
		await physics_frame
		n += 1
	return ped.state == st


func nodes_total() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _initialize() -> void:
	GS = root.get_node("GameState")
	PedClass = load("res://scripts/pedestrian.gd")
	ShotClass = load("res://scripts/weapons/shot.gd")
	EV = root.get_node("Events")
	GS.save_path = "user://check_gore_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	sys = main.systems.get("crime")
	ok(sys != null, "System crime ist geladen")
	if sys == null:
		quit(1)
		return
	gore = sys.gore
	var pl = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	main.patrol.enabled = false
	await frames(6)
	clear_area()
	await frames(2)

	print("Stufen")
	ok(gore.level == GoreBalance.LEVEL_MANY and gore.blood_on, "Standard ist „viel“ (%s)" % gore.level_name())
	sys.set_blood_level(0)
	ok(gore.level == 0 and not gore.blood_on and not sys.blood_on, "Stufe aus: blood_on falsch")
	sys.set_blood_level(1)
	ok(gore.level == 1 and gore.blood_on and gore.level_name() == "wenig", "Stufe wenig")
	sys.set_blood(true)
	ok(gore.level == 2 and gore.level_name() == "viel", "set_blood(true) heißt viel")
	var toggle: Dictionary = {}
	for tg in main.menus.pause_toggles:
		if String(tg["label"]) == "Blut":
			toggle = tg
	ok(not toggle.is_empty() and (toggle["stages"] as Array).size() == 3, "Pausenmenü: Blut hat drei Stufen")
	if not toggle.is_empty():
		(toggle["set"] as Callable).call(0)
		ok(main.menus._toggle_text(toggle) == "Blut: aus", "Pausenmenü zeigt „%s“" % main.menus._toggle_text(toggle))
		(toggle["set"] as Callable).call(2)
		ok(main.menus._toggle_text(toggle) == "Blut: viel", "Pausenmenü zeigt „%s“" % main.menus._toggle_text(toggle))

	print("Schalter aus: nichts Rotes")
	sys.set_blood_level(0)
	gore.clear_all()
	var off_ped = spawn_ped(6.0, 7101)
	await frames(4)
	EV.clear_history()
	shoot(off_ped, 1.2)
	gore.advance(3.0)
	ok(gore.mark_count() == 0, "aus: 0 Blutflächen (%d)" % gore.mark_count())
	ok(gore.wound_marks_of(off_ped) == 0, "aus: 0 Wundmasken")
	var att_n := 0
	for c in off_ped.skeleton.get_children():
		if String(c.name).begins_with("Wunde_"):
			att_n += 1
	ok(att_n == 0, "aus: kein Wund-Knoten an der Figur")
	ok(off_ped.health < Balance.PED_HEALTH and off_ped.wound_count == 1, "aus: der Treffer wirkt trotzdem (Gesundheit %.1f)" % off_ped.health)
	ok(EV.count("player_bloody") == 0, "aus: kein Blut an den Händen")
	off_ped.global_position = ahead(95.0, 95.0)

	print("Treffer auf den Rumpf (viel)")
	sys.set_blood_level(2)
	gore.clear_all()
	var t1 = spawn_ped(6.0, 7102)
	await frames(4)
	EV.clear_history()
	var h0: float = t1.health
	var r1 := shoot(t1, 1.2)
	await frames(3)
	gore.advance(2.5)
	ok(String(r1.get("zone", "")) == "torso" and t1.last_part in ["chest", "belly"], "Zone Rumpf, Teil „%s“" % t1.last_part)
	ok(t1.wound_parts.size() == 1 and t1.wound_count == 1, "Wunde gemerkt (%s)" % str(t1.wound_parts))
	ok(EV.count("ped_wounded") == 1, "Ereignis ped_wounded kam")
	ok(gore.count_of("stain") >= 1, "Fleck am Boden (%d)" % gore.count_of("stain"))
	ok(gore.count_of("drop") >= 3, "Tropfen sind gelandet (%d)" % gore.count_of("drop"))
	ok(gore.wound_marks_of(t1) == 1 and gore.body.of(t1)[0].soak != null and not gore.body.of(t1)[0].blade, "ein Einschuss mit Fleck an der Figur (%d)" % gore.wound_marks_of(t1))
	ok(EV.count("player_bloody") == 0, "Schuss aus 6 m: noch kein Blut an den Händen (Grenze %.0f m)" % GoreBalance.PLAYER_BLOODY_SHOT_NEAR)
	ok(t1.bleeding and t1.health < Balance.PED_HEALTH * GoreBalance.BLEED_BELOW and EV.count("ped_bleeding") >= 1, "blutet: Gesundheit %.1f → %.1f, Ereignis ped_bleeding" % [h0, t1.health])
	ok(t1.hold_part in ["chest", "belly"] and t1.state == PedClass.State.FLEE, "Hand an der Wunde und Flucht (%s, %d)" % [t1.hold_part, t1.state])
	# Die Wunde sitzt auf der Haut: der Abstand zur Knochenachse ist der Körperradius (ohne Kapsel von 28 cm)
	var wm: Dictionary = WoundSite.find(t1, t1.global_position + Vector3(0, 1.2, 0.3), Vector3(0, 0, -1))
	var lp: Vector3 = wm.get("lpos", Vector3(9, 9, 9))
	ok(not wm.is_empty() and lp.length() < 0.35, "WoundSite liefert eine Stelle am Knochen „%s“ (|lpos| = %.2f m)" % [String(wm.get("bone", "")), lp.length()])

	var close = spawn_ped(3.0, 7114)
	await frames(4)
	EV.clear_history()
	shoot(close, 1.2)
	ok(EV.count("player_bloody") >= 1, "Schuss aus 3 m: player_bloody (%d)" % EV.count("player_bloody"))
	close.global_position = ahead(95.0, 95.0)

	print("Wachsen, Trocknen und Verblassen der Lache")
	gore.clear_all()
	var dead_ped = spawn_ped(6.0, 7103)
	await frames(4)
	shoot(dead_ped, 1.65)
	ok(dead_ped.dead, "Kopfschuss tötet")
	var reached := await wait_state(dead_ped, PedClass.State.DEAD)
	ok(reached, "der Tote liegt (DEAD)")
	gore.advance(3.0)
	var pud = null
	for m in gore._list("puddle"):
		if m.active:
			pud = m
	ok(pud != null, "unter dem Toten liegt eine Lache")
	if pud != null:
		var d_first: float = pud.diameter()
		gore.advance(15.0)
		var d_mid: float = pud.diameter()
		gore.advance(40.0)
		var d_end: float = pud.diameter()
		ok(d_first < d_mid and d_mid < d_end, "wächst: %.2f → %.2f → %.2f m Durchmesser" % [d_first, d_mid, d_end])
		ok(d_end <= GoreBalance.PUDDLE_R_DEAD * 2.0 + 0.001 and d_end > GoreBalance.PUDDLE_R_WOUNDED * 2.0, "bleibt unter der Grenze (%.2f ≤ %.2f)" % [d_end, GoreBalance.PUDDLE_R_DEAD * 2.0])
		ok(pud.age >= pud.dry_time, "ist nach %.0f s getrocknet (Alter %.0f s)" % [pud.dry_time, pud.age])
		gore.advance(pud.life + pud.fade)
		ok(not pud.active and gore.count_of("puddle") == 0, "am Ende verblasst und weg")

	print("Obergrenzen der Pools")
	gore.clear_all()
	for i in 200:
		gore.stain_at(ahead(3.0 + float(i % 20) * 0.4, float(i / 20) * 0.5 - 2.5), 0.5)
	ok(gore.count_of("stain") <= GoreBalance.POOL_MAX["stain"] and gore.count_of("stain") == int(GoreBalance.POOL_MAX["stain"]), "Flecken: genau die Obergrenze %d" % gore.count_of("stain"))
	for i in 60:
		gore.spurt(ahead(6.0, float(i % 6) - 3.0) + Vector3(0, 1.1, 0), Vector3(0, 0.2, -1), 1.0)
		gore.advance(0.2)
	gore.advance(1.5)
	ok(gore.count_of("drop") <= int(GoreBalance.POOL_MAX["drop"]), "Tropfen höchstens %d (%d)" % [int(GoreBalance.POOL_MAX["drop"]), gore.count_of("drop")])
	ok(gore._pending.size() <= GoreBalance.PENDING_MAX, "Tropfen in der Luft gedeckelt (%d)" % gore._pending.size())

	print("Stufe wenig gegen viel")
	var counts := {}
	for lv in [1, 2]:
		sys.set_blood_level(lv)
		gore.clear_all()
		for i in 12:
			gore.spurt(ahead(6.0, float(i % 6) - 3.0) + Vector3(0, 1.1, 0), Vector3(0, 0.2, -1), 1.0)
			gore.stain_at(ahead(6.5, float(i % 6) - 3.0), 0.6)
		gore.advance(2.5)
		counts[lv] = gore.mark_count()
	ok(int(counts[1]) > 0 and int(counts[1]) < int(counts[2]), "wenig %d Flächen, viel %d" % [counts[1], counts[2]])
	sys.set_blood_level(1)
	var few_ped = spawn_ped(6.0, 7104)
	await frames(4)
	shoot(few_ped, 1.2)
	gore.advance(1.0)
	ok(gore.wound_marks_of(few_ped) == 1 and gore.count_of("wall") == 0, "wenig: Einschuss, keine Wandspritzer")
	gore.body.of(few_ped)[0].age = 60.0
	gore.body._grow(gore.body.of(few_ped)[0])
	ok(gore.body.of(few_ped)[0].stage < gore.body.STAGES_FEW, "wenig: Der Fleck bleibt klein (Stufe %d von %d)" % [gore.body.of(few_ped)[0].stage + 1, gore.body.STAGES])
	few_ped.global_position = ahead(95.0, 95.0)
	sys.set_blood_level(2)

	print("Spritzer an Wand und Auto")
	gore.clear_all()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(6, 4, 0.3)
	wcs.shape = wbox
	wall.add_child(wcs)
	main.add_child(wall)
	wall.global_position = ahead(7.5) + Vector3(0, 2, 0)
	await frames(2)
	var tries := 0
	while gore.count_of("wall") == 0 and tries < 12:
		gore._wall_splash(ahead(6.0) + Vector3(0, 1.2, 0), Vector3(0, 0, -1), 1.0)
		tries += 1
	ok(gore.count_of("wall") >= 1, "Spritzer an der Wand (%d nach %d Versuchen)" % [gore.count_of("wall"), tries])
	wall.queue_free()
	var car := Node3D.new()
	car.add_to_group("vehicles")
	var cmi := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(1.8, 1.4, 4.2)
	cmi.mesh = cbox
	cmi.position = Vector3(0, 0.7, 0)
	car.add_child(cmi)
	main.add_child(car)
	car.global_position = ahead(14.0, 4.0)
	var kids0 := car.get_child_count()
	EV.send("vehicle_hit_ped", {"ped": null, "by": "player", "speed": 11.0, "damage": 60.0, "killed": true, "pos": car.global_position + Vector3(0, 0, -2.3)})
	ok(gore.count_of("vehicle") >= 3 and car.get_child_count() - kids0 >= 3, "Blut auf dem Auto: Stoßfläche, Haube, Scheibe (%d Flecken, Kinder +%d)" % [gore.count_of("vehicle"), car.get_child_count() - kids0])
	for i in 12:
		EV.send("vehicle_hit_ped", {"ped": null, "by": "player", "speed": 11.0, "damage": 60.0, "killed": true, "pos": car.global_position + Vector3(0, 0, -2.3)})
	ok(car.get_child_count() - kids0 <= GoreBalance.VEHICLE_BLOOD_PER_CAR, "ein Auto trägt höchstens %d Flecken (%d)" % [GoreBalance.VEHICLE_BLOOD_PER_CAR, car.get_child_count() - kids0])
	var slow_before: int = gore.count_of("vehicle")
	EV.send("vehicle_hit_ped", {"ped": null, "by": "traffic", "speed": 1.0, "damage": 5.0, "killed": false, "pos": car.global_position})
	ok(gore.count_of("vehicle") == slow_before, "ein Schubser (1 m/s) macht kein Blut")
	car.queue_free()
	await frames(2)

	print("Fußabdrücke und Tropfspur")
	gore.clear_all()
	var spot := ahead(4.0)
	gore.stain_at(spot, 1.2)
	gore.advance(0.3)
	var p0: Vector3 = pl.global_position
	var before: int = gore.count_of("print")
	var step := 0.35
	var from := spot + Vector3(0, 0.05, 1.5)
	var player_blood0: int = EV.count("player_bloody")
	for i in 62:
		pl.global_position = from + Vector3(0, 0, -step * float(i))
		gore.advance(0.1)
	var prints: int = gore.count_of("print") - before
	ok(prints >= 14 and prints <= 30, "Spieler tritt in Blut: %d Fußabdrücke (gut 20 bis zum Versiegen)" % prints)
	var seen := {}
	for m in gore._list("print"):
		if m.active:
			seen[m.tex.substr(0, 4) + ("" if m.tex.begins_with("step") else m.tex.right(1))] = true
	ok(seen.has("step") and seen.has("sole0") and seen.has("sole1") and seen.has("sole2"), "Spritzer beim Reintreten, Sohlen satt, klar und fast leer (%s)" % str(seen.keys()))
	var slips := 0
	for m in gore._list("drop"):
		slips += 1 if m.active and m.tex.begins_with("smear") else 0
	ok(slips >= 1 and slips <= 8, "Ausrutscher und verwischte Abdrücke nur am Anfang der Spur (%d)" % slips)
	for i in 30:
		pl.global_position += Vector3(0, 0, -0.35)
		gore.advance(0.1)
	var end_prints: int = gore.count_of("print")
	for i in 20:
		pl.global_position += Vector3(0, 0, -0.35)
		gore.advance(0.1)
	ok(gore.count_of("print") == end_prints, "danach ist die Sohle leer (%d Abdrücke)" % end_prints)
	# Schwall einer Schrotladung
	gore.clear_all()
	gore.blast(ahead(5.0) + Vector3(0, 1.2, 0), Vector3(0, 0, -1), 0.1)
	ok(gore.mark_count() == 0 and gore._pending.is_empty(), "eine einzelne Schrotkugel macht keinen Schwall")
	gore.blast(ahead(5.0) + Vector3(0, 1.2, 0), Vector3(0, 0, -1), 1.0)
	var air: int = gore._pending.size()
	ok(gore.count_of("stain") == 1 and air >= 20, "Schrot: Fächer am Boden und %d Tropfen in der Luft" % air)
	for i in 12:
		gore.blast(ahead(5.0) + Vector3(0, 1.2, 0), Vector3(0, 0, -1), 1.0)
	ok(gore._pending.size() <= GoreBalance.PENDING_MAX, "auch zwölf Ladungen bleiben unter der Grenze (%d)" % gore._pending.size())
	gore.level = 0
	gore.blast(ahead(5.0) + Vector3(0, 1.2, 0), Vector3(0, 0, -1), 1.0)
	ok(gore.mark_count() == 0 and gore._pending.is_empty(), "Stufe aus: auch Schrot zeigt nichts Rotes")
	gore.level = 2
	gore.stain_at(spot, 1.2)
	ok(EV.count("player_bloody") > player_blood0, "Tritt in Blut: player_bloody (Hände)")
	pl.global_position = p0
	await frames(2)
	for i in 300:
		pl.global_position = from + Vector3(0, 0, -step * float(i % 40)) + Vector3(float(i / 40) * 0.3, 0, 0)
		gore.advance(0.1)
	ok(gore.count_of("print") <= int(GoreBalance.POOL_MAX["print"]), "Abdrücke höchstens %d (%d)" % [int(GoreBalance.POOL_MAX["print"]), gore.count_of("print")])
	pl.global_position = p0
	await frames(2)
	# Tropfspur hinter einem Blutenden
	gore.clear_all()
	var tr_ped = spawn_ped(6.0, 7105)
	await frames(4)
	shoot(tr_ped, 1.2)
	var drops0: int = gore.count_of("drop")
	for i in 40:
		await frames(6)
		gore.advance(0.1)
	ok(tr_ped.bleeding or tr_ped.state != PedClass.State.FLEE, "(Spur) der Verletzte läuft oder blutet")
	ok(gore.count_of("drop") > drops0 + 3, "Tropfspur hinter dem Läufer (%d Tropfen mehr)" % (gore.count_of("drop") - drops0))
	tr_ped.global_position = ahead(95.0, 95.0)

	print("Zonen und Reaktionen")
	# Bein: humpeln, schneller Treffer, langsamer
	clear_area()
	var leg = spawn_ped(6.0, 7106)
	await frames(4)
	var rl := shoot(leg, 0.5)
	ok(String(rl["zone"]) == "legs" and leg.last_part == "leg", "Beintreffer: Zone %s, Teil %s" % [rl["zone"], leg.last_part])
	ok(leg.limp > 0.99 and leg.hold_part == "leg" and leg.state == PedClass.State.FLEE and leg.wounded, "Bein: humpelt, Hand am Bein, flieht")
	await frames(40)
	var sp := 0.0
	for k in 20:
		await physics_frame
		sp = maxf(sp, leg.speed_now)
	ok(sp > 0.1 and sp <= PedClass.FLEE_SPEED * GoreBalance.LIMP_SPEED * 1.4, "Tempo auf der Flucht höchstens %.2f m/s (Grenze %.2f)" % [sp, PedClass.FLEE_SPEED * GoreBalance.LIMP_SPEED * 1.4])
	ok(absf(leg.model.rotation.z) > 0.0 or leg.limp_now > 0.0, "Körper schaukelt (rot.z %.3f)" % leg.model.rotation.z)
	var hu = leg.hands_layer
	ok(hu.mode == "hold_leg" and hu.weight > 0.5, "Hand an der Wunde: Haltung %s, Gewicht %.2f" % [hu.mode, hu.weight])
	if hu.mode == "hold_leg":
		var sk: Skeleton3D = leg.skeleton
		var hand_i := sk.find_bone("DEF-hand." + leg.hold_side)
		var thigh_i := sk.find_bone("DEF-thigh." + leg.hold_side)
		var dist: float = sk.get_bone_global_pose(hand_i).origin.distance_to(sk.get_bone_global_pose(thigh_i).origin)
		ok(dist < 0.5, "Hand liegt am Oberschenkel (Abstand %.2f m)" % dist)
	# leichte Wunde gerinnt von selbst
	ok(leg.bleeding and leg.bleed_clot_left < INF, "leichte Beinwunde: blutet, gerinnt in %.0f s" % leg.bleed_clot_left)
	var h_before: float = leg.health
	leg._tick_wounds(GoreBalance.BLEED_CLOT_TIME + 0.5)
	ok(not leg.bleeding and leg.health < h_before and leg.health >= Balance.PED_HEALTH * GoreBalance.BLEED_CLOT_ABOVE, "gerinnt nach %.0f s (Gesundheit %.1f → %.1f)" % [GoreBalance.BLEED_CLOT_TIME, h_before, leg.health])
	leg.global_position = ahead(95.0, 95.0)

	# zweiter Beintreffer: Zusammenbruch und Kriechen
	clear_area()
	var cr = spawn_ped(6.0, 7107)
	await frames(4)
	shoot(cr, 0.5)
	await frames(2)
	shoot(cr, 0.5)
	ok(cr.stay_down and cr.crawl_pending, "zwei Beintreffer: bricht zusammen, soll kriechen (Gesundheit %.1f)" % cr.health)
	var crawled := false
	var waited := 0
	while not cr.crawling and waited < 900 and not cr.dead:
		await physics_frame
		waited += 1
	crawled = cr.crawling
	ok(crawled, "kriecht (nach %d Bildern)" % waited)
	if crawled:
		await frames(30)
		var c0: Vector3 = cr.global_position
		await frames(150)
		var moved: float = Vector2(cr.global_position.x - c0.x, cr.global_position.z - c0.z).length()
		ok(cr.state == PedClass.State.KO and cr.knocked_out, "Zustand KO mit Kriechen (andere Systeme sehen: liegt)")
		ok(moved > 0.2 and moved < 2.0 * 2.5 * GoreBalance.CRAWL_SPEED, "kriecht %.2f m in 2,5 s (Tempo bis %.2f m/s)" % [moved, GoreBalance.CRAWL_SPEED])
		var away: Vector3 = (cr.global_position - c0)
		away.y = 0.0
		ok(away.normalized().dot(cr.crawl_dir) > 0.7, "kriecht in Richtung des Kopfes (%.2f)" % away.normalized().dot(cr.crawl_dir))
		ok(cr.bleeding and cr.health < 22.0, "blutet beim Kriechen (Gesundheit %.1f)" % cr.health)
		var tl: float = cr.bleed_time_left()
		ok(tl > 20.0 and tl < 80.0, "Verblutungszeit %.0f s" % tl)
		# Die Schmierspur hinter ihm: Tropfen liegen
		gore.advance(1.0)
		ok(gore.count_of("drop") > 0, "Schmierspur beim Kriechen (%d Tropfen)" % gore.count_of("drop"))
		# Lache unter dem still Liegenden
		cr.crawl_left = 0.0
		await frames(10)
		gore.advance(4.0)
		ok(not cr.crawling and gore.count_of("puddle") >= 1, "bleibt liegen, eine Lache wächst (%d)" % gore.count_of("puddle"))
		# Verbluten: die Zeit läuft in 1-s-Schritten ab
		EV.clear_history()
		var secs := 0
		var predicted: float = cr.bleed_time_left()
		while not cr.dead and secs < 200:
			cr._tick_wounds(1.0)
			secs += 1
		ok(cr.dead and absf(float(secs) - predicted) <= 2.0, "verblutet nach %d s (vorhergesagt %.0f s)" % [secs, predicted])
		ok(EV.count("ped_bled_out") == 1 and EV.count("ped_bleeding") >= 3, "Ereignisse ped_bled_out und ped_bleeding (%d)" % EV.count("ped_bleeding"))
		ok(cr.state == PedClass.State.DEAD, "der Verblutete liegt (DEAD)")
		gore.advance(60.0)
		ok(gore.count_of("puddle") >= 1, "die Lache wächst weiter (jetzt Endradius %.2f)" % gore._list("puddle")[0].d1)
	cr.global_position = ahead(95.0, 95.0)

	# Hilfe kommt
	clear_area()
	var hp = spawn_ped(6.0, 7108)
	await frames(4)
	shoot(hp, 1.2)
	ok(hp.bleeding, "(Hilfe) blutet")
	EV.clear_history()
	hp._tick_wounds(5.0)
	var h_help: float = hp.health
	hp.treat()
	ok(not hp.bleeding and hp.health >= Balance.PED_HEALTH * 0.5 and hp.health >= h_help and EV.count("ped_helped") == 1, "Hilfe: Blutung steht, Gesundheit %.1f, Ereignis ped_helped" % hp.health)
	hp._tick_wounds(100.0)
	ok(not hp.dead, "ohne Blutung stirbt er nicht mehr")
	hp.global_position = ahead(95.0, 95.0)

	# Arm: Handy fällt, Hand am Arm
	clear_area()
	var arm = spawn_ped(6.0, 7109)
	await frames(4)
	arm.phone_mode = true
	var dropped0 := get_nodes_in_group("gore_dropped").size()
	EV.clear_history()
	var ra := shoot(arm, 1.25, 0.2)
	ok(arm.last_part == "arm" and String(ra["zone"]) == "torso", "Armtreffer: Teil %s, Zone %s" % [arm.last_part, ra["zone"]])
	ok(arm.hold_part == "arm" and arm.hold_side in ["L", "R"], "Hand an den Arm (Seite %s)" % arm.hold_side)
	ok(get_nodes_in_group("gore_dropped").size() == dropped0 + 1 and EV.count("ped_dropped") == 1, "das Handy fällt (Ereignis ped_dropped)")
	arm.global_position = ahead(95.0, 95.0)
	# Polizist mit Treffer im Arm kann nicht zielen
	var cop = PedClass.new()
	main.add_child(cop)
	cop.setup(7110, {}, "officer")
	cop.global_position = ahead(6.0)
	await frames(3)
	cop.aim_at(pl.global_position)
	ok(cop.state == PedClass.State.AIM, "Polizist zielt")
	shoot_bone(cop, "DEF-forearm.R", 10.0)
	cop.aim_at(pl.global_position)
	ok(cop.no_aim_left > 0.0 and cop.state != PedClass.State.AIM, "Treffer im Arm: Polizist kann %.1f s nicht zielen" % cop.no_aim_left)
	cop.global_position = ahead(95.0, 95.0)
	# Kopf: nicht tödlicher Treffer wirft um
	clear_area()
	var hd = spawn_ped(6.0, 7111)
	await frames(4)
	var rh := shoot(hd, 1.65, 0.0, 8.0)
	ok(String(rh["zone"]) == "head" and hd.last_part == "head" and not hd.dead and hd.stay_down and hd.state == PedClass.State.STAGGER, "Kopftreffer ohne Tod wirft um (Zone %s, Teil %s, State %d, Gesundheit %.1f)" % [rh["zone"], hd.last_part, hd.state, hd.health])
	hd.global_position = ahead(95.0, 95.0)

	print("Hilferuf und Nachbarn")
	clear_area()
	var CryClass = load("res://scripts/crime/cry_voice.gd")
	var panic_sys = sys.panic
	ok(panic_sys != null and panic_sys.voice != null, "Panic hat die Stimme (CryVoice)")
	var wv = CryClass.make_stream(CryClass.VOICES[1])
	var wpeak := 0
	for k in range(0, wv.data.size() - 1, 2):
		wpeak = maxi(wpeak, absi(wv.data.decode_s16(k)))
	ok(wv.data.size() == int(CryClass.RATE * CryClass.DURATION) * 2 and wpeak > 8000 and wpeak <= 32767, "der Schrei ist ein Strom von %d Byte mit Spitze %d" % [wv.data.size(), wpeak])
	var victim = spawn_ped(6.0, 7130)
	var bystanders: Array = []
	for i in 8:
		bystanders.append(spawn_ped(8.0 + float(i) * 0.7, 7140 + i, 3.0 + float(i % 4)))
	var far_one = spawn_ped(40.0, 7150, 3.0)
	await frames(4)
	EV.clear_history()
	var cries0: int = panic_sys.voice.played.size()
	var n0: int = panic_sys.neighbours
	shoot(victim, 1.2)
	ok(EV.count("ped_cry") == 1 and panic_sys.voice.played.size() == cries0 + 1, "ein Schuss: ein Hilferuf (ped_cry), ein Laut")
	shoot(victim, 1.2)
	ok(EV.count("ped_cry") == 1, "der zweite Treffer gleich danach ruft nicht noch einmal (Pause %.0f s)" % GoreBalance.CRY_COOLDOWN)
	await frames(120)
	var fled := 0
	for b in bystanders:
		if b.state == PedClass.State.FLEE:
			fled += 1
	ok(fled >= 3 and fled <= 8 and panic_sys.neighbours - n0 >= fled, "Umstehende rennen weg: %d von 8 (Zähler %d)" % [fled, panic_sys.neighbours - n0])
	ok(far_one.state != PedClass.State.FLEE, "wer 40 m weg steht, bleibt")
	for b in bystanders:
		b.global_position = ahead(95.0, 95.0)
	victim.global_position = ahead(95.0, 95.0)
	far_one.global_position = ahead(95.0, 95.0)

	print("Freigegebene Figur im Opferverzeichnis")
	var gone = spawn_ped(6.0, 7160)
	await frames(4)
	shoot(gone, 1.2)
	var gone_id: int = gone.get_instance_id()
	ok(gore._victims.has(gone_id), "(frei) das Opfer steht im Verzeichnis")
	gone.free()
	gore.advance(0.5)
	ok(not gore._victims.has(gone_id), "(frei) nach dem Freigeben fliegt es ohne Fehler aus dem Verzeichnis")

	print("Kriechhaltung")
	var probe = spawn_ped(8.0, 7112, 3.0)
	await frames(3)
	probe._ensure_keys()
	var poses: Array = CrawlPose.build(probe.skeleton, probe.pose_keys["belly"])
	var a_l: float = CrawlPose.hand_ahead(probe.skeleton, poses[0], "L")
	var a_r: float = CrawlPose.hand_ahead(probe.skeleton, poses[0], "R")
	var b_r: float = CrawlPose.hand_ahead(probe.skeleton, poses[1], "R")
	ok(a_l > 0.15 and a_l > a_r + 0.15 and b_r > 0.15, "Pose A greift mit links (%.2f m vor der Schulter, rechts %.2f), Pose B mit rechts (%.2f)" % [a_l, a_r, b_r])
	probe.global_position = ahead(95.0, 95.0)

	print("Spielstand")
	sys.set_blood_level(1)
	var saved: Dictionary = sys._save()
	ok(int(saved["blood_level"]) == 1 and bool(saved["blood"]), "Stufe im Spielstand (wenig)")
	sys.set_blood_level(2)
	sys._load(saved)
	ok(gore.level == 1 and sys.blood_on, "Laden stellt „wenig“ wieder her")
	sys._load({"blood": false})
	ok(gore.level == 0 and not sys.blood_on, "alter Stand mit blood=false: aus")
	sys._load({"blood": true})
	ok(gore.level == 2, "alter Stand mit blood=true: viel")
	sys._reset()
	ok(gore.level == GoreBalance.LEVEL_DEFAULT and gore.mark_count() == 0, "Neues Spiel: viel, nichts Rotes")

	print("Testmenü")
	var entries: Array = []
	EV.send("cheats_collect", {"add": func(group: String, text: String, _act: Callable, _all := false) -> void: entries.append([group, text]), "place": func(_t: String, _p: Variant) -> void: pass})
	var blood_entries := 0
	for e in entries:
		if String(e[0]) == "Blut":
			blood_entries += 1
	ok(blood_entries >= 7, "Gruppe „Blut“ im Testmenü (%d Einträge)" % blood_entries)
	var shot_ped = sys.shoot_test_ped("leg")
	ok(shot_ped != null and shot_ped.wound_count == 1 and shot_ped.limp > 0.0, "„Passant anschießen (Bein)“ trifft das Bein")
	if shot_ped != null:
		shot_ped.global_position = ahead(95.0, 95.0)

	print("Speicherstabilität nach 500 Treffern")
	sys.set_blood_level(2)
	gore.clear_all()
	var tgt = spawn_ped(6.0, 7113)
	await frames(4)
	tgt.global_position = ahead(95.0, 95.0)
	var site: Dictionary = WoundSite.find(tgt, tgt.global_position + Vector3(0, 1.2, 0.25), Vector3(0, 0, -1))
	var fake_car := Node3D.new()
	fake_car.add_to_group("vehicles")
	var fmi := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(1.8, 1.4, 4.2)
	fmi.mesh = fbox
	fmi.position = Vector3(0, 0.7, 0)
	fake_car.add_child(fmi)
	main.add_child(fake_car)
	fake_car.global_position = ahead(20.0, 6.0)
	var node_counts: Array = []
	var peds_wound := 0
	for i in 600:
		var pos := ahead(6.0, float(i % 7) - 3.0) + Vector3(0, 1.1, 0)
		gore.spurt(pos, Vector3(0, 0.2, -1), 1.0)
		gore.stain_at(pos - Vector3(0, 1.0, 0), 0.6)
		gore.add_wound(tgt, site, 0.5)
		if i % 5 == 0:
			EV.send("vehicle_hit_ped", {"ped": null, "by": "player", "speed": 9.0, "damage": 40.0, "killed": false, "pos": fake_car.global_position + Vector3(0, 0, -2.3), "overrun": i % 20 == 0})
		gore.advance(0.1)
		if i == 299 or i == 599:
			node_counts.append(nodes_total())
		peds_wound = maxi(peds_wound, gore.wound_marks_of(tgt))
	ok(node_counts.size() == 2 and node_counts[0] == node_counts[1], "Knotenzahl nach 300 und nach 600 Treffern gleich (%s)" % str(node_counts))
	ok(peds_wound <= GoreBalance.WOUNDS_PER_PED, "Wunden je Figur höchstens %d (%d)" % [GoreBalance.WOUNDS_PER_PED, peds_wound])
	ok(gore.count_of("wound") <= int(GoreBalance.POOL_MAX["wound"]) and gore.count_of("vehicle") <= int(GoreBalance.POOL_MAX["vehicle"]), "Wunden und Fahrzeugblut unter ihren Obergrenzen (%d, %d)" % [gore.count_of("wound"), gore.count_of("vehicle")])
	for kind in GoreBalance.POOL_MAX:
		var cap: int = int(GoreBalance.POOL_MAX[kind])
		ok(gore.count_of(kind) <= cap, "Pool %s: %d von %d" % [kind, gore.count_of(kind), cap])

	print("Kosten des Takts")
	var rt0 := Time.get_ticks_usec()
	for i in 100:
		gore._ray_down(ahead(5.0, float(i % 10)) + Vector3(0, 1.0, 0), 3.0)
	print("  Strahl nach unten: %.0f µs" % (float(Time.get_ticks_usec() - rt0) / 100.0))
	# Alles voll: Flecken, Tropfen, Wunden; zehn Opfer; Läufer im Blut
	var victims: Array = []
	for i in 12:
		var v = spawn_ped(4.0 + float(i) * 0.6, 7200 + i, float(i % 5) - 2.0)
		victims.append(v)
	await frames(4)
	for v in victims:
		shoot(v, 1.2)
	for i in 80:
		gore.spurt(ahead(5.0, float(i % 9) - 4.0) + Vector3(0, 1.1, 0), Vector3(0, 0.2, -1), 1.0)
	var worst := 0.0
	var worst_phase := ""
	var samples: Array = []
	var total := 0.0
	var runs := 150
	for i in runs:
		pl.global_position = from + Vector3(0, 0, -0.3 * float(i % 30))
		gore._step(GoreBalance.TICK)
		if gore.step_us > worst:
			worst = gore.step_us
			worst_phase = str(gore.phase_us)
		total += gore.step_us
		samples.append(gore.step_us)
	samples.sort()
	var median: float = samples[samples.size() / 2]
	var p95: float = samples[int(float(samples.size()) * 0.95)]
	print("  Takt: Median %.0f µs, 95 %% unter %.0f µs, die drei größten %s" % [median, p95, str(samples.slice(samples.size() - 3))])
	# Auf einem ausgelasteten Rechner stören andere Prozesse die Messung (einzelne Ausreißer von mehreren ms): Maß ist der Median und
	# das beste Drittel (der Takt selbst, ohne Störung von außen).
	var best_third := 0.0
	for k in runs / 3:
		best_third += float(samples[k])
	best_third /= float(runs / 3)
	ok(median < 1500.0 and best_third < 1200.0, "Takt: Median %.0f µs, bestes Drittel %.0f µs (%d Flächen, %d Opfer)" % [median, best_third, gore.mark_count(), gore._victims.size()])
	print("  Kosten: Mittel %.0f µs, schlimmster %.0f µs je Takt (alle %.1f s), Teile des schlimmsten: %s" % [total / float(runs), worst, GoreBalance.TICK, worst_phase])
	pl.global_position = p0

	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)
