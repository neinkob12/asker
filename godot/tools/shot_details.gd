extends SceneTree
## Bilder von Auftrag 67 im echten Spiel (die ganze Stadt lädt mit): kaputte Scheiben, Fontäne, Laternen.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
##     --script tools/shot_details.gd -- --aus=/abs/ordner --szene=laden|haus|nacht|fontaene|laterne [--stunde=15] [--laden=kennung]
## Gezeichnet werden nur die gespeicherten Bilder; am Ende entsteht `details_<szene>.png` als Bogen.

var main: Node
var opts := {"aus": "/tmp", "stunde": "15", "szene": "laden", "laden": "", "wetter": "clear"}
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
	img.save_png(String(opts["aus"]) + "/details_%s_%s_%d.png" % [opts["szene"], opts["stunde"], shots.size()])
	print("Bild ", shots.size(), " nach ", Time.get_ticks_msec() / 1000, " s")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_details_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "systems": "details,shops,obstacles,figures,life" + (",traffic" if opts["szene"] in ["autos", "luft"] else ""), "nopatrol": "1", "nocustomers": "1", "hour": opts["stunde"], "weather": opts["wetter"]}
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
	cam = Camera3D.new()
	cam.far = 900.0
	main.add_child(cam)
	await call("_" + String(opts["szene"]))
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var cols := 2 if shots.size() < 5 else 3
	var sheet := Image.create(w * cols, h * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(String(opts["aus"]) + "/details_%s_%s.png" % [opts["szene"], opts["stunde"]])
	print("fertig")
	# Beim ordentlichen Beenden baut der Software-Renderer noch minutenlang Shader fertig: Die Bilder liegen schon auf der Platte
	OS.kill(OS.get_process_id())


func _stand(at: Vector3) -> void:
	main.player.global_position = Vector3(at.x, 0.25, at.z)
	cam.global_position = at
	cam.make_current()


## Laden: erst ein Loch mit Rissen, dann mehrere, dann herausgefallen, von nah und schräg.
func _laden() -> void:
	var g: Node = main.systems["details"].parts["glass"]
	for real: bool in [true, false]:
		var it: Dictionary = {}
		for x: Dictionary in (get_first_node_in_group("shop_fronts").get("items") as Array):
			if RoomPlan.of(String(x["key"])).is_empty() == real or x["goods"] != null or x["kind"] in ["leer", "bar", "brauhaus", "kneipe", "restaurant"] or (opts["laden"] != "" and real and x["key"] != opts["laden"]):
				continue
			if it.is_empty() or Vector2(x["x"], x["z"]).length() < Vector2(it["x"], it["z"]).length():
				it = x
		var cells: Array = g.panes_of(it).filter(func(p: Dictionary) -> bool: return (p["c"] as Vector3).y < 2.0)
		var p: Dictionary = cells[0]
		var out: Vector3 = g._out(p)
		var side: Vector3 = g._side(p)
		var c: Vector3 = p["c"]
		_stand(c + out * 4.0 + side * 1.5)
		await _go(300)
		g._rng.seed = 5
		g.hit_pane(p, c + side * 0.15 + Vector3(0, 0.25, 0), -out, GlassBalance.SOURCES["stab"], false)
		g.hit_pane(p, c - side * 0.3 + Vector3(0, -0.2, 0), -out, {"fall": 0.0, "next": 0.0}, false)
		if cells.size() > 1:
			g.hit_pane(cells[1], cells[1]["c"], -out, GlassBalance.SOURCES["car"], false)
		await _go(9)
		await _snap(c + out * 3.4 + side * 2.2 + Vector3(0, 0.2, 0), c + side * 0.9)
		await _go(100)
		await _snap(c + out * 1.5 + side * 0.2 + Vector3(0, 0.15, 0), c)
		await _snap(c + out * 3.0 + side * 2.6 + Vector3(0, 0.5, 0), c + side * 0.9 + Vector3(0, -0.5, 0))


func _haus() -> void:
	var g: Node = main.systems["details"].parts["glass"]
	var at: Vector3 = main.player.global_position
	var list: Array = g.near(at + Vector3(0, 2, 0), 45.0).filter(func(p: Dictionary) -> bool: return p["shop"] == "" and (p["c"] as Vector3).y < 8.0)
	var p: Dictionary = list[0]
	var out: Vector3 = g._out(p)
	var side: Vector3 = g._side(p)
	var c: Vector3 = p["c"]
	_stand(c + out * 7.0)
	await _go(200)
	var n := 0
	for q: Dictionary in g.near(c, 6.0):
		if q["shop"] != "" or n > 6:
			continue
		g.hit_pane(q, (q["c"] as Vector3) + side * (0.22 if n % 3 else -0.25) + Vector3(0, -0.2, 0), -out, GlassBalance.SOURCES["car" if n % 2 == 1 else "stab"], false)
		n += 1
	await _go(100)
	await _snap(c + out * 3.2 + side * 0.6, c, 55.0)
	await _snap(c + out * 7.5 + side * 3.0 + Vector3(0, -c.y + 1.7, 0), c, 60.0)
	await _snap(c + out * 1.7 + side * 0.4, c, 60.0)
	await _snap(c + out * 14.0 - side * 5.0 + Vector3(0, -c.y + 1.7, 0), c, 60.0)


func _mast(kind: String, far := 0.0) -> Dictionary:
	var best := {}
	for c: Array in main.systems["obstacles"].masts.cells.values():
		for p: Dictionary in c:
			if p["kind"] == kind and (p["pos"] as Vector3).length() >= far and (best.is_empty() or (p["pos"] as Vector3).length() < (best["pos"] as Vector3).length()):
				best = p
	return best


func _fontaene() -> void:
	var p := _mast("hydrant")
	var at: Vector3 = p["pos"]
	var away := (Vector3(0, at.y, 0) - at).normalized()
	_stand(at + away * 8.0 + Vector3(0, 1.6, 0))
	await _go(250)
	main.systems["obstacles"].masts.kink(p, -away.cross(Vector3.UP) * 9.0)
	await _go(24)
	await _snap(at + away * 8.0 + Vector3(0, 1.6, 0), at + Vector3(0, 1.9, 0))
	await _go(400)
	await _snap(at + away * 8.0 + Vector3(0, 1.6, 0), at + Vector3(0, 1.9, 0))
	await _snap(at + away * 3.2 + away.cross(Vector3.UP) * 1.5 + Vector3(0, 1.6, 0), at + Vector3(0, 1.0, 0))
	for i in 40:
		main.systems["details"].parts["street"].fountains[0].tick(0.5, Vector2(0.4, 0.2))
	await _go(5)
	await _snap(at + away * 7.0 + away.cross(Vector3.UP) * 6.0 + Vector3(0, 2.6, 0), at + Vector3(0, 1.0, 0))


func _laterne() -> void:
	var street: Node = main.systems["details"].parts["street"]
	var box: Vector3 = street._boxes[0]
	for b: Vector3 in street._boxes:
		if street.lanterns(b, 60.0).size() > street.lanterns(box, 60.0).size():
			box = b
	var lamps: Array = street.lanterns(box, 60.0)
	_stand(box + Vector3(0, 1.8, 0))
	await _go(200)
	# Blick dorthin, wo die Straße frei ist und die meisten Laternen stehen
	var eye := box
	var dir := Vector3.FORWARD
	var most := -1
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for k in 32:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 32.0)
		for back: float in [3.0, 5.0]:
			var at := box - d * back + d.cross(Vector3.UP) * 1.2 + Vector3(0, 1.75, 0)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + d * 26.0, 7)).is_empty() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 3, 0), at, 7)).is_empty():
				continue
			var n := lamps.filter(func(l: Dictionary) -> bool: return ((l["pos"] as Vector3) - at).slide(Vector3.UP).normalized().dot(d) > 0.88).size()
			if n > most:
				most = n
				eye = at
				dir = d
	print("Blick auf %d Laternen" % most)
	await _go(100)
	await _snap(eye, box + dir * 9.0 + Vector3(0, 1.8, 0))
	street.blow_box(street._boxes.find(box))
	await _go(30)
	await _snap(eye, box + dir * 9.0 + Vector3(0, 1.8, 0))
	await _go(160)
	await _snap(eye, box + dir * 9.0 + Vector3(0, 1.8, 0))
	main.systems["obstacles"].masts.mend_all()
	var p: Dictionary = lamps[0]
	var head: Vector3 = (p["xf"] as Transform3D) * Vector3(0.0, 4.75, 1.0)
	main.systems["obstacles"].masts.smash_lamp(p)
	await _go(8)
	await _snap(head + Vector3(2.5, -2.6, 2.5), head + Vector3(0, -0.4, 0))


