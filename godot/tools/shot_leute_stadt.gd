extends SceneTree
## Die realistischen Leute im Spiel (Auftrag 68): neun Leute nah vor der Kamera am Chlodwigplatz, im selben Lauf mit neuem und altem
## Aussehen (nur dieser Teil schaltet um), dazu Dreiecke, Zeichenaufrufe und Texturspeicher beider Stände.
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan --resolution 960x540 \
##     --script res://tools/shot_leute_stadt.gd -- --ordner=/abs [--zeit=13] [--regen=1] [--ab=300] [--roh=1] [--platz=figuren]

## Kamera, Blickpunkt; die Leute stehen in Kamerarichtung verteilt: [seitlich, vor der Kamera, Drehung, geht?]
const CAM := [Vector3(-3.0, 1.62, 40.0), Vector3(-9.0, 1.75, 14.0)]
const SPOTS := [[-0.75, 1.9, 2.8, false], [0.85, 2.6, 3.6, false], [-2.3, 4.2, 0.2, true], [0.1, 4.8, 3.2, true], [2.4, 4.4, 2.7, true],
		[-1.1, 7.5, 3.0, true], [1.5, 8.5, 0.2, true], [-4.0, 8.0, 2.4, true], [4.0, 9.5, 3.7, true]]


const MORE := [[-1.5, 3.1, 3.3, false], [0.55, 6.0, 0.3, true], [2.9, 6.6, 3.0, true]]          # `--zwoelf=1`: eine dichte Gruppe, keine Zwillinge
const ROLES := ["officer", "crew_ems", "crew_fire", "officer_team", "worker", "driver", "officer", "crew_ems", "civil"]          # `--rollen=1`


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var o := {"ordner": "/tmp", "zeit": "13", "regen": "0", "ab": "300", "roh": "0", "platz": "figuren", "rollen": "0", "zwoelf": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		o[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if o["roh"] != "0":
		LeuteModell.raw(int(o["roh"]))
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_leute_stadt.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "life,figures,platz", "platz": o["platz"], "grafik": "hoch"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	print("bereit nach %.1f s" % (Time.get_ticks_msec() / 1000.0))
	main.day_night.running = false
	gs.tips_enabled = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	cam.fov = 55.0
	main.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(CAM[0], CAM[1])
	main.player.global_position = CAM[0] + Vector3(0, -1.6, 3.0)
	main.systems["life"].set_weather("shower" if o["regen"] == "1" else "clear", true)
	main.day_night.hour = float(o["zeit"])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	gs.hour = main.day_night.hour
	var fw := (CAM[1] - CAM[0]) * Vector3(1, 0, 1)
	fw = fw.normalized()
	var side := fw.cross(Vector3.UP)
	var back := atan2(-fw.x, -fw.z)
	var peds := []
	var spots: Array = SPOTS + (MORE if o["zwoelf"] != "0" else [])
	for i in spots.size():
		var p: Node3D = (load("res://scripts/pedestrian.gd") as GDScript).new()
		p.setup(int(o["ab"]) + i, {}, ROLES[i % ROLES.size()] if o["rollen"] != "0" else "civil")
		main.add_child(p)
		p.set_meta("keep_live", true)
		p.global_position = CAM[0] * Vector3(1, 0, 1) + side * spots[i][0] + fw * spots[i][1] + Vector3.UP * 0.3
		p.call("face", back + spots[i][2])
		p.call("stand_still", not spots[i][3])
		peds.append(p)
	for i in 60:
		await process_frame
	for i in spots.size():
		if spots[i][3]:
			var d := Vector3(sin(back + spots[i][2]), 0, cos(back + spots[i][2]))
			peds[i].call("go_to", peds[i].global_position + d * 12.0, 1.2)
	for i in 45:
		await process_frame
	for i in spots.size():
		if not spots[i][3]:
			peds[i].call("face", back + spots[i][2])
	for i in 3:
		await process_frame
	paused = true
	PoolWait.quiet()                         # sonst warten der Raumbau im Hintergrund und das erste 3D-Bild aufeinander
	print("aufgestellt nach %.1f s" % (Time.get_ticks_msec() / 1000.0))
	root.get_viewport().disable_3d = false
	var part: Node = main.systems["platz"].parts["figuren"]
	if o["platz"] == "0":                    # Speicher ohne die neuen Leute, danach geladen
		for i in 5:
			await process_frame
		print("ohne: Texturspeicher %.0f MB, Puffer %.0f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0])
		var t0 := Time.get_ticks_msec()
		part._load_all()
		print("ohne: Laden der Leute %d ms" % (Time.get_ticks_msec() - t0))
	for on in [true, false]:
		part.apply(on)
		for i in 5:
			await process_frame
		var ids := peds.map(func(p: Node) -> String: return String(p.model.get_meta("leute", "alt")))
		print("Wer: %s" % [ids])
		root.get_viewport().get_texture().get_image().save_png("%s/leute_%s.png" % [o["ordner"], "neu" if on else "alt"])
		print("%s: %.2f Mio. Dreiecke, %d Zeichenaufrufe, Texturspeicher %.0f MB, Puffer %.0f MB" % ["neu" if on else "alt",
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0])
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen
