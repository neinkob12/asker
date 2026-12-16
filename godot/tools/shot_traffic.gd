extends SceneTree
## Bilder vom Verkehr: startet das Spiel mit Verkehr und Bahn, sucht sich fahrende Fahrzeuge und stellt eine eigene Kamera
## davor. So sieht man Autos, Bus, Rad und Roller aus der Nähe, den Kreisel von oben und eine Lücke am Kartenrand.
##
## Aufruf (braucht einen Bildschirm, im Container über xvfb und lavapipe; dauert einige Minuten, weil die Stadt gebaut wird):
##   godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_traffic.gd -- --bild=/abs/pfad/verkehr
## Es entstehen <pfad>_auto.png, _rad.png, _roller.png, _bus.png, _kreisel.png und _rand.png (was es gerade nicht gibt, fehlt).
## Weitere Angaben: --stunde=14 (Uhrzeit), --systeme=traffic,tram (welche Systeme laufen), --warten=240 (Physikbilder Vorlauf),
## --nur=auto,rand (nur diese Bilder).

var main: Node
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var out := _arg("bild", "")
	if out == "":
		push_error("--bild=/abs/pfad fehlt")
		quit(1)
		return
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_traffic_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": _arg("systeme", "traffic,tram"), "new": "1", "hour": _arg("stunde", "14"), "nohud": "1", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	var traffic: Node = main.systems.get("traffic")
	if not main.game_ready or traffic == null or not traffic.enabled:
		push_error("Spiel oder Verkehr nicht bereit")
		quit(1)
		return
	for i in int(_arg("warten", "240")):
		await physics_frame

	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 400.0
	root.add_child(cam)
	cam.make_current()

	# Fahrzeuge aus der Nähe: je Art das schnellste, das gerade fährt
	for view in [["auto", "car", 8.5, 2.6, 1.7], ["rad", "bike", 4.6, 1.7, 1.4], ["roller", "scooter", 4.6, 1.7, 1.4], ["bus", "bus", 15.0, 4.2, 2.6]]:
		if not _wanted(String(view[0])):
			continue
		var v = _fastest(traffic, String(view[1]))
		if v == null:
			print("kein Fahrzeug der Art ", view[1])
			continue
		var d: Vector2 = v.dir
		var left := -TrafficNet.right_of(d)
		var at := Vector3(v.pos.x, 0.0, v.pos.y)
		var eye := at + Vector3(d.x, 0.0, d.y) * float(view[2]) + Vector3(left.x, 0.0, left.y) * float(view[3]) + Vector3.UP * float(view[4])
		await _take(eye, at + Vector3.UP * 0.9, "%s_%s.png" % [out, view[0]])

	# Kreisel von oben
	var net: TrafficNet = traffic.net
	var mid := Vector2.ZERO
	var k := 0
	for lane in net.count:
		if net.ring[lane] >= 0 and not net.is_arc[lane]:
			mid += net.pos_at(lane, net.length[lane] * 0.5)
			k += 1
	if k > 0 and _wanted("kreisel"):
		mid /= float(k)
		var c := Vector3(mid.x, 0.0, mid.y)
		await _take(c + Vector3(0.0, 30.0, 26.0), c, out + "_kreisel.png")

	# Eine Einfahrt am Kartenrand: von innen (25 m vor dem Rand) nach außen gesehen
	if not net.sources.is_empty() and _wanted("rand"):
		var lane: int = net.sources[0]
		var s_in := 0.0
		while s_in < net.length[lane] - 1.0 and maxf(absf(net.pos_at(lane, s_in).x), absf(net.pos_at(lane, s_in).y)) > net.half - 25.0:
			s_in += 1.0
		var p := net.pos_at(lane, s_in)
		var q := net.pos_at(lane, maxf(s_in - 25.0, 0.0))
		var right := TrafficNet.right_of(net.dir_at(lane, s_in))
		await _take(Vector3(p.x + right.x * 3.0, 2.2, p.y + right.y * 3.0), Vector3(q.x, 0.8, q.y), out + "_rand.png")
	quit(0)


## Ist dieses Bild gewünscht? Ohne --nur alle.
func _wanted(view: String) -> bool:
	var only := _arg("nur", "")
	return only == "" or view in only.split(",")


## Das schnellste Fahrzeug einer Art, das nicht zu nah am Kartenrand ist.
func _fastest(traffic: Node, kind: String):
	var best = null
	for v in traffic.sim.vehicles:
		if v.kind != kind or v.state != "drive":
			continue
		if absf(v.pos.x) > 190.0 or absf(v.pos.y) > 190.0:
			continue
		if best == null or v.speed > best.speed:
			best = v
	return best


## Stellt die Kamera, holt den Spieler in die Nähe (die Detailstufen richten sich nach ihm) und speichert das Bild.
func _take(eye: Vector3, target: Vector3, path: String) -> void:
	var back := (eye - target).normalized()
	main.player.global_position = Vector3(eye.x + back.x * 3.0, 0.3, eye.z + back.z * 3.0)
	cam.global_position = eye
	cam.look_at(target, Vector3.UP)
	for i in 3:
		await process_frame
	cam.global_position = eye
	cam.look_at(target, Vector3.UP)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("Bild gespeichert: ", path)
