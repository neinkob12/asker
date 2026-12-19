extends SceneTree
## Bilder vom Streifenwagen mit Lichtbalken und Frontblitzern (Auftrag 55, Strang police3). Aufruf wie `shot_bus.gd`:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script tools/shot_police.gd -- --bild=/abs/pfad/polizei
## Es entstehen <pfad>_vorn.png (schräg von vorn) und <pfad>_hinten.png (schräg von hinten); `--modell=van` o. ä. wechselt die Karosserie.

var main: Node
var cam: Camera3D


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := _arg("bild", "")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_police_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic", "new": "1", "hour": "21", "nohud": "1", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	var tr: Node = main.systems.get("traffic")
	var v: TrafficVeh = tr.emergency_dispatch("police", main.player.global_position, {"away": 5.0})
	if v == null:
		print("kein Streifenwagen")
		quit(1)
		return
	v.siren = true
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 300.0
	root.add_child(cam)
	cam.make_current()
	for i in 20:
		await physics_frame
	# Wagen anhalten
	v.speed = 0.0
	for who in ["vorn", "hinten"]:
		var sign := 1.0 if who == "vorn" else -1.0
		var d := v.dir
		var right := TrafficNet.right_of(d)
		var at := Vector3(v.pos.x, 1.2, v.pos.y)
		var eye := at + Vector3(d.x, 0.0, d.y) * 6.0 * sign + Vector3(right.x, 0.0, right.y) * 3.0 + Vector3.UP * 1.9
		main.player.global_position = Vector3(eye.x, 0.3, eye.z)
		for i in 6:
			v.speed = 0.0
			await process_frame
		at = Vector3(v.pos.x, 1.2, v.pos.y)
		eye = at + Vector3(v.dir.x, 0.0, v.dir.y) * 6.0 * sign + Vector3(right.x, 0.0, right.y) * 3.0 + Vector3.UP * 1.9
		cam.global_position = eye
		cam.look_at(at, Vector3.UP)
		await RenderingServer.frame_post_draw
		var path := "%s_%s.png" % [out, who]
		root.get_texture().get_image().save_png(path)
		print("Bild gespeichert: ", path)
	quit(0)
