extends SceneTree
## Bilder der Dienstwagen und Teile des Stadtbetriebs ohne die Stadt (Auftrag 69), direkt aus den GLB-Dateien (kein Import nötig):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script tools/shot_betrieb.gd -- --out=<Ordner> [--was=muellwagen,koffer,bagger,teile] [--lage=ruhe,arbeit] [--blick=vorn,seite,hinten]
## Wagen kommen mit angesetzten Teilen nach `data/betrieb_points.json` (`ruhe`, `arbeit`, `ohne`), `teile` ist der Bilderbogen (`--modell=` wählt aus,
## `--dreh=` Grad, `--reihen=`). `--fern=1` grobe Stufe, `--nacht=1`, `--nah=<x,y,z,Abstand>` zusätzlich eine Nahaufnahme.

const PAINT := {"muellwagen": Color(0.90, 0.34, 0.05), "kehrmaschine": Color(0.90, 0.34, 0.05), "koffer": Color(0.10, 0.30, 0.42), "abschlepper": Color(0.93, 0.62, 0.05), "firetruck": Color(0.72, 0.1, 0.08), "klein": Color(0.2, 0.3, 0.5)}
const RAD := PI / 180.0
var opts := {}
var cam: Camera3D
var pts: Dictionary
var parts := {}
var depot: Node3D                  # Vorlagen, unsichtbar im Baum
var models_c
var mats_c


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	models_c = load("res://scripts/car_models.gd")
	mats_c = load("res://scripts/mats.gd")
	pts = JSON.parse_string(FileAccess.get_file_as_string("res://data/betrieb_points.json"))
	_light(opts.has("nacht"))
	depot = Node3D.new()
	depot.visible = false
	root.add_child(depot)
	var all := _glb("res://assets/betrieb/betrieb.glb")
	depot.add_child(all)
	for mi in all.find_children("*", "MeshInstance3D", true, false):
		parts[String(mi.name)] = mi
	var out := String(opts.get("out", "/tmp"))
	for w in String(opts.get("was", "muellwagen,kehrmaschine,koffer,abschlepper,bagger,teile")).split(","):
		if w == "teile":
			await _sheet(out)
			continue
		for lage in String(opts.get("lage", "ruhe")).split(","):
			var n := _bagger(lage) if w == "bagger" else _wagon(w, lage)
			var size := 0.62 if w in ["kehrmaschine", "bagger"] else 1.0
			for v in String(opts.get("blick", "vorn,seite,hinten")).split(","):
				var from: Vector3 = {"vorn": Vector3(-6.4, 2.7, -8.2), "seite": Vector3(-13.5, 1.9, 0.0), "hinten": Vector3(-5.8, 3.0, 8.6), "rechts": Vector3(6.4, 2.9, 8.2), "front": Vector3(0, 1.7, -13), "heck": Vector3(0, 1.9, 13),
					"oben": Vector3(-5.0, 9.0, 5.0), "unten": Vector3(-5.0, 0.35, 6.0)}[v]
				await _shoot(from * size, Vector3(0, 1.35 * size, 0.0), 30.0 if v in ["vorn", "hinten", "rechts", "oben"] else 26.0, "%s/%s_%s_%s.png" % [out, w, lage, v])
			if opts.has("nah"):
				var q := String(opts["nah"]).split_floats(",")
				var to := Vector3(q[0], q[1], q[2])
				var d := Vector3(q[4], q[5], q[6]).normalized() if q.size() > 6 else Vector3(-0.6, 0.35, 0.75)
				await _shoot(to + d * q[3], to, 40.0, "%s/%s_%s_nah.png" % [out, w, lage])
			n.free()
	quit()


func _glb(path: String) -> Node:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(path), st)
	return doc.generate_scene(st)


