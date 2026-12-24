extends SceneTree
## Kosten je Teil des Systems `loses` im vollen Spiel (µs im Mittel/höchstens), an mehreren Orten:
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_loses.gd
func _initialize() -> void:
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": "13"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var sys = main.systems["loses"]
	for i in 400: await process_frame
	var spots := [main.player.global_position]
	for s in sys.parts["lots"].spots.slice(0, 400, 130):
		spots.append(s["door"] + s["face"] * 3.0 + Vector3(0, 0.2, 0))
	for p in spots:
		main.player.global_position = p
		for i in 120: await process_frame
		for k in sys.peak: sys.peak[k] = 0.0
		var sum := {}
		for i in 240:
			await process_frame
			for k in sys.cost: sum[k] = float(sum.get(k, 0.0)) + float(sys.cost[k]) / 240.0
		var t := ""
		var all := 0.0
		for k in sum:
			all += sum[k]
			t += "%s %d/%d  " % [k, sum[k], sys.peak[k]]
		print("KOSTEN %d µs: %s | Papier %d, Koerper %d, phys %.1f" % [all, t, sys.parts["papers"].sheets.size(), sys.parts["lots"].live.size(), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	OS.kill(OS.get_process_id())
