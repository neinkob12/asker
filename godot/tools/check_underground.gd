extends SceneTree
## Prüft die U-Bahn-Station (Auftrag 62): Der Spieler läuft mit den echten Tasten jede Treppe hinunter und hinauf, fährt Rolltreppe und
## Aufzug, nirgends fällt jemand durch; dazu Fall-Netz, Ding und Figur auf dem Boden, Bild oben und unten, Leute, Fahndung, Speichern.
##   godot --headless --path godot --script tools/check_underground.gd [-- --nur=wege|rollen|aufzug|leute|polizei|rest]

var failures := 0
var checks := 0
var main: Node
var ug
var st
var player


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_underground.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,crime,impact,wanted,life,feel,underground", "nocustomers": "1", "hour": "13.0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	player = main.player
	ug = main.systems.get("underground")
	ok(main.game_ready and ug != null, "Spiel bereit, System `underground` geladen")
	if ug == null:
		quit(1)
		return
	st = ug.station
	main.day_night.running = false
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.substr(6)
	for part: String in ["wege", "rollen", "aufzug", "leute", "polizei", "rest"]:
		if only == "" or part in only.split(","):
			print("--- " + part)
			await call("_part_" + part)
	_keys_off()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func v(a: Array) -> Vector3:
	return UndergroundStation.vec(a)


func put(p: Vector3) -> void:
	player.global_position = p + Vector3(0, 0.15, 0)
	player.velocity = Vector3.ZERO


func wait(t: float) -> void:
	for i in int(t * Engine.physics_ticks_per_second):
		await physics_frame


func _keys_off() -> void:
	for a: String in ["move_forward", "sprint"]:
		if InputMap.has_action(a):
			Input.action_release(a)


## Läuft mit gedrückter Taste „vorwärts“ zum Ziel; gibt {ok, t, low} zurück. `low` ist die tiefste Höhe unterwegs.
func walk_to(goal: Vector3, limit := 20.0, sprint := false, radius := 0.7) -> Dictionary:
	var t := 0.0
	var low: float = player.global_position.y
	while t < limit:
		var d: Vector3 = goal - player.global_position
		if Vector2(d.x, d.z).length() < radius and absf(d.y) < 1.0:
			_keys_off()
			return {"ok": true, "t": t, "low": low}
		player.rotation.y = atan2(-d.x, -d.z)
		Input.action_press("move_forward")
		if sprint:
			Input.action_press("sprint")
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		low = minf(low, player.global_position.y)
	_keys_off()
	return {"ok": false, "t": t, "low": low}


func route(name: String, pts: Array, sprint := false) -> void:
	var low := INF
	var t := 0.0
	for i in pts.size():
		var r := await walk_to(pts[i], 20.0, sprint)
		low = minf(low, r["low"])
		t += float(r["t"])
		if not r["ok"]:
			ok(false, "%s: hängt vor Punkt %d %s bei %s (örtlich %s)" % [name, i, pts[i], player.global_position, st.local(player.global_position)])
			return
	var least := INF
	for p: Vector3 in pts:
		least = minf(least, p.y)
	ok(low > least - 0.4, "%s in %.1f s, tiefster Punkt %.2f" % [name, t, low])


func bank_route(b: Dictionary) -> Array:
	return [v(b["top"]), v(b["stair_top"]), v(b["stair_foot"]), v(b["foot"])]


