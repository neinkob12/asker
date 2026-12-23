extends SceneTree
## Kontaktbogen einer Schlägerei (Auftrag 63): ein Passant geht auf dich los, von der Seite und aus deinen Augen, auf leerer Fläche.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_brawl.gd -- --out=/ordner [--was=angriff|verlierer] [--ab=300]
## Schreibt brawl_<was>.png: je Spalte ein Zeitpunkt (Sekunden im Protokoll), oben von der Seite, unten aus den Augen.

class Dummy extends CharacterBody3D:
	var weapon_drawn := false
	var melee_drawn := false
	var ride = null
	var hurt: Array = []
	var t := 0.0
	func take_damage(a: float, _p: Vector3) -> void:
		hurt.append([snappedf(t, 0.01), a])


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-90, 0, -90), Vector3(-90, 0, 90), Vector3(90, 0, 90), Vector3(90, 0, -90)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	reg.navigation_layers = 3
	root.add_child(reg)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.60, 0.67, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	fl.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.41, 0.4)
	fl.material_override = m
	root.add_child(fl)
	var pl := Dummy.new()
	pl.add_to_group("player")
	root.add_child(pl)
	var post := MeshInstance3D.new()                 # hier steht der Spieler
	var cap := CapsuleMesh.new()
	cap.radius = 0.12
	cap.height = 1.7
	post.mesh = cap
	post.position.y = 0.85
	post.layers = 2
	pl.add_child(post)
	var what := _opt("was", "angriff")
	var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
	p.setup(int(_opt("ab", "300")))
	p.position = Vector3(0, 0.02, -3.4)
	root.add_child(p)
	p.temper = "fight"
	p.player_ref = pl
	p.look_yaw = p.yaw_to(Vector3.ZERO)
	p.rotation.y = p.look_yaw
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = 50
	for i in 30:
		await process_frame
	if what == "angriff":
		p.confront(Vector3.ZERO, true)
	var tiles: Array = []
	var from := float(_opt("von", "0.0"))
	var step := int(_opt("schritt", "8"))
	var f := 0
	while tiles.size() < 20 and f < 1200:
		await physics_frame
		f += 1
		pl.t = f / 60.0
		if what == "verlierer" and f % 30 == 5 and f < 170:
			p.take_hit(Vector3(0, 0.1, -1), 22.0, Vector3.ZERO)
		if f / 60.0 < from or f % step != 0:
			continue
		var pair: Array = []
		for view in 2:
			if view == 0:
				cam.look_at_from_position(Vector3(3.4, 1.4, -0.9), Vector3(0, 1.0, -0.9))
				cam.cull_mask = 3
			else:
				cam.look_at_from_position(Vector3(0, 1.66, 0), p.global_position + Vector3(0, 1.3, 0))
				cam.cull_mask = 1
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img = img.get_region(Rect2i(430, 0, 420, 720) if view == 0 else Rect2i(320, 0, 640, 720))
			img.resize(192, 329 if view == 0 else 216, Image.INTERPOLATE_BILINEAR)
			pair.append(img)
		tiles.append(pair)
		print("%.2f s: Zustand %d, holt aus %s, Treffer in %.2f" % [f / 60.0, p.state, p.fight_windup >= 0.0, p.fight_hit_pending])
	var sheet := Image.create(1920, 1090, false, Image.FORMAT_RGB8)
	for i in tiles.size():
		var o := Vector2i(i % 10 * 192, i / 10 * 545)
		sheet.blit_rect(tiles[i][0], Rect2i(0, 0, 192, 329), o)
		sheet.blit_rect(tiles[i][1], Rect2i(0, 0, 192, 216), o + Vector2i(0, 329))
	sheet.save_png(_opt("out", "/tmp").path_join("brawl_%s.png" % what))
	print("Bild fertig, Treffer beim Spieler: ", pl.hurt)
	quit(0)
