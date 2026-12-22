extends SceneTree
## Film echter Passanten im Spielbetrieb (Auftrag 59): dieselben Leute links mit den bisherigen, rechts mit den aufgenommenen
## Bewegungen (`MocapStyle`), auf einer leeren Fläche. Zeigt, was der Schalter `--anim=neu` im Spiel ändert.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 \
##     --script tools/film_street.gd -- --out=/ordner [--tempo=0] [--sek=7] [--name=passanten] [--ab=300]
## `--tempo=0`: jeder schlendert in seinem eigenen Tempo, sonst laufen alle so schnell (m/s). `--ab`: erste Kennung der Personen. `--flucht=1`: alle fliehen vor einem Schuss.

const SIDE := 60.0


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
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -190), Vector3(-190, 0, 190), Vector3(190, 0, 190), Vector3(190, 0, -190)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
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
	sun.directional_shadow_max_distance = 30.0
	root.add_child(sun)
	var img := Image.create(64, 64, true, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			img.set_pixel(x, y, Color(0.47, 0.46, 0.44) if (x / 32 + y / 32) % 2 == 0 else Color(0.38, 0.375, 0.37))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(300, 300, 1)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	fl.mesh = pm
	fl.material_override = m
	root.add_child(fl)
	var speed := float(_opt("tempo", "0"))
	var first := int(_opt("ab", "300"))
	var stage := Control.new()
	root.add_child(stage)
	var flee := _opt("flucht", "") != ""
	var runners := []
	for side in 2:
		MocapStyle.force(side == 1)
		for i in 9:
			var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
			p.setup(first + i)
			var x := (side * 2 - 1) * SIDE + (i % 3) * 1.5 - 1.5
			var z := (-2.0 if speed > 0.0 else 0.0) * speed - (i / 3) * 2.6 - (i % 3) * 0.8
			p.position = Vector3(x, 0.02, z)
			root.add_child(p)
			p.curious = false
			p.rotation.y = 0.0
			p.walk_path(PackedVector3Array([Vector3(x, 0, 120)]), speed if speed > 0.0 else 1.3 * float(p.walk_factor))
			runners.append(p)
			if side == 1:
				print("  %d: %s" % [first + i, p.motion.clips["walk"]])
		var box := SubViewportContainer.new()
		box.position = Vector2(640 * side, 0)
		var vp := SubViewport.new()
		vp.size = Vector2i(640, 720)
		vp.msaa_3d = Viewport.MSAA_4X
		vp.world_3d = root.find_world_3d()
		box.add_child(vp)
		stage.add_child(box)
		var cam := Camera3D.new()
		cam.fov = 38.0
		vp.add_child(cam)
		cam.current = true
		cam.look_at_from_position(Vector3((side * 2 - 1) * SIDE + 3.2, 1.7, 9.5), Vector3((side * 2 - 1) * SIDE, 0.95, 1.0))
		var l := Label.new()
		l.text = "ALT" if side == 0 else "NEU"
		l.position = box.position + Vector2(12, 8)
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("outline_size", 6)
		stage.add_child(l)
	var dir := _opt("out", "/tmp").path_join(_opt("name", "passanten") + "_bilder")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in 20:
		await process_frame
	if flee:                                      # Schuss von hinten: jeder zweite rudert mit den Armen, die anderen ducken sich
		for i in runners.size():
			var p = runners[i]
			p.panic(p.global_position - Vector3(0, 0, 4))
			p.motion.panic = 0.0
			for tries in 60:
				if p.motion.panic_kind == ("Run_Flail" if i % 2 == 0 else "Run_Cover") and p.motion.panic_want > 0.0:
					break
				p.motion.panic_want = 0.0
				p.motion.begin_flee(true)
			p.motion.panic_left = 9.0
	for f in int(float(_opt("sek", "7")) * 30.0):
		await process_frame
		await process_frame
		root.get_texture().get_image().save_jpg(dir.path_join("%04d.jpg" % f), 0.92)
	var mp4 := _opt("out", "/tmp").path_join(_opt("name", "passanten") + ".mp4")
	var log := []
	var err := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", "30", "-i", dir.path_join("%04d.jpg"), "-c:v", "libx264",
			"-pix_fmt", "yuv420p", "-crf", "22", "-movflags", "+faststart", mp4], log, true)
	print("Film: %s (ffmpeg %d) %s" % [mp4, err, "".join(log)])
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	DirAccess.remove_absolute(dir)
	quit()
