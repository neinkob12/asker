extends SceneTree
## Läden ohne Ladebild (Auftrag 62, Teil B): Der Spieler läuft mit den Tasten durch die offene Tür in den Raum, der wirklich im Haus steht,
## und wieder hinaus. Dazu Einkaufen, Klauen, Überfall, Kunden, Passanten, Kugeln, Polizei, Nacht, Regen, Licht, Speichern und die alte Art.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_shop_doors.gd [-- --nur=laufen,handel,strasse,polizei,stand,alle,vorbei,alt]
## `alle` geht durch jeden Laden mit Raum im Haus, mit `--teil=1/4` nur durch jeden vierten (vier Läufe nebeneinander).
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


## Warten, bis Helfer-Threads fertig sind (Räume, Wegenetz): in echter Zeit, denn ohne Bild laufen die Spielbilder viel schneller als sie.
func wait_real(cond: Callable, seconds := 45.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await physics_frame
	return cond.call()


## Hängen die Ladentüren schon am Wegenetz? Der Server rechnet das nach dem Start im Hintergrund, unter Last mehrere Sekunden.
func nav_ready() -> bool:
	var map: RID = main.get_world_3d().navigation_map
	var r := room(PILOTS[2])
	var goal: Vector3 = r.global_transform * RoomPlan.way_end(r.plan)
	var w := NavigationServer3D.map_get_path(map, load("res://scripts/nav_points.gd").closest(map, r.door_at(5.0)), goal, true, 3)
	return not w.is_empty() and w[w.size() - 1].distance_to(goal) < 0.6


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
	if RoomPlan.on():
		ok(await wait_real(nav_ready), "die Ladentüren hängen am Wegenetz")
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
		if has("vorbei"):
			await part_pass()
		if has("alle"):
			await part_all()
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
		var built := await wait_real(func() -> bool: return r.is_up())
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
			var from: Vector3 = r.global_transform * Vector3((r.info["middle"] as Vector2).x, 2.72 if k % 2 == 0 else 1.9, (r.info["middle"] as Vector2).y)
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
	ok(close <= ShopBalance.HOUSE_MAX, "höchstens %d Räume zugleich (%d)" % [ShopBalance.HOUSE_MAX, close])
	# Es gibt keinen Laden mehr ohne Raum im Haus (die alte Art mit Taste E prüft `--nur=alt`)
	var without: Array = sys.all_shops().filter(func(p: Node) -> bool: return not sys.has_house(p)).map(func(p: Node) -> String: return p.shop_id)
	ok(without.is_empty(), "jeder Laden hat einen Raum im Haus %s" % [without])
	await part_yield()
	part_two_doors()


## Ein Platz auf der Straße vor diesem Laden, der vor keiner Ladentür liegt (gegenüber und nebenan sind auch welche).
func away_from_doors(r: Node) -> Vector3:
	for out: float in [6.0, 5.0, 7.0, 8.0, 9.0, 10.0]:
		for side: float in [0.0, 3.0, -3.0, 6.0, -6.0]:
			var p: Vector3 = r.door_at(out) + r.global_basis.x * side + Vector3(0, 0.1, 0)
			if sys.rooms.values().all(func(q: Node) -> bool: return q.door_at().distance_to(p) > 4.5):
				return p
	return r.door_at(6.0) + Vector3(0, 0.1, 0)


## Stehen zwei Ladentüren nebeneinander, darf die eine einen Menschen nicht fest machen, den die andere noch weich braucht.
func part_two_doors() -> void:
	var a := room("severinstr-22-mode")
	var b := room(PILOTS[2])
	var pl = main.player
	var ped: Node = get_nodes_in_group("pedestrians")[0]
	a.set_process(false)
	b.set_process(false)
	pl.add_collision_exception_with(ped)
	a._soft = {ped.get_instance_id(): ped}
	b._soft = {ped.get_instance_id(): ped}
	a._end_yield()
	ok(pl.get_collision_exceptions().has(ped), "zwei Türen, eine gibt frei: Die Person bleibt für die andere weich")
	b._end_yield()
	ok(pl.get_collision_exceptions().is_empty(), "beide geben frei: wieder fest")
	a.set_process(a.is_up())
	b.set_process(b.is_up())


## Jemand kommt dem Spieler in der Tür entgegen oder steht davor: Er kommt trotzdem hinein.
func part_yield() -> void:
	print("Vortritt an der Tür")
	var pl = main.player
	for id: String in ["severinstr-22-mode", PILOTS[2]]:
		var r := room(id)
		for way: String in ["einer kommt heraus", "einer steht davor", "einer steht drinnen und will hinaus"]:
			stand_before(id, 5.0)
			await wait_real(func() -> bool: return r.is_up())
			var ped: Node = null
			var found := func() -> Node:
				for p in get_nodes_in_group("pedestrians"):
					if r._free(p):
						return p
				return null
			await wait_real(func() -> bool: return found.call() != null, 10.0)
			ped = found.call()
			if ped == null:
				ok(false, "%s: niemand da zum Prüfen" % id)
				continue
			r._visit_in = 60.0
			ped.velocity = Vector3.ZERO
			ped.global_position = r.door_at({"einer kommt heraus": -0.6, "einer steht davor": 0.9}.get(way, -1.9)) + Vector3(0, 0.1, 0)
			if way == "einer steht davor":
				ped.state = 1                                     # PAUSE
				ped.pause_time = 9.0
				r._near = [ped]
			else:
				var rec := {"ped": ped, "state": "out", "t": 12.0, "own": true}
				ped.set_meta("keep_live", true)
				r.visitors.append(rec)
				r._send_out(rec)
			stand_before(id, 1.7)
			var hz: float = float(r.plan["d"]) * 0.5
			var inside := await walk(func() -> bool: return r.to_room(pl.global_position).z < hz - 0.8, 150)
			ok(inside, "%s: %s, man kommt hinein (%s)" % [id, way, (r.to_room(pl.global_position) - Vector3(float(r.plan["door_x"]), 0, hz)).snappedf(0.1)])
			await frames(20)
			pl.global_position = away_from_doors(r)
			await wait_for(func() -> bool: return pl.get_collision_exceptions().is_empty(), 60)
			ok(pl.get_collision_exceptions().is_empty(), "%s: danach ist jeder wieder fest" % id)
			ok(await wait_for(func() -> bool: return not is_instance_valid(ped) or not ped.has_meta("keep_live"), 1500), "%s: und geht seiner Wege" % id)


# ------------------------------------------------------------------------------------------------ Handel

func go_in(id: String) -> void:
	stand_before(id, 3.0)
	await wait_real(func() -> bool: return room(id).is_up())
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
	var off: float = absf(wrapf(r.place.clerk.model.global_rotation.y - r.place.clerk.look_yaw, -PI, PI))
	ok(off < 0.05 and absf(r.global_rotation.y) > 0.3, "sein Modell schaut dorthin, wohin er schaut, auch im schräg stehenden Haus (%.0f° daneben, Haus %.0f°)" % [rad_to_deg(off), rad_to_deg(r.global_rotation.y)])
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
	await wait_real(func() -> bool: return r.is_up())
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
		await wait_for(func() -> bool: return is_instance_valid(ped) and not ped.has_meta("keep_live"), 240)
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
	ok(b.size() == 6 and b[0].x > 1.0, "im Raum fällt keiner (Aussparung %s)" % (b[0] if b.size() > 0 else null))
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
		pl.global_position = r.global_transform * (RoomPlan.way_end(r.plan) + Vector3(0, 0.1, 0))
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


# ------------------------------------------------------------------------------------------------ Vorbeifahren und Stufen

func part_pass() -> void:
	print("Welche Räume da sind")
	await start_game("shops", {"nopatrol": "1"})
	var pl = main.player
	var r := room(PILOTS[2])
	pl.set_physics_process(false)
	stand_before(PILOTS[2], 20.0)
	await wait_real(func() -> bool: return r.is_shown())
	await frames(60)
	ok(r.is_shown() and not r.is_up() and r.place.clerk == null, "aus 20 m sieht man hinein, Leute sind noch keine da")
	stand_before(PILOTS[2], 5.0)
	await wait_real(func() -> bool: return r.is_up())
	ok(r.is_up() and r.place.clerk != null, "aus 5 m ist der Verkäufer da")
	stand_before(PILOTS[2], 33.0)
	await frames(40)
	ok(r.is_shown() and not r.is_up() and r.place.clerk == null, "wieder weiter weg gehen die Leute, der Raum bleibt")
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(r.door_at(3.0) + Vector3(0, 1.0, 0), r.door_at(-2.0) + Vector3(0, 1.0, 0), 1))
	ok(not hit.is_empty() and not r.holds(hit["position"], -0.1), "ohne Leute ist auch die Tür zu")
	stand_before(PILOTS[2], 60.0)
	await wait_for(func() -> bool: return sys.rooms.values().all(func(q: Node) -> bool: return q.step == 0 or q.door_at().distance_to(pl.global_position) < ShopBalance.HOUSE_FREE), 400)
	ok(r.step == 0, "weit weg ist der Raum weg")
	# Mit 14 m/s an allen Läden entlang: Es entsteht nichts Neues
	await frames(60)
	var a: Vector3 = r.door_at(9.0)
	var side: Vector3 = r.global_basis.x
	var most := 0
	var started := 0
	for i in 360:
		pl.global_position = a + side * (-42.0 + 14.0 * float(i) / 60.0)
		await physics_frame
		var shown := 0
		var live := 0
		for q: Node in sys.rooms.values():
			shown += int(q.step != 0)
			live += int(q.step > 4)
		if i > 30:
			most = maxi(most, live)
			started = maxi(started, shown)
	ok(started == 0 and most == 0, "schnell vorbeigefahren: kein Raum entsteht (%d, mit Leuten %d)" % [started, most])
	pl.set_physics_process(true)


