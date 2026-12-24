extends SceneTree
## Zerlegt ein ruhiges Bild (Auftrag 67): schaltet der Reihe nach Teile ab und misst, was sie kosten. Nur zum Messen, das Spiel ist
## danach nicht mehr zu gebrauchen. Werte in ms Rechenzeit des Hauptfadens (`/proc/self/schedstat`), also ohne Grafikkarte.
##   godot --headless --path godot --fixed-fps 60 --script tools/bench_parts.gd -- [--frames=150] [--hour=18.7]

var main: Node
var frames := 150
var last := 0.0


func _initialize() -> void:
	var hour := "18.7"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frames="):
			frames = int(a.get_slice("=", 1))
		if a.begins_with("--hour="):
			hour = a.get_slice("=", 1)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://bench_parts_save.json"
	gs.autosave_enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": hour}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	for i in 200:
		await process_frame
	await _m("alles an")
	await _m("alles an (noch einmal)")
	_freeze_scripts(main, true)
	await _m("ohne eigene _process/_physics_process der Skripte")
	for t in _all("AnimationMixer"):
		(t as AnimationMixer).active = false
	await _m("ohne Animationen")
	for t in _all("Skeleton3D"):
		(t as Skeleton3D).modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	await _m("ohne Aufsätze der Skelette")
	for t in _all("GPUParticles3D") + _all("CPUParticles3D"):
		t.set("emitting", false)
		(t as Node).process_mode = Node.PROCESS_MODE_DISABLED
	await _m("ohne Teilchen")
	for m in NavigationServer3D.get_maps():
		NavigationServer3D.map_set_active(m, false)
	await _m("ohne Wegenetz")
	PhysicsServer3D.set_active(false)
	await _m("ohne Physik")
	for t in _all("AudioStreamPlayer3D") + _all("AudioStreamPlayer"):
		t.call("stop")
	await _m("ohne Ton")
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await _m("Rest: alles angehalten")
	quit(0)


func _freeze_scripts(n: Node, top := false) -> void:
	if n.get_script() != null and not top:
		n.set_process(false)
		n.set_physics_process(false)
	for c in n.get_children():
		_freeze_scripts(c)


func _all(kind: String) -> Array:
	return main.find_children("*", kind, true, false)


func _now() -> float:
	OS.delay_usec(1)
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return f.get_line().get_slice(" ", 0).to_int() / 1.0e6 if f != null else Time.get_ticks_usec() / 1000.0


func _m(what: String) -> void:
	for i in 10:
		await process_frame
	var t0 := _now()
	for i in frames:
		await process_frame
	var ms := (_now() - t0) / frames
	print("%-52s %6.2f ms   (%+.2f)" % [what, ms, ms - last])
	last = ms
