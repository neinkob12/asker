extends SceneTree
## Körper im Bild, ohne die Stadt (Auftrag 65, Session „Körper“):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x270 --fixed-fps 60 --script tools/film_koerper.gd -- --out=<Ordner> --mode=auto [--modell=klein] [--tempo=30] [--quer=0]
## Modi: `auto` Anfahren (`--tempo` km/h, `--quer` Meter neben der Mitte, `--dreh` Blickrichtung des Passanten in Grad, `--bremse=1`),
## `rollen` ein Toter wird überfahren, `schuss` ein Toter wird beschossen (`--teil=DEF-shin.L` …), `treppe` jemand fällt auf Stufen.
## `--jedes=4` jedes vierte Bild, `--bilder=16`, `--seed=…`. Legt `<name>.png` als Bildbogen ab.

const Lab = preload("res://tools/koerper_lab.gd")
var opts := {}
var cam: Camera3D
var lab
var shots: Array[Image] = []


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = Lab.new()
	await lab.setup(self)
	if opts.has("blut"):
		lab.gore.level = int(o("blut", "2"))
	_scene()
	match o("mode", "auto"):
		"auto":
			for m in o("modell", "klein").split(","):
				for t in o("tempo", "30").split(","):
					for q in o("quer", "0").split(","):
						await _auto(m, float(t), float(q))
		"rollen":
			await _rollen(o("modell", "klein"), float(o("tempo", "20")), float(o("quer", "0.6")))
		"schuss":
			await _schuss()
		"flaechen":
			await _flaechen()
		"treppe":
			await _treppe()
	quit()


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(60), 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 1200)
	fm.mesh = plane
	var sh := Shader.new()          # Meterraster, damit man Weiten sieht
	sh.code = "shader_type spatial;\nvarying vec3 w;\nvoid vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}\nvoid fragment(){vec2 g=abs(fract(w.xz+0.5)-0.5);float l=step(min(g.x,g.y),0.02);vec2 f=abs(fract(w.xz/5.0+0.5)-0.5)*5.0;float m=step(min(f.x,f.y),0.04);ALBEDO=vec3(0.2+0.06*l+0.2*m);ROUGHNESS=0.9;}"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	fm.material_override = mat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	load("res://scripts/mats.gd").set_night(0.0)


func _snap() -> void:
	if shots.is_empty():
		await process_frame              # die Kamera gilt erst im nächsten Bild
	await process_frame
	shots.append(root.get_viewport().get_texture().get_image())


func _sheet(name: String, cols := 4) -> void:
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var rows := ceili(float(shots.size()) / cols)
	var img := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		img.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	img.save_png("%s/%s.png" % [o("out", "/tmp"), name])
	shots.clear()
	print("Bild ", name)


func _view(at: Vector3, dist := 5.5, h := 1.5, ang := 0.0) -> void:
	var dir := Vector3(cos(ang), 0, sin(ang))
	cam.global_position = at + dir * dist + Vector3(0, h, 0)
	cam.reset_physics_interpolation()
	cam.look_at(at + Vector3(0, 0.7, 0))
	cam.fov = 50.0


func _auto(model: String, kmh: float, off: float) -> void:
	var v0 := kmh / 3.6
	var p = lab.ped(Vector3(off, 0, 0), deg_to_rad(float(o("dreh", "90"))), int(o("seed", "9100")))
	var half: float = -(CarProfile.of(model)["box"] as AABB).position.z
	var c = lab.car(model, Vector3(0, 0.05, half + 0.3 + v0 * 0.9), v0)
	cam.make_current()
	var every := int(o("jedes", "4"))
	var n := int(o("bilder", "16"))
	var hit := -1
	var i := 0
	while shots.size() < n and i < 900:
		if hit < 0 and p.state != p.State.STAND:
			hit = i
		if hit < 0:
			Lab.keep(c, v0)
		elif opts.has("bremse"):
			c.test_input = Vector2(-1.0 if c.linear_velocity.length() > 0.6 else 0.0, 0)
		await physics_frame
		i += 1
		var front: float = c.global_position.z - half
		if front < 0.35 and (hit < 0 or i - hit < 3 or i % every == 0):
			var at: Vector3 = Lab.hips(p)
			_view(Vector3(off, 0, at.z), float(o("weg", "5.5")), 1.6, deg_to_rad(float(o("winkel", "0"))))
			await _snap()
	await _sheet("auto_%s_%d_%d" % [model, int(kmh), int(off * 100)])
	p.queue_free()
	c.queue_free()
	lab.game.current_vehicle = null
	await process_frame


func _lie(at: Vector3, yaw := 0.6):
	var p = lab.ped(at, yaw, int(o("seed", "9100")))
	for i in 20:
		await physics_frame
	p.take_shot(Vector3(0.3, 0, -1).normalized(), 500.0, at + Vector3(0, 1.5, 4), at + Vector3(0, 1.3, 0))
	for i in 300:
		await physics_frame
	return p


