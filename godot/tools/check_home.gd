extends SceneTree
## Prüft die eigene Wohnung (Auftrag 56):  godot --headless --path godot --script tools/check_home.gd
## Läuft wirklich von der Straße durch Tor, Hof, Haustür und Flur in alle drei Räume und zurück (Tasten, Kollision), fährt einen Wagen durchs
## Tor, prüft Türen gegen Einklemmen, Schlafen, Speichern und Laden, Lager, Waffenkiste, Kleidung, Aufwachen und Fahndung.
## `-- --nur=weg,auto,…` wählt Teile. Exit-Code 1 bei Fehlern.

var main: Node
var GS: Node
var EV: Node
var sys: Node
var pl: Node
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


func secs(t: float) -> void:
	await create_timer(t, true, true).timeout


func new_main(args: Dictionary) -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	await frames(3)
	sys = main.systems.get("home")
	pl = main.player


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_home_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.substr(6).split(",", false)
	var sim := {"systems": "home,deal,crime,wanted,finds,life,game,cheats", "nocustomers": "1", "new": "1", "nopatrol": "1"}
	await new_main(sim)
	ok(sys != null and sys.root != null, "System home läuft, die Baulücke ist in der Karte")
	if sys == null or sys.root == null:
		quit(1)
		return
	ok(pl.global_position.distance_to(main.spawn_point) < 3.0, "Prüfläufe beginnen weiter am Platz")
	ok(sys.state == "none", "Weit weg sind die Räume nicht gebaut")
	for part: Array in [["weg", part_walk], ["tuer", part_doors], ["auto", part_car], ["netz", part_nav], ["dinge", part_things], ["schlaf", part_sleep],
			["fahndung", part_wanted], ["stand", part_save], ["start", part_start]]:
		if only.is_empty() or only.has(part[0]):
			print(String(part[0]).to_upper())
			await (part[1] as Callable).call()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Läuft mit der Vorwärtstaste auf den lokalen Punkt zu. Gibt zurück, ob er (auf `reach` Meter) erreicht wurde.
func walk(target: Vector2, reach := 0.3, limit := 9.0) -> bool:
	var t := 0.0
	Input.action_press("move_forward")
	var good := false
	while t < limit:
		var p: Vector3 = sys.to_local(pl.global_position)
		var to := target - Vector2(p.x, p.z)
		if to.length() < reach:
			good = true
			break
		pl.rotation.y = sys.yaw_to(to)
		await physics_frame
		t += 1.0 / 60.0
	Input.action_release("move_forward")
	await frames(2)
	if not good:
		print("         stecken geblieben bei ", sys.to_local(pl.global_position), " auf dem Weg nach ", target, " an ", touching())
	return good


## Was den Spieler gerade berührt (für die Fehlersuche)
func touching() -> Array:
	var out := []
	for i in pl.get_slide_collision_count():
		var c: KinematicCollision3D = pl.get_slide_collision(i)
		if absf(c.get_normal().y) < 0.7:
			out.append("%s (%s)" % [c.get_collider().name if c.get_collider() != null else "?", sys.to_local(c.get_position())])
	return out


## Schaut auf ein Ding und drückt E darauf (über den Strahl des Spielers).
func use(target: Vector3) -> String:
	var p: Vector3 = sys.to_local(pl.global_position)
	var to := target - p
	pl.rotation.y = sys.yaw_to(Vector2(to.x, to.z))
	pl.pitch = atan2(to.y - 1.62, Vector2(to.x, to.z).length())
	await frames(4)
	var hint: String = pl.focus
	if hint != "" and pl.focus_target != null:
		main._on_interact(pl.focus_target)
	return hint


func wait_door(door: Node, limit := 8.0) -> void:
	var t := 0.0
	while door != null and (door.moving() or door.is_physics_processing()) and t < limit:
		await physics_frame
		t += 1.0 / 60.0