## Die nächste Fahne und die nächste Decke, dazu die Straße entlang.
func _tuch() -> void:
	var c: Node = main.systems["details"].parts["cloth"]
	for kind: String in ["flag", "blanket", "wash"]:
		var mm: MultiMesh = c._mm[kind]
		for i in mini(mm.instance_count, 2):
			var t := mm.get_instance_transform(i)
			var out := t.basis.z.normalized() if kind != "flag" else Vector3(t.basis.y.x, 0, t.basis.y.z).normalized()
			_stand(t.origin + out * 8.0)
			await _go(120)
			await _snap(Vector3(t.origin.x, 1.7, t.origin.z) + out * 7.0 + out.cross(Vector3.UP) * 3.0, t.origin, 50.0)


## Kalte Nacht: Atem, Auspuff, Gully. Drei Leute und ein Auto werden davorgestellt.
func _luft() -> void:
	var air: Node = main.systems["details"].parts["air"]
	var at: Vector3 = air._gullies[0]
	for g: Vector3 in air._gullies:
		if g.length() < at.length():
			at = g
	_stand(at + Vector3(4.0, 1.7, 0))
	await _go(260)
	var car: Node3D = null
	for v in main.systems["details"].cars():
		if air._runs(v) and (car == null or v.global_position.distance_to(at) < car.global_position.distance_to(at)):
			car = v
	await _snap(at + Vector3(5.0, 1.5, 0), at + Vector3(0, 1.0, 0))
	if car != null:
		var back: Vector3 = car.global_basis.z.normalized() * air._back_sign(car)
		_stand(car.global_position + back * 6.0)
		await _go(40)
		back = car.global_basis.z.normalized() * air._back_sign(car)
		await _snap(car.global_position + back * 5.5 + car.global_basis.x * 2.0 + Vector3(0, 1.3, 0), car.global_position + Vector3(0, 0.5, 0))
	var ped: Node3D = null
	for p in get_nodes_in_group("pedestrians"):
		if ped == null or p.global_position.distance_to(main.player.global_position) < ped.global_position.distance_to(main.player.global_position):
			ped = p
	if ped != null:
		_stand(ped.global_position + Vector3(3, 1.6, 0))
		await _go(60)
		air._look_around()
		air._due.clear()
		await _go(14)
		var f: Vector3 = air._face_dir(ped)
		await _snap(ped.global_position + f * 1.3 + f.cross(Vector3.UP) * 1.2 + Vector3(0, 1.6, 0), ped.global_position + Vector3(0, 1.45, 0))
	var k: Array = []
	for x: Array in air._kitchens:
		if k.is_empty() or (x[0] as Vector3).length() < (k[0] as Vector3).length():
			k = x
	_stand(k[0] + k[1] * 6.0)
	await _go(300)
	await _snap(Vector3(k[0].x, 1.7, k[0].z) + k[1] * 6.5, k[0])


