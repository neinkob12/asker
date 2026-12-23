extends SceneTree
## Läden ohne Ladebild (Auftrag 62, Teil B): Der Spieler läuft mit den Tasten durch die offene Tür in den Raum, der wirklich im Haus steht,
## und wieder hinaus. Dazu Einkaufen, Klauen, Überfall, Kunden, Passanten, Kugeln, Polizei, Nacht, Regen, Licht, Speichern und die alte Art.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_shop_doors.gd [-- --nur=laufen,handel,strasse,polizei,stand,alt]
## `alt` prüft die alte Art und braucht den Startparameter dazu: -- --nur=alt --laeden=alt

const PILOTS := ["chlodwigplatz-9-kiosk", "chlodwigplatz-14-baeckerei", "chlodwigplatz-26-cafe"]
var fails := 0
var checks := 0
var main: Node
var sys: Node
var GS: Node
var EV: Node
var only := PackedStringArray()


func ok(cond: bool, text: String) -> void:
	checks += 1
	if not cond:
		fails += 1
	print("  %s %s" % ["ok    " if cond else "FEHLER", text])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func wait_for(cond: Callable, limit := 400) -> bool:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return cond.call()


func start_game(systems: String, more := {}) -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": systems, "nocustomers": "1"}
	main.args.merge(more, true)
	root.add_child(main)
	await wait_for(func() -> bool: return main.game_ready, 1500)
	sys = main.systems.get("shops")
	main.day_night.running = false
	set_time(12.0, 2, 3)


func set_time(h: float, weekday: int, day := -1) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	main.day_night.apply()
	GS.hour = h
	GS.weekday = weekday
	if day >= 0:
		GS.day = day


func room(id: String) -> Node:
	return sys.rooms[id]


## Spieler vor die Tür, `out` Meter weg, Blick hinein.
func stand_before(id: String, out := 3.0) -> void:
	var r := room(id)
	var pl = main.player
	pl.global_position = r.door_at(out) + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = r.global_rotation.y
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0


func walk(cond: Callable, limit := 240) -> bool:
	Input.action_press("move_forward")
	var done := await wait_for(cond, limit)
	Input.action_release("move_forward")
	return done


func count(event: StringName) -> int:
	var n := 0
	for h in EV.history:
		if h[0] == event:
			n += 1
	return n


func has(part: String) -> bool:
	return only.is_empty() or only.has(part)


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_shop_doors_%d.json" % OS.get_process_id()
	GS.autosave_enabled = false
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).trim_prefix("--nur=").split(",")
	if only.has("alt"):
		await part_old()
	else:
		if has("laufen"):
			await part_walk()
		if has("handel"):
			await part_trade()
		if has("strasse"):
			await part_street()
		if has("polizei"):
			await part_police()
		if has("stand"):
			await part_state()
	GS.delete_save()
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ------------------------------------------------------------------------------------------------ Laufen

