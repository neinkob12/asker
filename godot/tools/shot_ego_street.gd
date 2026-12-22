extends SceneTree
## Die Ego-Hände in der echten Straße statt im Testraum (Auftrag 59): Licht, Farbstimmung und Nässe des Spiels, feste Augenblicke der Bewegung.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/shot_ego_street.gd -- --anim=neu --ordner=/abs/ordner [--stunde=13] [--wetter=rain] [--fov=78]

const FROM := Vector3(-25.0, 1.6, -42.0)
const TO := Vector3(-34.5, 1.5, -104.0)
const DT := 1.0 / 60.0
## Name -> [Waffe, Handlung, Sekunden danach]
const SHOTS := {
	"revolver": ["revolver", "", 0.0], "revolver_ziel": ["revolver", "ziel", 1.0], "revolver_schuss": ["revolver", "schuss", 0.1],
	"pistole": ["pistol", "", 0.0], "pistole_laden": ["pistol", "laden:1.6", 0.72], "revolver_laden": ["revolver", "laden:3.1", 1.2], "mp_laden": ["smg", "laden:2.1", 0.8],
	"schrot": ["shotgun", "", 0.0], "schrot_laden": ["shotgun", "laden:0.55", 0.3], "schlaeger": ["bat", "", 0.0], "schlaeger_hieb": ["bat", "hieb", 0.24],
	"messer_hieb": ["knife", "hieb", 0.14], "faust": ["", "schlag", 0.12], "handy": ["", "handy", 0.8], "joint": ["", "joint", 1.5], "handel": ["", "geben", 0.55], "greifen": ["", "greifen", 0.2],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var dir := String(opts.get("ordner", "/tmp"))
	DirAccess.make_dir_recursive_absolute(dir)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_ego_street.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "life,shops", "grafik": "hoch"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	gs.tips_enabled = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var pl: Node3D = main.player
	pl.process_mode = Node.PROCESS_MODE_DISABLED            # steht still, die Hände rechnet dieses Skript
	pl.global_position = FROM - Vector3(0, 1.6, 0)
	pl.rotation = Vector3(0, atan2(FROM.x - TO.x, FROM.z - TO.z), 0)
	pl.camera.fov = float(opts.get("fov", "78"))
	pl.camera.make_current()
	var fronts := get_first_node_in_group("shop_fronts")
	if fronts != null:
		fronts.call("load_near", FROM)
	var life: Node = main.systems.get("life")
	if life != null:
		life.set_weather("shower" if opts.has("wetter") else "clear", true)
	main.day_night.hour = float(opts.get("stunde", "13"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	for i in 240:
		await process_frame
	var h: Node3D = pl.hands
	h.variation = false
	var fov: float = pl.camera.fov
	for id: String in SHOTS:
		if opts.has("nur") and not id.begins_with(String(opts["nur"])):
			continue
		var s: Array = SHOTS[id]
		h.set_weapon(s[0])
		for i in 420 if s[0] == "" else 90:
			h.update_motion(DT, 0.0, 0.0, false)
		var act := String(s[1])
		match act.get_slice(":", 0):
			"hieb": h.swing("")
			"schuss": h.fire_kick(0.055)
			"ziel":
				h.aim_amount = 1.0
				pl.camera.fov = 56.0
			"schlag": h.punch(1)
			"handy": h.start_phone()
			"joint": h.start_joint(3.2)
			"geben": h.start_handover(1.5, true)
			"greifen": h.motion.daily.reach() if h.motion != null else null
		var n := int(float(s[2]) / DT)
		for i in n:
			if act.begins_with("laden"):
				h.reload_progress = i * DT / float(act.get_slice(":", 1))
			h.update_motion(DT, 0.0, 0.0, false)
		root.get_viewport().disable_3d = false
		for i in 4:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, id])
		root.get_viewport().disable_3d = true
		h.reload_progress = -1.0
		h.aim_amount = 0.0
		pl.camera.fov = fov
		if act == "handy":
			h.stop_phone()
		print("Bild ", id)
	print("fertig")
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen
