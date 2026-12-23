extends SceneTree
## Prüft Bahnsteige und Abfahrtstafeln (Auftrag 63):
##   godot --headless --path godot --script tools/check_stops.gd [-- --nur=masse,wege,leute,tafeln,schilder]
## masse: Kante 0,5 bis 0,75 m über dem Gleisbett, Wagenboden auf gleicher Höhe, Übergänge ebenerdig.  wege: Der Spieler kommt mit den
## echten Tasten über Stufen und Rampen hinauf und aus dem Gleisbett wieder heraus.  leute: Wer ein Ziel hat, findet auf den Bahnsteig.
## tafeln: je Bahnsteig eine, zwei Seiten, echte Zeiten, „Sofort“, ferne Tafeln rechnen nicht.

const B := preload("res://scripts/life/tram/tram_balance.gd")
const Boards := preload("res://scripts/life/tram/tram_boards.gd")

var failures := 0
var checks := 0
var main: Node
var tram
var player
var st: Dictionary
var _high := 0.0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_stops_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "tram", "nocustomers": "1", "hour": "13.0", "passengers": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	player = main.player
	tram = main.systems.get("tram")
	st = main.world.placement["stops"]
	ok(main.game_ready and tram != null and tram.enabled, "Spiel bereit, Bahn läuft")
	main.day_night.running = false
	for i in 30:
		await physics_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.substr(6)
	for part: String in ["masse", "wege", "leute", "tafeln", "schilder"]:
		if only == "" or part in only.split(","):
			print("--- " + part)
			await call("_part_" + part)
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func _y(p: Vector3, from := 1.6) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, from, p.z), Vector3(p.x, -1.0, p.z), 1)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else NAN


## Punkt an Halt `h` von Gleis `t`: `s` Meter von der Mitte des Bahnsteigs, `lat` Meter neben der Gleisachse (zum Bahnsteig hin).
func _at(t: int, h: int, s: float, lat: float) -> Vector3:
	var rail = tram.rails[t]
	var halt: Dictionary = rail.stops[h]
	var m: float = (float(halt["a"]) + float(halt["b"])) * 0.5 + s
	var d: Vector3 = rail.dir_at(m)
	return rail.pos_at(m) + Vector3(-d.z, 0, d.x) * float(halt["side"]) * lat


func _part_masse() -> void:
	tram.clear_trains()
	await physics_frame
	await physics_frame
	var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/transit_layout.json"))["tram"]
	var floor_y: float = tram._rail_y - B.RIDE_DROP + float(lay["floor"])
	for t in tram.rails.size():
		for h in tram.rails[t].stops.size():
			var lo := INF
			var hi := -INF
			var top := 0.0
			for k in range(-26, 27, 4):
				var edge := _y(_at(t, h, k, 1.75))
				var bed := _y(_at(t, h, k, 1.2))
				lo = minf(lo, edge - bed)
				hi = maxf(hi, edge - bed)
				top = edge
			ok(lo >= 0.5 and hi <= 0.75, "Gleis %d, %s: Kante %.2f bis %.2f m über dem Gleisbett" % [t, tram.rails[t].stops[h]["name"], lo, hi])
			ok(floor_y - top >= 0.0 and floor_y - top < 0.05, "  Wagenboden %.0f mm über dem Bahnsteig" % ((floor_y - top) * 1000.0))
	var cr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crossings.json"))
	var worst := 0.0
	var seen := 0
	for r: Array in cr["crossings"]:
		if int(r[5]) == 1:
			seen += 1
			for f in [0.3, 0.5, 0.7]:
				var y := _y(Vector3(lerpf(r[0], r[2], f), 0, lerpf(r[1], r[3], f)))
				if not is_nan(y):
					worst = maxf(worst, y)
	ok(seen > 5 and worst < 0.16, "Übergänge über die Gleise sind ebenerdig (%d, höchster Punkt %.2f m)" % [seen, worst])


func _keys(on: bool, jump := false) -> void:
	if on:
		Input.action_press("move_forward")
	else:
		Input.action_release("move_forward")
	if jump:
		Input.action_press("jump")
	else:
		Input.action_release("jump")


## Der Spieler läuft mit der Taste „vorwärts“ zum Ziel.
func _walk(from: Vector3, to: Vector3, jump := false) -> bool:
	player.global_position = Vector3(from.x, _y(from) + 0.05, from.z)
	player.velocity = Vector3.ZERO
	for i in 12:
		await physics_frame
	var good := false
	_high = -INF
	for i in 60 * 12:
		_high = maxf(_high, player.global_position.y)
		var d: Vector3 = to - player.global_position
		if Vector2(d.x, d.z).length() < 0.35:
			good = true
			break
		player.rotation.y = atan2(-d.x, -d.z)
		_keys(true, jump and i % 40 > 20)
		await physics_frame
	_keys(false)
	for i in 25:
		await physics_frame
	if jump and not good:
		print("    höchster Punkt %.2f" % _high)
	return good and absf(player.global_position.y - _y(player.global_position, player.global_position.y + 0.5)) < 0.16 and (player.global_position.y > 0.5) == (_y(to) > 0.5)