func part_walk() -> void:
	var gx: float = sys.home["gate_x"]
	var fz: float = sys.foot_z()
	sys.put_player(Vector3(gx - 3.0, 0.3, fz), Vector2(1, 0))
	pl.input_enabled = true
	await frames(20)
	await walk(Vector2(gx - 1.2, fz))
	await walk(Vector2(gx + 1.0, fz), 0.3, 1.2)
	ok(sys.to_local(pl.global_position).x < gx, "Das geschlossene Tor hält auf")
	var h := await use(Vector3(gx, 1.2, fz + 0.1))
	ok(h.contains("Tor öffnen"), "Hinweis am Tor: „%s“" % h)
	await wait_door(sys.foot)
	ok(sys.foot.is_open and not sys.wide.is_open, "Nur die Türe im Tor ist offen")
	ok(await walk(Vector2(gx + 2.0, fz + 0.2)), "Durch die Türe im Tor gelaufen")
	var start: Vector3 = pl.global_position
	ok(await walk(Vector2(-4.0, 6.6), 0.3, 12.0), "Durch die Einfahrt in den Hof gelaufen")
	ok(await walk(Vector2(10.0, 6.0), 0.3, 12.0) and await walk(Vector2(18.3, 2.8), 0.3, 9.0), "Quer über den Hof")
	var n := 0
	while sys.state != "ready" and n < 400:
		await physics_frame
		n += 1
	ok(sys.state == "ready", "Die Räume sind gebaut (%d Bilder gewartet)" % n)
	ok(await walk(Vector2(19.25, 0.9)), "Vor der Haustür")
	print("         Weg vom Tor bis zur Haustür: %.1f m" % start.distance_to(pl.global_position))
	ok(start.distance_to(pl.global_position) >= 10.0, "Man läuft mindestens 10 m durch den Hof")
	h = await use(sys.B.HOUSE_DOOR_AT)
	ok(h.contains("Haustür"), "Hinweis an der Haustür: „%s“" % h)
	await wait_door(sys.house_door)
	ok(await walk(Vector2(19.25, -1.4)), "Ins Treppenhaus gelaufen")
	var up := true                                       # die gebogene Treppe hinauf bis aufs Podest und wieder hinunter
	for u: float in [0.5, 2.0, 4.0, 5.5, 7.0, 8.5, 10.0, 11.5, 13.0, 14.0, 16.0, 18.6]:
		up = up and await walk(HomeStairs.at(u, 1.15))
	var floor_y: float = sys.B.FLOOR_Y
	var high: float = (sys.to_local(pl.global_position)).y - floor_y
	ok(up and absf(high - (HomeStairs.STEPS + 1) * HomeStairs.RISE) < 0.1, "Die gebogene Treppe hinauf aufs Podest (%.2f m)" % high)
	for u: float in [16.0, 14.0, 13.0, 11.5, 10.0, 8.5, 7.0, 5.5, 4.0, 2.0, 0.5]:
		up = up and await walk(HomeStairs.at(u, 1.15))
	ok(up and await walk(Vector2(20.0, -1.42)), "Und wieder hinunter")
	ok(await walk(Vector2(20.3, -1.42)), "Bis zur Wohnungstür rechts")
	h = await use(sys.B.FLAT_DOOR_AT)
	ok(h.contains("Wohnungstür"), "Hinweis an der Wohnungstür: „%s“" % h)
	await wait_door(sys.flat_door)
	ok(await walk(Vector2(22.4, -1.4)), "In der Wohnung")
	await secs(0.3)
	ok(sys.inside and EV.count("home_entered") > 0, "Die Wohnung ist betreten (Ereignis home_entered)")
	ok(await walk(Vector2(23.5, -1.6)) and await walk(Vector2(22.75, -1.9)), "Durchs Zimmer bis vor Bett und Schreibtisch")
	ok(await walk(Vector2(23.9, -1.4)) and await walk(Vector2(24.65, 0.3)), "Vor die Küchentür: rechts neben dem Schrank")
	ok(sys.kitchen_door.is_open, "Sie steht offen wie im Alltag")
	ok(await walk(Vector2(24.65, 1.9)) and await walk(Vector2(24.7, 2.6)), "Küche: durch die Tür, links die Zeile, rechts das Fenster")
	ok(await walk(Vector2(24.6, 3.9)), "Geradeaus bis vor die Badtür gegenüber")
	h = await use(Vector3(24.2, 1.2, 4.6))
	ok(h.contains("Badtür"), "Hinweis an der Badtür: „%s“" % h)
	await wait_door(sys.bath_door)
	ok(await walk(Vector2(24.3, 5.3)), "Im Bad, geradeaus das Waschbecken")
	ok(await walk(Vector2(24.6, 3.9)) and await walk(Vector2(24.7, 2.6)) and await walk(Vector2(24.65, 1.9)) and await walk(Vector2(24.65, 0.3)), "Zurück durch die Küche")
	ok(await walk(Vector2(22.5, -1.4)) and await walk(Vector2(20.3, -1.42)) and await walk(Vector2(19.25, -1.2)) and await walk(Vector2(19.25, 1.3)) and await walk(Vector2(18.3, 2.8))
			and await walk(Vector2(10.0, 6.0), 0.3, 12.0) and await walk(Vector2(-4.0, 6.4), 0.3, 12.0) and await walk(Vector2(gx + 2.0, fz + 0.2), 0.3, 12.0) and await walk(Vector2(gx - 1.5, fz)), "Den ganzen Weg zurück auf die Straße")
	await secs(0.3)
	ok(not sys.inside and EV.count("home_left") > 0, "Die Wohnung ist verlassen (Ereignis home_left)")


