extends SceneTree
## Bilder vom Häuserblock der eigenen Wohnung ohne die Stadt, in Sekunden (Tor, Durchfahrt, Hof, Wohnung):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_block.gd -- --ordner=/abs/pfad [--nur=front,hof] [--nacht=1] [--nass=0.8]
## Kamera: [Name, Auge, Blickziel, Öffnungswinkel] in lokalen Metern der Wohnung.

const SHOTS := [
	["front", Vector3(-27.5, 1.7, 5.0), Vector3(-17.0, 6.0, 4.4), 78.0],
	["front_schraeg", Vector3(-23.5, 1.7, 9.2), Vector3(-17.0, 3.6, 3.6), 75.0],
	["laden", Vector3(-20.6, 1.6, 3.4), Vector3(-17.0, 2.0, 3.5), 70.0],
	["tor", Vector3(-20.6, 1.6, 6.4), Vector3(-17.0, 1.7, 6.8), 70.0],
	["durchfahrt", Vector3(-15.6, 1.6, 7.2), Vector3(-5.0, 1.4, 6.5), 75.0],
	["hof", Vector3(-5.0, 1.65, 6.8), Vector3(14.0, 3.6, 5.6), 78.0],
	["hof_links", Vector3(-3.5, 1.65, 6.0), Vector3(4.0, 2.4, 0.0), 78.0],
	["hof_rechts", Vector3(1.0, 1.65, 4.5), Vector3(9.0, 2.6, 14.0), 78.0],
	["hof_tonnen", Vector3(1.5, 1.65, 6.5), Vector3(-4.5, 1.6, 12.5), 78.0],
	["hof_ende", Vector3(12.0, 1.65, 6.0), Vector3(21.0, 2.6, 5.0), 78.0],
	["hof_zurueck", Vector3(13.0, 1.65, 6.5), Vector3(-5.0, 4.0, 6.0), 78.0],
	["eingang", Vector3(17.6, 1.65, 5.0), Vector3(19.5, 1.6, 0.0), 75.0],
	["treppenhaus", Vector3(19.4, 1.65, -0.6), Vector3(19.6, 1.3, -4.5), 78.0],
	["wohnungstuer", Vector3(18.6, 1.65, -2.2), Vector3(21.2, 1.3, -1.2), 75.0],
	["zimmer", Vector3(21.8, 1.65, -1.2), Vector3(24.0, 1.2, 4.0), 80.0],
	["zimmer_schrank", Vector3(23.8, 1.65, 2.6), Vector3(23.0, 1.4, -2.6), 80.0],
	["zimmer_tisch", Vector3(23.0, 1.65, 0.6), Vector3(24.8, 1.0, 3.4), 75.0],
	["zimmer_bett", Vector3(22.0, 1.65, 1.6), Vector3(23.2, 0.6, 5.0), 75.0],
	["kueche", Vector3(25.35, 1.65, -1.52), Vector3(27.9, 1.1, -0.82), 80.0],
	["kueche_zeile", Vector3(25.8, 1.65, -1.17), Vector3(27.1, 1.2, -2.62), 80.0],
	["kueche_bad", Vector3(25.7, 1.65, -1.62), Vector3(28.55, 1.2, -1.22), 80.0],
	["kueche_fenster", Vector3(27.8, 1.65, -1.92), Vector3(26.2, 1.2, -0.22), 80.0],
	["kueche_tuer", Vector3(28.1, 1.65, -1.52), Vector3(25.2, 1.3, -1.52), 80.0],
	["bad_spiegel", Vector3(28.8, 1.65, -1.17), Vector3(30.3, 1.25, -1.22), 80.0],
	["bad_zurueck", Vector3(29.8, 1.65, -1.22), Vector3(28.7, 1.0, -0.72), 80.0],
	["bad", Vector3(28.75, 1.65, -1.32), Vector3(30.2, 1.0, -0.52), 85.0],
	["bad_dusche", Vector3(29.3, 1.65, -0.52), Vector3(29.65, 0.9, -2.52), 85.0],
]

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var night := 1.0 if opts.has("nacht") else 0.0
	_light(night > 0.5)
	var home: Dictionary = {}
	var pf := FileAccess.get_file_as_string("res://data/placement.json")
	home = (JSON.parse_string(pf) as Dictionary).get("home", {})
	var node := Node3D.new()
	root.add_child(node)
	var builder: GDScript = load("res://scripts/home/home_builder.gd")
	var mats: GDScript = load("res://scripts/mats.gd")
	if opts.has("block") or not home.has("hall"):
		(load("res://scripts/home/home_block.gd") as GDScript).build(node)
	else:
		builder.outside(node, home)
		(load("res://scripts/home/home_rooms.gd") as GDScript).preview(node, home, night)
	var wet := float(opts.get("nass", "0.75"))
	(load("res://scripts/home/home_block.gd") as GDScript).set_wet(wet)
	mats.ground("asphalt")
	mats.set_night(night)
	mats.set_wetness(wet)
	mats.set_puddles(wet, 0.0)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.near = 0.05
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	var only: PackedStringArray = String(opts.get("nur", "")).split(",", false)
	for s: Array in SHOTS:
		var hit := only.is_empty()
		for o in only:
			hit = hit or String(s[0]).begins_with(o)
		if not hit:
			continue
		cam.fov = s[3]
		cam.position = s[1]
		cam.look_at(s[2])
		for i in 4:
			await process_frame
		var path := String(opts.get("ordner", "/tmp")).path_join(String(s[0]) + (".n" if night > 0.5 else "") + ".jpg")
		root.get_texture().get_image().save_jpg(path, 0.88)
		print("Bild: ", s[0])
	quit()


func _light(night: bool) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.55, 0.62, 0.7)
	psm.sky_horizon_color = Color(0.1, 0.1, 0.16) if night else Color(0.74, 0.76, 0.78)
	psm.ground_horizon_color = psm.sky_horizon_color
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.sun_angle_max = 0.0
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-60), 0)
	sun.light_energy = 0.06 if night else 0.75
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	root.add_child(sun)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	fm.mesh = plane
	fm.position.y = 0.05
	fm.material_override = (load("res://scripts/mats.gd") as GDScript).ground("asphalt")
	root.add_child(fm)
