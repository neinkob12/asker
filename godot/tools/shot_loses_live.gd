extends SceneTree
## Bilder der losen Dinge im echten Spiel (Auftrag 69, docs/loses.md): Laubhaufen, Dinge vor den Läden, Flyerverteilung, Geldregen, Plakate.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
##     --script tools/shot_loses_live.gd -- --aus=/abs/ordner [--szene=haufen,laden,flyer,geld,plakat,sammeln,tauben,umfahren,haengen,hund] [--stunde=15]

var main: Node
var now := ""
var sys: Node
var opts := {"aus": "/tmp", "stunde": "15", "szene": "haufen,flyer,geld,plakat,laden", "wetter": "clear"}
var shots: Array[Image] = []
var cam: Camera3D


func _go(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _snap(from: Vector3, to: Vector3, fov := 65.0) -> void:
	main.player.hands.visible = false
	cam.fov = fov
	cam.look_at_from_position(from, to)
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await process_frame
		cam.make_current()
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	img.save_png(String(opts["aus"]) + "/live_%s_%d.png" % [now, shots.size()])
	print("Bild ", shots.size(), " nach ", Time.get_ticks_msec() / 1000, " s")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_loses_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "systems": "alltag,loses,finds,actions,shops,obstacles,figures,life,details,crime,feel", "nopatrol": "1", "nocustomers": "1", "hour": opts["stunde"], "weather": opts["wetter"]}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts["stunde"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	main.hud.visible = false
	sys = main.systems["loses"]
	cam = Camera3D.new()
	cam.far = 900.0
	main.add_child(cam)
	for s: String in String(opts["szene"]).split(","):
		now = s
		print("Szene ", s, " nach ", Time.get_ticks_msec() / 1000, " s")
		await call("_" + s)
	print("fertig")
	# Beim ordentlichen Beenden baut der Software-Renderer noch minutenlang Shader fertig: Die Bilder liegen schon auf der Platte
	OS.kill(OS.get_process_id())


func _stand(at: Vector3) -> void:
	main.player.global_position = at
	cam.global_position = at + Vector3(0, 1.6, 0)
	cam.make_current()


func _haufen() -> void:
	var piles: Node = sys.parts["piles"]
	await _go(20)
	var best := Vector3.INF
	for s in piles.spots:
		if (s["pos"] as Vector3).distance_to(Vector3(-16, 0, 0)) < 150.0:
			_stand((s["pos"] as Vector3) + Vector3(2.4, 0.4, 1.6))
			await _go(60)
			if not piles.shown.is_empty():
				best = s["pos"]
				break
	var i: int = piles.nearest_pile(main.player_pos())
	best = piles.spots[i]["pos"]
	best.y = piles._heights[i]
	await _go(60)
	await _snap(best + Vector3(1.5, 1.3, 1.5), best + Vector3(0, 0.1, 0))
	for k in 4:
		piles._step.clear()
		piles._tread(best, Vector3(-4.5, 0, -2.0), 0.36, 0.14, 0.0)
		await _go(5)
	await _go(8)
	await _snap(best + Vector3(2.2, 1.3, 2.2), best + Vector3(-0.6, 0.4, -0.3))


func _laden() -> void:
	var lots: Node = sys.parts["lots"]
	var t0 := Time.get_ticks_msec()
	while (lots._warm >= 0 or lots._more or lots.spots.is_empty()) and Time.get_ticks_msec() - t0 < 60000:
		await _go(5)
	print("Läden: Auftrag %d, geplant %d, Stellen %d, gelegt %d" % [lots._warm, lots._planned, lots.spots.size(), lots.live.size()])
	var tries := 0
	var n := 0
	var done := {}
	for s in lots.spots:
		if done.has(s["door"]) or not (s["kind"] in ["egg", "tomato", "bread"]) or done.has(s["kind"]):
			continue
		_stand((s["door"] as Vector3) + (s["face"] as Vector3) * 2.5 + Vector3(0, 0.1, 0))
		tries += 1
		if tries > 12:
			return
		await _go(90)
		print("  %s: %d liegen" % [s["id"], lots.live.size()])
		if not lots.live.has(s["id"]):
			continue
		done[s["door"]] = true
		done[s["kind"]] = true
		var at: Vector3 = lots.live[s["id"]].global_position
		await _snap(at + (s["face"] as Vector3) * 1.7 + Vector3(0, 1.1, 0), at + Vector3(0, 0.15, 0))
		n += 1
		if n >= 3:
			return


func _flyer() -> void:
	var fl: Node = sys.parts["flyers"]
	fl._maybe_come(Vector3(300, 0, 300))
	_stand(fl.home + Vector3(8, 0.2, 5))
	await _go(100)
	fl.appear()
	await _go(60)
	_stand(fl.ped.global_position + Vector3(2.2, 0.1, 1.0))
	await _go(35)
	var at: Vector3 = fl.ped.global_position
	await _snap(at + Vector3(1.9, 1.6, 1.1), at + Vector3(0, 1.1, 0), 55.0)
	fl.burst()
	await _go(22)
	await _snap(at + Vector3(2.9, 1.6, 1.9), at + Vector3(0, 1.5, 0))


func _geld() -> void:
	var ped: Node3D = null
	for p in get_nodes_in_group("pedestrians"):
		if p.state == 0 and p.role == "civil" and p.is_on_floor() and p.global_position.distance_to(main.player_pos()) < 60.0:
			ped = p
			break
	if ped == null:
		print("niemand da")
		return
	var at: Vector3 = ped.global_position + Vector3(2.0, 0, 0)
	_stand(at + Vector3(4, 0.2, 3))
	await _go(20)
	sys.parts["money"].rain(at + Vector3(0, 2.0, 0), Vector3.ZERO)
	await _go(20)
	await _snap(at + Vector3(3.0, 1.6, 3.0), at + Vector3(0, 1.3, 0))
	await _go(130)
	await _snap(at + Vector3(3.6, 1.7, 3.6), at + Vector3(0, 0.4, 0))


func _plakat() -> void:
	var ch: Object = main.systems["finds"].chunks
	while not main.systems["finds"].ready_to_run:
		await _go(5)
	for p in main.world.placement["props"].filter(func(x: Dictionary) -> bool: return x["model"] in ["cabinet", "lantern"]).slice(0, 14):
		_stand(Vector3(float(p["x"]) + 1.5, 0.3, -float(p["y"])))
		await _go(30)
		print("  Halt nach ", Time.get_ticks_msec() / 1000, " s, Zellen ", ch.cells.size())
		for c in ch.cells:
			for m in ch.cells[c]["pasted"]:
				var xf: Transform3D = m["xf"]
				var n := xf.basis.z.normalized()
				var po: Node = sys.parts["posters"]
				if m["gone"] or po.reach_hint(xf.origin + n * 1.2, -n) == "":
					continue
				_stand(xf.origin + n * 1.8 - Vector3(0, xf.origin.y - 0.2, 0))
				await _go(45)
				var side := n.cross(Vector3.UP) * 0.5
				await _snap(xf.origin + n * 1.6 + side, xf.origin)
				po.reach_hint(xf.origin + n * 1.2, -n)
				po.reach()
				await _go(16)
				await _snap(xf.origin + n * 1.9 + side, xf.origin - Vector3(0, 0.15, 0))
				return


## Jemand Freies, gleich neben dem Spieler (jedes Bild der Stadt dauert hier rund 0,3 s, da wartet man nicht auf Passanten)
func _someone(seed_ := 5201) -> Node3D:
	var p: Node3D = load("res://scripts/wanted/figure_reserve.gd").civilian(main, "bild", main, seed_, main.player_pos() + Vector3(2.0 + seed_ % 7, 0.1, 2.0))
	await _go(20)
	return p


func _sammeln() -> void:
	while not main.systems["alltag"].ready_now:            # vorher rechnet niemand die Haltungen; geladen wird nur, solange gezeichnet wird
		RenderingServer.render_loop_enabled = true
		await process_frame
	_stand(Vector3(-22.0, 0.35, 22.0))                     # freie Fläche am Platz
	await _go(10)
	await _someone(5203)
	var ped: Node3D = await _someone()
	var mo: Node = sys.parts["money"]
	mo.rain(ped.global_position + Vector3(1.2, 0.4, 0.6), Vector3.ZERO)
	for i in 150:
		if not mo._keen.is_empty():
			ped = instance_from_id(mo._keen[0]["id"])
		cam.look_at_from_position(ped.global_position + Vector3(2.4, 1.5, 2.0), ped.global_position + Vector3(0, 0.7, 0))
		cam.make_current()                                  # wer nicht im Blick ist, bekommt keine gerechnete Haltung
		await _go(2)
		if not mo._keen.is_empty() and bool(mo._keen[0].get("down", false)) and float(mo._keen[0]["wait"]) < 0.25:
			ped = instance_from_id(mo._keen[0]["id"])
			break
	mo._stoop(ped, true)                                    # für das Bild festhalten: unten, bis die Haltung ganz da ist
	await _go(40)
	var at := ped.global_position
	print("  eingesammelt ", mo.grabbed, " ", mo._keen, " ", ped.global_position)
	var eye := at + Vector3(2.4, 1.5, 2.0)
	for k in 12:                                           # freie Sicht, keine Säule davor
		eye = at + Vector3(cos(k * TAU / 12.0) * 2.6, 1.3, sin(k * TAU / 12.0) * 2.6)
		var q := PhysicsRayQueryParameters3D.create(eye, at + Vector3(0, 0.6, 0), 1 | 4)
		if main.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			break
	await _snap(eye, at + Vector3(0, 0.5, 0), 55.0)


func _tauben() -> void:
	var pig: Node = sys.parts["birds"]._pigeons()
	var at: Vector3 = main.player_pos()
	for h: Vector3 in pig.homes:
		if h.distance_to(main.player_pos()) < 60.0:
			at = h
	print("  Futterplatz ", at, " Spieler ", main.player_pos())
	_stand(at + Vector3(5, 0.2, 0))
	await _go(40)
	var bread: Node3D = sys.throwing().spawn("bread", at + Vector3(0.5, 0.1, 0.5), Vector3.ZERO)
	bread.thrown = true
	for i in 10:                                           # vier sitzen schon in der Nähe, der Rest ist die Regel
		await _go(8)
		if i == 0:
			print("  Tauben da: ", pig.enabled_now)
			for g in pig.birds.slice(0, 5):
				g.mode = 0
				g.crow = false
				g.pos = bread.global_position + Vector3(sin(g.seed_phase * 9.0), 0, cos(g.seed_phase * 9.0)) * 1.6
	at = bread.global_position if is_instance_valid(bread) else at
	await _snap(at + Vector3(1.5, 0.9, 1.3), at + Vector3(0, 0.05, 0), 50.0)


func _umfahren() -> void:
	var lots: Node = sys.parts["lots"]
	while lots._warm >= 0 or lots._more or lots.spots.is_empty():
		RenderingServer.render_loop_enabled = Engine.get_process_frames() % 15 == 0     # geladen wird nur, solange ab und zu gezeichnet wird
		if Engine.get_process_frames() % 60 == 0:
			print("  lädt: Auftrag ", lots._warm, " fertig ", lots._warm < 0 or WorkerThreadPool.is_task_completed(lots._warm), " geplant ", lots._planned, " Stellen ", lots.spots.size(), " nach ", Time.get_ticks_msec() / 1000, " s")
		await process_frame
	for s in lots.spots:
		if not lots.crates.is_empty():
			break
		if s["crate"] != "" and s["slot"] == 0 and String(s["id"]).begins_with(String(opts.get("laden", ""))):
			_stand((s["door"] as Vector3) + (s["face"] as Vector3) * 3.0 + Vector3(0, 0.1, 0))
			for i in 90:                                        # gezeichnet: Der Laden lädt im Hintergrund nur dann weiter
				RenderingServer.render_loop_enabled = i % 15 == 0
				await process_frame
			print("  ", s["id"], ": Kisten ", lots.crates.size(), " nach ", Time.get_ticks_msec() / 1000, " s")
	await _go(10)
	var box: Node3D = lots.crates.values()[0]
	var at := box.global_position
	var out := -box.global_basis.z.normalized()
	var along := box.global_basis.x.normalized()
	await _snap(at + out * 2.4 + along * 0.8 + Vector3(0, 1.3, 0), at)
	var car: Node3D = main.spawn_vehicle("klein", Color(0.2, 0.3, 0.6), Transform3D(Basis(out, Vector3.UP, -along).orthonormalized(), at + out * 1.0 - along * 0.6 + Vector3(0, 0.3, 0)))
	main.enter_vehicle(car)
	car.linear_velocity = along * 6.0
	await _go(26)
	await _snap(at + out * 3.6 - along * 1.6 + Vector3(0, 1.7, 0), at + along * 1.2)
	main.exit_vehicle()


func _haengen() -> void:
	await _go(120)
	var pa: Node = sys.parts["papers"]
	var n := 0
	for s in pa.sheets:
		if s.state == 3 and s.pos.y - main.player_pos().y > 0.9 and n < 2:
			n += 1
			await _snap(s.pos + s.n * 1.6 + Vector3(0.5, 0.2, 0.5), s.pos)


func _hund() -> void:
	var an: Node = main.systems["alltag"].part("animals")
	while not an._ready_kinds:
		await _go(10)
	var ped: Node3D = await _someone()
	var b: Dictionary = an.dog_for(ped, "labrador")
	b["art"] = 0.3
	_stand(ped.global_position + Vector3(5, 0.2, 3))
	await _go(60)
	b["act"] = {}
	var dog: Node3D = b["a"]
	var way := dog.global_position - ped.global_position
	way.y = 0.0
	way = way.normalized()
	sys.throwing().spawn("ball", dog.global_position + way * 1.6 + Vector3(0, 0.12, 0), -way * 2.0)
	await _go(34)
	var at := dog.global_position
	await _snap(at + way.cross(Vector3.UP) * 3.0 + Vector3(0, 1.4, 0), at + Vector3(0, 0.4, 0), 55.0)
