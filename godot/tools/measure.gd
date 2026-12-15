extends SceneTree
## Leistung an drei Standpunkten messen (Platz Richtung Tor, Straße mit Läden und parkenden Autos, Haltestelle):
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/measure.gd -- [--hour=18.7]
## Mit einem echten Renderer (auch Lavapipe) stehen Draw Calls und Dreiecke im Bild; headless (Dummy-Renderer) sind sie 0,
## dann zeigt das Skript nur Objekte und Knoten. Exit-Code 1, wenn das Budget (2000 Draw Calls, 3 Mio. Dreiecke) überschritten ist.

const POINTS := [
	["Platz zum Tor", Vector3(-4.0, 1.7, 31.5), -10.0, -3.0],
	["Strasse mit Laeden", Vector3(12.0, 1.7, 100.0), -5.0, -4.0],
	["Haltestelle", Vector3(52.0, 1.7, 56.0), -138.0, -4.0],
	["Kreisel", Vector3(-30.0, 1.7, 70.0), -20.0, -5.0],
]


func _initialize() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		guard += 1
	main.hud.visible = false
	main.day_night.running = false
	main.day_night.hour = float(opts.get("hour", "18.7"))
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	main.add_child(cam)
	cam.make_current()
	var worst_calls := 0
	var worst_tris := 0
	print("%-22s %8s %10s %9s %7s" % ["Standpunkt", "DrawCalls", "Dreiecke", "Objekte", "FPS"])
	for p in POINTS:
		cam.global_position = p[1]
		cam.rotation = Vector3(deg_to_rad(float(p[3])), deg_to_rad(float(p[2])), 0.0)
		for i in 20:
			await process_frame
		var m := PerfMonitor.snapshot()
		worst_calls = maxi(worst_calls, m["draw_calls"])
		worst_tris = maxi(worst_tris, m["triangles"])
		print("%-22s %8d %10d %9d %7d" % [p[0], m["draw_calls"], m["triangles"], m["objects"], m["fps"]])
	var ok: bool = worst_calls <= PerfMonitor.BUDGET_DRAW_CALLS and worst_tris <= PerfMonitor.BUDGET_TRIANGLES
	print("Budget: %d Draw Calls (max %d), %d Dreiecke (max %d): %s" % [worst_calls, PerfMonitor.BUDGET_DRAW_CALLS,
			worst_tris, PerfMonitor.BUDGET_TRIANGLES, "eingehalten" if ok else "UEBERSCHRITTEN"])
	quit(0 if ok else 1)
