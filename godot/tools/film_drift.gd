extends SceneTree
## Film der Handbremse auf dem Zweirad, ohne die Stadt (Auftrag 65): Bildbogen aus der Verfolgersicht und von der Seite.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 480x300 --fixed-fps 60 \
##     --script tools/film_drift.gd -- --out=<Ordner> [--art=motorbike] [--szene=drift,wechsel,burnout] [--schritt=8] [--blick=hinten|seite] [--nacht=1]

var opts := {}
var cam: Camera3D
var night := false
# Szene -> [km/h, [[bis Sekunde, Handbremse, Lenker, Gas], …]]
const SCENES := {
	"drift": [75.0, [[0.25, false, 0.0, 1.0], [1.3, true, 1.0, 1.0], [2.4, false, 0.0, 1.0]]],
	"wechsel": [75.0, [[0.9, true, 1.0, 1.0], [2.0, true, -1.0, 1.0], [2.6, false, 0.0, 1.0]]],
	"burnout": [0.0, [[1.2, true, 0.0, 1.0], [2.2, true, 1.0, 1.0], [2.8, false, 0.0, 1.0]]],
}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	night = opts.has("nacht")
	await process_frame
	_scene()
	var kind := String(opts.get("art", "motorbike"))
	var i := 0
	for s: String in String(opts.get("szene", "drift,wechsel,burnout")).split(","):
		await _film(kind, s, Vector3(0, 0, 800.0 - 200.0 * i))
		i += 1
	quit()


func _film(kind: String, what: String, at: Vector3) -> void:
	var w = load("res://scripts/two_wheeler.gd").new()
	w.setup(kind)
	root.add_child(w)
	w.global_position = at + Vector3(0, 0.02, 0)
	w.set_rider(load("res://scripts/person_look.gd").roll(4711, "civil"))
	w.set_mounted(true)
	var fx = load("res://scripts/skid_fx.gd").new()
	root.add_child(fx)
	w.speed = float(SCENES[what][0]) / 3.6
	var step := int(opts.get("schritt", "14"))
	var size := root.size
	var strip := Image.create(size.x * 4, size.y * 3, false, Image.FORMAT_RGB8)
	var yaw := 0.0
	var k := 0
	var t := 0.0
	RenderingServer.render_loop_enabled = false
	for i in 400:
		var now: Array = []
		for part: Array in SCENES[what][1]:
			if t < part[0]:
				now = part
				break
		if now.is_empty() or k >= 12:
			break
		w.input_hand = now[1]
		w.input_steer = now[2]
		w.input_throttle = now[3]
		await physics_frame
		w.step(1.0 / 60.0)
		fx.follow(w, 1.0 / 60.0, false)
		t += 1.0 / 60.0
		yaw = lerp_angle(yaw, w.rotation.y - w.drift.angle * 0.65, 4.0 / 60.0)
		if i % step == step - 1:
			var p: Vector3 = w.global_position
			if String(opts.get("blick", "hinten")) == "hinten":
				cam.fov = 74.0
				cam.look_at_from_position(p + Vector3(sin(yaw), 0, cos(yaw)) * 3.9 + Vector3(0, 2.5, 0), p + Vector3(0, 1.3, 0))
			else:
				cam.fov = 42.0
				var f: Vector3 = w.travel_dir()
				cam.look_at_from_position(p + f * 4.6 + f.cross(Vector3.UP) * -2.2 + Vector3(0, 1.1, 0), p + Vector3(0, 0.75, 0))
			strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % 4), size.y * (k / 4)))
			k += 1
	RenderingServer.render_loop_enabled = true
	strip.save_png("%s/%s_%s_%s.png" % [String(opts.get("out", "/tmp")), kind, what, String(opts.get("blick", "hinten"))])
	print("Bild ", kind, " ", what, " Spur ", snappedf(fx.length, 0.1))
	w.queue_free()


func _shot() -> Image:
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(50), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 4000)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.36, 0.36, 0.37)
	fmat.roughness = 0.9
	fm.material_override = fmat
	ground.add_child(fm)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 50.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)