func part_doors() -> void:
	sys.build_now()
	var gx: float = sys.home["gate_x"]
	for e: Array in [[sys.foot, Vector2(gx, sys.foot_z()), Vector2(1, 0)], [sys.wide, Vector2(gx, 7.45), Vector2(1, 0)], [sys.house_door, Vector2(19.25, -0.4), Vector2(0, 1)],
			[sys.flat_door, Vector2(21.36, -1.42), Vector2(1, 0)], [sys.kitchen_door, Vector2(24.65, 1.18), Vector2(0, 1)], [sys.bath_door, Vector2(24.34, 4.62), Vector2(0, 1)]]:
		var door: Node = e[0]
		var stuck := 0
		# An neun Stellen rund um die Tür stehen, sie auf- und zuwerfen, danach wegkommen
		for i in 9:
			door.set_open(false, true)
			var side := (i % 3 - 1) * 0.55
			var c: Vector2 = e[1] + (e[2] as Vector2) * side + Vector2(-(e[2] as Vector2).y, (e[2] as Vector2).x) * (int(i / 3.0) - 1) * 0.3
			sys.put_player(Vector3(c.x, 0.2, c.y), e[2])
			await frames(3)
			door.set_open(true)
			await frames(25)
			door.set_open(false)
			await frames(90)
			var p0: Vector3 = pl.global_position
			var free := false
			for d: Vector3 in [Vector3(0.3, 0, 0), Vector3(-0.3, 0, 0), Vector3(0, 0, 0.3), Vector3(0, 0, -0.3)]:
				if not pl.test_move(Transform3D(pl.global_transform.basis, p0 + Vector3(0, 0.05, 0)), sys.root.global_transform.basis * d):
					free = true
			if not free:
				# Eng (Bad), aber nicht gefangen: Tür auf und wirklich hinausgehen
				door.set_open(true)
				await frames(60)
				var out: Vector2 = e[1] - (e[2] as Vector2) * 1.0
				if not await walk(out):
					stuck += 1
					print("         fest bei ", sys.to_local(p0), " gestellt ", c, " Tür ", door.angle)
		ok(stuck == 0, "%s klemmt niemanden ein (%d von 9 Stellungen fest)" % [door.title, stuck])
		sys.put_player(Vector3(8.0, 0.3, 6.0), Vector2(1, 0))
		await frames(2)
		door.set_open(false, true)
		await frames(3)
		door.set_open(true)
		await wait_door(door)
		var opened: bool = door.is_open
		door.set_open(false)
		await wait_door(door)
		ok(opened and not door.is_open and not door._shape.disabled, "%s geht ganz auf und wieder zu und ist dann fest" % door.title)
	# Steht jemand in der Tür, fällt sie nicht zu
	sys.house_door.set_open(true, true)
	sys.put_player(Vector3(19.25, 0.2, -0.55), Vector2(0, 1))
	await frames(5)
	sys.house_door.set_open(false)
	await frames(120)
	ok(absf(sys.house_door.angle) > 0.5, "Die Haustür wartet, solange jemand im Weg steht")