## Regen: ein Auto des Verkehrs mit laufenden Wischern, ein geparktes daneben. Mit `--wetter=rain`.
func _autos() -> void:
	var sys: Node = main.systems["details"]
	await _go(200)
	var best: Node3D = null
	for v: Node3D in sys.cars():
		if sys.parts["air"]._runs(v) and (best == null or v.global_position.length() < best.global_position.length()):
			best = v
	for i in 3:
		var f: Vector3 = best.global_basis.z.normalized() * -sys.parts["air"]._back_sign(best)
		_stand(best.global_position + f * 3.0 + best.global_basis.x * 6.0)
		await _go(90)
		f = best.global_basis.z.normalized() * -sys.parts["air"]._back_sign(best)
		await _snap(best.global_position + f * (4.2 - i * 0.6) + best.global_basis.x * (1.6 - i * 0.4) + Vector3(0, 1.75, 0), best.global_position + f * 0.8 + Vector3(0, 1.0, 0))


## Der Rhein von der Promenade: Schiffe, Kielwasser, Nebel (morgens um sechs am dichtesten).
func _rhein() -> void:
	var r: Node = main.systems["details"].parts["river"]
	var near: Vector3 = Vector3(604.0, 1.7, -100.0)
	_stand(near)
	for s: Dictionary in r._ships:
		s["s"] = float(s["len"]) * (0.5 if s["speed"] < 3.0 else 0.38)
	await _go(120)
	for t: Vector3 in [Vector3(700, 0.0, -170), Vector3(690, 0, -30), Vector3(640, -2.0, -110)]:
		await _snap(near + Vector3(0, 1.0, 0), t, 60.0)
