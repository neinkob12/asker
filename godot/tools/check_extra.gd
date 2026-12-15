extends RefCounted
## Zusatzprüfungen für check_game.gd (Rand und Festhängen, Arme, Fahrrad und E-Roller). Wird von check_game.gd geladen:
## `await load("res://tools/check_extra.gd").new().run(self)`; `t` ist das Prüfskript (hat `main`, `ok()`, `wait()`, `press()`).

var t
var main


func run(test) -> void:
	t = test
	main = test.main
	print("Rand und Festhängen")
	await _check_safety_net()
	print("Arme")
	_check_hands()


# --- Sicherheitsnetz ---

func _check_safety_net() -> void:
	var pl = main.player
	var net: SafetyNet = main.safety
	main.busy_scene = false
	pl.input_enabled = true
	pl.velocity = Vector3.ZERO
	pl.global_position = main.spawn_point
	await t.wait(1.6)
	t.ok(net.safe_points.size() >= 2, "Netz merkt sichere Punkte (%d)" % net.safe_points.size())
	var rescues := net.rescues
	# Käfig: vier Wände eng um den Körper, kein Weg hinaus
	var cage_at: Vector3 = main.spawn_point + Vector3(7, 0, 0)
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(cage_at + Vector3(0, 3, 0), cage_at + Vector3(0, -3, 0), 1)
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		cage_at = hit["position"]
	var cage := StaticBody3D.new()
	cage.collision_layer = 1
	main.add_child(cage)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 3.0, 1.4) if d.x != 0 else Vector3(1.4, 3.0, 0.2)
		cs.shape = box
		cs.position = d * 0.46 + Vector3(0, 1.5, 0)
		cage.add_child(cs)
	cage.global_position = cage_at
	pl.global_position = cage_at + Vector3(0, 0.05, 0)
	pl.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await t.wait(0.6)
	var near: bool = pl.global_position.distance_to(cage_at) < 0.5
	t.ok(near, "Käfig hält den Spieler fest (Probe ist echt)")
	await t.wait(3.2)
	Input.action_release("move_forward")
	t.ok(net.rescues == rescues + 1, "Festhängen: das Netz greift nach etwa 1,5 s (%d Rettungen)" % (net.rescues - rescues))
	t.ok(pl.global_position.distance_to(cage_at) > 2.5 and pl.global_position.y > -0.5, "Festhängen: Spieler steht wieder frei, weit vom Käfig")
	cage.queue_free()
	# Wer nur gegen eine Wand läuft, wird nicht versetzt
	var before := net.rescues
	var wall_ray := PhysicsRayQueryParameters3D.create(pl.global_position + Vector3(0, 1, 0), pl.global_position + Vector3(0, 1, 0) + Vector3(-40, 0, 0), 1)
	var wall := space.intersect_ray(wall_ray)
	if not wall.is_empty():
		pl.global_position = (wall["position"] as Vector3) + Vector3(3.0, -0.95, 0)
		pl.rotation.y = PI * 0.5
		pl.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		await t.wait(3.0)
		Input.action_release("move_forward")
		t.ok(net.rescues == before, "Gegen eine Wand laufen löst das Netz nicht aus")
	# Unter den Boden gefallen
	var r2 := net.rescues
	pl.global_position = Vector3(pl.global_position.x, -6.0, pl.global_position.z)
	await t.wait(1.2)
	t.ok(net.rescues == r2 + 1 and pl.global_position.y > -1.0, "Unter den Boden gefallen: das Netz setzt zurück")
	pl.velocity = Vector3.ZERO



# --- Arme: kein offenes Ende im Bild ---

func _check_hands() -> void:
	var h: Hands = main.player.hands
	var worst := 0
	var checked := 0
	var states: Array = []
	for aspect in [16.0 / 9.0, 21.0 / 9.0]:
		states.append(["rest", aspect])
		states.append(["guard", aspect])
		states.append(["block", aspect])
		states.append(["handover", aspect])
		states.append(["joint", aspect])
		for side in 2:
			for i in 11:
				states.append(["punch%d:%d" % [side, i], aspect])
	for st in states:
		var name := String(st[0])
		h.mode = Hands.Mode.REST
		h.guard_time = 0.0
		h.blocking = false
		h.punch_t = -1.0
		h.punch_len = 0.3
		h.handover_left = 0.0
		h.joint_left = 0.0
		h.prop_goods.visible = false
		h.prop_cash.visible = false
		h.prop_joint.visible = false
		match name.split(":")[0]:
			"guard":
				h.guard_time = 9999.0
			"block":
				h.blocking = true
			"handover":
				h.start_handover(9999.0, true)
			"joint":
				h.start_joint(9999.0)
			"punch0", "punch1":
				h.punch_len = 1e6
				h.punch_t = float(name.split(":")[1]) / 10.0 * 0.999
				h.punch_side = int(name.substr(5, 1))
		for k in 70:
			h.update_motion(0.016, 0.0, 0.0, h.blocking)
		var cuts := h.visible_cuts(78.0, st[1], 0.06)
		checked += 1
		worst = maxi(worst, cuts)
		if cuts > 0:
			print("    offenes Ende sichtbar: ", name, " Seitenverhältnis ", snappedf(st[1], 0.01))
	t.ok(worst == 0, "Arme: kein offenes Ende im Bild (%d Haltungen und Schlagphasen, 16:9 und 21:9)" % checked)
	h.mode = Hands.Mode.REST
	h.punch_t = -1.0
	h.punch_len = 0.3
	h.guard_time = 0.0
	h.blocking = false