func _drive(v: Node, target: Vector2, limit: float) -> bool:
	var t := 0.0
	while t < limit:
		var p: Vector3 = sys.to_local(v.global_position)
		var to := target - Vector2(p.x, p.z)
		if to.length() < 1.2:
			v.test_input = Vector2(0, 0)
			return true
		var f: Vector3 = sys.root.global_transform.basis.inverse() * (-v.global_transform.basis.z)
		var err := wrapf(atan2(to.y, to.x) - atan2(f.z, f.x), -PI, PI)
		var speed: float = v.forward_speed()
		v.test_input = Vector2(0.45 if speed < 3.5 else 0.0, clampf(-err * 1.6, -1.0, 1.0) * steer_sign)
		await physics_frame
		t += 1.0 / 60.0
	print("         Wagen steht bei ", sys.to_local(v.global_position), " Ziel ", target)
	return false


var steer_sign := 1.0


func part_car() -> void:
	var gx: float = sys.home["gate_x"]
	sys.set_gate(false)
	await wait_door(sys.wide)
	for model: String in ["kombi", "van"]:
		var xf: Transform3D = sys.root.global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(gx - 5.6, 0.14, 6.8))
		var v: Node = main.spawn_vehicle(model, Color(0.2, 0.3, 0.5), xf)
		await frames(50)
		main.enter_vehicle(v)
		await secs(0.4)
		var before: float = v.damage
		await frames(30)
		ok(sys.wide.want_open, "%s: Das Tor geht vor dem Auto von selbst auf" % model)
		await wait_door(sys.wide)
		var good := await _drive(v, Vector2(gx + 3.0, 6.8), 14.0)
		if not good:
			steer_sign = -steer_sign
			v.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0))
			v.linear_velocity = Vector3.ZERO
			await frames(30)
			good = await _drive(v, Vector2(gx + 3.0, 6.8), 14.0)
		ok(good, "%s passt durchs Tor" % model)
		ok(await _drive(v, Vector2(-7.5, 6.8), 14.0) and await _drive(v, Vector2(2.0, 6.6), 14.0), "%s steht im Hof" % model)
		v.test_brake = 1.0
		await frames(90)
		ok(v.damage - before < 1.0, "%s: ohne Schramme (Schaden %.1f)" % [model, v.damage - before])
		ok(sys.yard_vehicles().has(v), "%s zählt als Auto im Hof" % model)
		main.exit_vehicle()
		await frames(10)
		var p: Vector3 = sys.to_local(pl.global_position)
		ok(sys.in_lot(p), "Aussteigen im Hof geht (%.1f, %.1f)" % [p.x, p.z])
		v.test_brake = 0.0
		if model == "kombi":
			v.queue_free()
			await frames(3)
	# Tor fällt nach der Durchfahrt wieder zu
	sys.put_player(Vector3(18.0, 0.3, 6.0), Vector2(1, 0))
	await secs(8.0)
	ok(not sys.wide.want_open, "Das Tor geht nach der Durchfahrt wieder zu")


## Vom Gehweg des eigenen Blocks aus: Das Netz der Stadt endet am Bordstein (auch ohne die Wohnung), nur Übergänge verbinden manche Blöcke.
func part_nav() -> void:
	await frames(30)
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var gx: float = sys.home["gate_x"]
	var street: Vector3 = NavigationServer3D.map_get_closest_point(map, sys.to_world(Vector3(gx - 1.3, 0.14, -14.0)))
	# Die Karte wird nebenher neu gebaut (async): warten, bis der Hof dazugehört
	var yard: Vector3 = sys.to_world(Vector3(8.0, 0.16, 6.0))
	var n := 0
	while NavigationServer3D.map_get_closest_point(map, yard).distance_to(yard) > 0.5 and n < 1500:
		await physics_frame
		n += 1
	print("         Hof steht nach %d Bildern in der Karte" % n)
	for e: Array in [["Hof", Vector3(8.0, 0.16, 6.0)], ["Treppenhaus", Vector3(19.25, 0.16, -2.0)], ["Zimmer", Vector3(23.2, 0.16, -1.2)], ["Küche", Vector3(24.7, 0.16, 3.0)], ["Bad", Vector3(24.65, 0.16, 5.2)]]:
		var goal: Vector3 = sys.to_world(e[1])
		var path := NavigationServer3D.map_get_path(map, street, goal, true)
		var d := path[path.size() - 1].distance_to(goal) if path.size() > 0 else 99.0
		ok(d < 0.6, "Weg der Figuren von der Straße bis: %s (Rest %.2f m, %d Punkte)" % [e[0], d, path.size()])