func _part_wege() -> void:
	for i in 2:
		var s: Dictionary = st.data["stairs"][i]
		var inner := v(st.data["nodes"]["passA" if i == 0 else "passB"])
		for sprint: bool in [false, true]:
			var how := "rennt" if sprint else "geht"
			put(v(s["top"]) - v(s["dir"]) * 1.0)
			await wait(0.3)
			await route("Treppe %d hinunter (%s)" % [i, how], [v(s["mid"]), v(s["foot"]), inner], sprint)
			ok(WorldDepth.is_below(player.global_position), "gilt als unten")
			await route("Treppe %d hinauf (%s)" % [i, how], [v(s["foot"]), v(s["mid"]), v(s["top"]), v(s["top"]) - v(s["dir"]) * 1.0], sprint)
			ok(not WorldDepth.is_below(player.global_position), "gilt als oben")
	for i in 2:
		var pts := bank_route(st.data["banks"][i])
		for sprint: bool in [false, true]:
			put(pts[0])
			await wait(0.3)
			await route("Feste Treppe %d zum Bahnsteig (%s)" % [i, "rennt" if sprint else "geht"], pts, sprint)
			var back := pts.duplicate()
			back.reverse()
			await route("Feste Treppe %d zurück" % i, back, sprint)
	# rund um den Bahnsteig, beide Seiten
	var p := float(st.data["levels"]["platform"])
	put(st.at(-46.0, p, 4.3))
	await wait(0.3)
	await route("Bahnsteig einmal herum", [st.at(-20, p, 4.4), st.at(10, p, 4.4), st.at(34, p, 4.4), st.at(34, p, -4.4), st.at(0, p, -4.4), st.at(-46, p, -4.4)], true)
	# auf das Gleis und wieder hinauf
	put(st.at(8, p, 4.6))
	await wait(0.2)
	await walk_to(st.at(8, float(st.data["levels"]["pit"]), 7.4), 4.0)
	ok(player.global_position.y < p - 0.3, "ins Gleis gesprungen: %.2f" % player.global_position.y)
	Input.action_press("jump")
	var up := false
	for k in 5:
		Input.action_press("jump")
		var r := await walk_to(st.at(8, p, 4.6), 1.6)
		Input.action_release("jump")
		await wait(0.1)
		up = up or bool(r["ok"])
		if up:
			break
	ok(up, "kommt aus dem Gleis wieder auf den Bahnsteig (%.2f)" % player.global_position.y)


func _part_rollen() -> void:
	ug.people.enabled = false                        # niemand im Weg: hier geht es nur um die Treppen
	for r0: Dictionary in ug.people.recs:
		if is_instance_valid(r0["ped"]):
			r0["ped"].queue_free()
	ug.people.recs.clear()
	for i in 4:
		var e: Dictionary = st.data["escalators"][i]
		var a := v(e["top"] if e["down"] else e["bottom"])
		var b := v(e["bottom"] if e["down"] else e["top"])
		var d := v(e["dir"]) * (1.0 if e["down"] else -1.0)
		put(a - d * 1.6)
		await wait(0.3)
		var r := await walk_to(a + d * 0.5 + Vector3(0, -0.3 if e["down"] else 0.3, 0), 5.0, false, 0.35)
		var t := 0.0
		var goal := 60.0
		var low := INF
		while t < goal and (player.global_position - b).dot(d) < 0.1:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			low = minf(low, player.global_position.y)
		var floor_y := minf(a.y, b.y)
		ok(r["ok"] and t < goal and absf(player.global_position.y - b.y) < 0.4 and low > floor_y - 0.3, "Rolltreppe %d trägt %s in %.1f s ohne Taste (Ende %.2f)" % [i, "hinunter" if e["down"] else "hinauf", t, player.global_position.y])
		var w := await walk_to(b + d * 2.0, 6.0)
		ok(w["ok"], "und herunter von der Rolltreppe")
	ug.people.enabled = true


