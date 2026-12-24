extends SceneTree
## Gegenfahren im Bild (Auftrag 69, docs/anprall.md): Wand, Baum, junger Baum, Hecke, parkendes Auto, Wartehäuschen, Automat, Bautrupp in der echten Stadt.
##   GALLIVM_PERF=nopt xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 --script tools/shot_anprall.gd -- --out=/abs/ordner [--was=wand,baum,jung,hecke,auto,glas,poller,trupp] [--stunde=13]

var opts := {}
var main: Node
var sys: Node
var cam: Camera3D
var car: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_anprall.json"
	gs.autosave_enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"weather": "clear", "systems": "impact,finds,obstacles,shops,details,figures,life,anprall", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": String(opts.get("stunde", "13")), "stern": "0"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts.get("stunde", "13"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	main.player.hands.visible = false
	sys = main.systems["anprall"]
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 900.0
	main.add_child(cam)
	for layer in main.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	main.player.set_physics_process(false)
	for what: String in String(opts.get("was", "wand,baum,jung,hecke,auto,glas,poller,trupp")).split(","):
		await call("_" + what)
	OS.kill(OS.get_process_id())      # das ordentliche Beenden baut noch minutenlang Shader fertig


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func go(at: Vector3) -> void:
	main.player.global_position = at + Vector3(0, 0.3, 0)
	await frames(60)


func shot(name: String, from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
		cam.make_current()
	root.get_texture().get_image().save_png("%s/%s.png" % [opts["out"], name])
	RenderingServer.render_loop_enabled = false
	print("Bild ", name)


func ground(p: Vector3) -> float:
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.4, 0), p + Vector3(0, -1.5, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y


func free_way(at: Vector3, run: float) -> Vector3:
	for k in 24:
		var d := Vector3(sin(TAU * k / 24), 0, cos(TAU * k / 24))
		var good := true
		for off in [-1.0, 0.0, 1.0]:
			for h in [0.4, 1.0]:
				var q := PhysicsRayQueryParameters3D.create(at - d * (run + 4.0) + d.cross(Vector3.UP) * off + Vector3(0, h, 0), at - d * 1.2 + d.cross(Vector3.UP) * off + Vector3(0, h, 0), 1 | 4 | 32)
				q.hit_from_inside = true
				if not root.world_3d.direct_space_state.intersect_ray(q).is_empty():
					good = false
		if good and absf(ground(at - d * run) - ground(at - d * 2.0)) < 0.2:
			return d
	return Vector3.ZERO


func launch(at: Vector3, d: Vector3, speed: float, run: float) -> void:
	drop()
	var from := at - d * run
	from.y = ground(from) + 0.05
	car = main.spawn_vehicle("limousine", Color(0.7, 0.08, 0.06), Transform3D(Basis.looking_at(d, Vector3.UP), from))
	await frames(15)
	car.linear_velocity = d * speed


## Freie Seite für die Kamera: +side oder −side, je nachdem, wo bis 8 m nichts im Weg steht
func open_side(at: Vector3, d: Vector3) -> Vector3:
	var side := d.cross(Vector3.UP)
	for s: Vector3 in [side, -side]:
		var q := PhysicsRayQueryParameters3D.create(at + s * 1.2 + Vector3(0, 1.7, 0), at + s * 8.5 + Vector3(0, 1.7, 0), 1 | 4)
		if root.world_3d.direct_space_state.intersect_ray(q).is_empty():
			return s
	return side


func drop() -> void:
	if car != null and is_instance_valid(car):
		car.queue_free()
	car = null


## Hauswand neben einem Laden: [Ort, Normale]
func wall() -> Array:
	for w: Dictionary in main.world.placement["shop_slots"]:
		var n := Vector3(w["n"][0], 0, -float(w["n"][1]))
		var mid := Vector3(w["x"], 0.14, -float(w["y"]))
		if mid.length() > 260.0:
			continue
		await go(mid + n * 6.0)
		for off in [-8.0, 8.0]:
			var from: Vector3 = mid + n.cross(Vector3.UP) * off + n * 5.0 + Vector3(0, 0.9, 0)
			var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - n * 7.0, 1))
			if not hit.is_empty() and (hit["normal"] as Vector3).dot(n) > 0.99 and load("res://scripts/weapons/shot_surface.gd").of(hit) == "stone":
				return [hit["position"], n]
	return []