func part_walk() -> void:
	print("Hineinlaufen und hinauslaufen")
	await start_game("shops", {"nopatrol": "1"})
	var pl = main.player
	for id: String in PILOTS:
		var r := room(id)
		EV.clear_history()
		stand_before(id, 40.0)
		pl.global_position = r.door_at(60.0) + Vector3(0, 0.3, 0)
		await wait_for(func() -> bool: return not r.is_up(), 60)
		ok(not r.is_up(), "%s: weit weg gibt es den Raum nicht" % id)
		stand_before(id, 6.0)
		var before: int = int(Engine.get_physics_frames())
		var built := await wait_for(func() -> bool: return r.is_up(), 400)
		ok(built, "%s: Raum steht nach %d Bildern, längster Schritt %.1f ms" % [id, int(Engine.get_physics_frames()) - before, r.build_ms])
		print("    Schritte (ms): ", r.step_ms)
		await frames(30)
		ok(r.door_open < 0.01, "%s: aus 6 m ist die Tür zu" % id)
		ok(sys.current_shop() == null, "%s: draußen ist man nicht im Laden" % id)
		stand_before(id, 3.0)
		await frames(4)
		var top := 0.0
		var min_y := 9.0
		Input.action_press("move_forward")
		var inside := false
		for i in 240:
			await physics_frame
			top = maxf(top, r.door_open)
			min_y = minf(min_y, pl.global_position.y)
			if r.to_room(pl.global_position).z < r.plan["d"] / 2.0 - 1.0:
				inside = true
				break
		Input.action_release("move_forward")
		ok(inside, "%s: mit W durch die Tür gelaufen (%s)" % [id, r.to_room(pl.global_position)])
		ok(top > 0.6, "%s: die Tür ging dabei auf (%.2f)" % [id, top])
		ok(min_y > 0.05, "%s: kein Loch an der Schwelle (tiefste Stelle %.2f)" % [id, min_y])
		ok(sys.current_shop() == r.place and count(&"shop_entered") == 1, "%s: drinnen gilt man als im Laden" % id)
		ok(not main.busy_scene and main.hud.fade.color.a < 0.01 if main.hud.get("fade") is ColorRect else not main.busy_scene, "%s: kein Schwarzbild" % id)
		ok(absf(pl.global_position.x) < 200.0, "%s: der Raum liegt auf der Karte" % id)
		# Wände: von der Mitte aus in alle Richtungen eingesperrt, nur die Tür ist offen
		var space = main.get_world_3d().direct_space_state
		var holes := 0
		for k in 48:
			var a := TAU * float(k) / 48.0
			var from: Vector3 = r.global_transform * Vector3(0.0, 2.72 if k % 2 == 0 else 1.9, 0.0)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0, sin(a)) * 12.0, 1)
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty() or not (r.holds(hit["position"], 0.4) or absf(r.to_room(hit["position"]).x - r.plan["door_x"]) < 6.0):
				holes += 1
		ok(holes <= 4, "%s: Wände dicht (%d offene Richtungen durch die Tür)" % [id, holes])
		pl.rotation.y += PI
		var out: bool = await walk(func() -> bool: return r.to_room(pl.global_position).z > r.plan["d"] / 2.0 + 1.5)
		ok(out, "%s: wieder hinausgelaufen" % id)
		await frames(3)
		ok(sys.current_shop() == null and count(&"shop_left") == 1, "%s: draußen ist man wieder draußen" % id)
	var close := 0
	for id: String in PILOTS:
		close += int(room(id).step != 0)
	ok(close <= 3, "höchstens drei Räume zugleich (%d)" % close)
	# Alle drei sind Raum im Haus, andere Läden wie bisher
	var other: Node = null
	for p in sys.all_shops():
		if not sys.has_house(p) and sys.open_now(p):
			other = p
			break
	await sys.enter(other, false)
	await frames(5)
	ok(sys.current_shop() == other and pl.global_position.x > 2000.0, "ein anderer Laden (%s) geht wie bisher" % other.kind)
	await sys.leave(false)
	ok(sys.current_shop() == null and pl.global_position.x < 1500.0, "und wieder heraus")


# ------------------------------------------------------------------------------------------------ Handel

func go_in(id: String) -> void:
	stand_before(id, 3.0)
	await wait_for(func() -> bool: return room(id).is_up(), 400)
	await frames(3)
	await sys.enter(room(id).place, false)
	await frames(12)