func _rollen(model: String, kmh: float, off: float) -> void:
	var p = await _lie(Vector3.ZERO)
	var at: Vector3 = Lab.hips(p)
	var v0 := kmh / 3.6
	var c = lab.car(model, Vector3(at.x + off, 0.05, 3.2 + v0 * 0.3), v0)
	cam.make_current()
	var every := int(o("jedes", "5"))
	var i := 0
	while shots.size() < int(o("bilder", "16")):
		if i < 30:
			Lab.keep(c, v0)
		await physics_frame
		i += 1
		if i % every == 0:
			_view(Vector3(at.x, 0, Lab.hips(p).z if i > 90 else at.z - 0.5), 4.6, 1.4, deg_to_rad(float(o("winkel", "0"))))
			await _snap()
	await _sheet("rollen_%s_%d" % [model, int(kmh)])


## Links das Bild, rechts dasselbe mit den Trefferflächen: Jeder Bildpunkt fragt `BodyHit`, was ein Schuss dorthin träfe.
func _flaechen() -> void:
	var look_at := {"steht": Vector3(0, 0, 0), "rennt": Vector3(6, 0, 0), "liegt": Vector3(12, 0, 0), "sitzt": Vector3(18, 0, 0)}
	var colors := {"head": Color(1, 0.25, 0.2), "torso": Color(1, 0.75, 0.15), "legs": Color(0.2, 0.6, 1.0), "arm": Color(0.3, 0.9, 0.4)}
	var peds := {}
	for k in look_at:
		peds[k] = lab.ped(look_at[k], 0.7, 9100 + peds.size() * 3)
	peds["liegt"].take_shot(Vector3(0.3, 0, -1).normalized(), 500.0, Vector3(12, 1.5, 4), Vector3(12, 1.3, 0))
	for i in 240:
		await physics_frame
	for pair in [["sitzt", "Sitting_Idle"], ["rennt", "Sprint"]]:
		var q = peds[pair[0]]
		q.anim_tree.active = false
		q.set_physics_process(false)
		q.anim_player.play(pair[1])
	for i in 14:
		await physics_frame
	for k in look_at:
		var p = peds[k]
		var c: Vector3 = Lab.hips(p)
		cam.global_position = c + Vector3(1.1, 0.9 if k == "liegt" else 0.35, 2.2)
		cam.reset_physics_interpolation()
		cam.look_at(c + Vector3(0, -0.05, 0))
		cam.fov = 50.0
		p.anim_player.speed_scale = 0.0
		await process_frame
		await _snap()
		var img: Image = shots[shots.size() - 1].duplicate()
		img.convert(Image.FORMAT_RGB8)
		var hold: Dictionary = {}
		for y in range(0, img.get_height(), 2):
			for x in range(0, img.get_width(), 2):
				var from := cam.project_ray_origin(Vector2(x, y))
				var hit: Dictionary = BodyHit.ray(p.skeleton, p.look, from, from + cam.project_ray_normal(Vector2(x, y)) * 6.0)
				if hit.is_empty():
					continue
				var col: Color = colors["arm" if hit["part"] == "arm" else hit["zone"]]
				for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var q: Vector2i = Vector2i(x, y) + (d as Vector2i)
					if q.x < img.get_width() and q.y < img.get_height():
						img.set_pixelv(q, img.get_pixelv(q).lerp(col, 0.55))
				hold[hit["part"]] = true
		print("Haltung ", k, ": ", hold.keys(), " Füße %.2f / %.2f m" % [Lab.bone(p, "DEF-foot.L").y, Lab.bone(p, "DEF-foot.R").y])
		shots.append(img)
	await _sheet("flaechen", 4)


func _schuss() -> void:
	var p = await _lie(Vector3.ZERO)
	cam.make_current()
	for teil in o("teil", "DEF-shin.L,DEF-forearm.R,DEF-head,DEF-spine.002").split(","):
		var at: Vector3 = Lab.bone(p, teil)
		_view(Lab.hips(p) - Vector3(0, 0.4, 0), 2.6, 1.5, deg_to_rad(float(o("winkel", "60"))))
		await _snap()
		var from := cam.global_position
		var dir := (at - from).normalized()
		var ShotC = load("res://scripts/weapons/shot.gd")
		var hit: Dictionary = ShotC.cast(root.world_3d.direct_space_state, from, dir, 9.0)
		print(teil, " -> ", hit.get("part", "nichts"), " ", hit.get("side", ""))
		ShotC.apply(hit, dir, load("res://scripts/weapons/weapon_defs.gd").get_def("pistol"), from, lab.gore)
		for k in 7:
			for j in (2 if k < 4 else 12):
				await physics_frame
			await _snap()
	await _sheet("schuss", 8)


func _treppe() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.44, 0.42)
	lab.add_steps(Vector3(0, 0, -0.6), mat)
	cam.make_current()
	for s in 4:
		var p = lab.ped(Vector3(-1.2 + s * 0.8 if s != 3 else 1.2, 0.0, 0.5), 0.5 * s, 9100 + s)
		for i in 20:
			await physics_frame
		p.take_shot(Vector3(0.1, 0, -1).normalized(), 500.0, Vector3(0, 1.5, 4), p.global_position + Vector3(0, 1.3, 0))
		for i in 270:
			await physics_frame
		_view(Vector3(p.global_position.x, 0, -0.5), 2.8, 1.1, deg_to_rad(20))
		await _snap()
		_view(Vector3(p.global_position.x, 0, -0.5), 2.8, 1.6, deg_to_rad(80))
		await _snap()
		p.queue_free()
	await _sheet("treppe")
