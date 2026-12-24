extends SceneTree
## Prüfung von Auftrag 69, Strang F (docs/loses.md): Papier, Wurfliste, Treten und Rollen. Läuft ohne Bild:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_loses.gd -- [--nur=papier,liste,wurf,rollen,flyer,plakat,haufen,geld,hund,kiste,haengen]

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var sent := {}
var only := ""


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func frames(n: int) -> void:
	var goal := Engine.get_physics_frames() + n
	while Engine.get_physics_frames() < goal:
		await process_frame


func want(part: String) -> bool:
	return only == "" or only.split(",").has(part)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_loses_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"loses": "1", "systems": "alltag,loses,finds,actions,shops,life,crime,obstacles,details", "new": "1", "hour": "12", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["loses"]
	ev.on("crime", func(d: Dictionary) -> void: sent["crime"] = int(sent.get("crime", 0)) + 1)
	ok(sys.parts.size() == _balance().PARTS.keys().filter(func(k: String) -> bool: return ResourceLoader.exists(_balance().PARTS[k]["file"])).size(), "alle Teile geladen: %s" % [sys.parts.keys()])
	for part: String in ["papier", "liste", "wurf", "rollen", "flyer", "plakat", "haufen", "geld", "hund", "kiste", "haengen"]:
		if want(part) and has_method("_" + part):
			print(part.capitalize())
			await call("_" + part)
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("loses: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _balance() -> Object:
	return load("res://scripts/loses/loses_balance.gd")


func _wind(v: float) -> void:
	main.systems["life"].set_process(false)
	sys.parts["air"].wind = v


# ------------------------------------------------------------------------------------------------ Papier

func _papier() -> void:
	var p: Node = sys.parts["papers"]
	var air: Node = sys.parts["air"]
	_wind(0.0)
	await frames(200)
	print("  Spitze beim ersten Verteilen: %.0f µs" % sys.peak["papers"])
	sys.peak["papers"] = 0.0
	ok(p.sheets.size() > 50, "um den Spieler liegen Bögen (%d)" % p.sheets.size())
	var kinds := {}
	var low := 0
	for s in p.sheets:
		kinds[s.kind] = true
		if absf(s.pos.y - main.player.global_position.y) > 1.5:
			low += 1
	ok(kinds.size() >= 8, "verschiedene Arten (%d)" % kinds.size())
	ok(low == 0, "alle liegen auf der Straße, keiner auf einem Dach (%d daneben)" % low)
	var lie: int = p.awake.size()
	ok(lie <= 3, "bei Windstille ruht fast alles (%d wach)" % lie)
	ok(main.systems["life"].get_node_or_null("Papier") == null or not main.systems["life"].get_node("Papier").active, "die alten Papier-Teilchen sind aus")
	# Bö
	var before: int = p.stats["lifted"]
	_wind(0.85)
	await frames(240)
	ok(p.stats["lifted"] - before > 25, "im Sturm heben viele ab (%d)" % (p.stats["lifted"] - before))
	ok(p.awake.size() <= int(_balance().AWAKE_MAX[0]) + 40, "die Zahl der Wachen ist begrenzt (%d)" % p.awake.size())
	ok(p.stats["hung"] > 0, "manche bleiben an Wänden und Zäunen hängen (%d)" % p.stats["hung"])
	var bad := 0
	for s in p.sheets:
		if not s.pos.is_finite() or s.pos.y > 40.0 or s.pos.y < -10.0:
			bad += 1
	ok(bad == 0, "keiner ist im Nirgendwo")
	_wind(0.0)
	await frames(500)
	ok(p.awake.size() < 25, "danach kommt es zur Ruhe (%d wach)" % p.awake.size())
	print("  Spitze im Sturm: %.0f µs" % sys.peak["papers"])
	# Regen klebt fest
	for s in p.sheets:
		s.wet = 1.0
	air.wet = 1.0
	air.rain = 0.8
	before = p.stats["lifted"]
	_wind(0.85)
	await frames(120)
	ok(p.stats["lifted"] - before <= 2, "nasses Papier klebt auch im Sturm (%d hoben ab)" % (p.stats["lifted"] - before))
	air.rain = 0.0
	air.wet = 0.0
	_wind(0.0)
	# Druckwelle
	p.clear()
	await frames(120)
	for s in p.sheets:
		s.wet = 0.0
	before = p.stats["lifted"]
	air.blast(main.player.global_position + Vector3(4, 0.4, 0), 1.0)
	await frames(40)
	ok(p.stats["lifted"] - before >= 3, "eine Explosion wirbelt Papier auf (%d)" % (p.stats["lifted"] - before))
	# Fahrtsog und Mitfahren
	var body := AnimatableBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.2)
	cs.shape = box
	cs.position.y = 0.9
	body.add_child(cs)
	main.add_child(body)
	body.global_position = main.player.global_position + Vector3(0, 0, -3)
	var sheet: Object = p.scatter("flyer", body.global_position + Vector3(0, 2.2, 0), Vector3.ZERO, 1, 0.0)[0]
	sheet.age = 1.0
	p._board(sheet, body, Vector3.UP)
	for i in 60:
		body.global_position.x += 0.1
		await physics_frame
	await process_frame
	ok(sheet.state == 4 and absf(sheet.pos.x - body.global_position.x) < 0.6, "ein Blatt auf dem Auto fährt mit")
	sheet.left = 0.0
	await frames(3)
	ok(sheet.state == 1, "und wird irgendwann heruntergeweht")
	body.queue_free()
	await frames(5)
	# Straße gekehrt
	var at: Vector3 = p.sheets[0].pos
	ev.send("street_swept", {"pos": at, "radius": 3.0})
	ok(p.nearest(at, 1.0) == null, "gekehrte Straße ist leer")
	ok(sys.cost["papers"] < 300.0, "Papier kostet unter 0,3 ms (%.0f µs)" % sys.cost["papers"])
	gs.reset_all() if gs.has_method("reset_all") else p.clear()
	await frames(100)
	ok(p.sheets.size() > 30, "nach „Neues Spiel“ liegt wieder Papier (%d)" % p.sheets.size())