func _part_aufzug() -> void:
	var m = ug.moves
	var c := v(st.data["lift"]["center"])
	put(m.stop_pos(0))
	var t := 0.0
	while t < 25.0 and (m.lift_at != 0 or m.door < 0.95):
		await physics_frame
		t += 1.0 / 60.0
	ok(m.door >= 0.95 and m.lift_at == 0, "Aufzug kommt zur Straße und öffnet (%.1f s)" % t)
	var r := await walk_to(Vector3(c.x, 0.17, c.z), 5.0, false, 0.3)
	ok(r["ok"], "eingestiegen: %s" % player.global_position)
	for stop: int in [1, 2]:
		t = 0.0
		var gap := 0.0
		while t < 25.0 and (m.lift_at != stop or m.door < 0.95):
			await physics_frame
			t += 1.0 / 60.0
			gap = maxf(gap, absf(player.global_position.y - m.lift_y))
		ok(m.lift_at == stop and gap < 0.35, "fährt zu Halt %d in %.1f s, Spieler steht auf dem Boden (Abstand höchstens %.2f)" % [stop, t, gap])
	r = await walk_to(m.stop_pos(2), 6.0, false, 0.5)
	ok(r["ok"], "auf dem Bahnsteig ausgestiegen: %s" % player.global_position)
	put(m.stop_pos(0))
	t = 0.0
	while t < 40.0 and (m.lift_at != 0 or m.door < 0.95):
		await physics_frame
		t += 1.0 / 60.0
	ok(m.lift_at == 0 and m.door > 0.9, "kommt wieder herauf, wenn oben jemand wartet (%.1f s)" % t)


func _part_leute() -> void:
	put(v(st.data["nodes"]["mid"]))
	GameStateHour(17.0)
	await wait(3.0)
	var p = ug.people
	# zwei gezielt losschicken: hinunter und hinauf
	var down: Dictionary = p.add("down", true)
	var up: Dictionary = p.add("up", true)
	ok(not down.is_empty() and not up.is_empty(), "jemand kommt herunter, jemand geht hinauf")
	var low := INF
	var done := [false, false]
	var t := 0.0
	while t < 150.0 and not (done[0] and done[1]):
		await physics_frame
		t += 1.0 / 60.0
		for i in 2:
			var r: Dictionary = [down, up][i]
			if done[i] or not is_instance_valid(r["ped"]):
				done[i] = true
				continue
			low = minf(low, r["ped"].global_position.y)
			if i == 0 and r["mode"] == "wait":
				done[0] = true
			if i == 1 and r["mode"] == "gone":
				done[1] = true
	ok(done[0] and done[1] and p.stats["down"] > 0 and p.stats["up"] > 0, "beide kommen an (%.0f s; %s)" % [t, p.stats])
	ok(low > float(st.data["levels"]["platform"]) - 0.3, "niemand sinkt ein (%.2f)" % low)
	ok(p.stats["freed"] <= 1, "niemand kommt vom Weg ab (%d)" % p.stats["freed"])
	ok(p.recs.size() >= 4, "%d Leute in der Station" % p.recs.size())


func GameStateHour(h: float) -> void:
	root.get_node("GameState").hour = h


