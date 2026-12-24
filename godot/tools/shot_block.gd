extends SceneTree
## Bilder vom Häuserblock der eigenen Wohnung ohne die Stadt, in Sekunden (Tor, Durchfahrt, Hof, Wohnung):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_block.gd -- --ordner=/abs/pfad [--nur=front,hof] [--nacht=1] [--nass=0.8] [--licht=aus] [--frei=x:y:z>x:y:z>winkel,…]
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
	["treppe_oben", Vector3(18.0, 5.0, -0.8), Vector3(19.4, 2.2, -3.8), 82.0],
	["treppe_auge", Vector3(18.6, 1.55, -0.9), Vector3(18.7, 3.0, -3.6), 85.0],
	["treppe_tuer", Vector3(19.7, 1.65, -0.35), Vector3(19.3, 1.5, -3.2), 86.0],
	["haustuer", Vector3(19.5, 1.5, 1.9), Vector3(19.5, 1.45, 0.0), 80.0],
	["wohnungstuer_nah", Vector3(19.75, 1.65, -1.25), Vector3(21.2, 1.2, -1.75), 82.0],
	["wohnungstuer", Vector3(19.0, 1.65, -1.7), Vector3(21.2, 1.3, -1.35), 75.0],
	["zimmer", Vector3(21.75, 1.65, -1.4), Vector3(26.0, 1.3, -1.0), 80.0],
	["zimmer_schrank", Vector3(22.3, 1.65, -0.9), Vector3(26.0, 1.3, -1.6), 80.0],
	["zimmer_tisch", Vector3(24.6, 1.65, -1.0), Vector3(21.6, 1.0, -3.0), 75.0],
	["zimmer_bett", Vector3(22.9, 1.65, -0.9), Vector3(24.8, 0.6, -4.0), 75.0],
	["zimmer_links", Vector3(24.7, 1.65, 0.75), Vector3(21.6, 1.2, -1.6), 85.0],
	["zimmer_schraege", Vector3(24.6, 1.65, -2.2), Vector3(22.2, 1.3, 0.5), 80.0],
	["zimmer_oben", Vector3(23.7, 3.4, 0.9), Vector3(23.6, 0.0, -1.9), 100.0],
	["nische", Vector3(17.5, 1.65, 4.5), Vector3(22.3, 2.0, 1.2), 75.0],
	["kueche", Vector3(24.62, 1.65, 1.35), Vector3(23.92, 1.1, 3.90), 80.0],
	["kueche_zeile", Vector3(24.27, 1.65, 1.80), Vector3(25.72, 1.2, 3.10), 80.0],
	["kueche_bad", Vector3(24.72, 1.65, 1.70), Vector3(24.32, 1.2, 4.55), 80.0],
	["kueche_fenster", Vector3(25.02, 1.65, 3.80), Vector3(23.32, 1.2, 2.20), 80.0],
	["kueche_tuer", Vector3(24.62, 1.65, 4.10), Vector3(24.62, 1.3, 1.20), 80.0],
	["bad_spiegel", Vector3(24.27, 1.65, 4.80), Vector3(24.32, 1.25, 6.30), 80.0],
	["bad_zurueck", Vector3(24.32, 1.65, 5.80), Vector3(23.82, 1.0, 4.70), 80.0],
	["bad", Vector3(24.42, 1.65, 4.75), Vector3(23.62, 1.0, 6.20), 85.0],
	["bad_tuer", Vector3(24.0, 1.65, 6.0), Vector3(24.3, 1.3, 4.6), 95.0],
	["bad_wand", Vector3(25.6, 1.65, 5.5), Vector3(23.2, 1.0, 5.3), 95.0],
	["bad_dusche", Vector3(23.62, 1.65, 5.30), Vector3(25.62, 0.9, 5.65), 85.0],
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
		(load("res://scripts/home/home_rooms.gd") as GDScript).preview(node, home, night, String(opts.get("licht", "")))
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
	if opts.has("schatten"):                                       # Kosten suchen: nur diese Lampen (Nummern) werfen Schatten
		var om := node.find_children("*", "OmniLight3D", true, false)
		for q in om.size():
			(om[q] as OmniLight3D).shadow_enabled = (om[q] as OmniLight3D).shadow_enabled and String(opts["schatten"]).split(",").has(str(q))
	var only: PackedStringArray = String(opts.get("nur", "")).split(",", false)
	var shots := SHOTS.duplicate()
	var free := 0
	for v in String(opts.get("frei", "")).split(",", false):          # freie Blicke in den Maßen der Wohnung (HomeBalance.FLAT), mit `k` davor in denen der Küche
		var ps := v.trim_prefix("k").split(">")
		var ends: Array[Vector3] = []
		for q in 2:
			var c := ps[q].split(":")
			var at := Vector3(float(c[0]), float(c[1]), float(c[2]))
			ends.append(HomeBalance.FLAT * (HomeRooms.at_kitchen(at) if v.begins_with("k") else at))
		shots.append(["frei%d" % free, ends[0], ends[1], float(ps[2]) if ps.size() > 2 else 60.0])
		only.append("frei")
		free += 1
	for s: Array in shots:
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
		var parts: Array[String] = []
		for k: int in [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_TYPE_SHADOW]:
			parts.append("%d Draw Calls, %d Dreiecke" % [root.get_render_info(k, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), root.get_render_info(k, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
		print("  %s: Bild %s, Schatten %s" % [s[0], parts[0], parts[1]])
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