# ------------------------------------------------------------------------------------------------ Liste

func _liste() -> void:
	var L := load("res://scripts/loses/throw_list.gd")
	var BB := load("res://scripts/loses/loses_balance.gd")
	var CB := load("res://scripts/actions/carry_balance.gd")
	var bad := []
	for k: String in L.ITEMS:
		var it: Dictionary = L.ITEMS[k]
		for f in ["name", "the", "mass", "damage", "view", "shape", "sound", "breaks", "bounce", "roll", "grip"]:
			if not it.has(f):
				bad.append(k + "." + f)
		if not BB.SOUNDS.has(it.get("sound", "")) or not CB.GRIPS.has(it.get("grip", "")) or not CB.HELD.has(it.get("grip", "")):
			bad.append(k + ": Klang oder Griff")
		if float(it["breaks"]) > 0.0 and not L.MESS.has(it.get("mess", "")):
			bad.append(k + ": bricht ohne Rest")
		if it.has("leaves") and not L.ITEMS.has(it["leaves"]):
			bad.append(k + ": Rest unbekannt")
		var pic: MeshInstance3D = load("res://scripts/actions/throwable.gd").view_of(k)
		if pic.mesh == null:
			bad.append(k + ": kein Bild")
		pic.free()
	ok(bad.is_empty(), "%d kleine Dinge, jede Zeile vollständig %s" % [L.ITEMS.size(), bad])
	bad.clear()
	for k: String in BB.SOUNDS:
		for i in int(BB.SOUNDS[k][0]):
			if not ResourceLoader.exists("res://assets/audio/loses/%s_%d.wav" % [k, i]):
				bad.append("%s_%d" % [k, i])
	ok(bad.is_empty(), "alle Klänge sind da %s" % [bad])
	# Vollständig? Alles, was in der Welt vorkommt, hat eine Zeile
	bad.clear()
	var need := {}
	for p in main.world.placement["props"]:
		need[p["model"]] = "Möbel"
	for k in main.world.placement["shopfront"]["kinds"]:
		need[k] = "Hauswand"
	for k in load("res://scripts/finds/finds_bodies.gd").SPECS:
		need[k] = "Kleinleben"
	for k in load("res://scripts/obstacles/obstacles_balance.gd").STANDS:
		need[k] = "Auslage"
	for k in load("res://scripts/phys_props.gd").FROM_WORLD + ["cone", "aframe", "crate", "fruitcrate"]:
		need[k] = "Gegenstand"
	for k: String in need:
		if not L.WORLD.has(k) and not L.ITEMS.has(k):
			bad.append("%s (%s)" % [k, need[k]])
	ok(bad.is_empty(), "%d Arten in der Welt, alle in der Liste %s" % [need.size(), bad])
	# Stimmt „tragen“ und „fest“?
	var fb := load("res://scripts/finds/finds_bodies.gd")
	var brk: Dictionary = load("res://scripts/obstacles/obstacles_balance.gd").BREAK
	bad.clear()
	for k: String in L.WORLD:
		var how := String(L.WORLD[k]["do"])
		if how == "tragen" and fb.SPECS.has(k) and CB.class_of(float(fb.SPECS[k]["mass"])) == "too_heavy":
			bad.append(k + " ist zu schwer")
		if (how == "brechen") != brk.has(k):
			bad.append(k + " bricht nicht wie angegeben")
		if not BB.SOUNDS.has(L.WORLD[k]["sound"]):
			bad.append(k + " ohne Klang")
	ok(bad.is_empty(), "was man tragen, schieben oder nicht bewegen kann, stimmt mit der Physik überein %s" % [bad])
	bad.clear()
	for k in load("res://scripts/loses/throw_list.gd").LOTS:
		for row in L.LOTS[k]:
			if not L.ITEMS.has(row[0]):
				bad.append(row[0])
	ok(bad.is_empty(), "vor den Läden liegt nur, was es gibt")


# ------------------------------------------------------------------------------------------------ Wurf

func _throw() -> Node:
	return main.systems["actions"].throwing


## Ein freier Platz vor einer gebauten Wand, weit genug weg von allem: [Standpunkt, Wandkörper]
func _lab() -> Array:
	var floor_ := StaticBody3D.new()
	var at: Vector3 = main.player_pos() + Vector3(0, 34, 0)
	for d in [[Vector3(30, 1, 30), Vector3(0, -0.5, 0)], [Vector3(30, 8, 1), Vector3(0, 3.5, -8.5)]]:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = d[0]
		cs.shape = b
		cs.position = d[1]
		floor_.add_child(cs)
	main.add_child(floor_)
	floor_.global_position = at
	return [at, floor_]


