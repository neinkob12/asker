extends SceneTree
## Bilder der Leute in Autos ohne die Stadt, in Sekunden (Auftrag 67): der echte Körper des Verkehrs (`TrafficCarBody`), seine Insassen und Scheiben.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_car_people.gd -- --out=<Ordner> [--modell=klein,taxi,police] [--blick=seite,vorn,hinten,schraeg]
## `--tot=seite|rechts|vorn|hinten` erschießt den Fahrer aus dieser Richtung, `--zeit=0,0.2,0.4,1.7` = Bilder so lange danach (s),
## `--samen=<n>` andere Leute, `--abstand=<Faktor>` weiter weg, `--nacht=1`, `--ohne=1` leeres Auto,
## `--regen=1` nasse Scheiben mit laufenden Wischern, `--schmutz=0..1`, `--tuer=1` Fahrertür offen (Auftrag 67, `nassglas.gdshaderinc`).

const EM := {"police": "limousine", "team": "mannschaftswagen", "ambulance": "van", "fire": "firetruck"}
var opts := {}
var cam: Camera3D


## Steht für den Verkehr: sagt nur, dass Blut zu sehen ist.
class Stage extends Node3D:
	var game: Node = null
	func blood_shown() -> bool:
		return true
	func guest_aboard(_v: TrafficVeh) -> bool:
		return true


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene(opts.has("nacht"))
	var stage := Stage.new()
	root.add_child(stage)
	for n: String in String(opts.get("modell", "limousine")).split(","):
		var v := TrafficVeh.new()
		v.id = 7
		v.kind = {"team": "police"}.get(n, n) if EM.has(n) else "car"
		v.crew = 3
		v.hail = n if n in ["rueber", "flitz"] else ""
		v.model = EM.get(n, "kombi" if v.hail != "" else n)
		v.paint = Color(0.86, 0.89, 0.95) if EM.has(n) else (Color(0.93, 0.78, 0.18) if n == "taxi" else Color(0.14, 0.26, 0.42))
		v.seed_value = int(opts.get("samen", "11"))
		v.vacant = opts.has("ohne")
		var dims: Array = TrafficBalance.DIMS[v.model]
		v.hl = float(dims[0])
		v.hw = float(dims[1])
		v.dir = Vector2(0, -1)
		v.snap_pose()
		var body := TrafficCarBody.new()
		stage.add_child(body)
		body.build(v, stage)
		body.set_lod(0)
		var times := PackedStringArray(["-1"])
		if opts.has("tot"):
			times = String(opts.get("zeit", "1.7")).split(",")
			_shoot_driver(body, String(opts["tot"]))
		var now := 0.0
		for t in times:
			var goal := float(t)
			while now < goal:
				v.people.tick(1.0 / 60.0)
				now += 1.0 / 60.0
			body.update_visual(0.0, false)
			await _weather(body)
			for view: String in String(opts.get("blick", "seite,vorn,schraeg")).split(","):
				var s := float(opts.get("abstand", "1")) * (1.3 if v.model in ["van", "firetruck", "mannschaftswagen"] else 1.0)
				var h: Vector3 = v.people.head_of(0)
				var from: Vector3 = {"seite": Vector3(-2.6, 1.45, h.z - 0.3), "rechts": Vector3(2.6, 1.45, h.z - 0.3), "vorn": Vector3(-0.5, 1.6, -3.9),
						"hinten": Vector3(-0.7, 1.7, 4.4), "schraeg": Vector3(-2.3, 1.6, -2.6), "weit": Vector3(-7.0, 1.7, -8.0)}[view]
				await _shoot(Vector3(from.x * s, h.y + (from.y - 1.2) * s, from.z * s), h + Vector3(0.1 if view != "rechts" else 0.5, -0.12, 0.25), 38.0 if view != "weit" else 24.0,
						"%s/%s_%s%s.png" % [opts.get("out", "/tmp"), n, view, "" if goal < 0.0 else "_%s_%s" % [opts["tot"], t]])
		body.free()
	quit()


func _weather(body: TrafficCarBody) -> void:
	var rain := float(opts.get("regen", "0"))
	RenderingServer.global_shader_parameter_set("wetter_nass", rain)
	RenderingServer.global_shader_parameter_set("wetter_regen", rain)
	RenderingServer.global_shader_parameter_set("wischer_uhr", 0.22)
	var mi: MeshInstance3D = body._body_mi
	mi.set_instance_shader_parameter("schmutz", float(opts.get("schmutz", "0.35")))
	mi.set_instance_shader_parameter("wischen", 1.0 if rain > 0.0 else 0.0)
	if opts.has("tuer"):
		var rig := PanelRig.for_body(mi, body.veh.model, TrafficBody.paint_material(body.veh.paint))
		rig.swing(["door_l"], true, 60.0)
		for i in 40:
			await process_frame


func _shoot_driver(body: TrafficCarBody, side: String) -> void:
	var h := body.veh.people.head_of(0)
	var from: Vector3 = {"seite": Vector3(-4, 1.5, h.z - 0.4), "rechts": Vector3(4, 1.5, h.z), "vorn": Vector3(-0.6, 1.5, -6), "hinten": Vector3(-0.2, 1.5, 6)}[side]
	var to := h + Vector3(0.0, -0.02, 0.0)
	var dir := (to - from).normalized()
	var pane := body.veh.glass.ray(from, dir, 1)
	if not pane.is_empty():
		body.glass_hit(pane["point"], dir)
	var p := body.veh.people.driver()
	var hit := body.veh.people.ray(p, from, to + dir)
	p.health = 0.0
	body.veh.people.kill(p, dir)
	if not hit.is_empty():
		body.veh.people.add_wound(p, hit["cap"], hit["position"], 0.045)
		body.blood_on_glass(hit["position"], dir, 0.16)


func _scene(night: bool) -> void:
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
	env.ssao_enabled = true
	env.glow_enabled = night
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_normal_bias = float(opts.get("bias", "1.2"))          # wie im Spiel (main.gd); zum Suchen von Schattenmustern
	sun.shadow_bias = 0.04
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-150), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.21, 0.21, 0.22)
	fmat.roughness = 0.9
	fm.material_override = fmat
	root.add_child(fm)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)




func _shoot(from: Vector3, to: Vector3, fov: float, path: String) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, to)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("  ", path)
