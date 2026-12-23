extends SceneTree
## Messung für die Zweiräder (Auftrag 66, zweiter Teil): Tempo aus dem Stand und bergauf, Sturz gegen Wand, Auto, Mast und Bordstein, Leute umfahren.
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_bikes.gd -- [--teil=tempo|sturz|leute]

const TOP := {"bike": 25.0, "scooter": 20.0, "moped": 45.0, "motorbike": 60.0}
var lab


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--teil="):
			part = a.trim_prefix("--teil=")
	await process_frame
	seed(5)
	lab = load("res://tools/hit_lab.gd").new()
	await lab.full(self, false)
	if part in ["", "tempo"]:
		await _speed()
	if part in ["", "sturz"]:
		await _crash()
	if part in ["", "leute"]:
		await _people()
	quit()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _fresh(kind: String, at := Vector3.ZERO):
	Input.action_release("move_forward")
	await lab.clear()
	lab.gs.down = false
	lab.gs.health = 100.0
	lab.player.down_t = 0.0
	if not lab.player.active:
		lab.player.set_active(true)
	var w = lab.seat_player(kind, at, 0.0)
	await _ticks(4)
	return w


func _box(size: Vector3, at: Vector3, tilt := 0.0, layer := 1) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = size
	b.add_child(c)
	b.collision_layer = layer
	b.rotation.x = tilt
	b.position = at
	root.add_child(b)
	return b


func _speed() -> void:
	print("Tempo: aus dem Stand mit W, ohne zu schalten")
	for slope: float in [0.0, 0.05]:
		for kind: String in ["bike", "scooter", "moped", "motorbike"]:
			var hill: StaticBody3D = null
			var z0 := 0.0
			if slope > 0.0:
				var ang := atan(slope)
				hill = _box(Vector3(20, 2, 400), Vector3(0, 0, -200) + Vector3(0, 200.0 * slope - 1.0 / cos(ang), 0), ang)
				z0 = -4.0
			var w = await _fresh(kind, Vector3(0, absf(z0) * slope, z0))
			Input.action_press("move_forward")
			var goal := {"bike": 24.5, "scooter": 20.5, "moped": 44.0, "motorbike": 100.0}[kind] as float
			var t_goal := -1.0
			var line := ""
			for i in 1500:
				await physics_frame
				var kmh: float = w.speed * 3.6
				if t_goal < 0.0 and kmh >= goal:
					t_goal = (i + 1) / 60.0
				if (i + 1) in [120, 300, 600, 900, 1500]:
					line += "  %ds %.1f" % [(i + 1) / 60, kmh]
			print("%-9s %3.0f %%  km/h nach:%s   | %.0f km/h nach %.1f s, Gang %d" % [kind, slope * 100.0, line, goal, t_goal, w.gear])
			Input.action_release("move_forward")
			if hill != null:
				hill.queue_free()


func _crash() -> void:
	print("Sturz: Weg der Hüfte ab dem Hindernis (m), Höhe, Drehung, Schaden, bis er steht")
	for what: String in ["wand", "auto", "mast", "stufe"]:
		for kind: String in ["bike", "scooter", "moped", "motorbike"]:
			var w = await _fresh(kind, Vector3(0, 0, 9.0))
			var extra: Array = []
			match what:
				"wand": extra.append(_box(Vector3(12, 4, 0.5), Vector3(0, 2, -0.25)))
				"mast": extra.append(_box(Vector3(0.16, 5, 0.16), Vector3(0, 2.5, -0.08)))
				"stufe": extra.append(_box(Vector3(12, 0.45, 8.0), Vector3(0, 0.225, -4.0)))
				"auto":
					var car = lab.traffic_vehicle("car", "klein", Vector3(0, 0, -0.95), 0.0)
					car.dir = Vector2(1, 0)
					car.snap_pose()
					car.state = "dwell"
					car.node.apply_pose(1.0)
			w.speed = TOP[kind] / 3.6
			Input.action_press("move_forward")
			var you = lab.impact.you
			var hit := false
			var top := 0.0
			var far := -99.0
			var up := -1.0
			var t := 0
			var turn := 0.0
			var was := Basis.IDENTITY
			var end := Vector3.ZERO
			for i in 900:
				await physics_frame
				if you.active():
					var h: Vector3 = you.hips()
					var b: Basis = you.body.skeleton.global_transform.basis * you.body.skeleton.get_bone_global_pose(0).basis if you.body.get("skeleton") != null else Basis.IDENTITY
					if hit:
						turn += Quaternion(was.orthonormalized()).angle_to(Quaternion(b.orthonormalized()))
					was = b
					hit = true
					t += 1
					top = maxf(top, h.y)
					far = maxf(far, -h.z)
					end = h
					if lab.gs.down and t > 300:
						break
				elif hit:
					up = t / 60.0
					break
				elif i > 200:
					break
			Input.action_release("move_forward")
			print("%-6s %-9s %2.0f km/h: %s weit %.1f, Ende (%.1f, %.1f), hoch %.2f, gedreht %4.0f°, Schaden %.0f, steht nach %.1f s" % [what, kind, TOP[kind], "fliegt," if hit else "KEIN STURZ,", far, -end.z, end.x, top, rad_to_deg(turn), 100.0 - lab.gs.health, up])
			for e in extra:
				e.queue_free()


func _people() -> void:
	print("Leute umfahren: Versatz zur Mitte, Tempo; was mit der Person und dem Fahrer geschieht")
	for kind: String in ["bike", "scooter", "moped", "motorbike"]:
		for off: float in [0.0, 0.35, 0.55]:
			for kmh: float in [8.0, 14.0, 20.0, 45.0]:
				if kmh > TOP[kind] + 1.0:
					continue
				var w = await _fresh(kind, Vector3(0, 0, 6.0))
				var ped = lab.ped(Vector3(off, 0, 0), PI * 0.5)
				await _ticks(3)
				w.speed = kmh / 3.6
				Input.action_press("move_forward")
				var from: Vector3 = ped.global_position
				var states := {}
				for i in 150:
					await physics_frame
					states[lab.PedC.State.keys()[ped.state]] = true
				Input.action_release("move_forward")
				var me := "stürzt" if lab.riding.mounted != w else "fährt %2.0f km/h" % (w.speed * 3.6)
				print("%-9s Versatz %.2f, %2.0f km/h: Person %4.1f m weit, Gesundheit %3.0f, %-24s | Fahrer %s" % [kind, off, kmh, Vector2(ped.global_position.x - from.x, ped.global_position.z - from.z).length(), ped.health, ",".join(states.keys()), me])