func _wurf() -> void:
	var L := load("res://scripts/loses/throw_list.gd")
	var th := _throw()
	var splats: Node = sys.parts["splats"]
	var lab := _lab()
	var at: Vector3 = lab[0]
	await frames(3)
	# Jedes Ding einmal hart gegen die Wand
	var wrong := []
	var i := 0
	for k: String in L.ITEMS:
		var it: Dictionary = L.ITEMS[k]
		if it.has("glide") or k == "cash":
			continue
		splats.clear()
		sys.audio.played.clear()
		var t: Node = th.spawn(k, at + Vector3(-6 + (i % 7) * 2.0, 1.4, -4), Vector3.ZERO, 1)
		i += 1
		t.launch(Vector3(0, 0.6, -14), at, 5)
		await frames(28)
		var gone := not is_instance_valid(t)
		if gone != (float(it["breaks"]) > 0.0):
			wrong.append("%s %s" % [k, "bricht" if gone else "bleibt ganz"])
		if gone and splats.list.is_empty():
			wrong.append(k + " hinterlässt nichts")
		if sys.audio.played.is_empty():
			wrong.append(k + " ist still")
		if not gone:
			t.queue_free()
	ok(wrong.is_empty(), "jedes Ding klingt, bricht und hinterlässt, was in der Liste steht %s" % [wrong])
	var left := 0
	for n in get_nodes_in_group("throwables"):
		if n.kind in ["can", "cup_empty", "paint_empty"] and n.global_position.y > at.y - 3:
			left += 1
			n.queue_free()
	ok(left >= 3, "Dose, Becher und Farbdose bleiben leer liegen (%d)" % left)
	# sanft fallen lassen: ein Ei bricht, eine Tomate nicht
	var soft: Node = th.spawn("tomato", at + Vector3(0, 0.3, 0), Vector3.ZERO)
	await frames(40)
	ok(is_instance_valid(soft), "eine fallen gelassene Tomate bleibt ganz")
	if is_instance_valid(soft):
		soft.queue_free()
	# Fleck am Auto fährt mit
	var car := AnimatableBody3D.new()
	car.add_to_group("vehicles")
	car.collision_layer = 4
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(2, 2, 4)
	cs.shape = b
	cs.position.y = 1.0
	car.add_child(cs)
	main.add_child(car)
	car.global_position = at + Vector3(0, 0, -5)
	await frames(2)
	splats.clear()
	var egg: Node = th.spawn("egg", at + Vector3(0, 1.2, 0), Vector3.ZERO)
	egg.launch(Vector3(0, 0.5, -13), at, 3)
	await frames(25)
	ok(splats.list.size() == 1 and splats.list[0].on == car, "das Ei klebt am Auto")
	car.queue_free()
	await frames(20)
	ok(splats.list.is_empty(), "und verschwindet mit ihm")
	# Leute ärgern sich
	var moods := {}
	var peds := get_nodes_in_group("pedestrians")
	var hurt := 0
	for n in peds.slice(0, 14):
		if n.is_protected() or n.dead:
			continue
		var hp: float = n.health
		var d := {}
		var grab := func(x: Dictionary) -> void:
			if x.get("ped") == n:
				d.merge(x, true)
		ev.on("throwable_hit", grab)
		load("res://scripts/actions/throw_hit.gd").hit_ped(n, "egg", 0.7, 0.0, Vector3(0, 0, -12), n.global_position + Vector3(0, 1.4, 0), n.global_position + Vector3(0, 0, 5), 12.0)
		ev.off("throwable_hit", grab)
		moods[d.get("mood", "nichts")] = int(moods.get(d.get("mood", "nichts"), 0)) + 1
		if n.health < hp:
			hurt += 1
	ok(moods.size() >= 2 and not moods.has("nichts") and hurt == 0, "wer ein Ei abbekommt, reagiert, ohne Schaden %s" % [moods])
	# Obstkiste
	ev.send("prop_crashed", {"kind": "fruitcrate", "pos": at, "vel": Vector3(0, 0, -4), "speed": 6.0, "body": _crate(at + Vector3(4, 0.5, 2))})
	await frames(30)
	var fruit := 0
	for n in get_nodes_in_group("throwables"):
		if n.kind in ["orange", "apple"] and n.global_position.y > at.y - 3:
			fruit += 1
	ok(fruit >= 6, "eine geworfene Obstkiste streut %d Früchte" % fruit)
	# Papierflieger
	var plane: Node = th.spawn("plane", at + Vector3(0, 1.6, 6), Vector3.ZERO)
	plane.launch(Vector3(0, 0.8, -7), at, 1)
	var air := 0
	while is_instance_valid(plane) and air < 400 and plane.global_position.y > at.y + 0.1 and plane.linear_velocity.length() > 0.5:
		air += 1
		await physics_frame
	ok(air > 75, "der Papierflieger gleitet %.1f s" % (air / 60.0))
	# Papier aufheben, falten; Lage im Stapel
	var pl: Node = main.player
	th.carried.clear()
	var sheet: Object = sys.parts["papers"].make("schein20", pl.global_position)
	sheet.value = 20
	var money: float = gs.dirty
	th.take_paper(sheet)
	ok(gs.dirty == money + 20.0 and th.carried.is_empty(), "ein Schein wandert in die Tasche")
	th.take_paper(sys.parts["papers"].make("flyer", pl.global_position))
	await frames(30)
	ok(th.held_kind() == "paper" and pl.hands.carry_key == "paper", "ein Flyer wird zum Knäuel in der Hand")
	th.fold_paper()
	await frames(30)
	ok(th.held_kind() == "plane" and pl.hands.carry_key == "plane", "R faltet einen Flieger daraus")
	th.carried.clear()
	th._refresh_held()
	# Kleckse: Obergrenze
	for k in 80:
		splats.burst("ei", at + Vector3(k * 0.1, 0, 0), Vector3.UP)
	ok(splats.list.size() <= int(_balance().SPLAT_MAX[0]), "höchstens %d Kleckse" % splats.list.size())
	splats.clear()
	(lab[1] as Node).queue_free()