func part_things() -> void:
	sys.go_inside()
	await frames(10)
	var deal: Node = main.systems.get("deal")
	GS.stock = {"Gras": 40} if not GS.stock.has("Gras") else GS.stock
	var sort: String = GS.stock.keys()[0]
	GS.stock[sort] = 40
	ok(deal.stashes.has("home"), "Das Versteck ist angemeldet")
	ok(deal.stash_put("home", sort, 30) == 30 and GS.grams_of(sort) == 10, "30 g ins Versteck gelegt")
	ok(deal.stash_take("home", sort, 10) == 10, "10 g wieder herausgenommen")
	sys.put_player(Vector3(24.7, 0.2, -0.8), Vector2(1, 0))
	await frames(4)
	var h := await use(Vector3(25.5, 1.2, -0.8))
	ok(h.contains("Versteck") and main.menus.is_open(), "Am Schrank öffnet E das Lager („%s“)" % h)
	main.menus.close()
	for e: Array in [["Bett", Vector2(24.0, -2.0), Vector3(24.7, 0.6, -3.2)], ["Computer", Vector2(22.9, -2.5), Vector3(21.75, 0.95, -3.1)], ["Klamotten", Vector2(23.9, -1.6), Vector3(24.7, 0.25, -2.05)],
			["Waffenkiste", Vector2(23.3, -2.75), Vector3(23.2, 0.45, -3.75)]]:
		sys.put_player(Vector3(e[1].x, 0.2, e[1].y), Vector2(1, 0))
		await frames(4)
		h = await use(e[2])
		await process_frame
		if h == "":
			print("         Blick trifft: ", pl.ray.get_collider(), " von ", sys.to_local(pl.global_position), " an ", touching())
		ok(h.contains(e[0]) and main.menus.is_open(), "%s öffnet sein Fenster („%s“)" % [e[0], h])
		main.menus.close()
	var pc: Node = load("res://scripts/home/home_pc.gd").new(sys)
	root.add_child(pc)
	for i in 4:
		pc.show_page(i)
		ok(pc._list.get_child_count() > 0, "Computer: Seite %d zeigt etwas" % i)
	pc.queue_free()
	sys.set_music(1)
	ok(sys._music.playing, "Musik läuft am Computer")
	sys.set_music(-1)
	# Kühlschrank, Pfand, Licht, Waschbecken
	GS.health = 40.0
	sys.put_player(Vector3(24.5, 0.2, 1.95), Vector2(-1, 0))
	await frames(4)
	h = await use(Vector3(23.75, 1.0, 1.65))
	ok(h.contains("Kühlschrank") and GS.health > 60.0, "Kühlschrank gibt Gesundheit (%d)" % int(GS.health))
	sys.eat()
	sys.eat()
	ok(not sys.eat(), "Nach drei Mahlzeiten ist er leer")
	GS.day += 1
	ok(sys.meals_left() == 3, "Am nächsten Tag ist wieder etwas da")
	var finds: Node = main.systems.get("finds")
	var n: int = finds.pfand.size()
	sys.put_player(Vector3(22.9, 0.2, -0.9), Vector2(-1, 1))
	await frames(4)
	h = await use(Vector3(21.95, 0.3, -0.05))
	ok(h.contains("Pfandflasche") and finds.pfand.size() == n + 1, "Pfandflasche eingesammelt („%s“)" % h)
	ok(not sys.take_bottle(sys.bottles_taken[0]), "Dieselbe Flasche gibt es nicht zweimal")
	sys.put_player(Vector3(22.5, 0.2, -1.9), Vector2(-1, 0))
	await frames(4)
	h = await use(Vector3(21.42, 1.3, -2.15))
	if h == "":
		print("         Blick trifft: ", pl.ray.get_collider(), " von ", sys.to_local(pl.global_position), " Menü: ", main.menus.kind, " Eingabe: ", pl.input_enabled)
	ok(h.contains("Licht") and not sys.lights_on["room"] and not sys._lights["room"][0].visible, "Lichtschalter macht das Zimmer dunkel („%s“)" % h)
	sys.switch_light("room")
	ok(sys._lights["room"][0].visible, "und wieder hell")
	var shadows := 0
	for l: Node in sys.rooms.find_children("*", "Light3D", true, false):
		if l.shadow_enabled:
			shadows += 1
	ok(shadows <= 2, "Höchstens zwei Lampen mit Schatten (%d)" % shadows)
	# Waffen
	var arm: Node = main.systems["crime"].armory
	arm.give("pistol", 5, 20)
	arm.draw("pistol")
	ok(sys.put_weapon("pistol") and not arm.has_weapon("pistol") and arm.current == "fists", "Pistole abgelegt")
	ok(sys.take_weapon("pistol") and int(arm.ammo["pistol"]["mag"]) == 5, "und mit fünf Schuss im Magazin wieder genommen")
	# Dusche und Kleidung
	EV.send("player_bloody", {"amount": 1.0})
	ok(sys.bloody, "Blut an den Klamotten gemerkt")
	sys.put_player(Vector3(24.45, 0.2, 5.4), Vector2(1, 0))
	await frames(4)
	h = await use(Vector3(25.9, 1.35, 5.45))
	ok(h.contains("Duschen"), "Dusche vom Waschbecken aus erreichbar („%s“)" % h)
	await secs(3.4)
	ok(not sys.bloody and pl.input_enabled and not sys.busy, "Nach der Dusche ist das Blut ab")
	await sys.change("schwarz")
	ok(sys.outfit == "schwarz" and pl.hands.look["sleeve"].v < 0.2, "Umgezogen, die Ärmel sind schwarz")


