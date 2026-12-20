extends SceneTree
## Bilder der Ego-Hände in allen Haltungen, vor ruhigem Grund, ohne Welt (schnell):
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_hands.gd -- <Ordner>
## Schreibt hands_<haltung>.png in den Ordner.

func _initialize() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if not String(a).begins_with("--"):
			out = String(a)
	var ground := ""
	var cross := false
	var close := false
	var study := false
	var tag := ""                             # Zusatz im Dateinamen (`--name=...`)
	var view_from := Vector3(-0.2, 0.3, -0.27)    # Standort der Studien-Kamera im Raum des rechten Arms (`--blick=x,y,z`)
	var turn := 0.0
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--grund="):
			ground = String(a).substr(8)      # hell oder dunkel (Waffe bei Tag und nachts)
		if String(a).begins_with("--dreh="):
			turn = float(String(a).substr(7))   # Hände um die Hochachse drehen: Waffe von der Seite ansehen
		if String(a) == "--nah":
			close = true                      # Nahaufnahme der rechten Hand (enger Blickwinkel, Hand in die Mitte)
		if String(a).begins_with("--blick="):
			var parts := String(a).substr(8).split(",")
			view_from = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
		if String(a).begins_with("--name="):
			tag = "_" + String(a).substr(7)
		if String(a) == "--studie":
			study = true                      # Handstudie: rechte Hand aus der Nähe von schräg vorn oben (Form der Finger beurteilen)
		if String(a) == "--kreuz":
			cross = true                      # Fadenkreuz-Markierung in der Bildmitte (Zielen prüfen)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.2, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.ambient_light_energy = 1.1
	var sun_energy := 0.8
	if ground == "hell":
		env.background_color = Color(0.66, 0.7, 0.74)
		env.ambient_light_energy = 1.3
	elif ground == "dunkel":
		env.background_color = Color(0.03, 0.035, 0.05)
		env.ambient_light_color = Color(0.25, 0.3, 0.45)
		env.ambient_light_energy = 0.18
		sun_energy = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.light_energy = sun_energy
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	root.add_child(cam)
	cam.make_current()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--stil="):
			HandStyle.use(String(a).substr(7))      # klassik, kantig, weich, block (`scripts/hand_style.gd`)
	var hands := Hands.new()
	cam.add_child(hands)
	hands.rotation_degrees.y = turn
	if close:
		cam.fov = 26.0
		hands.scale = Vector3.ONE                 # Nahaufnahme zeigt die wahre Form, ohne die Streckung des Stils
		hands.position = Vector3(-0.1, 0.19, 0.02)
	if study:
		hands.scale = Vector3.ONE
		hands.position = Vector3.ZERO
	if turn != 0.0:
		hands.position = Vector3(-0.13, 0.15, -0.1)
	for a in OS.get_cmdline_user_args():
		# Ausführung für die Bilder: Jacke (Standard), dunkler Hoodie mit hochgekrempelten Ärmeln, T-Shirt
		if String(a) == "--look=hoodie":
			hands.set_look({"sleeve_kind": "hoodie", "sleeve_roll": 0.75, "sleeve": Color(0.1, 0.1, 0.12), "cuff": Color(0.15, 0.15, 0.17)})
		elif String(a) == "--look=tee":
			hands.set_look({"sleeve_kind": "tee", "bracelet": false})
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
		"phone": func() -> void: hands.start_phone(0.0),
		"gun": func() -> void: hands.set_weapon("pistol"),
		"gun_aim": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(1.0),
		"gun_fire": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(1.0),
		"gun_draw": func() -> void: hands.set_weapon("pistol"),
		"gun_reload": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(0.0),
		"gun_reload2": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(0.0),
		"revolver": func() -> void: hands.set_weapon("revolver"),
		"revolver_aim": func() -> void:
			hands.set_weapon("revolver")
			hands.set_aim(1.0),
		"shotgun": func() -> void: hands.set_weapon("shotgun"),
		"shotgun_aim": func() -> void:
			hands.set_weapon("shotgun")
			hands.set_aim(1.0),
		"smg": func() -> void: hands.set_weapon("smg"),
		"smg_aim": func() -> void:
			hands.set_weapon("smg")
			hands.set_aim(1.0),
		"bat": func() -> void: hands.set_weapon("bat"),
		"bat_wind": func() -> void: hands.set_weapon("bat"),
		"bat_hit": func() -> void: hands.set_weapon("bat"),
		"bat_swing": func() -> void: hands.set_weapon("bat"),
		"bat_follow": func() -> void: hands.set_weapon("bat"),
		"knife": func() -> void: hands.set_weapon("knife"),
		"knife_stab": func() -> void: hands.set_weapon("knife"),
		"sleeves_up": func() -> void:
			hands.set_look({"sleeve_roll": 0.8, "sleeve_kind": "hoodie"})
			hands.guard_time = 9999.0,
	}
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
	var wanted := only.split(",")
	for name in poses:
		if only != "" and not wanted.has(name):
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
		hands.stop_phone()
		hands._remove_weapon()
		hands.gun_drawn = false
		hands.swing_t = -1.0
		hands._draw_cur = 0.0
		hands._aim_cur = 0.0
		hands.aim_amount = 0.0
		hands.recoil = 0.0
		hands.reload_progress = -1.0
		poses[name].call()
		var hold := {"bat_wind": 0.28, "bat_hit": 0.46, "bat_swing": 0.62, "bat_follow": 0.84, "knife_stab": 0.42}
		for i in (9 if name == "gun_draw" else 70):      # Ziehen: nur ein Drittel der Zeit, mitten in der Bewegung
			if hold.has(name):
				hands.swing_t = float(hold[name])      # Hieb auf einer Stelle festhalten
				hands.swing_kind = "knife" if name.begins_with("knife") else "bat"
			hands.update_motion(0.016, 0.0, 0.0, hands.blocking)
		if name == "gun_fire":
			hands.fire_kick(0.06)
			hands.update_motion(0.016, 0.0, 0.0, false)
		elif name == "gun_reload" or name == "gun_reload2":
			hands.set_reload(0.32 if name == "gun_reload" else 0.68)
			for i in 40:
				hands.update_motion(0.016, 0.0, 0.0, false)
		if study:
			# Handstudie: eigene Kamera schräg über der rechten Hand, die Form von Fingern, Hand und Unterarm aus der Nähe
			var arm: Node3D = hands.arms[1]
			var cam2 := Camera3D.new()
			cam2.fov = 44.0
			cam2.near = 0.02
			root.add_child(cam2)
			cam2.look_at_from_position(arm.to_global(view_from), arm.to_global(Vector3(0.0, 0.0, -0.06)), arm.global_basis.y)
			cam2.make_current()
			var fill := DirectionalLight3D.new()       # Aufheller aus Blickrichtung, sonst liegt die gezeigte Seite im Schatten
			fill.light_energy = 0.45
			cam2.add_child(fill)
			for i in 3:
				await process_frame
		for i in 3:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		if study:
			cam.make_current()
			for c in root.get_children():
				if c is Camera3D and c != cam:
					c.queue_free()
		if cross:
			for d in range(-6, 7):
				img.set_pixel(img.get_width() / 2 + d, img.get_height() / 2, Color(1, 0.1, 0.1))
				img.set_pixel(img.get_width() / 2, img.get_height() / 2 + d, Color(1, 0.1, 0.1))
		img.save_png("%s/hands_%s%s%s%s.png" % [out, name, tag, ("_" + ground) if ground != "" else "", ("_" + HandStyle.id) if HandStyle.id != "klassik" else ""])
		print("Bild ", name)
	quit()
