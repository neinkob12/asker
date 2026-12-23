extends SceneTree
## Misst die Linie des Einsatzzugs an vielen Stellen der Karte: wie viele der Plätze frei und erreichbar sind, früher und jetzt (Auftrag 63).
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_line.gd [-- --n=200]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://measure_line.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted", "nocustomers": "1", "hour": "13", "new": "1"}
	root.add_child(main)
	while not main.game_ready:
		await physics_frame
	var w = main.systems.get("wanted")
	var sim = main.systems.get("traffic").sim
	var WB = load("res://scripts/wanted/wanted_balance.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 63
	for i in 60:
		await physics_frame
	var v = null
	for c in sim.vehicles:
		if c.kind != "bus":
			v = c
			break
	var old := [0, 0]
	var new := [0, 0]
	var n := 0
	var us := 0
	var worst := 0
	while n < 200:
		var lane: int = rng.randi() % sim.net.length.size()
		if sim.net.is_arc[lane] or sim.net.length[lane] < 20.0:
			continue
		n += 1
		var s: float = rng.randf_range(6.0, sim.net.length[lane] - 6.0)
		v.pos = sim.net.pos_at(lane, s)
		v.dir = (sim.net.pos_at(lane, s + 1.0) - v.pos).normalized()
		var a := rng.randf() * TAU
		var u := {"line_to": Vector3(v.pos.x + cos(a) * 20.0, 0.0, v.pos.y + sin(a) * 20.0)}
		var bad := 0
		for k in WB.TEAM_SIZE:
			var at: Vector3 = w._line_raw(u, v, k, 0.0, 0.0)
			var ok: bool = w._stand_free(at) and (k == 0 or w._stand_free(w._line_raw(u, v, k - 1, 0.0, 0.0), at))
			bad += 0 if ok else 1
		var t := Time.get_ticks_usec()
		var pts: Array = w._free_line(u, v)
		t = Time.get_ticks_usec() - t
		us += t
		if t > 8000:
			print("  langsam: Ort %d, %.1f ms" % [n, t / 1000.0])
		worst = maxi(worst, t)
		var bad2 := 0
		var side := Vector3(-sin(a), 0.0, cos(a))
		pts.sort_custom(func(p, q) -> bool: return p.dot(side) < q.dot(side))
		for k in pts.size():
			bad2 += 0 if w._stand_free(pts[k]) and (k == 0 or w._stand_free(pts[k - 1], pts[k])) else 1
		old[0] += bad
		old[1] += 1 if bad >= 2 else 0
		new[0] += bad2
		new[1] += 1 if bad2 >= 2 else 0
	print("%d Orte, %d Leute je Linie. Früher: %d Plätze versperrt, an %d Orten zwei oder mehr. Jetzt: %d Plätze, %d Orte. Rechnen im Mittel %.1f ms, höchstens %.1f ms, einmal je Einsatz" % [n, WB.TEAM_SIZE, old[0], old[1], new[0], new[1], us / 1000.0 / n, worst / 1000.0])
	gs.delete_save()
	quit()
