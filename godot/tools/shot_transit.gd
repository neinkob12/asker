extends SceneTree
## Studio-Bilder von Bahn und Bus (Auftrag 56) ohne die Stadt, in Sekunden: Gleis bzw. Straße, Bahnsteig oder Bordstein, Fahrdraht.
##
##   godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_transit.gd -- --was=tram --blick=front --bild=/abs/x.png
##
## --was=tram|bus, --blick=front|seite|tuer|heck|innen|innen2|sitz|gelenk|oben|bahnsteig|foto2|foto12, --auf=0..1 (Türen), --nacht=1,
## --kurve=<rad je Teil>, --fern=1 (grobe Stufe), --werbung=1 (Vollwerbung), --cam=x,y,z --ziel=x,y,z (Weltpunkte; die Nase steht im
## Ursprung, Fahrt nach −z), --leute=1 (Fahrgäste an Bord)
##
## --reihe=<Datei>: viele Kameras in einem Lauf, je Zeile „name x,y,z x,y,z [Blickwinkel]“ (Ort, Ziel); --bild ist dann ein Ordner.

const Vehicle := preload("res://scripts/life/transit/transit_vehicle.gd")
const Models := preload("res://scripts/life/transit/transit_models.gd")
const TB := preload("res://scripts/life/transit/transit_balance.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(n: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return fallback


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _slab(size: Vector3, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	b.material = m
	mi.mesh = b
	mi.position = pos
	root.add_child(mi)


func _run() -> void:
	var what := _arg("was", "tram")
	var view := _arg("blick", "front")
	var night := _arg("nacht", "0") == "1"
	var open := float(_arg("auf", "0"))
	var kink := float(_arg("kurve", "0"))
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.02, 0.03, 0.08) if night else Color(0.35, 0.5, 0.72)
	sm.sky_horizon_color = Color(0.06, 0.06, 0.1) if night else Color(0.75, 0.78, 0.8)
	sm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	sm.ground_horizon_color = sm.sky_horizon_color
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.4, 0.66) if night else Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.3 if night else 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.9, 0)
	sun.light_energy = 0.05 if night else 1.1
	sun.shadow_enabled = true
	root.add_child(sun)
	var tram := what == "tram"
	_slab(Vector3(120, 0.2, 160), Vector3(0, -0.1, 20), Color(0.33, 0.33, 0.35))
	if tram:
		_slab(Vector3(3.2, 0.02, 160), Vector3(0, 0.0, 20), Color(0.36, 0.33, 0.30))
		for sx in [-0.72, 0.72]:
			_slab(Vector3(0.07, 0.05, 160), Vector3(sx, 0.02, 20), Color(0.5, 0.5, 0.52))
		_slab(Vector3(2.6, 0.60, 64), Vector3(1.62 + 1.3, 0.30, 30), Color(0.55, 0.55, 0.55))
		_slab(Vector3(0.1, 0.02, 64), Vector3(1.75, 0.61, 30), Color(0.25, 0.26, 0.28))
		_slab(Vector3(0.3, 0.01, 64), Vector3(2.35, 0.605, 30), Color(0.62, 0.48, 0.25))
		_slab(Vector3(0.03, 0.03, 160), Vector3(0, 5.51, 20), Color(0.05, 0.05, 0.05))
	else:
		_slab(Vector3(6, 0.14, 80), Vector3(1.45 + 3.0, 0.07, 10), Color(0.6, 0.58, 0.55))
	for i in 8:
		_slab(Vector3(8, 12.0 + (i * 37 % 5), 9.5), Vector3(-22 if i % 2 else 20, 6, -30 + i * 10), Color.from_hsv(0.08, 0.15 + 0.05 * (i % 3), 0.6 + 0.05 * (i % 4)))
	Models.set_night(1.0 if night else 0.0)
	var wagons: Array = []
	for w in (2 if tram else 1):
		var v := Vehicle.new()
		root.add_child(v)
		v.build(what, w + 3)
		v.front_lit = w == 0
		v.rear_lit = not tram or w == 1
		var xfs := []
		var pos := Vector3(0, 0.02 if tram else 0.0, w * 29.5)
		for i in v.lay["parts"].size():
			var l: float = v.lay["parts"][i]["len"]
			var yaw: float = kink * i
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var c := pos - fwd * l * 0.5
			xfs.append(Transform3D(Basis(Vector3.UP, yaw), c))
			pos = c - fwd * l * 0.5
		v.snap(xfs)
		if _arg("werbung", "0") == "1":
			v.set_wrap(TB.WRAP_TEXTS[0])
		v.set_texts("15" if tram else "31", "Chorweiler" if tram else "Kiesgrube", "Nächster Halt: Chlodwigplatz")
		wagons.append(v)
	if _arg("leute", "0") == "1":
		var Riders = load("res://scripts/life/transit/transit_riders.gd")
		for v in wagons:
			var r = Riders.new()
			v.add_child(r)
			r.setup(v, 7 + v.index)
			r.fill(float(_arg("voll", "0.35")))
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	root.add_child(cam)
	cam.current = true
	var lay: Dictionary = wagons[0].lay
	var L: float = lay["len"]
	var d0: float = lay["doors"][0]
	var end: float = 58.5 if tram else L
	var views := {
		"front": [Vector3(4.2, 1.9, -6.0), Vector3(-0.3, 1.5, 3.0)],
		"foto2": [Vector3(2.4, 1.98, -4.6), Vector3(0.6, 1.75, 0.0)],
		"foto12": [Vector3(-16.0, 2.0, L * 0.5), Vector3(0, 2.6, L * 0.5)],
		"seite": [Vector3(11.5, 2.2, L * 0.35), Vector3(0, 1.6, L * 0.35)],
		"tuer": [Vector3(4.2, 1.96, d0 + 1.2), Vector3(0, 1.3, d0)],
		"heck": [Vector3(4.6, 2.0, end + 5.5), Vector3(0, 1.5, end - 4.0)],
		"innen": [Vector3(0.0, 1.98, 2.5), Vector3(0, 1.5, 9.0)],
		"innen2": [Vector3(0.1, 1.98, L * 0.86), Vector3(0, 1.45, 2.0)],
		"sitz": [Vector3(0.95, 1.55, 7.4), Vector3(3.0, 1.4, 4.5)],
		"gelenk": [Vector3(0.0, 1.98, 10.2), Vector3(0, 1.4, 15.0)],
		"oben": [Vector3(9.0, 8.5, 4.0), Vector3(0, 2.0, 12.0)],
		"bahnsteig": [Vector3(3.0, 1.98, 9.0), Vector3(0.6, 1.5, 1.0)],
	}
	cam.position = views[view][0]
	cam.look_at(views[view][1])
	if _arg("cam", "") != "":
		cam.position = _vec(_arg("cam", ""))
		cam.look_at(_vec(_arg("ziel", "0,1,5")))
	var series := [["", cam.position, Vector3.INF, 75.0]]
	if _arg("reihe", "") != "":
		series.clear()
		for l in FileAccess.get_file_as_string(_arg("reihe", "")).split("\n", false):
			var p := l.split(" ", false)
			series.append([p[0], _vec(p[1]), _vec(p[2]), float(p[3]) if p.size() > 3 else 75.0])
	for e in series:
		cam.position = e[1]
		cam.fov = e[3]
		if e[2] != Vector3.INF:
			cam.look_at(e[2])
		for i in ((6 if e == series[0] else 2) if _arg("leute", "0") == "0" else 24):
			await process_frame
			for v in wagons:
				v.update_visual(cam.position, 1.0 if night else 0.0, false, 0.016 if _arg("leute", "0") == "0" else 0.08, 0.0, _arg("fern", "0") == "1")
				v.set_doors(open, 1, open > 0.0 and open < 1.0)
		await RenderingServer.frame_post_draw
		var out := _arg("bild", "/tmp/x.png")
		root.get_texture().get_image().save_png(out if e[0] == "" else out.path_join(e[0] + ".png"))
		print(e[0], " Dreiecke: ", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
			" Zeichenaufrufe: ", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	quit(0)
