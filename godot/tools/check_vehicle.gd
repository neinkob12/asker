extends SceneTree
## Prüfskript Auto: godot --headless --path godot --script tools/check_vehicle.gd
## Stellt ein Auto auf die Straße, lässt es ruhen, beschleunigt, lenkt und bremst; gibt Zahlen aus.

const MODEL := "van"

func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	await process_frame
	# freie Testfläche weit draußen (Oberkante y=0)
	var floor_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(3000, 2, 3000)
	fcs.shape = fb
	floor_body.add_child(fcs)
	floor_body.position = Vector3(0, -1, 3000)
	root.add_child(floor_body)
	var v = main.spawn_vehicle(MODEL, Color(0.1, 0.25, 0.5), Transform3D(Basis.IDENTITY, Vector3(0, 0.0, 3000)))
	# Straße suchen: Raycast, ob Boden da ist
	var space := root.world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(v.global_position + Vector3(0, 5, 0), v.global_position + Vector3(0, -5, 0), 1))
	print("Boden unter Auto bei y=", hit.get("position", Vector3.ZERO).y)
	main.enter_vehicle(v)
	v.test_input = Vector2(0, 0)
	for i in 120:
		await physics_frame
	print("ruhend: y=%.3f, Raeder y:" % v.global_position.y)
	for w in v.wheels:
		var ground: float = w.global_position.y - w.wheel_radius
		var gh: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(w.global_position, w.global_position + Vector3(0, -3, 0), 1))
		print("  Boden y=", gh.get("position", Vector3.ZERO).y)
		print("  Rad %s Nabe=%.3f unten=%.3f Kontakt=%s" % [w.name, w.global_position.y, ground, w.is_in_contact()])
	var p0: Vector3 = v.global_position
	v.test_input = Vector2(1, 0)
	var t := 0.0
	var reached := {}
	for i in 60 * 14:
		await physics_frame
		t += 1.0 / 60.0
		var kmh: float = v.forward_speed() * 3.6
		for mark in [50, 100]:
			if kmh >= mark and not reached.has(mark):
				reached[mark] = t
	print("Beschleunigung: ", reached, " Endtempo km/h=%.1f" % (v.forward_speed() * 3.6), " Strecke m=%.1f" % v.global_position.distance_to(p0))
	v.test_input = Vector2(1, 1)
	var yaw0: float = v.rotation.y
	for i in 90:
		await physics_frame
	print("Lenken links 1,5 s: Kursaenderung Grad=%.1f, Tempo km/h=%.1f, Lage up.y=%.2f" % [rad_to_deg(angle_difference(yaw0, v.rotation.y)), v.forward_speed() * 3.6, v.global_transform.basis.y.y])
	v.test_input = Vector2(-1, 0)
	var tb := 0.0
	for i in 60 * 6:
		await physics_frame
		tb += 1.0 / 60.0
		if v.forward_speed() < 0.5:
			break
	print("Bremsen bis Stillstand: %.2f s" % tb)
	# aussteigen
	main.exit_vehicle()
	await physics_frame
	await physics_frame
	print("Spieler steht neben dem Auto: Abstand=%.2f m, aktiv=%s" % [main.player.global_position.distance_to(v.global_position), main.player.active])
	quit()