func _crate(at: Vector3) -> Node3D:
	var b: Node3D = main.physprops.make_body("fruitcrate", Transform3D(Basis.IDENTITY, at))
	return b


# ------------------------------------------------------------------------------------------------ Rollen

func _rollen() -> void:
	var th := _throw()
	var roll: Node = sys.parts["rolling"]
	var lab := _lab()
	var at: Vector3 = lab[0]
	await frames(3)
	var far := {}
	for k in ["ball", "can", "orange", "brick"]:
		var t: Node = th.spawn(k, at + Vector3(0, 0.02, 10), Vector3.ZERO, 1)
		if k == "can":
			t.rotation.z = PI * 0.5
			t.global_position.y += 0.05
		await frames(5)
		var from: Vector3 = t.global_position
		t.linear_velocity = Vector3(0, 0, -4)
		await frames(150)
		far[k] = from.distance_to(t.global_position)
		t.queue_free()
	ok(far["ball"] > 5.0 and far["ball"] > far["brick"] * 3.0 and far["can"] > far["brick"], "Ball rollt weit, Dose weniger, Ziegel gar nicht %s" % [far])
	# Gefälle
	var ramp := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(4, 0.2, 14)
	cs.shape = b
	ramp.add_child(cs)
	main.add_child(ramp)
	ramp.global_position = at + Vector3(10, 1.2, 0)
	ramp.rotation.x = deg_to_rad(5)
	await frames(2)
	var o: Node = th.spawn("orange", at + Vector3(10, 1.6, 0), Vector3.ZERO)
	await frames(150)
	ok(o.global_position.distance_to(at + Vector3(10, 1.6, 0)) > 1.5, "eine Orange rollt den Hang hinunter")
	o.queue_free()
	# Tritt
	var pl: Node = main.player
	var ball: Node = th.spawn("ball", pl.global_position + Vector3(0, 0.02, -0.5), Vector3.ZERO)
	await frames(3)
	var n0: int = roll.kicked
	roll._kick(pl.global_position, Vector3(0, 0, -5))
	ok(roll.kicked == n0 + 1 and ball.linear_velocity.length() > 5.0, "der Fuß schießt den Ball (%.1f m/s)" % ball.linear_velocity.length())
	# Tauben
	var birds: Node = sys.parts["birds"]
	var pig: Node = birds._pigeons()
	var bread: Node = th.spawn("bread", at + Vector3(-6, 0.02, 4), Vector3.ZERO)
	bread.thrown = true
	await frames(20)
	for pg in pig.birds.slice(0, 4):
		pg.mode = 0
		pg.crow = false
		pg.pos = bread.global_position + Vector3(2.0, 0, 0.3)
	var ate := 0
	while ate < 60 and pig.birds[0].pos.distance_to(bread.global_position) > 0.3:
		ate += 1
		birds._feed(bread, pig)
		for pg in pig.birds.slice(0, 4):
			pg.pos += Vector3(pg.walk_dir.x, 0, pg.walk_dir.y) * 0.1
	ok(ate < 60, "ein Brötchen lockt Tauben an")
	birds._on_landed({"kind": "stone", "pos": pig.birds[0].pos})
	ok(birds.scared > 0, "ein Stein daneben verscheucht sie (%d)" % birds.scared)
	bread.queue_free()
	# Zurückspielen
	var ped: Node = null
	for n in get_nodes_in_group("pedestrians"):
		if n.state in [0, 1, 6] and not n.is_protected() and n.role != "officer" and n.global_position.distance_to(pl.global_position) > 5.0:
			ped = n
			break
	var back := 0
	for k in 12:
		if ped == null:
			break
		ball.global_position = ped.global_position + Vector3(0.4, 0.05, 0)
		ball.linear_velocity = Vector3(3, 0, 0)
		ball.remove_meta("pass") if ball.has_meta("pass") else null
		back = roll.returned
		roll._maybe_return(ball, pl.global_position)
		if roll.returned > back:
			var way: Vector3 = pl.global_position - ped.global_position
			ok(ball.linear_velocity.normalized().dot(Vector3(way.x, 0, way.z).normalized()) > 0.8, "ein Passant spielt den Ball zurück")
			break
	ok(roll.returned > 0, "das passiert auch (%d)" % roll.returned)
	ball.queue_free()
	var can: Node = th.spawn("can", pl.global_position + Vector3(0, 0.02, -1), Vector3.ZERO)
	roll.squash(can)
	ok(can.has_meta("platt"), "überrollte Dosen sind platt")
	can.queue_free()
	ramp.queue_free()
	(lab[1] as Node).queue_free()
	# Fundorte
	var lots: Node = sys.parts["lots"]
	var t0 := Time.get_ticks_usec()
	lots._plan()
	print("  Kosten Tagesplan: %d µs" % (Time.get_ticks_usec() - t0))
	for k in ["egg", "tomato", "pot", "paint", "can", "ball"]:
		t0 = Time.get_ticks_usec()
		var probe: Node = load("res://scripts/actions/throwable.gd").create(k, 0)
		print("  Kosten %s bauen: %d µs" % [k, Time.get_ticks_usec() - t0])
		probe.free()
	t0 = Time.get_ticks_usec()
	root.get_node("Sfx").surface_at(main.player_pos())
	print("  Kosten Belag: %d µs" % (Time.get_ticks_usec() - t0))
	ok(lots.spots.size() > 100, "vor den Läden der Karte liegen Dinge an %d Stellen" % lots.spots.size())
	var spot := {}
	for s in lots.spots:
		if s["kind"] == "egg":
			spot = s
			break
	var home: Vector3 = pl.global_position
	pl.global_position = (spot["door"] as Vector3) + (spot["face"] as Vector3) * 3.0 + Vector3(0, 0.2, 0)
	var waited := 0
	while lots.live.size() < 3 and waited < 900:
		waited += 10
		await frames(10)
	ok(lots.live.size() >= 3, "beim Näherkommen liegen sie da (%d)" % lots.live.size())
	await frames(90)
	# die erste Stelle kann verstellt sein: durch die Läden gehen, bis irgendwo eine Kiste steht
	var tries := 0
	for s in lots.spots:
		if not lots.crates.is_empty() or tries > 14:
			break
		if s["crate"] != "" and s["slot"] == 0:
			tries += 1
			pl.global_position = (s["door"] as Vector3) + (s["face"] as Vector3) * 3.0 + Vector3(0, 0.2, 0)
			await frames(60)
	await frames(60)
	var which: String = lots.crates.keys()[0] if not lots.crates.is_empty() else ""
	var box: Node3D = lots.crates.get(which)
	ok(box != null, "Essen liegt in einer Kiste (nach %d weiteren Läden: %s)" % [tries, which])
	if box != null:
		var to_wall := PhysicsRayQueryParameters3D.create(box.global_position + Vector3(0, 0.4, 0), box.global_position + Vector3(0, 0.4, 0) + box.global_basis.z.normalized() * 1.0, 1)
		var wall: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(to_wall)
		ok(not wall.is_empty() and (wall["position"] as Vector3).distance_to(box.global_position + Vector3(0, 0.4, 0)) < 0.32, "sie steht an der Hauswand")
		var inside := 0
		for id in lots.live:
			var off: Vector3 = box.global_position - lots.live[id].global_position
			if String(id).begins_with(which) and absf(off.x) < 0.35 and absf(off.z) < 0.35 and off.y < -0.04:
				inside += 1
		ok(inside >= 2, "und bleiben darin (%d)" % inside)
	var hang := 0
	for id in lots.live:
		if is_instance_valid(lots.live[id]) and absf(lots.live[id].global_position.y - pl.global_position.y) > 1.6:
			hang += 1
	ok(hang == 0, "keines schwebt oder ist durch den Boden gefallen")
	if not lots.live.is_empty():
		var id: String = lots.live.keys()[0]
		th.pick_up(lots.live[id])
		await frames(12)
		ok(lots.taken.has(id) and th.carried.size() > 0, "genommen heißt weg bis morgen")
		var saved: Dictionary = lots.save()
		lots.load_state(saved)
		ok(lots.taken.has(id), "auch nach dem Laden")
	th.carried.clear()
	th._refresh_held()
	pl.global_position = home


