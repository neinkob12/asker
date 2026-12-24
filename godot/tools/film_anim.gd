extends SceneTree
## Nimmt Bewegungen als FILM auf (Auftrag 59): alt und neu nebeneinander, von der Seite, von vorn und aus Augenhöhe, mit gleichem Tempo
## über den Boden. Standbilder reichen nicht: Rutschen, Zittern und Sprünge sieht man nur in Bewegung.
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 1280x720 \
##     --script tools/film_anim.gd -- --auftrag=res://tools/film_jobs.json --nur=gehen --out=/ordner
##   … oder ein einzelner Film:  -- --alt=gait/Walk --neu=mocap/Walk_Neutral --tempo=1.3 --sek=4 --name=gehen --out=/ordner
##
## Ein Auftrag (JSON): {"name", "titel", "tempo" (m/s; nur Gangarten), "sek", "seed", "links": Spur, "rechts": Spur, "blick": ["seite", "vorn", "ego"]}
## Eine Spur ist ein Clip ("mocap/Walk_Old") oder eine Folge [["Clip", von, bis, Tempo, Überblenden], …] (Sekunden; bis 0 = Ende).
## `ding` "flasche"/"pistole" in der rechten Hand, sichtbar ab `ding_ab`, losgelassen bei `ding_bis` (Sekunden).
## Der Boden hat Platten von 50 cm: Ein stehender Fuß muss auf seiner Platte bleiben. `--fps=30`, `--bilder` behält die Einzelbilder.
## Mit `--dichte=2` nimmt er jedes zweite Bild auf (schneller, 15 Bilder/s). Braucht ffmpeg.

const LIBS := {"mocap": "res://assets/characters/people/mocap.res", "gait": "res://assets/characters/people/gaits.res",
		"rescue": "res://assets/characters/people/rescue.res"}

var fps := 30
var libs := {}


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	fps = int(_opt("fps", "30")) / int(_opt("dichte", "1"))
	for k in LIBS:
		var p := _opt("lib-" + k, LIBS[k])
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			libs[k] = load(p)
	await process_frame
	root.size = Vector2i(int(_opt("breite", "1280")), int(_opt("hoehe", "720")))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	await process_frame
	var jobs: Array = []
	if _opt("auftrag", "") != "":
		jobs = JSON.parse_string(FileAccess.get_file_as_string(_opt("auftrag", "")))
	else:
		jobs = [{"name": _opt("name", "film"), "titel": _opt("titel", ""), "tempo": float(_opt("tempo", "1.3")), "sek": float(_opt("sek", "4")),
				"seed": int(_opt("seed", "104")), "links": _opt("alt", ""), "rechts": _opt("neu", "")}]
	var only := _opt("nur", "").split(",", false)
	for j in jobs:
		if only.is_empty() or j["name"] in only:
			await _film(j)
	quit()