func _touching() -> Array:
	var out := []
	for i in player.get_slide_collision_count():
		var c: KinematicCollision3D = player.get_slide_collision(i)
		out.append([str(c.get_collider().get_path()).get_slice("/root/Main/", 1), c.get_normal().snapped(Vector3.ONE * 0.1), c.get_position().snapped(Vector3.ONE * 0.1)])
	return out


func _part_wege() -> void:
	tram.clear_trains()
	tram.sim.spawn_enabled = false
	var up := 0
	var down := 0
	for a: Array in st["stairs"]:
		var top := Vector3(a[0], 0, -float(a[1]))
		var foot := Vector3(a[2], 0, -float(a[3]))
		var d := (top - foot).normalized()
		if await _walk(foot - d * 0.7, top + d * 0.45):
			up += 1
		else:
			print("    Stufen bei %s: hinauf nur bis %s" % [foot, player.global_position])
		if await _walk(top + d * 0.45, foot - d * 0.7):
			down += 1
		else:
			print("    Stufen %s -> %s: hinunter nur bis %s, stößt an %s" % [top, foot, player.global_position, _touching()])
	ok(up == st["stairs"].size() and down == up, "Stufen: hinauf %d, hinunter %d von %d" % [up, down, st["stairs"].size()])
	var ramps := 0
	var back := 0
	for t in 2:
		for h in tram.rails[t].stops.size():
			var half: float = (float(tram.rails[t].stops[h]["b"]) - float(tram.rails[t].stops[h]["a"])) * 0.5
			for sg in [-1.0, 1.0]:
				if await _walk(_at(t, h, sg * (half + 5.1), 2.8), _at(t, h, sg * (half - 1.0), 2.8)):
					ramps += 1
				else:
					print("    Rampe Gleis %d Halt %d Ende %d: %s" % [t, h, int(sg), player.global_position])
			if await _walk(_at(t, h, 14.0, 0.0), _at(t, h, 14.0, 2.5), true):      # aus dem Gleisbett zurück: springen
				back += 1
			else:
				print("    Gleisbett Gleis %d Halt %d: %s statt %s, stößt an %s" % [t, h, player.global_position, _at(t, h, 14.0, 2.5), _touching()])
	ok(ramps == 16, "Rampen: %d von 16 begehbar" % ramps)
	ok(back == 8, "aus dem Gleisbett mit einem Sprung zurück auf den Bahnsteig: %d von 8" % back)
	ok(not await _walk(_at(0, 0, 14.0, 0.6), _at(0, 0, 14.0, 2.5)) and _high < 0.2, "ohne Sprung hält die Kante auf, und man wippt nicht davor (höchstens %.2f m)" % _high)


func _part_leute() -> void:
	tram.clear_trains()
	tram.sim.spawn_enabled = false
	var map: RID = main.get_world_3d().navigation_map
	for i in 200:
		await physics_frame
	var routes := 0
	for t in 2:
		for h in tram.rails[t].stops.size():
			var goal := _at(t, h, 14.0, 2.6)
			var from := NavPoints.closest(map, _at(t, h, 0.0, 7.0))
			var path := NavigationServer3D.map_get_path(map, from, NavPoints.closest_any(map, goal), true, 3)
			var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
			if Vector2(end.x - goal.x, end.z - goal.z).length() < 1.0:
				routes += 1
			else:
				print("    kein Weg: Gleis %d Halt %d, Ende %s statt %s" % [t, h, end, goal])
	ok(routes == 8, "Wegenetz führt auf %d von 8 Bahnsteigen" % routes)
	# einer läuft wirklich hinauf: über Stufen (Gleis 1) und über die Rampe (Gleis 0)
	for t in 2:
		player.global_position = _at(t, tram.rails[t].main_stop, 0.0, 12.0) + Vector3(0, 0.6, 0)
		var goal := _at(t, tram.rails[t].main_stop, 14.0, 2.3)
		var ped = get_nodes_in_group("pedestrians")[t]
		ped.global_position = NavPoints.closest(map, _at(t, tram.rails[t].main_stop, 24.0, 7.0))
		ped.set_meta("keep_live", true)
		ped.go_to(goal, 3.0)
		var f := 0
		while f < 60 * 28 and Vector2(ped.global_position.x - goal.x, ped.global_position.z - goal.z).length() > 0.9:
			await physics_frame
			f += 1
			if f % 240 == 0 and OS.get_cmdline_user_args().has("--spur"):
				print("    %.0f s: %s Zustand %d Tempo %.1f nächster %s Ziel %s" % [f / 60.0, ped.global_position, ped.state, ped.speed_now, ped.agent.get_next_path_position(), goal])
		ok(ped.global_position.y > 0.5 and f < 60 * 28, "Gleis %d: Person kommt auf den Bahnsteig (%.0f s, Höhe %.2f m)" % [t, f / 60.0, ped.global_position.y])


