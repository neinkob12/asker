extends SceneTree
## Ein Auto brennt am Chlodwigplatz im laufenden Spiel (Auftrag 66), aus den Augen des Spielers. Die ganze Stadt lädt mit (rund eine Minute):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x360 \
##     --script tools/shot_fire_live.gd -- --aus=/abs/ordner [--stunde=15] [--modell=kombi]
## Gerendert werden nur die gespeicherten Bilder; am Ende entsteht `feuer_live_<stunde>.png` als Bogen.

var main: Node
var opts := {"aus": "/tmp", "stunde": "15", "modell": "kombi"}
var shots: Array[Image] = []


func _go(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _snap() -> void:
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	shots.append(img)
	print("Bild ", shots.size())


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs := root.get_node("GameState")
	gs.save_path = "user://shot_fire_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "carfire", "nopatrol": "1"}
	root.add_child(main)
	RenderingServer.render_loop_enabled = false
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	main.day_night.hour = float(opts["stunde"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	await _go(60)
	var pl: Node3D = main.player
	var fwd := -pl.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(String(opts["modell"]), Color(0.55, 0.08, 0.07))
	main.vehicles.add_child(v)
	v.global_position = pl.global_position + fwd * 8.5 + Vector3(0, 0.4, 0)
	v.look_at(v.global_position + fwd.cross(Vector3.UP) + fwd * 0.35)
	await _go(50)
	v.ignite(true)
	for s: int in [90, 110, 120, 120]:
		await _go(s)
		gs.health = 100.0
		await _snap()
	var left := 900
	while not v.has_exploded and left > 0:
		left -= 1
		await _go(1)
	for s: int in [6, 14, 24, 16, 30, 60, 180, 240]:
		await _go(s)
		gs.health = 100.0
		gs.down = false
		await _snap()
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 3, h * ceili(shots.size() / 3.0), false, Image.FORMAT_RGB8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
	sheet.save_png(String(opts["aus"]) + "/feuer_live_%s.png" % opts["stunde"])
	print("fertig")
	quit()