func part_trade() -> void:
	print("Einkaufen, Klauen, Überfall")
	await start_game("shops,crime", {"nopatrol": "1"})
	var pl = main.player
	var id: String = PILOTS[0]
	await go_in(id)
	var r := room(id)
	GS.dirty = 200.0
	ok(r.place.clerk != null and is_instance_valid(r.place.clerk), "Verkäufer steht im Laden")
	print("    Verkäufer bei %s, soll %s, Zustand %d" % [r.to_room(r.place.clerk.global_position), r.info["clerk"], r.place.clerk.state])
	ok(r.holds(r.place.clerk.global_position), "der Verkäufer steht im echten Raum")
	# Blick auf den Verkäufer: Taste E
	var cp: Vector3 = r.to_room(r.place.counter_pos)
	pl.global_position = r.global_transform * Vector3(cp.x - 0.6, 0.1, cp.z + 1.05)
	var to: Vector3 = r.place.clerk.global_position - pl.global_position
	pl.rotation.y = atan2(-to.x, -to.z)
	await frames(10)
	ok(String(pl.focus).contains("kaufen"), "am Tresen: „%s“" % pl.focus)
	var ware: Dictionary = r.place.kind_def["wares"][0]
	var money: float = GS.dirty + GS.clean
	ok(sys.buy(r.place, ware) and GS.dirty + GS.clean < money, "gekauft: %s" % ware["name"])
	# Regal, bezahlen
	ok(sys.take_ware(r.place, ware) and sys.basket_count() == 1, "Ware aus dem Regal in den Korb")
	ok(sys.checkout(r.place) and sys.basket_count() == 0, "am Tresen bezahlt")
	# Klauen: mit Korb hinauslaufen, der Verkäufer schaut weg
	EV.clear_history()
	sys.take_ware(r.place, ware)
	sys.customers._clerk_turned_for = 30.0
	stand_before(id, -1.3)
	pl.rotation.y += PI
	await walk(func() -> bool: return r.to_room(pl.global_position).z > r.plan["d"] / 2.0 + 1.6)
	await frames(3)
	ok(count(&"shop_theft") == 1 and sys.basket_count() == 0, "mit Ware hinausgelaufen: geklaut")
	# Klauen gesehen: Er ruft und kommt
	await go_in(id)
	EV.clear_history()
	sys.take_ware(r.place, ware)
	sys.customers.force_clerk_watch()
	sys.customers._clerk_turned_for = 0.0
	stand_before(id, -0.9)
	pl.rotation.y += PI
	var noticed := await wait_for(func() -> bool: return count(&"shop_theft_noticed") > 0, 120)
	ok(noticed, "an der Tür mit Ware: Der Verkäufer merkt es")
	var grabbed := await wait_for(func() -> bool: return count(&"shop_theft_stopped") > 0, 600)
	ok(grabbed and sys.basket_count() == 0, "er läuft um die Theke und packt zu")
	# Überfall
	await start_game("shops,crime", {"nopatrol": "1"})
	pl = main.player
	r = room(id)
	await go_in(id)
	var crime: Node = main.systems["crime"]
	crime.armory.give("pistol")
	for rec in sys.customers.customers:
		if is_instance_valid(rec["ped"]):
			rec["ped"].queue_free()
	sys.customers.customers.clear()
	cp = r.to_room(r.place.counter_pos)
	pl.global_position = r.global_transform * Vector3(cp.x - 0.6, 0.1, cp.z + 1.05)
	to = r.place.clerk.global_position - pl.global_position
	pl.rotation.y = atan2(-to.x, -to.z)
	await frames(6)
	crime.armory.draw()
	var began := await wait_for(func() -> bool: return crime.robbery.active, 400)
	ok(began, "Überfall beginnt im echten Raum")
	var dirty: float = GS.dirty
	var done := await wait_for(func() -> bool:
		if is_instance_valid(r.place.clerk):
			to = r.place.clerk.global_position - pl.global_position
			pl.rotation.y = atan2(-to.x, -to.z)
		return not crime.robbery.active, 2600)
	await frames(30)
	ok(done and GS.dirty > dirty + 100.0, "Kasse geleert (%.0f €)" % (GS.dirty - dirty))
	# Von draußen gezielt beginnt keiner
	crime.robbery.locks.clear()
	stand_before(id, 1.2)
	await frames(5)
	ok(not crime.robbery.begin(r.place.clerk) and crime.robbery.last_reason == "outside", "von draußen gezielt beginnt kein Überfall")
	crime.armory.holster()


# ------------------------------------------------------------------------------------------------ Straße

func part_street() -> void:
	print("Kunden, Passanten, Kugeln, Nacht, Regen, Licht")
	await start_game("shops,crime,life", {"nopatrol": "1", "weather": "clear"})
	var pl = main.player
	var id: String = PILOTS[2]
	var r := room(id)
	stand_before(id, 7.0)
	await wait_for(func() -> bool: return r.is_up(), 400)
	await frames(30)
	var n: int = r.customers.customers.size()
	print("    Kunden im Café: %d" % n)
	var placed := true
	for rec in r.customers.customers:
		placed = placed and r.holds(rec["ped"].global_position)
	ok(placed, "Kunden stehen im echten Raum")
	# Ein Passant geht hinein und wieder hinaus
	var ped: Node = null
	for p in get_nodes_in_group("pedestrians"):
		if r._free(p):
			ped = p
			break
	ok(ped != null, "es gibt einen freien Passanten")
	if ped != null:
		ped.global_position = NavPoints.closest(main.get_world_3d().navigation_map, r.door_at(3.0))
		r.invite(ped)
		ok(await wait_for(func() -> bool: return is_instance_valid(ped) and r.holds(ped.global_position), 1200), "ein Passant geht durch die Tür hinein")
		for v in r.visitors:
			if v["ped"] == ped:
				v["t"] = minf(v["t"], 6.0)
		await wait_for(func() -> bool: return r._visit_of(ped).get("state", "") == "look", 1000)
		if not r._visit_of(ped).is_empty():
			r._visit_of(ped)["t"] = 0.5
		ok(await wait_for(func() -> bool: return is_instance_valid(ped) and not r.holds(ped.global_position, 0.5), 1500), "und kommt wieder heraus")
		await frames(40)
		ok(is_instance_valid(ped) and not ped.has_meta("keep_live"), "danach gehört er wieder sich selbst")
	# Wer schlendert, bleibt draußen: Zufallspunkte und nächste Punkte vor der Tür
	var map: RID = main.get_world_3d().navigation_map
	var bad := 0
	for i in 200:
		if RoomPlan.at(NavPoints.random_point_near(map, r.door_at(1.5), 0.0, 12.0)) != "":
			bad += 1
	ok(bad == 0, "Ziele zum Schlendern liegen nie im Laden")
	# Kugel durch die Tür: Sie trifft drinnen, nicht die Hauswand
	var space = main.get_world_3d().direct_space_state
	var from: Vector3 = r.door_at(2.5) + Vector3(0, 1.4, 0)
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, r.door_at(-3.0) + Vector3(0, 1.4, 0), 1))
	if not hit.is_empty():
		print("    trifft %s bei %s" % [hit["collider"], r.to_room(hit["position"])])
	ok(hit.is_empty() or r.holds(hit["position"], -0.2), "ein Schuss von der Straße fliegt durch die Tür")
	# Schüsse drinnen: Kunden rennen auf die Straße hinaus und bleiben dort sichtbar
	if n > 0:
		pl.global_position = r.global_transform * Vector3(0.0, 0.1, 1.0)
		await frames(3)
		var runner: Node = r.customers.customers[0]["ped"]
		EV.send("weapon_fired", {"pos": pl.global_position, "weapon": "pistol"})
		var fled := await wait_for(func() -> bool: return is_instance_valid(runner) and not r.holds(runner.global_position, 0.6), 1500)
		ok(fled, "nach einem Schuss rennt ein Kunde durch die Tür auf die Straße")
		if not fled and is_instance_valid(runner):
			print("    er steht bei ", r.to_room(runner.global_position), " Zustand ", runner.state)
	# Licht: Sonne und Laternen scheinen nicht in den Raum
	ok(main.sun.light_cull_mask & (1 << 19) == 0 and main.sun.light_cull_mask & 1 == 1, "die Sonne scheint draußen, nicht im Raum")
	var lamp_ok := true
	for l in r._lamps:
		lamp_ok = lamp_ok and l.light_cull_mask & 1 == 0
	ok(lamp_ok and r._lamps.size() >= 2, "die Lampen des Raums scheinen nicht durch die Wand (%d)" % r._lamps.size())
	# Regen: draußen ja, im Raum nein
	var life: Node = main.systems["life"]
	life.set_weather("shower")
	pl.global_position = r.global_transform * Vector3(0.0, 0.1, 1.0)
	await wait_for(func() -> bool: return life.rain_amount() > 0.3 and sys.in_house(), 1500)
	await frames(30)
	ok(life.rain_fx.active, "vom Laden aus sieht man den Regen draußen")
	var b: PackedVector4Array = life.rain_fx.mat.get_shader_parameter("room_b")
	ok(b.size() == 3 and b[0].x > 1.0, "im Raum fällt keiner (Aussparung %s)" % (b[0] if b.size() > 0 else null))
	life.set_weather("clear")
	# Nachts zu
	stand_before(id, 4.0)
	set_time(2.0, 2, 3)
	ok(await wait_for(func() -> bool: return not r.is_up(), 60), "nachts ist der Raum weg")
	await frames(40)
	stand_before(id, 2.0)
	var in2 := await walk(func() -> bool: return r.holds(pl.global_position, 0.0), 120)
	ok(not in2, "nachts kommt man nicht hinein")
	stand_before(id, 1.2)
	await frames(10)
	ok(String(pl.focus).contains("Geschlossen"), "an der Tür steht: „%s“" % pl.focus)
	# Feierabend, während man drin ist
	set_time(12.0, 2, 3)
	await go_in(id)
	set_time(22.0, 2, 3)
	await frames(20)
	ok(sys.current_shop() == r.place and r.is_up(), "Ladenschluss: Der Raum bleibt, solange man drin ist")
	pl.global_position = r.door_at(-1.2) + Vector3(0, 0.1, 0)
	pl.rotation.y = r.global_rotation.y + PI
	ok(await walk(func() -> bool: return r.to_room(pl.global_position).z > r.plan["d"] / 2.0 + 1.6), "und man kann selbst hinausgehen")