func _text(b: Dictionary, side: int, col: String) -> PackedStringArray:
	return ((b["faces"][side] as Node3D).get_meta(col) as Label3D).text.split("\n")


## Stationsschilder: je Bahnsteig eines, mit dem echten Namen, abseits von Gleis und allem, was dort steht.
func _part_schilder() -> void:
	var list: Array = tram.sign_view.signs
	ok(list.size() == tram.boards.size(), "je Bahnsteig ein Stationsschild (%d)" % list.size())
	var solids: Array = main.world.placement["stops"]["masts"]
	for e in list:
		var node: Node3D = e["node"]
		var off := absf((tram.rails[int(e["track"])].project(node.global_position, 40.0) as Vector3).y)
		var room := off - 0.04 - 1.62
		var mast := INF
		for m in solids:
			mast = minf(mast, Vector2(float(m[0]) - node.global_position.x, -float(m[1]) - node.global_position.z).length())
		ok(room > 1.4 and mast > 0.9 and String(e["name"]) != "", "Schild %s: %.2f m Platz davor, nächster Mast %.1f m" % [e["name"], room, mast])


func _part_tafeln() -> void:
	tram.sim.spawn_enabled = true
	ok(tram.boards.size() == 8, "acht Tafeln (%d)" % tram.boards.size())
	player.global_position = _at(1, tram.rails[1].main_stop, 10.0, 2.6) + Vector3(0, 0.7, 0)
	for i in 150:
		await physics_frame
	var near := 0
	var far := 0
	for b in tram.boards:
		var node: Node3D = b["node"]
		var i: int = b["track"]
		var top := _y(node.global_position + node.global_basis.x * 0.5)
		var low: float = node.global_position.y + B.BOARD_HEIGHT - B.BOARD_SIZE.y * 0.5 - top
		var rel: Vector3 = tram.rails[i].project(node.global_position, 40.0)
		var inner := absf(rel.y) - B.BOARD_SHIFT - B.BOARD_SIZE.x * 0.5
		ok(low > 2.4 and inner > B.PAX_AXIS_MIN, "Tafel %s: %.2f m frei darunter, %.2f m von der Gleisachse" % [node.name, low, inner])
		if (b["pos"] as Vector3).distance_to(player.global_position) < B.BOARD_RANGE:
			near += 1
			ok(b["level"] and absf(node.global_position.y - top) < 0.02, "  steht auf dem Bahnsteig (gemessen)")
			var rows: Array = tram._board_rows(i, int(b["stop"]))
			var bad := 0
			for side in 2:
				for k in rows.size():
					var secs := float(rows[k][2])
					var shown := _text(b, side, "time")[k]
					if _text(b, side, "line")[k] != rows[k][0] or _text(b, side, "dest")[k] != rows[k][1] \
							or not (shown in [Boards.minutes_label(secs), Boards.minutes_label(secs + 1.2)]):
						bad += 1
			ok(rows.size() == B.BOARD_ROWS and bad == 0, "  zeigt auf beiden Seiten die Zeiten der Simulation (%s %s %s)" % [rows[0][0], rows[0][1], Boards.minutes_label(float(rows[0][2]))])
			ok((b["faces"][0] as Node3D).global_basis.z.dot((b["faces"][1] as Node3D).global_basis.z) < -0.99, "  zwei Seiten, von beiden Enden zu lesen")
		else:
			far += 1
	var before: int = tram.board_view.updates
	for i in 121:
		await physics_frame
	var per: float = (tram.board_view.updates - before) / 2.0
	ok(near >= 2 and per <= near + 0.6, "nur die %d nahen Tafeln rechnen (%.1f Abfragen je Sekunde, %d fern)" % [near, per, far])
	# fährt eine Bahn ein, steht „Sofort“ da
	tram.clear_trains()
	tram.spawn_test_train(1, float(tram.rails[1].stops[tram.rails[1].main_stop]["s"]) - 60.0, 8.0)
	var now := false
	for i in 60 * 12:
		await physics_frame
		for b in tram.boards:
			if int(b["track"]) == 1 and int(b["stop"]) == tram.rails[1].main_stop and _text(b, 0, "time")[0] == "Sofort":
				now = true
	ok(now, "bei der Einfahrt steht „Sofort“ auf der Tafel")
	var lum := []
	for hour in [13.0, 23.5]:
		main.day_night.running = true
		main.day_night.hour = hour
		for i in 130:
			await physics_frame
		lum.append((tram.boards[0]["faces"][0].get_meta("time") as Label3D).modulate.r)
	ok(lum[1] > lum[0] * 1.2, "nachts leuchtet die Schrift heller (%.2f statt %.2f)" % [lum[1], lum[0]])