# ------------------------------------------------------------------------------------------------ Alle Läden

func part_all() -> void:
	var part := [1, 1]
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--teil="):
			part = Array(String(a).trim_prefix("--teil=").split("/")).map(func(s: String) -> int: return int(s))
	print("Alle Läden, Teil %d von %d" % part)
	await start_game("shops", {"nopatrol": "1"})
	var pl = main.player
	var map: RID = main.get_world_3d().navigation_map
	var i := 0
	var slow := [0.0, ""]
	var pick := OS.get_environment("LADEN")                     # nur Läden, deren Kennung das enthält
	for id: String in sys.rooms:
		if pick != "" and not Array(pick.split(",")).any(func(q: String) -> bool: return id.contains(q)):
			continue
		i += 1
		if i % part[1] != part[0] % part[1]:
			continue
		var r := room(id)
		var bad: Array = []
		for h: float in [12.0, 19.0, 22.0, 9.0]:
			set_time(h, 2, 3)
			if sys.open_now(r.place):
				break
		stand_before(id, 5.0)
		pl.set_physics_process(false)
		if not await wait_real(func() -> bool: return r.is_up()):
			ok(false, "%s: Raum entsteht nicht" % id)
			continue
		pl.set_physics_process(true)
		for s: String in r.step_ms:
			if float(r.step_ms[s]) > float(slow[0]):
				slow = [float(r.step_ms[s]), "%s %s" % [id, s]]
		# Verkäufer an seinem Platz, Theke von der Tür aus zu Fuß zu erreichen
		if not is_instance_valid(r.place.clerk) or r.to_room(r.place.clerk.global_position).distance_to(r.info["clerk"]) > 0.6:
			bad.append("Verkäufer nicht an seinem Platz")
		var space = main.get_world_3d().direct_space_state
		var hz: float = float(r.plan["d"]) * 0.5
		var counter: Vector3 = r.to_room(r.place.counter_pos)
		var front := Vector3(float(r.plan["door_x"]), 0.1, hz - 0.6)
		var way: PackedVector3Array = r.grid.path(space, front, Vector3(counter.x, 0.1, counter.z) + Vector3(sin(r.info["counter_yaw"]), 0, cos(r.info["counter_yaw"])) * 0.8, pl.global_position.y)
		if way.is_empty() or r.to_room(way[way.size() - 1]).distance_to(counter) > 1.9:
			bad.append("kein Weg zur Theke (%s, Ziel %s)" % ["leer" if way.is_empty() else str(r.to_room(way[way.size() - 1]).snappedf(0.1)), counter.snappedf(0.1)])
		if OS.has_environment("RASTER"):
			_print_grid(r)
		for st: Dictionary in r.info.get("stations", []):
			var found := false
			for k in 9:                                       # so weit reicht der Griff mit E, auch schräg von der Seite
				var a: float = float(st["yaw"]) + [0.0, -0.8, 0.8][k % 3]
				var at: Vector3 = st["pos"] + Vector3(sin(a), 0, cos(a)) * [0.7, 1.0, 1.4][floori(k / 3.0)]
				found = found or RoomPlan.contains(r.plan, at.x, at.z) and not r.grid.path(space, front, Vector3(at.x, 0.1, at.z), 0.0).is_empty()
			if not found:
				bad.append("Regal bei %s nicht zu erreichen" % (st["pos"] as Vector3).snappedf(0.1))
		# Beamte und Fliehende: Weg von der Straße in den Raum
		var goal: Vector3 = r.global_transform * RoomPlan.way_end(r.plan)
		var from_street: Vector3 = load("res://scripts/nav_points.gd").closest(map, r.door_at(5.0))
		var nav: PackedVector3Array = NavigationServer3D.map_get_path(map, from_street, goal, true, 3)
		if nav.is_empty() or nav[nav.size() - 1].distance_to(goal) > 0.6:
			bad.append("kein Weg für Beamte (%s)" % ("leer" if nav.is_empty() else str(r.to_room(nav[nav.size() - 1]).snappedf(0.1))))
		# Wände dicht
		var holes := 0
		for k in 32:
			var a := TAU * float(k) / 32.0
			var from: Vector3 = r.global_transform * Vector3((r.info["middle"] as Vector2).x, 2.72 if k % 2 == 0 else 1.9, (r.info["middle"] as Vector2).y)
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0, sin(a)) * 14.0, 1))
			if hit.is_empty() or not r.holds(hit["position"], 0.4) and absf(r.to_room(hit["position"]).x - float(r.plan["door_x"])) > 6.0:
				holes += 1
		if holes > 4:
			bad.append("Wände offen (%d)" % holes)
		# hinein und hinaus mit W
		stand_before(id, 1.7)
		await frames(3)
		if not await walk(func() -> bool: return r.to_room(pl.global_position).z < hz - 0.8, 150):
			bad.append("hinein geht es nicht (bis %s)" % (r.to_room(pl.global_position) - Vector3(float(r.plan["door_x"]), 0, hz)).snappedf(0.1))
			for k in pl.get_slide_collision_count():
				var sc: KinematicCollision3D = pl.get_slide_collision(k)
				var own: Node3D = sc.get_collider_shape() as Node3D
				print("    stößt an %s bei %s, Form %s" % [sc.get_collider(), r.to_room(sc.get_position()).snappedf(0.01), r.to_room(own.global_position).snappedf(0.01) if own != null else ""])
			for q in _touching(space, pl):
				print("    dort (Höhe %.2f): " % (pl.global_position.y - r.global_position.y), q)
		elif sys.current_shop() != r.place:
			await frames(3)
			if sys.current_shop() != r.place:
				bad.append("drinnen, gilt aber nicht als im Laden")
		pl.rotation.y += PI
		if bad.is_empty() and not await walk(func() -> bool: return r.to_room(pl.global_position).z > hz + 1.1, 180):
			bad.append("hinaus geht es nicht")
		ok(bad.is_empty(), "%s (%.1f × %.1f m)%s" % [id, float(r.plan["w"]), float(r.plan["d"]), "" if bad.is_empty() else ": " + ", ".join(bad)])
	print("    längster Schritt %.1f ms (%s)" % slow)


