extends SceneTree
## Himmel von Auftrag 67 ohne Stadt, in Sekunden: ein Bogen über Uhrzeiten und Bewölkung.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 480x300 --script tools/shot_sky.gd -- --aus=/abs/himmel.png

const SHOTS := [[8.0, 0.25, 0.0], [13.0, 0.3, 0.0], [13.0, 0.65, 0.0], [17.6, 0.35, 0.0], [18.3, 0.3, 0.0], [18.9, 0.45, 0.0], [23.0, 0.25, 180.0], [23.0, 0.6, 180.0], [13.0, 1.0, 0.0]]


class Game:
	extends Node3D
	var day_night: Node


func _initialize() -> void:
	var out := "/tmp/himmel.png"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--aus="):
			out = String(a).substr(6)
	var g := Game.new()
	root.add_child(g)
	await process_frame
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	we.environment.sky = Sky.new()
	we.environment.sky.sky_material = ProceduralSkyMaterial.new()
	we.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment.glow_enabled = true
	g.add_child(we)
	var sun := DirectionalLight3D.new()
	var moon := DirectionalLight3D.new()
	g.add_child(sun)
	g.add_child(moon)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(400, 400)
	ground.position.y = -1.6
	g.add_child(ground)
	var dn: Node = load("res://scripts/day_night.gd").new()
	dn.running = false
	g.add_child(dn)
	dn.setup(we, sun, moon)
	g.day_night = dn
	var sys: Node = load("res://scripts/details/details_system.gd").new()
	sys.set("game", g)
	var sky: Node3D = load("res://scripts/details/sky_dome.gd").new()
	g.add_child(sky)
	sky.setup(sys)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 900.0
	g.add_child(cam)
	cam.make_current()
	var imgs: Array[Image] = []
	for s: Array in SHOTS:
		dn.hour = s[0]
		dn.target_hour = s[0]
		dn.apply()
		sky._drift = Vector2(imgs.size() * 3.1, imgs.size() * 1.7)
		sky.tick(0.0)
		sky._mat.set_shader_parameter("decke", s[1])
		var to: Vector3 = sun.global_basis.z if s[0] < 20.0 else moon.global_basis.z
		cam.look_at(Vector3(to.x, 0.30 if s[0] < 20.0 else 0.62, to.z).normalized().rotated(Vector3.UP, 0.35))
		for i in 4:
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		imgs.append(img)
	var w := imgs[0].get_width()
	var h := imgs[0].get_height()
	var sheet := Image.create(w * 3, h * 3, false, Image.FORMAT_RGB8)
	for i in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
	sheet.save_png(out)
	quit()
