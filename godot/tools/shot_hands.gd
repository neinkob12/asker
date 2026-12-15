extends SceneTree
## Bilder der Ego-Hände in allen Haltungen, vor ruhigem Grund, ohne Welt (schnell):
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_hands.gd -- <Ordner>
## Schreibt hands_<haltung>.png in den Ordner.

func _initialize() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		out = String(a)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.2, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.ambient_light_energy = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.light_energy = 0.8
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	root.add_child(cam)
	cam.make_current()
	var hands := Hands.new()
	cam.add_child(hands)
	await process_frame
	await process_frame
	var poses := {
		"rest": func() -> void: pass,
		"guard": func() -> void: hands.guard_time = 9999.0,
		"block": func() -> void: hands.blocking = true,
		"punch": func() -> void:
			hands.punch_len = 1e6
			hands.punch_t = 0.45
			hands.punch_side = 1,
		"punchl": func() -> void:
			hands.punch_len = 1e6
			hands.punch_t = 0.45
			hands.punch_side = 0,
		"handover": func() -> void: hands.start_handover(9999.0, true),
		"cash": func() -> void: hands.start_handover(9999.0, false),
		"joint": func() -> void: hands.start_joint(9999.0),
	}
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
	for name in poses:
		if only != "" and name != only:
			continue
		hands.mode = Hands.Mode.REST
		hands.guard_time = 0.0
		hands.blocking = false
		hands.punch_t = -1.0
		hands.punch_len = 0.3
		hands.prop_goods.visible = false
		hands.prop_cash.visible = false
		hands.prop_joint.visible = false
		hands.handover_left = 0.0
		hands.joint_left = 0.0
		poses[name].call()
		for i in 70:
			hands.update_motion(0.016, 0.0, 0.0, hands.blocking)
		for i in 3:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/hands_%s.png" % [out, name])
		print("Bild ", name)
	quit()