## Raster des Raums als Text (Umgebungsvariable RASTER=1): # gesperrt, . frei, T Tür.
func _print_grid(r: Node) -> void:
	var g = r.grid
	var reg: Rect2i = g._astar.region
	print("    Boden %.2f, Gehweg %.2f, Tür %.2f breit bei %.2f" % [r.plan["y"], r.place.door_pos.y - 0.1, r.plan["door_w"], r.plan["door_x"]])
	for z in reg.size.y:
		var line := "    "
		for x in reg.size.x:
			var c := Vector2i(x, z)
			line += "#" if g._astar.is_point_solid(c) else ("T" if z == reg.size.y - 1 and absf(g._center(c).x - float(r.plan["door_x"])) < 0.5 else ".")
		print(line)


## Was den Spieler gerade berührt (für die Meldung, wenn er nicht hineinkommt).
func _touching(space: PhysicsDirectSpaceState3D, pl: Node3D) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := CapsuleShape3D.new()
	ball.radius = 0.45
	ball.height = 1.5
	q.shape = ball
	q.transform = Transform3D(Basis(), pl.global_position + Vector3(0, 1.0, 0) - pl.global_basis.z * 0.1)
	q.exclude = [(pl as CollisionObject3D).get_rid()]
	return space.intersect_shape(q).map(func(h: Dictionary) -> String: return "%s (%s)" % [(h["collider"] as Node).get_path(), (h["collider"] as CollisionObject3D).shape_owner_get_owner((h["collider"] as CollisionObject3D).shape_find_owner(h["shape"]))])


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