# ------------------------------------------------------------------------------------------------ Haufen, Plakate, Flyer, Geld

func _haufen() -> void:
	var piles: Node = sys.parts["piles"]
	var pl: Node = main.player
	await frames(5)
	ok(piles.spots.size() > 150, "Laubhaufen auf der ganzen Karte (%d)" % piles.spots.size())
	var i := -1
	for k in piles.spots.size():
		if (piles.spots[k]["pos"] as Vector3).length() < 160.0:
			i = k
			pl.global_position = (piles.spots[k]["pos"] as Vector3) + Vector3(3, 0.3, 0)
			await frames(90)
			if not piles.shown.is_empty():
				break
	ok(not piles.shown.is_empty(), "in der Nähe sind %d zu sehen" % piles.shown.size())
	if piles.shown.is_empty():
		return
	i = piles.nearest_pile(pl.global_position)
	var at := Vector3((piles.spots[i]["pos"] as Vector3).x, piles._heights[i], (piles.spots[i]["pos"] as Vector3).z)
	var laub := _count("laub")
	piles._tread(at, Vector3(4, 0, 0), 0.36, 0.09, 0.16)
	ok(piles.amount(i) < 1.0 and _count("laub") > laub, "wer hindurchläuft, wirbelt Blätter auf (%d)" % (_count("laub") - laub))
	piles._step.clear()
	piles._tread(at, Vector3(12, 0, 0), 1.9, 0.6, 0.12)
	piles._step.clear()
	piles._tread(at, Vector3(12, 0, 0), 1.9, 0.6, 0.12)
	ok(piles.amount(i) < 0.05, "ein Auto fegt ihn weg")
	piles.clear()
	await frames(50)
	ok(piles.amount(i) == 1.0, "neuer Tag, neuer Haufen")


func _count(kind: String) -> int:
	var n := 0
	for s in sys.parts["papers"].sheets:
		if s.kind == kind:
			n += 1
	return n