# ------------------------------------------------------------------------------------------------ Polizei

func part_police() -> void:
	print("Polizei durch die Tür")
	await start_game("shops,crime")               # ohne die Fahndung: Sie zöge den Beamten ohne Sterne wieder ab
	var pl = main.player
	for id: String in PILOTS:
		var r := room(id)
		await frames(30)
		main.patrol.reset()
		set_time(12.0, 2, 3)
		await go_in(id)
		pl.global_position = r.global_transform * Vector3(float(r.plan["lane_x"][0]) + 0.5, 0.1, float(r.plan["lane_z"]))
		pl.set_physics_process(false)
		GS.set_attention(70.0)
		main.patrol.start_chase()
		var cop: Node = main.patrol.add_officer_at(r.door_at(9.0))
		var best := 99.0
		var inside := false
		var last := Vector3.ZERO
		for i in 1500:
			await physics_frame
			GS.health = 100.0
			GS.set_attention(70.0)               # er hat dich hineingehen sehen
			if i == 60 or i == 700:
				print("    Beamter bei %s, Weg: %s" % [r.to_room(cop.global_position), Array(cop.agent.get_current_navigation_path()).map(func(q: Vector3) -> Vector3: return r.to_room(q).snappedf(0.1))])
			if not is_instance_valid(cop) or main.patrol.arrest_pending:
				print("    Beamter nach %d Bildern fertig (jagt: %s, liegt am Boden: %s)" % [i, main.patrol.chasing, GS.down])
				break
			last = r.to_room(cop.global_position)
			for o in main.patrol.all_cops():
				best = minf(best, o.global_position.distance_to(pl.global_position))
				inside = inside or r.holds(o.global_position)
			if inside:
				break
			if GS.down:
				break
		if not inside:
			print("    zuletzt bei ", last)
		if not inside and is_instance_valid(cop):
			print("    steht bei %s, Ziel %s, Zustand %d" % [r.to_room(cop.global_position), r.to_room(cop.agent.target_position), cop.state])
			for q in cop.agent.get_current_navigation_path():
				print("      ", r.to_room(q))
		ok(inside or best < 2.2, "%s: ein Beamter kommt durch die Tür (nächster Abstand %.1f m, drinnen %s)" % [id, best, inside])
		pl.set_physics_process(true)
		main.patrol.end_chase()
		GS.set_attention(0.0)
		await wait_for(func() -> bool: return not GS.down, 1200)
	await start_game("shops,crime,wanted")
	await go_in(PILOTS[2])
	ok(sys.in_house() and not main.systems["wanted"]._in_shop, "der offene Laden ist kein Versteck")