func _wand() -> void:
	var w: Array = await wall()
	var at: Vector3 = w[0]
	var n: Vector3 = w[1]
	var t := n.cross(Vector3.UP)
	var walls: Node = sys.parts["walls"]
	var dummy: Node = main.spawn_vehicle("limousine", Color(0.7, 0.08, 0.06), Transform3D(Basis.IDENTITY, at + n * 9.0))
	walls.hit(at + Vector3(0, -0.2, 0), n, -n * 14.0, 14.0, "stone", dummy)
	walls.hit(at + t * 2.6 + Vector3(0, -0.2, 0), n, -n * 6.0, 6.0, "stone", dummy)
	var s := {"slide": {}}
	for i in 30:
		walls._slide(s, at - t * (1.4 + i * 0.1) + Vector3(0, -0.2, 0), n, -t * 7.0, dummy, 0.016)
	await frames(8)
	await shot("wand_0", at + n * 5.0 + t * 0.6 + Vector3(0, 0.7, 0), at - t * 0.3 + Vector3(0, 0.1, 0))
	await frames(120)
	await shot("wand_1", at + n * 5.0 + t * 0.6 + Vector3(0, 0.7, 0), at - t * 0.3 + Vector3(0, 0.1, 0))
	for c: Dictionary in sys.parts["crew"].cases.duplicate():
		sys.parts["crew"]._finish(c)
	await shot("wand_2_geflickt", at + n * 5.0 + t * 0.6 + Vector3(0, 0.7, 0), at - t * 0.3 + Vector3(0, 0.1, 0))
	dummy.queue_free()


func _tree(thin: bool) -> Array:
	var trees: Node = sys.parts["trees"]
	var all: Array = []
	for c: Array in trees._cells.values():
		all.append_array(c.filter(func(t: Dictionary) -> bool: return trees.thin(t) == thin))
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].length() < b["pos"].length())
	for t: Dictionary in all.slice(0, 60):
		await go(t["pos"] + Vector3(2, 0, 0))
		var d := free_way(t["pos"], 9.0)
		if d != Vector3.ZERO:
			return [t, d]
	return []


func _baum() -> void:
	var r: Array = await _tree(false)
	var at: Vector3 = r[0]["pos"]
	var d: Vector3 = r[1]
	var side := open_side(at, d)
	await launch(at, d, 13.0, 9.0)
	await frames(60)
	await shot("baum_0", at + side * 7.0 - d * 3.0 + Vector3(0, 1.8, 0), at + Vector3(0, 1.8, 0))
	await frames(120)
	car.global_position += side * 4.0
	await shot("baum_1", at - d * 3.4 + side * 0.8 + Vector3(0, 1.4, 0), at + Vector3(0, 0.5, 0))
	drop()


func _jung() -> void:
	var r: Array = await _tree(true)
	var at: Vector3 = r[0]["pos"]
	var d: Vector3 = r[1]
	var side := open_side(at, d)
	await launch(at, d, 13.0, 9.0)
	var n := 0
	while not r[0]["down"] and n < 120:
		await physics_frame
		n += 1
	await frames(22)
	await shot("jung_0", at + side * 8.0 + d * 1.0 + Vector3(0, 1.8, 0), at + d * 1.5 + Vector3(0, 1.4, 0))
	await frames(100)
	await shot("jung_1", at + side * 8.0 + d * 1.0 + Vector3(0, 1.8, 0), at + d * 1.5 + Vector3(0, 1.0, 0))
	drop()
	for c: Dictionary in sys.parts["crew"].cases.duplicate():
		sys.parts["crew"]._finish(c)
	await shot("jung_2_neu", at + side * 6.0 + Vector3(0, 1.8, 0), at + Vector3(0, 1.4, 0))


func _hecke() -> void:
	var bushes: Node = sys.parts["bushes"]
	var list: Array = bushes._list.filter(func(e: Dictionary) -> bool: return not e["ivy"])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].length() < b["pos"].length())
	var b: Dictionary = list[0]
	await go(b["pos"] + Vector3(3, 0, 0))
	var out := free_way(b["pos"], 4.0)
	out = -out if out != Vector3.ZERO else Vector3(0, 0, 1)
	await shot("hecke_0", b["pos"] + out * 4.0 + Vector3(0, 1.6, 0), b["pos"] + Vector3(0, 0.4, 0))
	bushes.press(b, 8.0)
	await frames(30)
	await shot("hecke_1", b["pos"] + out * 4.0 + Vector3(0, 1.6, 0), b["pos"] + Vector3(0, 0.4, 0))


func _auto() -> void:
	var list: Array = main.world.parked.duplicate()
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() < b.global_position.length())
	var body: Node3D = list[3]
	var at := body.global_position
	await go(at + body.global_transform.basis.x * 4.0)
	var alarm: Node = sys.parts["alarm"]
	alarm.ring(body, String((body.get_meta("parked_car") as Dictionary)["model"]), at, true)
	alarm.alarms[0]["called"] = false
	await frames(8)
	var x := body.global_transform.basis.x
	var z := body.global_transform.basis.z
	for s: float in [1.0, -1.0]:
		await shot("auto_%d" % int(s > 0), at + x * 4.0 * s + z * 4.5 + Vector3(0, 1.7, 0), at + Vector3(0, 0.6, 0))
	var n := 0
	while alarm.owner_of.is_empty() or alarm.owner_of["phase"] == "run":
		await physics_frame
		n += 1
		if n > 2000:
			break
	await frames(70)
	var ped := instance_from_id(alarm.owner_of["ped"]) as Node3D if not alarm.owner_of.is_empty() else null
	if ped != null:
		await shot("auto_besitzer", ped.global_position + (at - ped.global_position).normalized() * -3.0 + x * 1.5 + Vector3(0, 1.8, 0), ped.global_position + Vector3(0, 1.0, 0))


