extends SceneTree
## Der Weg in die U-Bahn im echten Spiel, auf Augenhöhe (Auftrag 62): Bilder von festen Stellen oder ein Film (Einzelbilder) von der Straße
## bis zum Bahnsteig. Mit Stadt, Leuten, Wetter und Tageszeit.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script res://tools/shot_underground_way.gd -- --ordner=/abs/ordner [--nur=strasse_tag,hoch_nacht] | [--film --von=0 --bis=1 --fps=12]

const TIMES := {"tag": [13.0, ""], "nacht": [23.0, ""], "regen": [15.0, "rain"]}
const EYE := 1.68

var main: Node
var st
var ug
var cam: Camera3D
var opts := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var dir := String(opts.get("ordner", "/tmp"))
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_underground_way.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "grafik": String(opts.get("stufe", "hoch")),
			"systems": "traffic,tram,shops,figures,life,underground"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	gs.tips_enabled = false
	main.day_night.running = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	ug = main.systems["underground"]
	st = ug.station
	cam = Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	cam.fov = 72.0
	main.add_child(cam)
	cam.make_current()
	if opts.has("film"):
		await _film(dir)
	else:
		await _stills(dir)
	print("fertig")
	OS.kill(OS.get_process_id())


func p(a: Array) -> Vector3:
	return UndergroundStation.vec(a)


## Der ganze Weg auf Bodenhöhe: Straße, Treppe Bonner Straße, Gang, Halle, Rolltreppe, Bahnsteig.
func way() -> PackedVector3Array:
	var s: Dictionary = st.data["stairs"][int(opts.get("treppe", "0"))]
	var n: Dictionary = st.data["nodes"]
	var b: Dictionary = st.data["banks"][0]
	var top := p(s["top"])
	var d := p(s["dir"])
	var out := PackedVector3Array([top - d * 7.0, top - d * 3.0, top, p(s["end"]), p(n["passA"]), p(n["inA"]), p(n["east"]), p(n["midE"])])
	for e: Dictionary in st.data["escalators"]:
		if bool(e["down"]) and p(e["dir"]).dot(p(b["foot"]) - p(b["top"])) > 0.0:
			var ed := p(e["dir"])
			out.append_array([p(e["top"]) - ed * 1.8, p(e["top"]), p(e["bottom"]), p(e["bottom"]) + ed * 1.5])
	out.append_array([st.at(-2.6, st.data["levels"]["platform"], -3.4), st.at(22.0, st.data["levels"]["platform"], -3.4)])
	return out


## Punkt nach `m` Metern Weg.
func along(pts: PackedVector3Array, m: float) -> Vector3:
	for i in range(1, pts.size()):
		var l := pts[i - 1].distance_to(pts[i])
		if m <= l:
			return pts[i - 1].lerp(pts[i], m / maxf(l, 0.001))
		m -= l
	return pts[pts.size() - 1]


func _time(t: String) -> void:
	var life: Node = main.systems.get("life")
	if life != null:
		life.set_weather("shower" if TIMES[t][1] == "rain" else "clear", true)
		if TIMES[t][1] == "":
			life.model.wet = 0.0
			life.model.puddle = 0.0
	main.day_night.hour = float(TIMES[t][0])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	root.get_node("GameState").hour = main.day_night.hour


func _look(eye: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(eye, at)
	main.player.global_position = eye - Vector3(0, 1.6, 0)


func _settle(n: int) -> void:
	root.get_viewport().disable_3d = true
	var fronts := get_first_node_in_group("shop_fronts")
	if fronts != null:
		fronts.call("load_near", cam.global_position)
	for i in n:
		await process_frame
	root.get_viewport().disable_3d = false


func _save(path: String) -> void:
	root.get_viewport().get_texture().get_image().save_jpg(path, 0.92)


func _stills(dir: String) -> void:
	var up := Vector3(0, EYE, 0)
	var s: Dictionary = st.data["stairs"][0]
	var s2: Dictionary = st.data["stairs"][1]
	var top := p(s["top"])
	var d := p(s["dir"])
	var top2 := p(s2["top"])
	var d2 := p(s2["dir"])
	var lift := p(st.data["lift"]["center"])
	var foot := p(s["foot"])
	var pl: float = st.data["levels"]["platform"]
	var hall: float = st.data["levels"]["hall"]
	var n: Dictionary = st.data["nodes"]
	var views := {
		"01_strasse": [top - d * 5.2 + d.cross(Vector3.UP) * 0.5 + up, foot + Vector3(0, 2.6, 0)],
		"02_oben": [top - d * 1.2 + up, foot + Vector3(0, 0.6, 0)],
		"03_mitte": [p(s["mid"]) - d * 0.5 + up, foot + d * 8.0 + Vector3(0, 1.4, 0)],
		"03b_stufen": [p(s["mid"]) + up, p(s["mid"]) + d * 2.0 + Vector3(0, -1.0, 0)],
		"04_hoch": [foot + d * 1.6 + up, top - d * 3.0 + Vector3(0, 1.6, 0)],
		"05_gang": [p(n["passA"]) + up, p(n["east"]) + Vector3(0, 1.4, 0)],
		"06_halle": [st.at(-46.0, hall, -3.6) + up, st.at(-10.0, hall, 1.0) + Vector3(0, 1.3, 0)],
		"07_rolltreppe": [st.at(-24.4, hall, -1.0) + up, st.at(-8.0, pl, 0.0) + Vector3(0, 1.0, 0)],
		"08_fahrt": [p(st.data["escalators"][0]["top"]).lerp(p(st.data["escalators"][0]["bottom"]), 0.45) + up, p(st.data["escalators"][0]["bottom"]) + Vector3(0, 1.2, 0)],
		"09_bahnsteig": [st.at(-1.0, pl, -3.5) + up, st.at(30.0, pl, -2.0) + Vector3(0, 1.8, 0)],
		"10_bahnsteig_sued": [st.at(-1.0, pl, 3.9) + up, st.at(-40.0, pl, 4.6) + Vector3(0, 1.3, 0)],
		"11_nord": [st.at(36.0, pl, 3.4) + up, st.at(-10.0, pl, 1.0) + Vector3(0, 2.4, 0)],
		"12_treppe2": [top2 - d2 * 8.0 + up, p(s2["foot"]) + Vector3(0, 2.6, 0)],
		"13_pavillon": [lift + Vector3(7.0, EYE, 6.0), lift + Vector3(0, 1.4, 0)],
		"14_kiosk": [st.at(-30.0, hall, 5.2) + up, st.at(-22.0, hall, 12.5) + Vector3(0, 1.4, 0)],
	}
	var only := String(opts.get("nur", "")).split(",", false)
	for v: String in views:
		for t: String in TIMES:
			var id := v + "_" + t
			var hit := only.is_empty()
			for o in only:
				hit = hit or id.contains(o)
			if not hit:
				continue
			_look(views[v][0], views[v][1])
			_time(t)
			await _settle(int(opts.get("warten", "260")))
			for i in 6:
				await process_frame
			_save("%s/%s.jpg" % [dir, id])
			print("Bild " + id)


func _film(dir: String) -> void:
	_time(String(opts.get("zeit", "tag")))
	var pts := way()
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var fps := float(opts.get("fps", "12"))
	var speed := float(opts.get("tempo", "2.9"))
	var count := int(total / speed * fps)
	var from := int(count * float(opts.get("von", "0")))
	var to := int(count * float(opts.get("bis", "1")))
	Engine.max_fps = 0
	print("Weg %.0f m, %d Bilder, hier %d bis %d" % [total, count, from, to])
	var look := Vector3.ZERO
	for i in range(maxi(from - 20, 0), to):
		var m := float(i) * speed / fps
		var eye := (along(pts, m - 0.45) + along(pts, m) + along(pts, m + 0.45)) / 3.0 + Vector3(0, EYE + sin(m * 4.2) * 0.018, 0)
		var goal := (along(pts, m + 3.2) + along(pts, m + 4.4) + along(pts, m + 5.6)) / 3.0 + Vector3(0, EYE - 0.25, 0)
		if m + 5.0 > total:
			goal = eye + (st.at(30.0, 0, -2.0) - st.at(0, 0, -2.0)).normalized() * 5.0
		look = goal if look == Vector3.ZERO else look.lerp(goal, minf(3.2 / fps * 1.6, 1.0))
		if i == maxi(from - 20, 0):
			look = goal
			_look(eye, look)
			await _settle(300)
		_look(eye, look)
		await process_frame
		await process_frame
		if i >= from:
			_save("%s/f%04d.jpg" % [dir, i])
