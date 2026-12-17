extends SceneTree
## Bilder der Ego-Arme in der Welt (Ruhe, Schläge an der weitesten Stelle, Block, Sprint) bei Blick geradeaus, 45° nach unten und 45° nach oben:
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_arms.gd -- --out=<Ordner> [--hour=19] [--hud]
## Schreibt arms_<haltung>_<blick>.png (blick = gerade, unten, oben). Für 21:9 mit --resolution 1680x720 starten.

var opts := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.day_night.running = false
	main.day_night.hour = float(opts.get("hour", "19"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	if not opts.has("hud"):
		main.hud.visible = false
	var out := String(opts.get("out", "/tmp"))
	var pl = main.player
	var h: Hands = pl.hands
	var states := String(opts.get("states", "rest,punchr,punchl,block,sprint")).split(",")
	var looks := {"gerade": 0.0, "unten": -45.0, "oben": 45.0}
	for st in states:
		for look_name in looks:
			h.mode = Hands.Mode.REST
			h.guard_time = 0.0
			h.blocking = false
			h.punch_t = -1.0
			h.punch_len = 0.3
			var moving := 0.0
			match st:
				"punchr":
					h.punch_len = 1e6
					h.punch_t = 0.45
					h.punch_side = 1
				"punchl":
					h.punch_len = 1e6
					h.punch_t = 0.45
					h.punch_side = 0
				"block":
					Input.action_press("block")
				"sprint":
					moving = 7.4
					Input.action_press("move_forward")
					Input.action_press("sprint")
			if st != "block":
				Input.action_release("block")
			if st != "sprint":
				Input.action_release("move_forward")
				Input.action_release("sprint")
			pl.pitch = deg_to_rad(float(looks[look_name]))
			pl.head.rotation.x = pl.pitch
			if st == "block" or st == "sprint":
				for i in 40:
					await physics_frame
			else:
				for i in 40:
					h.update_motion(0.016, moving, float(i) * 0.3, h.blocking)
			for i in 3:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/arms_%s_%s.png" % [out, st, look_name])
			print("Bild ", st, " ", look_name)
	quit()
