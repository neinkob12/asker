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