func _part_polizei() -> void:
	# Weg von der Straße zum Bahnsteig auf dem Wegenetz
	put(v(st.data["nodes"]["mid"]))                 # das Netz der Station hängt nur ein, wenn sie nah ist
	await wait(4.0)                                  # so lange braucht das große Netz nach dem Start, bis es eingebunden ist
	var map: RID = main.get_world_3d().navigation_map
	var from: Vector3 = v(st.data["stairs"][0]["top"]) - v(st.data["stairs"][0]["dir"]) * 8.0
	var goal := v(st.data["wait_spots"][14])
	var path := NavigationServer3D.map_get_path(map, NavPoints.closest_any(map, from), NavPoints.closest_any(map, goal), true, 3)
	ok(path.size() > 2 and path[path.size() - 1].distance_to(goal) < 1.0, "Wegenetz verbindet Straße und Bahnsteig (%d Punkte, Ende %s)" % [path.size(), path[path.size() - 1] if path.size() > 0 else Vector3.ZERO])
	var stroll := NavigationServer3D.map_get_path(map, NavPoints.closest(map, from), NavPoints.closest(map, goal), true, 1)
	ok(stroll.is_empty() or stroll[stroll.size() - 1].distance_to(goal) > 3.0, "Spaziergänger kommen nicht von selbst herunter")
	# ein Beamter verfolgt den Spieler hinunter
	put(goal)
	var cop = main.patrol.add_officer_at(from) if main.patrol.has_method("add_officer_at") else null
	ok(cop != null and cop.global_position.y > -0.5, "Beamter steht oben auf der Straße")
	if cop == null:
		return
	cop.go_to(goal, 4.5)
	var t := 0.0
	var low := INF
	while t < 75.0 and cop.global_position.distance_to(goal) > 3.0:
		await physics_frame
		t += 1.0 / 60.0
		low = minf(low, cop.global_position.y)
		if int(t * 60.0) % 240 == 0 and cop.global_position.distance_to(goal) > 3.0:
			cop.go_to(goal, 4.5)
	ok(cop.global_position.distance_to(goal) <= 3.0, "Beamter kommt über die Treppen bis zum Bahnsteig (%.0f s, steht %s)" % [t, st.local(cop.global_position)])
	ok(low > goal.y - 0.5, "ohne durch den Boden zu fallen (%.2f)" % low)
	var alone: Vector3 = goal
	ok(WorldDepth.apart(alone, from), "oben und unten sind getrennt")


func _part_rest() -> void:
	# Fallnetz: auf dem Bahnsteig bleibt man, außerhalb wird man geholt
	var p := v(st.data["wait_spots"][10])
	put(p)
	await wait(1.5)
	ok(player.global_position.distance_to(p) < 0.6, "steht nach 1,5 s noch auf dem Bahnsteig (%s)" % player.global_position)
	ok(ug.below and absf(main.day_night.under - 1.0) < 0.01, "Bild und Licht unten (under %.2f)" % main.day_night.under)
	ok(not ug.city_on and not main.world.visible, "Stadt unten nicht gezeichnet")
	ok(main.day_night.sun.light_energy < 0.06, "keine Sonne unten (%.2f)" % main.day_night.sun.light_energy)
	# etwas fallen lassen
	var body := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(0.3, 0.3, 0.3)
	body.add_child(cs)
	main.add_child(body)
	body.global_position = p + Vector3(0.8, 2.0, 0.4)
	await wait(2.0)
	ok(absf(body.global_position.y - p.y - 0.15) < 0.1, "Kiste liegt auf dem Bahnsteig (%.2f)" % body.global_position.y)
	body.queue_free()
	# Speichern unten, laden
	var gs := root.get_node("GameState")
	var pos: Vector3 = main._save_pos()
	ok(pos.distance_to(p) < 0.7, "Spielstand merkt sich den Platz unten (%s)" % pos)
	put(v(st.data["stairs"][0]["top"]) - v(st.data["stairs"][0]["dir"]) * 3.0)
	await wait(0.6)
	ok(not ug.below and ug.city_on and main.world.visible and main.day_night.under == 0.0, "oben: Stadt da, Licht normal")
	put(st.at(60, 0.0, 60))
	player.global_position = Vector3(90, 1.5, 60)
	await wait(0.4)
	ok(not ug.station_on or ug.near_station(main.get_viewport().get_camera_3d().global_position, 46.0), "weit weg: Station aus")
	# jeder Punkt der Station hat Boden unter sich
	var space := main.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var holes := 0
	for y: Array in [[float(st.data["levels"]["hall"]), -48, 2, 9], [float(st.data["levels"]["platform"]), -52, 36, 5]]:
		for u in range(int(y[1]), int(y[2])):
			for w in range(-int(y[3]), int(y[3]) + 1):
				var from: Vector3 = st.at(u, float(y[0]) + 1.0, w)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -30, 0), 1))
				if hit.is_empty():
					holes += 1
	ok(holes == 0, "Boden überall geschlossen (%d Löcher)" % holes)
