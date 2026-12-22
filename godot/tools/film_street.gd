extends SceneTree
## Film echter Passanten im Spielbetrieb (Auftrag 59): dieselben Leute links mit den bisherigen, rechts mit den aufgenommenen
## Bewegungen (`MocapStyle`), auf einer leeren Fläche. Zeigt, was der Schalter `--anim=alt` im Spiel ändert.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 \
##     --script tools/film_street.gd -- --out=/ordner [--tempo=0] [--sek=7] [--name=passanten] [--ab=300]
## `--szene=wege`: zwei Leute gehen los, halten an, drehen sich um 90 und 180 Grad (Auftrag 59, „Körper“); `--szene=schreck`: sechs
## Leute stehen und gehen, ein Schuss fällt, alle erschrecken und fliehen. Am Ende steht je Seite, wie weit die Füße gerutscht sind.
## Diese Szenen filmt eine mitlaufende Kamera, `--blick=seite|vorn|hinten`.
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
	var scene := _opt("szene", "")
	var runners := []
	for side in 2:
		MocapStyle.force(side == 1)
		for i in int({"": 9, "wege": 2, "schreck": 6}[scene]):
			var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
			p.setup(first + i)
			var x := (side * 2 - 1) * SIDE + (i % 3) * 1.5 - 1.5
			var z := (-2.0 if speed > 0.0 else 0.0) * speed - (i / 3) * 2.6 - (i % 3) * 0.8
			p.position = Vector3(x, 0.02, z)
			root.add_child(p)
			p.curious = false
			p.rotation.y = 0.0
			if scene == "":
				p.walk_path(PackedVector3Array([Vector3(x, 0, 120)]), speed if speed > 0.0 else 1.3 * float(p.walk_factor))
			else:
				_place(p, scene, side, i)
			runners.append(p)
			if side == 1:
				print("  %d: %s" % [first + i, p.motion.clips["walk"]])
		var box := SubViewportContainer.new()
		box.position = Vector2(640 * side, 0)
		var vp := SubViewport.new()
		vp.size = Vector2i(640, 720)
		vp.scaling_3d_scale = float(_opt("schaerfe", "1"))
		vp.msaa_3d = Viewport.MSAA_4X
		vp.world_3d = root.find_world_3d()
		box.add_child(vp)
		stage.add_child(box)
		var cam := Camera3D.new()
		cam.fov = 38.0
		vp.add_child(cam)
		cam.current = true
		var at := Vector3((side * 2 - 1) * SIDE, 0.0, 0.0)
		if scene == "":
			cam.look_at_from_position(at + Vector3(3.2, 1.7, 9.5), at + Vector3(0, 0.95, 1.0))
		_cams.append(cam)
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
	var every := 2 * int(_opt("dichte", "1"))                # --dichte=2: 15 Bilder/s, schneller; --nurmessen=1: ohne Bilder (geht --headless)
	var blind := _opt("nurmessen", "") != ""
	var late := Late.new()                    # misst am Ende jedes Bildes, was wirklich gezeigt wird
	root.add_child(late)
	for f in int(float(_opt("sek", "7")) * 60.0 / every):
		for part in every:
			await late.done
			_drive(runners, scene, f * every + part)
		_follow(runners, scene, f == 0)
		if blind:
			continue
		root.get_texture().get_image().save_jpg(dir.path_join("%04d.jpg" % f), 0.92)
	var mp4 := _opt("out", "/tmp").path_join(_opt("name", "passanten") + ".mp4")
	var log := []
	var err := 0 if blind else OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(60 / every), "-i", dir.path_join("%04d.jpg"), "-c:v", "libx264",
			"-pix_fmt", "yuv420p", "-crf", "22", "-movflags", "+faststart", mp4], log, true)
	for side in 2:
		var part: Array = runners.filter(func(p) -> bool: return (p.position.x > 0.0) == (side == 1))
		var way := 0.0
		var slip := 0.0
		for p in part:
			way += float(_track[p]["way"])
			slip += float(_track[p]["slip"])
		print("%s: Weg %.1f m, Füße gerutscht %.2f m (%.1f %%)" % ["neu" if side == 1 else "alt", way, slip, 100.0 * slip / maxf(way, 0.01)])
		if side == 1:
			for p in part:
				print("  ", p.steps.counts, "  Nachsetzen ", p.foot_lock.resteps if p.foot_lock != null else 0)
	print("Film: %s (ffmpeg %d) %s" % [mp4, err, "".join(log)])
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	DirAccess.remove_absolute(dir)
	quit()


## Kommt in jedem Bild als Letzter dran, nach Physik, Animation und allen Schichten am Skelett.
class Late extends Node:
	signal done

	func _init() -> void:
		process_priority = 100000

	func _process(_delta: float) -> void:
		done.emit()


var _track := {}                         # Figur -> {way, slip, last, leg, wait}


