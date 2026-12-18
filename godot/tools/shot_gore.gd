extends SceneTree
## Ein einziges Bild vom Blut (Auftrag 55, Strang „gore“): links ein Verletzter in seiner Lache vor einer Wand mit Spritzer, rechts nah an
## Wunde, Lache und Fußabdrücken. Beide Ansichten stehen in einer PNG-Datei nebeneinander (2 × 960 × 540).
##
## Aufruf (braucht einen Bildschirm, im Container über xvfb und lavapipe; dauert einige Minuten, weil die Stadt gebaut wird):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script tools/shot_gore.gd -- --bild=/abs/pfad/blut.png
## Weitere Angaben: --stunde=14 (Uhrzeit).

var main: Node
var cam: Camera3D


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var out := _arg("bild", "")
	if out == "":
		push_error("--bild=/abs/pfad.png fehlt")
		quit(1)
		return
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_gore_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "crime", "new": "1", "hour": _arg("stunde", "14"), "nohud": "1", "nocustomers": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	if not main.game_ready:
		push_error("Spiel nicht bereit")
		quit(1)
		return
	var sys: Node = main.systems.get("crime")
	var gore: Node = sys.gore
	var pl: Node3D = main.player
	pl.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	pl.rotation.y = 0.0
	main.patrol.enabled = false
	await _frames(6)
	for pp in get_nodes_in_group("pedestrians"):
		if (pp as Node3D).global_position.distance_to(pl.global_position) < 40.0:
			(pp as Node3D).global_position += Vector3(0, 0, 120)
	var fwd := -pl.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := pl.global_transform.basis.x
	var base := pl.global_position

	# Eine Wand 7,4 m vor dem Spieler, höchstens 1,5 m hinter dem Treffer (Reichweite `WALL_SPLASH_RANGE` 2,4 m), damit der Spritzer entsteht.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wmesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(7.0, 3.2, 0.3)
	wmesh.mesh = box
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.78, 0.74, 0.68)
	wmat.roughness = 0.9
	wmesh.material_override = wmat
	wall.add_child(wmesh)
	var wshape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = box.size
	wshape.shape = bs
	wall.add_child(wshape)
	main.add_child(wall)
	wall.global_position = base + fwd * 7.4 + Vector3(0, 1.6, 0)
	wall.look_at(wall.global_position - fwd, Vector3.UP)

	# Zwei Treffer in den Rumpf: der Passant geht zu Boden; die Zeit läuft vor (Lache wächst und trocknet etwas)
	var victim: Node3D = sys.shoot_test_ped("chest", 6.0)
	await _frames(3)
	gore.spurt(victim.global_position + Vector3(0, 1.2, 0), fwd, 1.2)
	await _frames(2)
	victim.take_shot(fwd, 20.0, base, victim.global_position + Vector3(0, 1.1, 0))
	await _frames(240)
	gore.advance(30.0)
	# Spuren im Blut: Abdrücke aus der Lache weg
	var pool_at: Vector3 = victim.global_position
	for i in 7:
		var step_at := pool_at + right * (0.9 + float(i) * 0.62) + fwd * (-0.2 - float(i) * 0.16)
		gore._print_at(step_at, right + fwd * -0.25, 1.0 if i % 2 == 0 else -1.0, 1.0 - float(i) * 0.13)
	gore.advance(1.0)
	print("Flächen: ", gore.mark_count(), " Lachen: ", gore.count_of("puddle"), " Wand: ", gore.count_of("wall"),
			" Wunden: ", gore.count_of("wound"), " Abdrücke: ", gore.count_of("print"))

	cam = Camera3D.new()
	cam.far = 300.0
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	var left := await _take(base + right * -1.5 + Vector3(0, 1.7, 0.0), victim.global_position + fwd * 1.6 + Vector3(0, 0.9, 0), 62.0)
	var focus := victim.global_position
	var right_img := await _take(focus + right * 1.6 + fwd * -1.8 + Vector3(0, 1.4, 0), focus + right * 0.4 + Vector3(0, 0.25, 0), 55.0)
	var both := Image.create(left.get_width() * 2, left.get_height(), false, left.get_format())
	both.blit_rect(left, Rect2i(Vector2i.ZERO, left.get_size()), Vector2i.ZERO)
	both.blit_rect(right_img, Rect2i(Vector2i.ZERO, right_img.get_size()), Vector2i(left.get_width(), 0))
	both.save_png(out)
	print("Bild gespeichert: ", out)
	quit(0)


func _take(eye: Vector3, target: Vector3, fov: float) -> Image:
	cam.fov = fov
	for i in 3:
		cam.global_position = eye
		cam.look_at(target, Vector3.UP)
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