func part_sleep() -> void:
	sys.go_inside()
	GS.hour = 22.0
	main.day_night.load_from_state()
	GS.health = 30.0
	var day: int = GS.day
	ok(absf(sys.hours_until(7.5) - 9.5) < 0.01, "Bis zum Morgen sind es 9,5 Stunden")
	ok(await sys.sleep(sys.hours_until(7.5)), "Geschlafen")
	ok(GS.day == day + 1 and absf(GS.hour - 7.5) < 0.2, "Es ist der nächste Morgen (%s)" % GS.clock_text())
	ok(GS.health >= 99.0, "Ausgeschlafen und gesund")
	ok(GS.has_save() and pl.input_enabled, "Gespeichert, die Steuerung ist zurück")
	await secs(2.8)
	ok(sys.in_flat(sys.to_local(pl.global_position)) and pl.down_t < 0.05, "Steht neben dem Bett")
	ok(await walk(Vector2(22.7, -1.4)), "und kann loslaufen")


func part_wanted() -> void:
	var w: Node = main.systems.get("wanted")
	sys.go_inside()
	await secs(0.3)
	ok(w._in_shop, "Die Fahndung weiß: Der Spieler ist drin")
	main.patrol.enabled = true
	main.patrol.chasing = true
	ok(sys.sleep_block() != "" and not await sys.sleep(2.0), "Mit Beamten im Nacken wird nicht geschlafen: „%s“" % sys.sleep_block())
	main.patrol.chasing = false
	main.patrol.last_seen = false
	main.patrol.enabled = false
	sys.level = 2
	sys.seen_t = 3.0
	ok(sys.sleep_block() != "", "Kurz nach der letzten Sichtung auch nicht")
	sys.seen_t = 60.0
	ok(sys.sleep_block() == "", "Später schon")
	sys.level = 0
	w.heat = 60.0
	w._update_level()
	w._set_description(w.signature())
	ok(w.matches_description() and w.level > 0, "Gesucht (Stufe %d) nach dem jetzigen Aussehen" % w.level)
	await sys.change("trainer" if sys.outfit != "trainer" else "regen")
	ok(not w.matches_description() and w.heat < 60.0, "Nach dem Umziehen passt die Beschreibung nicht mehr (%s)" % w.signature()["text"])
	var h0: float = w.heat
	await sys.shower()
	ok(w.heat < h0, "Dusche: Fahndung sinkt etwas (%.0f auf %.0f)" % [h0, w.heat])
	await sys.sleep(9.0)
	ok(w.level == 0, "Nach einer Nacht ist die Fahndung vorbei")
	# Beamte öffnen die Türen
	sys.house_door.set_open(false, true)
	main.patrol.enabled = true
	main.patrol.chasing = true
	var cop: Node = main.patrol.officers[0]
	main.patrol.search_left = 30.0
	cop.global_position = sys.to_world(Vector3(19.25, 0.2, 0.9))
	await frames(12)
	ok(sys.house_door.want_open, "Ein Beamter auf deiner Spur macht sich die Haustür auf")
	main.patrol.reset()
	main.patrol.enabled = false