# ------------------------------------------------------------------------------------------------ Spielstand

func part_state() -> void:
	print("Speichern und Laden im Laden")
	await start_game("shops,saves,home", {"nopatrol": "1"})
	var pl = main.player
	var id: String = PILOTS[1]
	await go_in(id)
	var r := room(id)
	var where: Vector3 = r.global_transform * Vector3(0.0, 0.1, 0.6)
	pl.global_position = where
	await frames(5)
	GS.position = pl.global_position
	GS.yaw = pl.rotation.y
	GS.has_position = true
	GS.hour = 12.0
	var data: Dictionary = GS.to_dict()
	pl.global_position = main.spawn_point
	await frames(20)
	ok(sys.current_shop() == null, "versetzt: nicht mehr im Laden")
	await main.systems["saves"].put_state(data)
	await frames(10)
	ok(sys.current_shop() == r.place and pl.global_position.distance_to(where) < 0.6, "geladen: man steht wieder im Laden (%.2f m daneben)" % pl.global_position.distance_to(where))
	ok(r.is_up() and r.place.clerk != null, "mit Raum und Verkäufer")
	# Nachts gespeichert: davor
	data["hour"] = 3.0
	await main.systems["saves"].put_state(data)
	await frames(10)
	ok(sys.current_shop() == null and not r.holds(pl.global_position, 0.3), "hat der Laden zu, steht man vor der Tür")
	# Neues Spiel im Laden
	set_time(12.0, 2, 3)
	await go_in(id)
	GS.reset()
	await frames(5)
	ok(sys.current_shop() == null or pl.global_position.distance_to(where) < 10.0, "Neues Spiel im Laden: kein Absturz")
	# Alte Häuser: kein Loch in der Wand, dann gilt die alte Art
	var houses = load("res://scripts/fassaden.gd").current
	houses.switch(false)
	await frames(60)
	stand_before(id, 3.0)
	await frames(60)
	ok(not r.is_up() and not sys.has_house(r.place), "mit den alten Häusern: kein Raum im Haus")
	stand_before(id, 1.3)
	await frames(10)
	ok(String(pl.focus).contains("betreten"), "dort gibt es wieder „%s“" % pl.focus)
	houses.switch(true)


func part_old() -> void:
	print("Alte Art (--laeden=alt)")
	await start_game("shops", {"nopatrol": "1"})
	var pl = main.player
	ok(not RoomPlan.on(), "Schalter wirkt")
	for id: String in PILOTS:
		stand_before(id, 1.3)
		await frames(40)
		ok(String(pl.focus).contains("betreten"), "%s: „%s“" % [id, pl.focus])
		await sys.enter(sys.shop_by_id(id), false)
		await frames(5)
		ok(pl.global_position.x > 2000.0, "%s: Raum weit draußen" % id)
		await sys.leave(false)
	var body := false
	var r := room(PILOTS[0])
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(r.door_at(3.0) + Vector3(0, 1.8, 0), r.door_at(-2.0) + Vector3(0, 1.8, 0), 1))
	body = not hit.is_empty() and not r.holds(hit["position"], -0.1)
	ok(body, "die Hauswand ist dort zu")
