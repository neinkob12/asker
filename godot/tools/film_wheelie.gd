extends "res://tools/film_koerper.gd"
## Wheelies als Bildbogen, ohne die Stadt (Auftrag 66). Aufruf wie `film_koerper.gd`, Skript tools/film_wheelie.gd:
##   --art=bike,scooter,moped,motorbike --was=gut|sturz|stoppie|seite --sicht=spiel|seite --jedes=12 --bilder=16

const HitLab = preload("res://tools/hit_lab.gd")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = HitLab.new()
	await lab.full(self, true)
	_scene()
	for kind in o("art", "bike,scooter,moped,motorbike").split(","):
		for was in o("was", "gut").split(","):
			await _shot(kind, was)
	quit()


func _shot(kind: String, was: String) -> void:
	await lab.clear()
	lab.gs.health = 100.0
	var w = lab.seat_player(kind, Vector3.ZERO, 0.0)
	w.speed = {"bike": 4.5, "scooter": 4.0, "moped": 7.0, "motorbike": 12.0}[kind] * (1.4 if was == "stoppie" else 1.0)
	var side := Camera3D.new()
	side.fov = 45
	root.add_child(side)
	var game_view := o("sicht", "spiel") == "spiel"
	(lab.riding.cam if game_view else side).make_current()
	var pics: Array[Image] = []
	var every := int(o("jedes", "12"))
	var many := int(o("bilder", "16"))
	for i in every * many:
		var cmd := [1.0, 0.0, true]
		if is_instance_valid(w) and lab.riding.mounted == w:
			var x = w.wheelie
			var goal := float(x.spec["balance"]) - 0.1
			var ahead: float = x.angle + x.rate * 0.35
			var tip: float = x.tip + x.tip_rate * 0.4
			var lean := 0.0 if absf(tip) < 0.05 else -signf(tip)
			match was:
				"gut": cmd = [1.0 if ahead < goal else (-1.0 if ahead > goal + 0.22 else 0.0), lean, i < every * (many - 4)]
				"sturz": cmd = [1.0, lean, true]
				"seite": cmd = [1.0 if ahead < goal else 0.0, 1.0 if i > 70 else 0.0, true]
				"stoppie": cmd = [-1.0 if x.angle > -0.45 else 0.0, 0.0, true]
		else:
			cmd = [0.0, 0.0, false]
		for k: Array in [["wheelie", cmd[2]], ["move_forward", cmd[0] > 0.0], ["move_back", cmd[0] < 0.0], ["move_left", cmd[1] > 0.0], ["move_right", cmd[1] < 0.0]]:
			if k[1]:
				Input.action_press(k[0])
			else:
				Input.action_release(k[0])
		await physics_frame
		if not game_view:
			var at: Vector3 = lab.impact.you.hips() if lab.impact.you.active() else w.global_position + Vector3(0, 0.9, 0)
			side.global_position = at + Vector3(4.6, 0.3, -0.4)
			side.look_at(at)
			side.make_current()
		if i % every == every - 1:
			await RenderingServer.frame_post_draw
			pics.append(root.get_texture().get_image())
	var sz := pics[0].get_size()
	var sheet := Image.create(sz.x * 4, sz.y * ceili(pics.size() / 4.0), false, pics[0].get_format())
	for i in pics.size():
		sheet.blit_rect(pics[i], Rect2i(Vector2i.ZERO, sz), Vector2i(i % 4 * sz.x, i / 4 * sz.y))
	var f := "%s/wheelie_%s_%s_%s.png" % [o("out", "user://"), kind, was, o("sicht", "spiel")]
	sheet.save_png(f)
	print("Bild ", f)
	side.queue_free()