func _plakat() -> void:
	var po: Node = sys.parts["posters"]
	var t0 := Time.get_ticks_msec()
	while not main.systems["finds"].ready_to_run and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	var ch: Object = main.systems["finds"].chunks
	# von Laterne zu Laterne, bis eins in der Nähe hängt
	var pl: Node = main.player
	for p in main.world.placement["props"].filter(func(x: Dictionary) -> bool: return x["model"] in ["cabinet", "lantern"]).slice(0, 12):
		pl.global_position = Vector3(float(p["x"]) + 1.5, 0.4, -float(p["y"]))
		ch.update(pl.global_position)
		ch.flush()
		if ch.cells.values().any(func(e: Dictionary) -> bool: return not e["pasted"].is_empty()):
			break
	var found: Dictionary = {}
	var cell := Vector2i.ZERO
	for c in ch.cells:
		for m in ch.cells[c]["pasted"]:
			if not m["gone"]:
				found = m
				cell = c
	ok(not found.is_empty(), "in der Nähe hängen Plakate")
	if found.is_empty():
		return
	var xf: Transform3D = found["xf"]
	var n := xf.basis.z.normalized()
	var eye := xf.origin + n * 1.2
	ok(po.reach_hint(eye, -n) != "" and po.reach_hint(eye, n) == "", "der Hinweis kommt nur beim Hinschauen")
	po.reach_hint(eye, -n)
	var before := _count("fetzen")
	ok(po.reach() and found["gone"] and _count("fetzen") == before + 3, "E reißt es ab, Fetzen fliegen")
	ok(po.reach_hint(eye, -n) == "" or po._aim["item"] != found, "danach ist es weg")
	ok(ch.moved.has(found["id"]), "und bleibt es für heute")
	if cell != Vector2i.ZERO:
		await frames(5)


func _flyer() -> void:
	var fl: Node = sys.parts["flyers"]
	var pl: Node = main.player
	gs.hour = 13.0
	fl.clear()                                             # die Würfe vorher können die Person verscheucht haben (dann macht sie Pause)
	main.systems["life"].set_weather("clear")
	for k in 60:
		if sys.parts["air"].rain < 0.05:
			break
		await frames(20)
	fl._maybe_come(Vector3(200, 0, 200))
	ok(fl.home != Vector3.INF, "der Platz der Flyerverteilung liegt auf dem Gehweg %s" % [fl.home])
	fl.appear()
	pl.global_position = fl.home + Vector3(2.4, 0.2, 0)
	await frames(40)
	ok(fl.ped != null and fl.ped.state == 6 and fl.ped.global_position.distance_to(fl.home) < 1.5, "jemand steht dort und verteilt")
	var th := _throw()
	th.carried.clear()
	fl.give_player()
	ok(th.held_kind() == "paper", "E: Flyer in der Hand")
	th.carried.clear()
	th._refresh_held()
	var n := 0
	# nur Leute in der Nähe: Wer weit weg ist, wird vom Streamer weggeräumt und wirft dann nichts mehr weg
	for i in 2:                                            # zwei eigene, falls nach den Wegen quer durch die Stadt noch niemand hier ist
		var one: Node = load("res://scripts/wanted/figure_reserve.gd").civilian(main, "pruefung", main, 5200 + i, fl.home + Vector3(3 + i, 0, 2))
		one.state = 0
	for tries in 40:
		for p in get_nodes_in_group("pedestrians"):
			if p.state == 0 and p.role == "civil" and p != fl.ped and p.skeleton != null and not p.has_meta("feel") and fl._hand_free(p) and p.global_position.distance_to(pl.global_position) < 45.0 and n < 4:
				fl.hand_to(p)
				n += 1
		if n > 0:
			break
		await frames(30)
	for c in fl._carry:
		c["keep"] = false
	var fly := _count("flyer")
	for k in 72:
		sys.parts["air"].rain = 0.0                       # im Regen ginge die Person nach Hause
		await frames(10)
	ok(n > 0 and fl._carry.is_empty() and fl.dropped > 0, "%d nehmen einen, %d werfen ihn weg" % [n, fl.dropped])
	ok(_count("flyer") != fly or fl.dropped > 0, "die liegen dann auf der Straße")
	ok(fl.ped != null, "die Verteilung steht noch da (Tag offen: %s, Regen %s)" % [fl._open(), sys.parts["air"].get("rain")])
	if fl.ped != null:
		var figure: Node = fl.ped
		var had := _count("flyer")
		figure.panic(pl.global_position)
		await frames(30)
		ok(fl.ped == null and _count("flyer") > had + 8, "erschreckt: der Stapel fliegt in die Luft (%d)" % (_count("flyer") - had))
		ok(not figure.has_meta("interactable"), "und die Person gehört wieder dem Spiel")
	fl.clear()


func _geld() -> void:
	var mo: Node = sys.parts["money"]
	var th := _throw()
	th.carried.clear()
	gs.dirty = 20.0
	ok(not mo.take(), "ohne 50 € geht es nicht")
	gs.dirty = 500.0
	ok(mo.take() and gs.dirty == 450.0 and th.held_kind() == "cash", "das Bündel kostet 50 €")
	await frames(30)
	var d := {"items": [], "in_car": false}
	mo._on_wheel(d)
	ok(d["items"].size() == 1, "und steht im Auswahlrad")
	th.throw_now(0.4)
	await frames(60)
	ok(mo.rains == 1 and _count("schein5") >= 6, "es regnet Fünfer (%d)" % _count("schein5"))
	var ped: Node = await _near_free(38.0)                 # weiter weg räumt `papers` die Scheine ab
	ok(ped != null, "jemand ist in der Nähe")
	if ped == null:
		return
	mo.clear()
	mo.rain(ped.global_position + Vector3(1.5, 2.0, 0), Vector3.ZERO)
	ok(mo._keen.size() >= 1, "%d Leute wollen es haben" % mo._keen.size())
	for e in mo._keen:
		ok(instance_from_id(e["id"]).has_meta("feel"), "solange gehören sie dem Geldregen")
		break
	await frames(60 * 14)
	ok(mo.grabbed >= 3, "und stecken %d Scheine ein" % mo.grabbed)
	await frames(60 * 14)
	ok(mo._keen.is_empty(), "danach gehen alle weiter")
	mo.clear()
	# verschwinden alle Scheine auf einmal, bleibt niemand belegt stehen
	ped = await _near_free(38.0)
	if ped != null:
		mo.rain(ped.global_position + Vector3(1.5, 2.0, 0), Vector3.ZERO)
		var who: Array = mo._keen.map(func(e: Dictionary) -> int: return e["id"])
		await frames(80)
		for n in mo._notes.duplicate():
			sys.parts["papers"].remove(n)
		await frames(30)
		var stuck := 0
		for id in who:
			var q: Object = instance_from_id(id)
			if q != null and (q.has_meta("feel") and q.get_meta("feel") == "geldregen" or q.has_meta("geldregen")):
				stuck += 1
		ok(who.size() > 0 and stuck == 0 and mo._keen.is_empty(), "verwehen alle Scheine, sind die %d Sammler wieder frei" % who.size())
	mo.clear()