func _world(vp: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.60, 0.67, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	vp.add_child(sun)
	var img := Image.create(64, 64, true, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var even := (x / 32 + y / 32) % 2 == 0
			img.set_pixel(x, y, Color(0.47, 0.46, 0.44) if even else Color(0.38, 0.375, 0.37))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(80, 80, 1)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	fl.mesh = pm
	fl.material_override = m
	vp.add_child(fl)


## Eine Spur in Abschnitte zerlegen: [Clip, von, bis, Tempo, Überblenden]
func _track(spec: Variant, ap: AnimationPlayer, speed: float, scale: float) -> Array:
	var out := []
	for e in ([[spec]] if spec is String else spec):
		var clip: String = e[0]
		if not ap.has_animation(clip):
			push_error("Clip fehlt: " + clip)
			continue
		var a := ap.get_animation(clip)
		var from: float = e[1] if e.size() > 1 else 0.0
		var to: float = e[2] if e.size() > 2 and float(e[2]) > 0.0 else a.length
		var rate: float = e[3] if e.size() > 3 else 1.0
		var stride := _stride(clip)
		var move := 0.0
		if stride > 0.0 and spec is String:
			rate = speed / (stride * scale)
			move = speed
		out.append({"clip": clip, "from": from, "to": to, "rate": rate, "fade": float(e[4]) if e.size() > 4 else 0.0, "move": move,
				"travel": _travel(clip), "loop": a.loop_mode != Animation.LOOP_NONE and spec is String})
	return out


func _stride(clip: String) -> float:
	var l: AnimationLibrary = libs.get(clip.get_slice("/", 0))
	return float((l.get_meta("stride") as Dictionary).get(clip.get_slice("/", 1), 0.0)) if l != null else 0.0


func _travel(clip: String) -> PackedVector3Array:
	var l: AnimationLibrary = libs.get(clip.get_slice("/", 0))
	return (l.get_meta("travel", {}) as Dictionary).get(clip.get_slice("/", 1), PackedVector3Array()) if l != null else PackedVector3Array()


func _film(j: Dictionary) -> void:
	var speed := float(j.get("tempo", 0.0))
	var secs := float(j.get("sek", 4.0))
	var views: Array = j.get("blick", ["seite", "vorn"])
	var size := Vector2i(int(_opt("breite", "1280")), int(_opt("hoehe", "720")))
	var cell := Vector2i(size.x / (2 * views.size()), size.y) if views.size() < 3 else Vector2i(size.x / 3, size.y / 2)
	var look := PersonLook.roll(int(j.get("seed", 104)), "civil")
	look["scale"] = 1.0
	for kv in j.get("look", {}):
		look[kv] = j["look"][kv]
	var stage := Control.new()
	root.add_child(stage)
	var actors := []
	var alone: bool = j["links"] is String and j["links"] == ""        # gab es bisher nicht: nur das Neue, dafür größer
	if alone:
		cell = Vector2i(size.x / views.size(), size.y)
	for side in 2:
		var spec: Variant = j["links" if side == 0 else "rechts"]
		if spec is String and spec == "":
			continue
		var first: SubViewport = null
		var cams := []
		for v in views.size():
			var box := SubViewportContainer.new()
			box.position = Vector2(cell.x * ((0 if alone else side) * views.size() + v), 0) if views.size() < 3 or alone else Vector2(cell.x * v, cell.y * side)
			var vp := SubViewport.new()
			vp.size = cell
			vp.msaa_3d = Viewport.MSAA_4X
			box.add_child(vp)
			stage.add_child(box)
			if first == null:
				first = vp
				vp.own_world_3d = true
				_world(vp)
			else:
				vp.world_3d = first.world_3d if first.world_3d != null else first.find_world_3d()
			var cam := Camera3D.new()
			cam.current = true
			vp.add_child(cam)
			cams.append(cam)
			var l := Label.new()
			l.text = ("ALT" if side == 0 else "NEU") + "  " + {"seite": "Seite", "vorn": "vorn", "ego": "aus deinen Augen", "schraeg": "schräg"}[views[v]]
			l.position = box.position + Vector2(10, 6)
			l.add_theme_font_size_override("font_size", 20)
			l.add_theme_color_override("font_color", Color.WHITE)
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
			l.add_theme_constant_override("outline_size", 6)
			stage.add_child(l)
		var p := PersonModel.instance(look)
		first.add_child(p)
		var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for k in libs:
			if not ap.has_animation_library(k):
				ap.add_animation_library(k, libs[k])
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var held := _prop(p, String(j.get("ding", "")), stage)
		actors.append({"held": held, "gone": float(j.get("ding_bis", 0.0)), "from": float(j.get("ding_ab", 0.0)), "time": 0.0, "clock": 0.0, "vel": Vector3.ZERO, "last": Vector3.ZERO, "p": p, "ap": ap, "cams": cams, "track": _track(spec, ap, speed, 1.0), "at": -1, "t": 0.0, "base": Transform3D.IDENTITY, "focus": Vector3.ZERO})
	var title := Label.new()
	title.text = String(j.get("titel", ""))
	title.position = Vector2(10, size.y - 36)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	title.add_theme_constant_override("outline_size", 6)
	stage.add_child(title)
	var out := _opt("out", "/tmp")
	var dir := out.path_join(String(j["name"]) + "_bilder")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in int(secs * fps):
		for a in actors:
			_step(a, 1.0 / fps if f > 0 else 0.0, views, f == 0)
		await process_frame
		if f == 0:
			for k in 3:
				await process_frame
		root.get_texture().get_image().save_jpg(dir.path_join("%04d.jpg" % f), 0.92)
	stage.queue_free()
	await process_frame
	var mp4 := out.path_join(String(j["name"]) + ".mp4")
	var log := []
	var err := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(fps), "-i", dir.path_join("%04d.jpg"), "-c:v", "libx264",
			"-pix_fmt", "yuv420p", "-crf", "21", "-movflags", "+faststart", mp4], log, true)
	print("Film: %s (%d Bilder, ffmpeg %d) %s" % [mp4, int(secs * fps), err, "".join(log)])
	if not "--bilder" in OS.get_cmdline_user_args():
		for n in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(n))
		DirAccess.remove_absolute(dir)


## Etwas in die rechte Hand: "pistole" (wie bei den Beamten) oder "flasche"
func _prop(p: Node3D, what: String, _stage: Control) -> Node3D:
	if what == "":
		return null
	var at := BoneAttachment3D.new()
	at.bone_name = "DEF-hand.R"
	(p.find_child("Skeleton3D", true, false) as Skeleton3D).add_child(at)
	var mi := MeshInstance3D.new()
	if what == "pistole":
		mi.mesh = (load("res://scripts/pedestrian.gd") as GDScript).call("_gun_mesh")
		mi.position = Vector3(0, 0.07, 0.02)
	else:
		var c := CylinderMesh.new()
		c.top_radius = 0.014
		c.bottom_radius = 0.034
		c.height = 0.24
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.17, 0.06)
		m.roughness = 0.2
		c.material = m
		mi.mesh = c
		mi.rotation.x = PI / 2
		mi.position = Vector3(0, 0.08, 0.06)
	at.add_child(mi)
	return mi


## Losgelassenes fliegt mit dem Schwung der Hand weiter
func _loose(a: Dictionary, dt: float) -> void:
	var h: Node3D = a["held"]
	a["time"] += dt
	if h != null:
		h.visible = a["time"] >= a["from"]
	if h == null or float(a["gone"]) <= 0.0 or dt <= 0.0:
		return
	a["clock"] += dt
	if a["clock"] < a["gone"]:
		a["vel"] = (h.global_position - (a["last"] as Vector3)) / dt
		a["last"] = h.global_position
		return
	if h.get_parent() is BoneAttachment3D:
		h.reparent((a["p"] as Node3D).get_parent(), true)
		a["vel"] = Vector3(0, 2.2, maxf((a["vel"] as Vector3).z, 9.0))
	if h.global_position.y > 0.05:
		h.global_position += (a["vel"] as Vector3) * dt
		h.rotate_x(9.0 * dt)
		a["vel"] += Vector3(0, -9.8, 0) * dt


func _place(a: Dictionary, s: Dictionary) -> Transform3D:
	var tr: PackedVector3Array = s["travel"]
	if tr.is_empty():
		return Transform3D.IDENTITY
	var i := clampf(float(a["t"]) * 30.0, 0.0, tr.size() - 1.0)
	var q := tr[int(i)].lerp(tr[mini(int(i) + 1, tr.size() - 1)], i - int(i))
	return Transform3D(Basis(Vector3.UP, q.z), Vector3(q.x, 0, q.y))


func _step(a: Dictionary, dt: float, views: Array, first: bool) -> void:
	var tr: Array = a["track"]
	var ap: AnimationPlayer = a["ap"]
	var p: Node3D = a["p"]
	if a["at"] < 0:
		a["at"] = 0
		a["t"] = tr[0]["from"]
		ap.play(tr[0]["clip"], 0.0)
		ap.seek(a["t"], true)
	else:
		var s: Dictionary = tr[a["at"]]
		var d: float = dt * float(s["rate"])
		a["t"] += d
		ap.advance(d)
		a["base"].origin += (a["base"].basis as Basis) * Vector3(0, 0, float(s["move"]) * dt)
		if not s["loop"] and a["t"] >= float(s["to"]) - 0.0001 and a["at"] + 1 < tr.size():
			a["base"] = (a["base"] as Transform3D) * _place(a, s)
			a["at"] += 1
			var n: Dictionary = tr[a["at"]]
			a["t"] = n["from"]
			ap.play(n["clip"], float(n["fade"]))
			ap.seek(a["t"], false)
			ap.advance(0.0)
	p.transform = (a["base"] as Transform3D) * _place(a, tr[a["at"]])
	(p.find_child("Skeleton3D", true, false) as Skeleton3D).advance(0.0)
	_loose(a, dt)
	var at := p.position
	a["focus"] = at if first else (a["focus"] as Vector3).lerp(at, 1.0 if float(tr[0]["move"]) > 0.0 else 0.12)
	var o: Vector3 = a["focus"]
	for i in views.size():
		var c: Camera3D = a["cams"][i]
		match views[i]:
			"seite":
				c.fov = 26.0
				c.look_at_from_position(o + Vector3(5.2, 1.15, 0), o + Vector3(0, 0.92, 0))
			"vorn":
				c.fov = 26.0
				c.look_at_from_position(o + Vector3(0.0, 1.25, 5.2), o + Vector3(0, 0.92, 0))
			"schraeg":
				c.fov = 28.0
				c.look_at_from_position(o + Vector3(3.4, 1.5, 3.8), o + Vector3(0, 0.9, 0))
			"ego":
				c.fov = 70.0
				c.look_at_from_position(o + Vector3(0.7, 1.65, 2.2), o + Vector3(0, 1.1, 0))