func _part(n: String, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var mi := (parts[n] as Node3D).duplicate() as Node3D
	parent.add_child(mi)
	mi.position = pos
	mi.rotation = rot * RAD
	return mi


func _v(a) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _wagon(w: String, lage: String) -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	var sc := _glb("res://assets/vehicles/%s.glb" % w)
	holder.add_child(sc)
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		(mi as Node3D).visible = (String(mi.name) == "Far") == opts.has("fern")
		for s in mi.mesh.get_surface_count():
			var fixed = models_c._fix_material(mi.mesh.surface_get_material(s), [])
			if fixed is ShaderMaterial:
				fixed = mats_c.paint(PAINT.get(w, Color.GRAY))
			mi.set_surface_override_material(s, fixed)
	if lage == "ohne" or not pts.has(w):
		return holder
	var p: Dictionary = pts[w]
	var work := lage == "arbeit"
	match w:
		"muellwagen":
			var s: Dictionary = p["MW_Schuettung"]
			var lift := _part("MW_Schuettung", holder, _v(s["drehpunkt"]), Vector3(s["winkel_gekippt"] if work else s["winkel_unten"], 0, 0))
			var props := _glb("res://assets/props/furniture.glb")
			depot.add_child(props)
			var bin := props.find_child("bin240", true, false).duplicate() as Node3D
			lift.add_child(bin)
			bin.position = _v(s["tonne_im_teil"])
			bin.rotation.y = float(s["tonne_dreh_y"]) * RAD
			if work:
				_part("MW_Leuchte", holder, _v(p["MW_Leuchte"]["orte"][0]))
				_part("MW_Leuchte", holder, _v(p["MW_Leuchte"]["orte"][2]))
		"kehrmaschine":
			for o in p["KM_Besen"]["orte"]:
				_part("KM_Besen", holder, _v(o) + Vector3(0, 0.0 if work else 0.1, 0))
		"koffer":
			var door := _part("KO_Rolltor", holder, _v(p["KO_Rolltor"]["zu"]))
			var b: Dictionary = p["KO_Buehne"]
			var at := _v(b["drehpunkt"])
			var tilt := float(b["winkel_zu"])
			if work:
				door.scale.y = float(p["KO_Rolltor"]["scale_offen"])
				at.y = 0.5
				tilt = 0.0
				_part("Rollcontainer", holder, at + Vector3(0, 0, 0.8))
				for q in p["laderaum"]["plaetze_rollcontainer"]:
					_part("Rollcontainer", holder, _v(q))
			_part("KO_Buehne", holder, at, Vector3(tilt, 0, 0))
			_part("KO_Schlitten", holder, at)
		"abschlepper":
			var pose: Dictionary = p[lage]
			var col := _part("AB_Saeule", holder, _v(p["AB_Saeule"]["drehpunkt"]), Vector3(0, pose["saeule_y"], 0))
			var arm := _part("AB_Arm", col, _v(p["AB_Arm"]["drehpunkt"]), Vector3(pose["arm"], 0, 0))
			var arm2 := _part("AB_Arm2", arm, _v(p["AB_Arm2"]["drehpunkt"]), Vector3(pose["arm2"], 0, 0))
			var ext := _part("AB_Schub", arm2, _v(p["AB_Schub"]["drehpunkt"]) + Vector3(0, 0, pose["ausschub"]))
			if work:
				var hook := ext.global_transform * _v(p["AB_Kreuz"]["drehpunkt"])
				print("Haken bei ", hook)
				_part("AB_Kreuz", holder, hook)
				var car := _wagon("klein", "ohne")
				car.get_parent().remove_child(car)
				holder.add_child(car)
				car.position = hook + Vector3(0, -2.2, 0)
	return holder


func _bagger(lage: String) -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	var p: Dictionary = pts["bagger"]
	var pose: Dictionary = p["graben" if lage == "arbeit" else ("heben" if lage == "heben" else "ruhe")]
	if lage == "gestreckt":
		pose = {"ausleger": 0, "stiel": 0, "loeffel": 0}
	_part("BG_Unterwagen", holder)
	var top := _part("BG_Oberwagen", holder, _v(p["BG_Oberwagen"]["drehpunkt"]), Vector3(0, 25 if lage == "arbeit" else 0, 0))
	var boom := _part("BG_Ausleger", top, _v(p["BG_Ausleger"]["drehpunkt"]), Vector3(pose["ausleger"], 0, 0))
	var stick := _part("BG_Stiel", boom, _v(p["BG_Stiel"]["drehpunkt"]), Vector3(pose["stiel"], 0, 0))
	_part("BG_Loeffel", stick, _v(p["BG_Loeffel"]["drehpunkt"]), Vector3(pose["loeffel"], 0, 0))
	var tube := _part("BG_Zylinder", boom, _v(p["BG_Zylinder"]["drehpunkt"]))
	var rod := _part("BG_Kolben", stick, _v(p["BG_Kolben"]["drehpunkt"]))
	print("Stielzylinder ", tube.global_position.distance_to(rod.global_position))
	tube.look_at(rod.global_position)
	rod.look_at(rod.global_position * 2.0 - tube.global_position)
	holder.position.z = 0.8
	return holder


func _sheet(out: String) -> void:
	var names: Array = Array(String(opts["modell"]).split(",")) if opts.has("modell") else parts.keys()
	var per := int(opts.get("je", "12"))
	var rows := int(opts.get("reihen", "3"))
	var page := 0
	while page * per < names.size():
		var some := names.slice(page * per, (page + 1) * per)
		var cols := ceili(some.size() / float(rows))
		var hold := Node3D.new()
		root.add_child(hold)
		for i in some.size():
			var src := parts[some[i]] as MeshInstance3D
			var box := src.mesh.get_aabb()
			var h := Node3D.new()
			hold.add_child(h)
			var s := 1.75 / maxf(Vector2(box.size.x, box.size.z).length(), maxf(box.size.y, 0.05))
			var mi := src.duplicate() as MeshInstance3D
			h.add_child(mi)
			mi.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
			h.scale = Vector3.ONE * s
			h.rotation.y = float(opts.get("dreh", "145")) * RAD
			h.position = Vector3((i % cols - (cols - 1) * 0.5) * 2.1, 0.0, floorf(i / float(cols)) * 2.6)
			var lab := Label3D.new()
			lab.text = some[i]
			lab.font_size = 44
			lab.pixel_size = 0.004
			lab.position = h.position + Vector3(0, 0.03, 1.05)
			lab.rotation.x = -0.9
			hold.add_child(lab)
		var width := maxf(cols * 2.1, rows * 3.2)
		var mid := Vector3(0, 0.6, (rows - 1) * 1.3)
		await _shoot(mid + Vector3(0, 0.62, 1.0).normalized() * (width * 0.5 / tan(15.0 * RAD) / 1.7 + rows * 1.1), mid, 30.0, "%s/teile_%d%s.png" % [out, page + 1, String(opts.get("name", ""))])
		hold.free()
		page += 1


func _light(night: bool) -> void:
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
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	for k in 2:                                          # Sonne von vorn links, schwaches Gegenlicht von hinten
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-42 if k == 0 else -30, -150 if k == 0 else -35, 0) * RAD
		sun.light_energy = (0.12 if night else 1.35) * (1.0 if k == 0 else 0.35)
		sun.light_color = Color(1.0, 0.94, 0.85)
		sun.shadow_enabled = k == 0
		sun.shadow_normal_bias = 1.2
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
	mats_c.set_night(1.0 if night else 0.0)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


func _shoot(from: Vector3, to: Vector3, fov: float, path: String) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.fov = fov
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(path)
	print("Bild: ", path)
