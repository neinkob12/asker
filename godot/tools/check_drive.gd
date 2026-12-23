extends SceneTree
## Fahrtest (Fehlerrunde): godot --headless --path godot --script tools/check_drive.gd
## Ein Testauto fährt alle Straßen aus tools/drive_routes.json (neu schreiben: python3 tools/export_routes.py) und das Tor
## ab, mit einfacher Zielverfolgung und 5 m/s. Fehler: das Auto bleibt am Boden hängen (Bordstein, Kante zwischen Boden-
## stücken), kippt um oder fällt durch. Bleibt es an etwas anderem stehen (geparktes Auto, Pfosten), steht das als Hinweis da.
## Ausgang 1 bei Fehlern.

const SPEED := 5.0
const LOOKAHEAD := 7.0
const STUCK_SEC := 3.0
const MAX_SEC_PER_ROUTE := 90.0
# Das Tor ist für Autos hinter vier Pollern bei z = 15 gesperrt; dahinter muss der Durchgang selbst frei sein.
# (Der Durchgang liegt 12,4 Grad schief: Mitte der Mündungen (-15,57; 2,3) und (-19,43; -15,3), je 10 m verlängert.)
const GATE_ROUTE := [[-13.4, 12.1], [-15.57, 2.3], [-19.43, -15.3], [-21.3, -23.8]]
# Auftrag 55: Einige Strecken beginnen außerhalb der Randwand (x oder z jenseits von WorldArea.RECT minus 3 m), dort gibt es keinen Spielboden.
# Bleibt das Auto dort außen stehen, ist das kein Bodenfehler der Stadt, sondern ein Hinweis (die Wand und der Rand liegen dort schräg im Weg).
# Bleibt es innerhalb der Wand stehen, zählt es wie immer, auch wenn die Strecke außen begann.
const EDGE_MARGIN := 3.0
const BOLLARD_ROUTE := [[-18.9, 24.0], [-18.9, 18.0], [-18.9, 10.0]]

var failures := 0
var notes := 0
var checks := 0
var main: Node


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	var routes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/drive_routes.json"))
	routes.append({"name": "Tor (Severinstor)", "class": "gate", "width": 4.0, "pts": GATE_ROUTE})
	routes.append({"name": "Poller vor dem Tor", "class": "gate", "width": 4.0, "pts": BOLLARD_ROUTE, "blocked": true})
	var only := ""
	var part := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
		if String(a).begins_with("--teil="):            # `--teil=2/3`: nur ein Drittel, zum Verteilen auf mehrere Läufe
			part = String(a).substr(7).split("/")
	for k in routes.size():
		var r: Dictionary = routes[k]
		if part.size() == 2 and k % int(part[1]) != int(part[0]) - 1:
			continue
		if only != "" and not String(r["name"]).contains(only):
			continue
		await _drive(r)
	gs.delete_save()
	print("\n%d Strecken, %d Fehler, %d Hinweise" % [checks, failures, notes])
	quit(1 if failures > 0 else 0)