func _glas() -> void:
	var sh: Node = sys.parts["shelter"]
	var best: Dictionary = {}
	var out := Vector3.ZERO
	for p: Dictionary in sh.panes:                                # eine Scheibe, vor der 5 m weit nichts steht
		await go(p["mid"] + p["n"] * 5.0)
		for k in [1.0, -1.0]:
			var free := true
			for off in [-0.5, 0.5, 2.0]:
				var to: Vector3 = p["mid"] + p["n"] * k * 0.3 + p["side"] * off * 0.4
				var q := PhysicsRayQueryParameters3D.create(p["mid"] + p["n"] * k * 5.0 + p["side"] * off + Vector3(0, 0.4, 0), to, 1 | 4)
				free = free and root.world_3d.direct_space_state.intersect_ray(q).is_empty()
			if free and best.is_empty():
				best = p
				out = p["n"] * k
		if not best.is_empty():
			break
	await shot("glas_0", best["mid"] + out * 5.0 + best["side"] * 2.0 + Vector3(0, 0.4, 0), best["mid"])
	sh.smash(best, -out * 6.0, "car")
	await frames(6)
	await shot("glas_1", best["mid"] + out * 5.0 + best["side"] * 2.0 + Vector3(0, 0.4, 0), best["mid"])
	await frames(90)
	await shot("glas_2", best["mid"] + out * 4.0 + best["side"] * 1.5 + Vector3(0, 0.6, 0), best["mid"] - Vector3(0, 0.9, 0))


func _poller() -> void:
	for kind: String in ["bollard", "bikestand", "bench", "ticket", "glasscont", "planterbox", "cabinet"]:
		var list: Array = main.world.placement["props"].filter(func(p: Dictionary) -> bool: return p["model"] == kind).map(func(p: Dictionary) -> Vector3: return Vector3(p["x"], float(p.get("h", 0.14)), -float(p["y"])))
		list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length() < b.length())
		for at: Vector3 in list.slice(0, 40):
			await go(at + Vector3(2, 0, 0))
			var d := free_way(at, 8.0)
			if d == Vector3.ZERO or main.systems["obstacles"].masts.pole_at(at).get("hold", false):
				continue
			var side := open_side(at, d)
			await launch(at, d, 9.0 if kind in ["bollard", "bikestand"] else 14.0, 8.0)
			main.enter_vehicle(car)                             # ohne Fahrer bremst der Wagen von selbst
			car.linear_velocity = d * (9.0 if kind in ["bollard", "bikestand"] else 14.0)
			var n := 0
			while (car.global_position - at).dot(d) < 1.0 and n < 90:
				car.test_input = Vector2(1.0, 0.0)
				await physics_frame
				n += 1
			car.test_input = Vector2.ZERO
			await frames(14)
			var p: Dictionary = main.systems["obstacles"].masts.pole_at(at)
			print(kind, ": ab ", p.get("down"), ", krumm ", main.systems["obstacles"].masts.bent.size(), ", Tempo %.1f" % car.linear_velocity.length(), ", Wagen %.1f m dahinter" % (car.global_position - at).dot(d))
			await shot(kind + "_0", at + side * 6.0 - d * 1.0 + Vector3(0, 1.7, 0), at + d * 1.6 + Vector3(0, 0.5, 0))
			await frames(110)
			main.exit_vehicle()
			drop()
			await shot(kind + "_1", at + side * 4.5 - d * 1.0 + Vector3(0, 1.7, 0), at + d * 1.6 + Vector3(0, 0.3, 0))
			break


func _trupp() -> void:
	var crew: Node = sys.parts["crew"]
	crew.clear()
	var w: Array = await wall()
	var at: Vector3 = w[0]
	var n: Vector3 = w[1]
	at.y = ground(at + n * 0.8)
	sys.parts["walls"].hit(at + Vector3(0, 0.8, 0), n, -n * 14.0, 14.0, "stone")
	crew._open(crew.cases[0])
	await go(at + n * 32.0)
	await frames(90)
	await shot("trupp", at + n * 4.6 - n.cross(Vector3.UP) * 2.2 + Vector3(0, 1.8, 0), at + n * 0.6 + Vector3(0, 0.7, 0))
