extends "res://tools/check_bus_drive.gd"
## Bilder vom Bus als Tatort und Beute in der Stadt (Auftrag 67), eins nach dem anderen aus einem Ablauf:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --fixed-fps 60 --script tools/shot_bus_drive.gd -- --aus=<Ordner> [--stunde=15] [--nur=schaden]
## `--nur=schaden` lässt Tatort und Fahrt weg und zeigt nur Beulen, Scheiben, Innenraum und Brand.

var out := ""
var cam: Camera3D


func _run() -> void:
	out = _arg("aus", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_bus_drive.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var hour := float(_arg("stunde", "15"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,transit,impact,crime,carjack,carfire", "nocustomers": "1", "nopatrol": "1", "hour": str(hour)}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	player = main.player
	ride = main.systems.get("transit")
	traffic = main.systems.get("traffic")
	sim = traffic.sim
	main.day_night.running = false
	main.day_night.hour = hour
	main.day_night.target_hour = hour
	main.day_night.apply()
	sim.enabled_density = 0.0
	cam = Camera3D.new()
	cam.fov = 62.0
	root.add_child(cam)
	if _arg("nur") == "schaden":
		await _damage(await own_bus())
		gs.delete_save()
		quit()
		return
	var bus = await bus_on_road(110.0, 5.0)
	var t = bus.node.transit
	shoot(t._driver, 500.0)
	shoot(t.riders.recs[4]["fig"], 500.0)
	await wait(3.2)
	await shot("1_alarm", t, Vector3(9.0, 2.6, -3.0), Vector3(1.0, 1.2, 5.0))
	await until(func(): return t.riders.living() == 0, 12.0)
	await wait(1.0)
	var dead: Dictionary = t.riders.recs[0]
	await shot("2_innen", t, Vector3(0.0, 2.2, 5.6), t.to_lane(dead["fig"].global_position, t.phys) + Vector3(0, 0.9, 0))
	await shot("3_fahrer", t, Vector3(0.7, 1.9, 2.4), Vector3(-0.7, 1.2, 1.2))
	at_front_door(t)
	traffic.take_bus(bus.node)
	var b = main.current_vehicle
	await wait(1.5)
	await shot("4_verfolger")
	await shot("5_tueren", t, Vector3(6.5, 1.8, -3.5), Vector3(0.6, 1.4, 3.0))
	b.toggle_doors()
	b.test_input = Vector2(1, 0)
	await wait(3.0)
	await shot("6_fahrt")
	b.test_input = Vector2(0.4, 0.9)
	await wait(1.2)
	await shot("7_kurve", t, Vector3(5.5, 1.6, -4.0), Vector3(0.3, 1.0, 3.0))
	b.test_input = Vector2(0, 0)
	b.test_brake = 1.0
	await wait(2.5)
	await _damage(b)
	gs.delete_save()
	quit()


func _damage(b) -> void:
	var t = b.cabin
	var mid: Vector3 = b.global_transform * Vector3(1.27, 1.7, -2.0)
	for i in 3:
		b.glass_hit(mid + b.global_transform.basis.z * (1.6 * i), -b.global_transform.basis.x)
	b.glass_hit(mid + Vector3(0, 0.1, 0), -b.global_transform.basis.x)
	b.glass_hit(mid + Vector3(0, 0.2, 0), -b.global_transform.basis.x)
	b.take_hit(13.0, b.global_transform * Vector3(0.5, 1.2, -6.0), null)
	await wait(0.6)
	await shot("8_schaden", t, Vector3(6.0, 2.0, -4.0), Vector3(0.6, 1.4, 3.0))
	await shot("8b_scheiben", t, Vector3(3.6, 1.8, 5.0), Vector3(1.2, 1.7, 5.0))
	await shot("8c_front", t, Vector3(1.8, 1.7, -3.6), Vector3(0.3, 1.2, 0.0))
	await shot("9_innen_fahrbar", t, Vector3(0.0, 2.2, 8.0), Vector3(0.0, 1.2, 0.0))
	var fire: Node3D = b.become_fire()
	fire.ignite(true)
	await wait(4.0)
	cam.global_position = fire.global_transform * Vector3(8.0, 3.0, 9.0)
	cam.look_at(fire.global_position + Vector3(0, 1.4, 0))
	cam.make_current()
	await shot("10_feuer")


## `at` und `look` im Gang des Wagens (x rechts, d hinter der Nase); ohne Wagen gilt die Kamera des Spiels.
func shot(name: String, t = null, at := Vector3.ZERO, look := Vector3.ZERO) -> void:
	var old := root.get_camera_3d()
	if t != null:
		cam.global_position = t.to_world(at, t.phys)
		cam.look_at(t.to_world(look, t.phys))
		cam.make_current()
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
	if t != null and is_instance_valid(old):
		old.make_current()
	print("Bild ", name)
