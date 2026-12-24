extends SceneTree
## Bilderbogen der losen Dinge ohne die Stadt (Auftrag 69, docs/loses.md).
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x300 --fixed-fps 60 --script tools/film_loses.gd -- --out=<Ordner> [--szene=auto,boe,wand,hose,nass,nah] [--schritt=6]

const CAM := {
	"auto": [Vector3(-3.6, 1.4, -4.6), Vector3(0.3, 0.6, 1.0), 62.0],
	"boe": [Vector3(-2.2, 1.4, 4.6), Vector3(0.5, 0.6, 0.0), 58.0],
	"wand": [Vector3(0.4, 1.4, 3.8), Vector3(2.6, 0.8, 0.0), 58.0],
	"hose": [Vector3(-1.5, 1.7, 5.2), Vector3(0.0, 0.9, 0.0), 58.0],
	"nass": [Vector3(0.0, 0.9, 1.3), Vector3(0.0, 0.0, 0.0), 50.0],
	"nah": [Vector3(0.0, 0.85, 1.05), Vector3(0.0, 0.0, 0.0), 50.0],
}

class Lab extends Node3D:
	var game_ready := true
	var args := {}
	var systems := {}
	var current_vehicle: Variant = null
	var player: Node3D
	func player_pos() -> Vector3:
		return player.global_position

class Car extends AnimatableBody3D:
	var speed := 0.0
	var veh := {"kind": "car"}

var opts := {}
var cam: Camera3D
var lab: Lab
var sys: Node
var car: Car


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene()
	lab = Lab.new()
	root.add_child(lab)
	lab.player = CharacterBody3D.new()
	lab.add_child(lab.player)
	lab.player.global_position = Vector3(3, 0, 3)
	lab.args = {"loses": "air,papers"}
	sys = load("res://scripts/loses/loses_system.gd").new()
	root.add_child(sys)
	sys.setup(lab)
	var papers: Node = sys.parts["papers"]
	papers.spread_on = false
	for s: String in String(opts.get("szene", "nah,auto,boe,wand,hose,nass")).split(","):
		await _film(s)
	quit()


func _lay(papers: Node, count: int, w: float, d: float) -> void:
	var kinds := ["flyer", "zeitung", "bon", "serviette", "laub", "flyer", "laub", "baecker", "fahrschein", "folie"]
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in count:
		papers.make(kinds[i % kinds.size()], Vector3(r.randf_range(-w, w), 0.008, r.randf_range(-d, d)), r.randf())


func _film(what: String) -> void:
	var papers: Node = sys.parts["papers"]
	var air: Node = sys.parts["air"]
	papers.clear()
	air.clear()
	air.wind = 0.12
	air.wet = 0.0
	air.rain = 0.0
	air.clock = 0.0
	RenderingServer.global_shader_parameter_set("wind", Vector3(0.93, 0.37, 0.12))
	var step := int(opts.get("schritt", "7"))
	var start := 0
	match what:
		"auto":
			_lay(papers, 60, 2.0, 4.0)
			car.global_position = Vector3(0, 0, 13)
			car.speed = 14.0
			start = 48
		"boe":
			_lay(papers, 50, 3.0, 3.0)
			air.wind = 0.75
			RenderingServer.global_shader_parameter_set("wind", Vector3(0.93, 0.37, 0.75))
		"wand":
			_lay(papers, 60, 3.0, 2.5)
			air.wind = 0.8
			start = 60
			step *= 2
		"hose":
			_lay(papers, 60, 2.5, 2.5)
			air.start_twirl(Vector3(-0.4, 0, 0))
			air.twirl["left"] = 9.0
			start = 90
			step *= 2
		"nass":
			air.wet = 1.0
			_lay(papers, 34, 0.75, 0.5)
		_:
			_lay(papers, 34, 0.75, 0.5)
	cam.fov = CAM[what][2]
	cam.look_at_from_position(CAM[what][0], CAM[what][1])
	var size := root.size
	var cols := 1 if what in ["nah", "nass"] else 4
	var rows := 1 if cols == 1 else 3
	var strip := Image.create(size.x * cols, size.y * rows, false, Image.FORMAT_RGB8)
	RenderingServer.render_loop_enabled = false
	var k := 0
	var i := 0
	while k < cols * rows:
		await physics_frame
		if car.speed > 0.0:
			car.global_position.z -= car.speed / 60.0
		i += 1
		if i > start and (i - start) % step == 0:
			await process_frame
			strip.blit_rect(_shot(), Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % cols), size.y * (k / cols)))
			k += 1
	car.speed = 0.0
	car.global_position = Vector3(0, 0, 200)
	RenderingServer.render_loop_enabled = true
	strip.save_png("%s/loses_%s.png" % [String(opts.get("out", "/tmp")), what])
	print("Bild ", what, " ", papers.stats, " wach ", papers.awake.size(), " Kosten ", sys.cost, " Spitze ", sys.peak)


func _shot() -> Image:
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	b.add_child(mi)
	root.add_child(b)
	b.global_position = at


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.72, 0.74, 0.76)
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
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	root.add_child(sun)
	_box(Vector3(60, 2, 400), Vector3(0, -1, 0), Color(0.36, 0.36, 0.37))
	_box(Vector3(0.3, 2.4, 14), Vector3(3.4, 1.2, -3.0), Color(0.5, 0.42, 0.36))      # Wand
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	car = Car.new()
	car.collision_layer = 4
	car.collision_mask = 0
	car.sync_to_physics = false
	car.add_to_group("traffic_vehicles")
	for part: Array in [[Vector3(1.75, 0.65, 4.3), 0.65], [Vector3(1.5, 0.6, 2.1), 1.2]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = part[0]
		cs.shape = bs
		cs.position.y = part[1]
		car.add_child(cs)
		var mi := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = part[0]
		mi.mesh = m
		mi.position.y = part[1]
		car.add_child(mi)
	root.add_child(car)
	car.global_position = Vector3(0, 0, 200)
