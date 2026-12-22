extends SceneTree
## Prüfskript Passanten: godot --headless --path godot --script tools/check_peds.gd

func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}          # ruhige Welt ohne Verkehr, Bahn und die übrigen Systeme
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 600:
		await physics_frame
		guard += 1
	var peds: Array = main.peds.peds
	if peds.is_empty():
		print("FEHLER keine Passanten")
		quit(1)
		return
	print("Passanten: ", peds.size())
	var start := []
	for p in peds:
		start.append(p.global_position)
	for i in 60 * 12:
		await physics_frame
	var moved := 0
	var states := {}
	for i in peds.size():
		var d: float = peds[i].global_position.distance_to(start[i])
		if d > 3.0:
			moved += 1
		states[peds[i].state] = states.get(peds[i].state, 0) + 1
	print("Nach 12 s: %d von %d haben sich mehr als 3 m bewegt; Zustaende: %s" % [moved, peds.size(), states])
	var minmax := [1e9, -1e9]
	for p in peds:
		minmax[0] = minf(minmax[0], p.global_position.y)
		minmax[1] = maxf(minmax[1], p.global_position.y)
	print("Hoehen der Passanten y von %.2f bis %.2f" % [minmax[0], minmax[1]])
	# Schlag
	# Die Prüfung hält diese Figur 13 Sekunden lang fest. Ohne die Marke `keep_live` räumt das Spiel sie ab: Wer weit weg K. o. liegt, kommt
	# woanders neu, ist dort zu weit weg und wird als Datensatz in den Pool gelegt und freigegeben. Der nächste Methodenaufruf auf die
	# freigegebene Figur beendete Godot dann mit Signal 11 (ohne Debugger prüft die Engine das nicht).
	var victim = peds[0]
	victim.set_meta("keep_live", true)
	var before: Vector3 = victim.global_position
	victim.hit(Vector3(1, 0.2, 0).normalized())
	await physics_frame
	print("nach Schlag: Zustand RAGDOLL=%s" % (victim.state == victim.State.RAGDOLL))
	var track := []
	for i in 60 * 7:
		await physics_frame
		if i % 60 == 59:
			track.append("%.2f" % victim._hips_world().y)
	print("Hueftenhoehe je Sekunde: ", track, " Zustand jetzt ", victim.state, " Abstand zum Start %.2f m" % victim._hips_world().distance_to(before))
	for i in 60 * 6:
		await physics_frame
	print("nach weiteren 6 s: Zustand ", victim.state, " (0 WANDER, 1 PAUSE, 2 RAGDOLL, 3 GETUP, 4 KO, 5 FLEE), y=%.2f" % victim.global_position.y)
	quit()