func _near_free(reach: float) -> Node:
	main.player.global_position = main.spawn_point + Vector3(0, 0.2, 0)       # die Teile davor enden irgendwo in der Stadt
	await frames(30)
	for tries in 60:
		for p in get_nodes_in_group("pedestrians"):
			if p.global_position.distance_to(main.player_pos()) < reach and main.systems["alltag"].is_free(p) and p.skeleton != null:
				return p
		await frames(30)
	return null


func _hund() -> void:
	var al: Node = main.systems["alltag"]
	var an: Node = al.part("animals")
	var t0 := Time.get_ticks_msec()
	while not (al.ready_now and an._ready_kinds) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var ped: Node = await _near_free(40.0)
	ok(ped != null, "jemand ist da, der einen Hund ausführen kann")
	if ped == null:
		return
	var b: Dictionary = an.dog_for(ped, "labrador")
	b["art"] = 0.3
	main.player.global_position = ped.global_position + Vector3(6, 0.2, 0)
	await frames(60)
	for i in 60:                                       # der Mensch muss gerade gehen oder stehen, nicht über die Straße müssen
		if b["mode"] == "da" and ped.state in [0, 1, 6] and ped.cross.is_empty():
			break
		await frames(15)
	b["act"] = {}
	b["next"] = 20.0
	var dog: Node3D = b["a"]
	var way: Vector3 = dog.global_position - ped.global_position        # vom Menschen weg, dort steht niemand dazwischen
	way.y = 0.0
	way = way.normalized()
	var ball: Node = _throw().spawn("ball", dog.global_position + way * 1.6 + Vector3(0, 0.12, 0), -way * 2.0)
	var chased := false
	var near := 99.0
	for i in 420:
		await physics_frame
		chased = chased or String((b["act"] as Dictionary).get("key", "")) == "ball"
		if is_instance_valid(ball):
			near = minf(near, ball.global_position.distance_to(dog.global_position))
	ok(chased, "ein rollender Ball weckt den Hund (%s, Zustand des Menschen %d)" % [b["mode"], ped.state])
	ok(int(al.stats.get("nudged", 0)) > 0 or near < 1.1, "er läuft hin (bis %.2f m) und stupst ihn %d mal an" % [near, int(al.stats.get("nudged", 0))])
	await frames(60 * 8)
	ok(String((b["act"] as Dictionary).get("key", "")) != "ball", "danach geht es weiter")
	ok(ped.state != 6 or ped.act != "alltag" or not (b["act"] as Dictionary).is_empty(), "und der Mensch bleibt nicht stehen (Zustand %d, %s)" % [ped.state, ped.act])
	if is_instance_valid(ball):
		ball.queue_free()


func _kiste() -> void:
	var lots: Node = sys.parts["lots"]
	var t0 := Time.get_ticks_msec()
	while (lots._warm >= 0 or lots._more or lots.spots.is_empty()) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	# verstellte Stellen sind nicht „genommen“ und stehen nicht im Spielstand (sonst fehlte dort heute etwas, das niemand hat)
	lots.clear()
	var went := {}
	for s in lots.spots:
		if went.size() >= 5:
			break
		if not went.has(s["door"]):
			went[s["door"]] = true
			main.player.global_position = (s["door"] as Vector3) + (s["face"] as Vector3) * 3.0 + Vector3(0, 0.2, 0)
			await frames(60)
	ok(not lots._again.is_empty() and lots.save()["taken"].is_empty(), "%d verstellte Stellen, keine davon gilt als genommen" % lots._again.size())
	var some: String = lots.live.keys()[0] if not lots.live.is_empty() else ""
	if some != "":
		(lots.live[some] as Node).queue_free()
		await frames(20)
		var kept: Dictionary = lots.save()
		lots.load_state(kept)
		ok(kept["taken"] == [some] and lots.save()["taken"] == [some], "Genommenes schon, auch nach dem Laden")
	lots.clear()
	# Ladenschluss
	for s in lots.spots:
		if not lots.crates.is_empty():
			break
		if s["crate"] != "" and s["slot"] == 0:
			main.player.global_position = (s["door"] as Vector3) + (s["face"] as Vector3) * 3.0 + Vector3(0, 0.2, 0)
			await frames(90)
	if not lots.crates.is_empty():
		var shut: String = String(lots.crates.keys()[0]).get_slice(":", 0)
		var of_shop := func() -> int: return lots.live.keys().filter(func(id: String) -> bool: return id.begins_with(shut + ":")).size() + lots.crates.keys().filter(func(id: String) -> bool: return id.begins_with(shut + ":")).size()
		var eye := Camera3D.new()
		main.add_child(eye)
		var spot: Vector3 = (lots.crates.values()[0] as Node3D).global_position
		var out: Vector3 = -(lots.crates.values()[0] as Node3D).global_basis.z.normalized()
		eye.look_at_from_position(spot + out * 4.0 + Vector3(0, 1.6, 0), spot)
		eye.make_current()
		await frames(2)
		var ev: Node = root.get_node("Events")
		var had: int = of_shop.call()
		ev.send("laden_offen", {"shop": shut, "open": false, "pos": spot, "jumped": false})
		await frames(20)
		ok(of_shop.call() >= had and had > 1, "Ladenschluss: solange man hinsieht, bleibt die Auslage stehen (%d)" % had)
		eye.look_at_from_position(spot + out * 4.0 + Vector3(0, 1.6, 0), spot + out * 40.0)
		await frames(20)
		ok(of_shop.call() == 0, "sieht man weg, ist sie drinnen")
		await frames(120)
		ok(of_shop.call() == 0 and lots.save()["taken"].filter(func(id: String) -> bool: return id.begins_with(shut + ":")).is_empty(), "sie bleibt weg und gilt nicht als genommen")
		ev.send("laden_offen", {"shop": shut, "open": true, "pos": spot, "jumped": false})
		for i in 40:
			await frames(30)
			if of_shop.call() > 0:
				break
		ok(of_shop.call() > 0, "morgens steht sie wieder da")
		eye.look_at_from_position(spot + out * 4.0 + Vector3(0, 1.6, 0), spot)
		await frames(2)
		ev.send("laden_offen", {"shop": shut, "open": false, "pos": spot, "jumped": true})
		await frames(3)
		ok(of_shop.call() == 0, "nach einem Zeitsprung sofort")
		ev.send("laden_offen", {"shop": shut, "open": true, "pos": spot, "jumped": true})
		eye.queue_free()
	lots.clear()
	var tries := 0
	for s in lots.spots:
		if not lots.crates.is_empty() or tries > 14:
			break
		if s["crate"] != "" and s["slot"] == 0:
			tries += 1
			main.player.global_position = (s["door"] as Vector3) + (s["face"] as Vector3) * 3.0 + Vector3(0, 0.2, 0)
			await frames(60)
	await frames(60)
	ok(not lots.crates.is_empty(), "eine Kiste steht da (nach %d Läden)" % tries)
	if lots.crates.is_empty():
		return
	var which: String = lots.crates.keys()[0]
	var box: Node3D = lots.crates[which]
	var at := box.global_position
	var out := -box.global_basis.z.normalized()
	var along := box.global_basis.x.normalized()
	var things: Array = []
	for s in lots.spots:
		if s["crate"] == which and is_instance_valid(lots.live.get(s["id"])):
			things.append(lots.live[s["id"]])
	var was: Array = things.map(func(t: Node3D) -> Vector3: return t.global_position)
	var car: Node = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis(out, Vector3.UP, -along).orthonormalized(), at + out * 1.0 + Vector3(0, 0.3, 0)))
	main.enter_vehicle(car)
	for i in 24:                                           # anschieben: Je nach Laden steht noch anderes im Weg
		car.global_position = at + out * 1.0 + along * (0.1 * i - 0.6) + Vector3(0, car.global_position.y - at.y, 0)
		car.linear_velocity = along * 6.0
		await frames(1)
	await frames(70)
	ok(not lots.crates.has(which), "das Auto räumt die Kiste ab")
	var moved := 0
	for i in things.size():
		if not is_instance_valid(things[i]) or (things[i] as Node3D).global_position.distance_to(was[i]) > 0.4:
			moved += 1
	ok(things.size() > 0 and moved * 2 >= things.size(), "%d von %d Dingen kullern davon oder platzen" % [moved, things.size()])
	await frames(150)
	ok(not lots.crates.has(which), "heute steht sie nicht wieder da")
	main.exit_vehicle()
	car.queue_free()


func _haengen() -> void:
	var pa: Node = sys.parts["papers"]
	var t0 := Time.get_ticks_msec()
	while not main.systems["finds"].ready_to_run and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	pa.clear()
	await frames(150)
	var high := 0
	var top := 0.0
	for s in pa.sheets:
		if s.state == PaperSheet.HANGS:
			var over: float = s.pos.y - main.player_pos().y
			top = maxf(top, over)
			if over > 0.8:
				high += 1
	ok(high >= 2, "%d Bögen hängen über Kniehöhe, der höchste auf %.1f m" % [high, top])
	# vor einer Wand steigen sie im Wind und bleiben oben hängen
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(12, 9, 0.3)
	shape.shape = slab
	wall.add_child(shape)
	main.add_child(wall)
	var base: Vector3 = main.player.global_position + Vector3(0, 16, 0)          # nah genug, dass jeder Schritt gerechnet wird (`FAR_STEP`)
	wall.global_position = base + Vector3(0, 0, -3)
	var air: Object = pa._air
	var gale := _gale()
	pa._air = gale
	var up := 0.0
	var n := 0
	var list: Array = pa.scatter("flyer", base, Vector3(0, 0, -4), 14, 1.0)
	for i in 240:
		await physics_frame
	for s in list:
		if s.slot >= 0 and s.state == PaperSheet.HANGS:
			n += 1
			up = maxf(up, s.pos.y - base.y)
	ok(n >= 4 and up > 0.4, "im Wind bleiben %d von 14 an der Wand hängen, bis %.1f m höher als geworfen" % [n, up])
	pa._air = air
	gale.free()
	wall.queue_free()
	pa.clear()


func _gale() -> Node:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar rain := 0.0\nvar wet := 0.0\nfunc flow(_p: Vector3, _g := false) -> Vector3:\n\treturn Vector3(0.3, 0, -5.5)\n"
	g.reload()
	return g.new()