func _drive(route: Dictionary) -> void:
	var pts: Array = []
	for p in route["pts"]:
		pts.append(Vector3(p[0], 0.0, p[1]))
	# dichter machen: alle 2 m ein Punkt
	var dense: Array = []
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var steps := maxi(1, int(a.distance_to(b) / 2.0))
		for k in steps:
			dense.append(a.lerp(b, float(k) / steps))
	dense.append(pts[pts.size() - 1])
	# Strecken, die an der Randwand beginnen (Rand von WorldArea.RECT): erst innerhalb der Wand starten, sonst steht das Auto beim
	# Absetzen in der Wand (Jolt hebt es dann auf die Wand, die alte Physik schob es zur Seite)
	while dense.size() > 4 and not WorldArea.has(dense[0], EDGE_MARGIN + 3.0):
		dense.remove_at(0)
	var first: Vector3 = dense[0]
	var dir: Vector3 = ((dense[3] if dense.size() > 3 else dense[1]) as Vector3) - first
	dir.y = 0.0
	dir = dir.normalized()
	var space := root.world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(first + Vector3(0, 8, 0), first + Vector3(0, -2, 0), 1))
	var start_y: float = hit["position"].y if not hit.is_empty() else 0.14
	var basis := Basis.looking_at(dir, Vector3.UP)
	var v = main.spawn_vehicle("van", Color(0.1, 0.25, 0.5), Transform3D(basis, Vector3(first.x, start_y, first.z)))
	main.enter_vehicle(v)
	for i in 30:
		await physics_frame
	checks += 1
	var idx := 0
	var t := 0.0
	var still := 0.0
	var verdict := "ok"
	var detail := ""
	var length := 0.0
	for i in dense.size() - 1:
		length += (dense[i] as Vector3).distance_to(dense[i + 1])
	while true:
		await physics_frame
		t += 1.0 / 60.0
		var pos: Vector3 = v.global_position
		# nächster Punkt voraus
		var best := idx
		var best_d := INF
		for k in range(idx, mini(idx + 12, dense.size())):
			var d := pos.distance_to(dense[k])
			if d < best_d:
				best_d = d
				best = k
		idx = best
		var target_i := idx
		var acc := 0.0
		while target_i < dense.size() - 1 and acc < LOOKAHEAD:
			acc += (dense[target_i] as Vector3).distance_to(dense[target_i + 1])
			target_i += 1
		var local: Vector3 = (v.global_transform as Transform3D).affine_inverse() * (dense[target_i] as Vector3)
		var err: float = atan2(local.x, -local.z)
		v.test_input = Vector2(1.0 if v.forward_speed() < SPEED else 0.0, clampf(-err * 1.6, -1.0, 1.0))
		if idx >= dense.size() - 3:
			break
		if (v.global_transform as Transform3D).basis.y.y < 0.4:
			verdict = "FEHLER"
			detail = "kippt um bei (%.1f, %.1f)" % [pos.x, pos.z]
			break
		if pos.y < -1.0:
			verdict = "FEHLER"
			detail = "fällt durch den Boden bei (%.1f, %.1f)" % [pos.x, pos.z]
			break
		if absf(v.forward_speed()) < 0.3 and t > 1.0:
			still += 1.0 / 60.0
		else:
			still = 0.0
		if still > STUCK_SEC:
			var blocker: String = _blocker(v)
			var on_ground := blocker.begins_with("t_")
			if not WorldArea.has(pos, EDGE_MARGIN):
				on_ground = false   # das Auto steht selbst außerhalb der Randwand (dort ist kein Spielboden): nur ein Hinweis; wer im Innern hängt, bleibt ein Fehler
			verdict = "FEHLER" if on_ground else "Hinweis"
			detail = "steht bei (%.1f, %.2f, %.1f) Nase %.0f Grad, nach %.0f von %.0f m vor: %s" % [pos.x, pos.y, pos.z, rad_to_deg(asin(clampf((v.global_transform as Transform3D).basis.z.y, -1.0, 1.0))), _walked(dense, idx), length, blocker]
			break
		if t > MAX_SEC_PER_ROUTE:
			verdict = "FEHLER"
			detail = "braucht zu lange (%.0f s) bei (%.1f, %.1f)" % [t, pos.x, pos.z]
			break
	if route.get("blocked", false):
		# gesperrt heißt: Das Auto muss hängen bleiben, durchfahren ist der Fehler
		if verdict == "ok":
			verdict = "FEHLER"
			detail = "fährt durch, soll aber gesperrt sein"
		else:
			verdict = "ok"
			detail = "gesperrt, wie gewollt (%s)" % detail
	if verdict == "FEHLER":
		failures += 1
	elif verdict == "Hinweis":
		notes += 1
	print("  %-7s %-26s %-13s %3.0f m  %s" % [verdict, route["name"], route["class"], length, detail])
	main.exit_vehicle()
	main.vehicles.remove_child(v)
	v.queue_free()
	await physics_frame


func _walked(dense: Array, idx: int) -> float:
	var s := 0.0
	for i in mini(idx, dense.size() - 1):
		s += (dense[i] as Vector3).distance_to(dense[i + 1])
	return s


## Was liegt vor dem stehenden Auto? Strahlen in zwei Höhen nach vorn.
func _blocker(v) -> String:
	var space := root.world_3d.direct_space_state
	var fwd: Vector3 = -(v.global_transform as Transform3D).basis.z
	var names: Array = []
	for h in [0.15, 0.5, 1.0]:
		var from: Vector3 = v.global_position + Vector3(0, h, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 4.0, 0xFFFF)
		q.exclude = [v.get_rid()]
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty():
			var c: Node = res["collider"]
			names.append("%s (%s, Höhe %.2f, bei %.1f/%.1f/%.1f)" % [c.name, c.get_parent().name if c.get_parent() else "", h, res["position"].x, res["position"].y, res["position"].z])
	if names.is_empty():
		# nichts vor der Mitte: was berührt den Wagen ringsum (Ecke an Ecke mit einem geparkten Auto)?
		var box := BoxShape3D.new()
		box.size = Vector3(v.size.x + 0.3, 1.0, v.size.z + 0.5)
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = box
		sq.transform = (v.global_transform as Transform3D).translated_local(Vector3(0, 0.85, 0))
		sq.collision_mask = 0xFFFF
		sq.exclude = [v.get_rid()]
		for r in space.intersect_shape(sq, 8):
			var c: Node = r["collider"]
			names.append("neben %s/%s" % [c.get_parent().name if c.get_parent() else "", c.name])
	return ", ".join(names) if not names.is_empty() else "nichts erkannt"