var _cams: Array[Camera3D] = []
var _seen := [Vector3.ZERO, Vector3.ZERO]


## Kamera nah dran und mitlaufend (nicht bei den alten Szenen): `--blick=seite|vorn|hinten`
func _follow(all: Array, scene: String, first: bool) -> void:
	if scene == "":
		return
	var from: Vector3 = {"seite": Vector3(6.6, 1.5, 1.2), "vorn": Vector3(2.6, 1.6, 6.4), "hinten": Vector3(2.4, 1.7, -6.4)}[_opt("blick", "seite")]
	for side in 2:
		var mid := Vector3.ZERO
		var n := 0
		for p in all:
			if (p.position.x > 0.0) == (side == 1):
				mid += p.global_position
				n += 1
		mid /= maxf(n, 1.0)
		_seen[side] = mid if first else (_seen[side] as Vector3).lerp(mid, 0.12)
		var at: Vector3 = _seen[side]
		_cams[side].fov = 33.0 if scene == "wege" else 40.0
		_cams[side].look_at_from_position(at + from * (1.0 if scene == "wege" else 1.25), at + Vector3(0, 0.85, 0))


func _place(p: Node3D, scene: String, side: int, i: int) -> void:
	var o := Vector3((side * 2 - 1) * SIDE, 0.02, 0.0)
	p.temper = "flee"
	if scene == "wege":
		p.position = o + Vector3(-2.2 * i, 0, -1.4 * i)
		p.look_yaw = 0.0
		_hold(p)
	else:
		p.position = o + Vector3((i % 3) * 1.5 - 1.5, 0, -1.6 * (i / 3) - (i % 3) * 0.5)
		p.look_yaw = [0.3, -0.4, 2.8, 0.6, -2.2, 0.1][i]
		if i == 1 or i == 3:
			p.walk_path(PackedVector3Array([p.position + Vector3(0, 0, 30)]), 1.2)
		else:
			_hold(p)
	p.model.rotation.y = p.look_yaw


func _hold(p: Node3D) -> void:
	p.stand_still()
	p.begin_act("idle")
	p.act_time = 99.0
	p.stand_timer = 99.0


## Jeden Rechenschritt: Wege vorgeben und messen, wie weit ein Ballen am Boden rutscht.
func _drive(all: Array, scene: String, tick: int) -> void:
	for i in all.size():
		var p = all[i]
		if not _track.has(p):
			_track[p] = {"way": 0.0, "slip": 0.0, "last": {}, "pos": p.global_position, "leg": 0, "wait": 0.8}
		var d: Dictionary = _track[p]
		if scene == "wege":
			var o := Vector3((-1 if p.position.x < 0.0 else 1) * SIDE, 0, 0) + (Vector3(-2.2, 0, -1.4) if i % 2 == 1 else Vector3.ZERO)
			if p.state == p.State.STAND:
				if p.act != "idle":
					_hold(p)
				d["wait"] = float(d["wait"]) - 1.0 / 60.0
				if float(d["wait"]) <= 0.0:
					d["wait"] = 1.5
					var stops := [Vector3(0, 0, 4), Vector3(2.6, 0, 3.6), Vector3(0.2, 0, 3.2), Vector3(0, 0, 0)]
					p.go_to(o + (stops[int(d["leg"]) % 4] as Vector3), 1.3)
					d["leg"] = int(d["leg"]) + 1
		elif scene == "schreck" and tick == 90 + (i % 6) * 5:
			var from := Vector3((-1 if p.position.x < 0.0 else 1) * SIDE + 1.0, 0, 5.5)
			if p.figure_life != null:
				p.figure_life.startle_now(from)
			var id: int = p.get_instance_id()
			create_timer(0.12 + 0.08 * (i % 6)).timeout.connect(func() -> void: instance_from_id(id).call("panic", from))
		var step: Vector3 = p.global_position - (d["pos"] as Vector3)
		d["pos"] = p.global_position
		d["way"] = float(d["way"]) + Vector2(step.x, step.z).length()
		# Der ruhigere der beiden tragenden Füße darf nicht wandern (gelesen über Anhänger: nur sie sehen die fertige Pose)
		var least := INF
		var ground := INF
		for s in ["L", "R"]:
			if not d.has(s):
				var h := BoneAttachment3D.new()
				h.bone_name = "DEF-toe." + s
				p.skeleton.add_child(h)
				d[s] = h
			var w: Vector3 = (d[s] as Node3D).global_position
			ground = minf(ground, w.y)
			if (d["last"] as Dictionary).has(s) and w.y < 0.06:
				var m := w - (d["last"][s] as Vector3)
				least = minf(least, Vector2(m.x, m.z).length())
			d["last"][s] = w
		if least < 6.0 * root.get_process_delta_time() and ground < 0.03:
			d["slip"] = float(d["slip"]) + least