func part_save() -> void:
	sys.go_inside()
	sys.outfit = "regen"
	sys.lights_on["kitchen"] = false
	sys.station = 2
	sys.rack = {"bat": {"mag": 0, "wear": 2}}
	for v: Node in sys.yard_vehicles():
		v.queue_free()
	await frames(3)
	main.spawn_vehicle("limousine", Color(0.6, 0.1, 0.1), sys.root.global_transform * Transform3D(Basis(Vector3.UP, 0.4), Vector3(8.0, 0.14, 8.0)))
	await frames(40)
	var where: Vector3 = sys.to_local(pl.global_position)
	main.systems["deal"].stash_put("home", String(GS.stock.keys()[0]), 5)
	ok(sys.save_here(), "In der Wohnung gespeichert")
	var text := FileAccess.get_file_as_string(GS.save_path)
	ok(text.contains("limousine"), "Der Wagen im Hof steht im Spielstand")
	await new_main({"systems": "home,deal,crime,wanted,finds,life,game", "nocustomers": "1", "nopatrol": "1"})
	ok(sys.to_local(pl.global_position).distance_to(where) < 0.4, "Nach dem Laden steht man wieder in der Wohnung")
	await frames(40)
	ok(pl.global_position.y > 0.0 and pl.is_on_floor(), "auf festem Boden (Räume sofort gebaut: %s)" % sys.state)
	ok(sys.outfit == "regen" and not sys.lights_on["kitchen"] and sys.station == 2 and int(sys.rack["bat"]["wear"]) == 2, "Outfit, Licht, Musik und Waffenkiste sind geblieben")
	var cars: Array = sys.yard_vehicles()
	ok(cars.size() == 1 and cars[0].model_name == "limousine" and sys.to_local(cars[0].global_position).distance_to(Vector3(8.0, 0.3, 8.0)) < 1.0, "Der Wagen steht wieder im Hof (%d)" % cars.size())
	ok(not main.systems["deal"].stash_items("home").is_empty(), "Die Ware liegt noch im Versteck")


func part_start() -> void:
	GS.delete_save()
	GS.reset()
	await new_main({"systems": "home,deal,crime,wanted,finds,life,game", "nocustomers": "1", "nopatrol": "1", "new": "1", "home": "1"})
	ok(sys.in_flat(sys.to_local(pl.global_position)), "Ein neues Spiel beginnt in der Wohnung")
	ok(absf(GS.hour - 8.0) < 0.2 and pl.down_t > 0.4, "morgens, liegend (%s)" % GS.clock_text())
	await secs(4.6)
	ok(pl.input_enabled and pl.down_t < 0.05 and main.hud.fade_rect.color.a < 0.05, "Aufgestanden, Blende weg, Steuerung da")
	ok(await walk(Vector2(22.7, -1.4)) and await walk(Vector2(22.2, -1.42)), "Vom Bett bis zur Wohnungstür")
	# Aufgeben und Festnahme
	sys.put_player(Vector3(-30.0, 0.3, 6.0), Vector2(1, 0))
	pl.global_position = main.spawn_point
	await frames(10)
	GS.hurt(999.0)
	await secs(1.5)
	GS.give_up()
	await secs(6.5)
	ok(sys.in_flat(sys.to_local(pl.global_position)) and pl.is_on_floor(), "Nach dem Aufgeben wacht man zu Hause auf")
	pl.global_position = main.spawn_point
	await frames(10)
	GS.arrest()
	await secs(7.0)
	ok(sys.in_flat(sys.to_local(pl.global_position)) and pl.input_enabled, "Nach der Festnahme auch")
	GS.new_game()
	await secs(3.8)
	ok(sys.in_flat(sys.to_local(pl.global_position)) and sys.outfit == "bomber", "Neues Spiel aus dem laufenden Spiel: wieder im Bett, alles auf Anfang")
