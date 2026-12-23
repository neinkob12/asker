extends RefCounted
## Zusatzprüfungen für check_game.gd (Rand und Festhängen, Arme, Fahrrad und E-Roller). Wird von check_game.gd geladen:
## `await load("res://tools/check_extra.gd").new().run(self)`; `t` ist das Prüfskript (hat `main`, `ok()`, `wait()`, `press()`).

var t
var main


func run(test) -> void:
	t = test
	main = test.main
	print("Arme")
	_check_hands()
	print("Rand und Festhängen")
	await _check_safety_net()
	print("Fahrrad und E-Roller")
	await _check_riding()


# --- Arme: kein offenes Ende im Bild ---

func _check_hands() -> void:
	var h: Hands = main.player.hands
	var worst := 0
	var checked := 0
	var states: Array = []
	for aspect in [16.0 / 9.0, 21.0 / 9.0]:
		states.append(["rest", aspect])
		states.append(["guard", aspect])
		states.append(["block", aspect])
		states.append(["handover", aspect])
		states.append(["joint", aspect])
		for side in 2:
			for i in 11:
				states.append(["punch%d:%d" % [side, i], aspect])
	for st in states:
		var name := String(st[0])
		h.mode = Hands.Mode.REST
		h.guard_time = 0.0
		h.blocking = false
		h.punch_t = -1.0
		h.punch_len = 0.3
		h.handover_left = 0.0
		h.joint_left = 0.0
		h.prop_goods.visible = false
		h.prop_cash.visible = false
		h.prop_joint.visible = false
		match name.split(":")[0]:
			"guard":
				h.guard_time = 9999.0
			"block":
				h.blocking = true
			"handover":
				h.start_handover(9999.0, true)
			"joint":
				h.start_joint(9999.0)
			"punch0", "punch1":
				h.punch_len = 1e6
				h.punch_t = float(name.split(":")[1]) / 10.0 * 0.999
				h.punch_side = int(name.substr(5, 1))
		for k in 70:
			h.update_motion(0.016, 0.0, 0.0, h.blocking)
		var cuts := h.visible_cuts(78.0, st[1], 0.06)
		checked += 1
		worst = maxi(worst, cuts)
		if cuts > 0:
			print("    offenes Ende sichtbar: ", name, " Seitenverhältnis ", snappedf(st[1], 0.01))
	t.ok(worst == 0, "Arme: kein offenes Ende im Bild (%d Haltungen und Schlagphasen, 16:9 und 21:9)" % checked)
	h.mode = Hands.Mode.REST
	h.punch_t = -1.0
	h.punch_len = 0.3
	h.guard_time = 0.0
	h.blocking = false


# --- Sicherheitsnetz ---

func _check_safety_net() -> void:
	var pl = main.player
	var net: SafetyNet = main.safety
	main.busy_scene = false
	pl.input_enabled = true
	pl.velocity = Vector3.ZERO
	pl.global_position = main.spawn_point
	await t.wait(1.6)
	t.ok(net.safe_points.size() >= 2, "Netz merkt sichere Punkte (%d)" % net.safe_points.size())
	var rescues := net.rescues
	# Käfig: vier Wände eng um den Körper, kein Weg hinaus
	var cage_at: Vector3 = main.spawn_point + Vector3(7, 0, 0)
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(cage_at + Vector3(0, 3, 0), cage_at + Vector3(0, -3, 0), 1)
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		cage_at = hit["position"]
	var cage := StaticBody3D.new()
	cage.collision_layer = 1
	main.add_child(cage)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 3.0, 1.4) if d.x != 0 else Vector3(1.4, 3.0, 0.2)
		cs.shape = box
		cs.position = d * 0.46 + Vector3(0, 1.5, 0)
		cage.add_child(cs)
	cage.global_position = cage_at
	pl.global_position = cage_at + Vector3(0, 0.05, 0)
	pl.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await t.wait(0.6)
	var near: bool = pl.global_position.distance_to(cage_at) < 0.5
	t.ok(near, "Käfig hält den Spieler fest (Probe ist echt)")
	await t.wait(3.2)
	Input.action_release("move_forward")
	t.ok(net.rescues == rescues + 1, "Festhängen: das Netz greift nach etwa 1,5 s (%d Rettungen)" % (net.rescues - rescues))
	t.ok(pl.global_position.distance_to(cage_at) > 2.5 and pl.global_position.y > -0.5, "Festhängen: Spieler steht wieder frei, weit vom Käfig")
	cage.queue_free()
	# Wer nur gegen eine Wand läuft, wird nicht versetzt
	var before := net.rescues
	var wall_ray := PhysicsRayQueryParameters3D.create(pl.global_position + Vector3(0, 1, 0), pl.global_position + Vector3(0, 1, 0) + Vector3(-40, 0, 0), 1)
	var wall := space.intersect_ray(wall_ray)
	if not wall.is_empty():
		pl.global_position = (wall["position"] as Vector3) + Vector3(3.0, -0.95, 0)
		pl.rotation.y = PI * 0.5
		pl.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		await t.wait(3.0)
		Input.action_release("move_forward")
		t.ok(net.rescues == before, "Gegen eine Wand laufen löst das Netz nicht aus (Wand: %s bei %s, Spieler %s)" % [
			(wall["collider"] as Node).get_path(), wall["position"], pl.global_position])
	# Unter den Boden gefallen
	var r2 := net.rescues
	pl.global_position = Vector3(pl.global_position.x, -6.0, pl.global_position.z)
	await t.wait(1.2)
	t.ok(net.rescues == r2 + 1 and pl.global_position.y > -1.0, "Unter den Boden gefallen: das Netz setzt zurück (%d Rettungen, Höhe %.2f)" % [
		net.rescues - r2, pl.global_position.y])
	pl.velocity = Vector3.ZERO


# --- Fahrrad und E-Roller ---

func _check_riding() -> void:
	var rd: Riding = main.riding
	var pl = main.player
	main.busy_scene = false
	var bikes := 0
	var scooters := 0
	for w in rd.wheelers:
		if w.kind == "bike":
			bikes += 1
		else:
			scooters += 1
	t.ok(bikes >= 3 and scooters >= 2, "Fahrräder (%d) und E-Roller (%d) stehen in der Welt" % [bikes, scooters])
	for kind in ["bike", "scooter"]:
		var w: TwoWheeler = null
		for c in rd.wheelers:
			if c.kind == kind:
				w = c
				break
		if w == null:
			continue
		# 1. Aufsteigen
		var home := w.global_transform
		_stand_near(w, 1.2)
		await t.wait(0.3)
		t.ok(rd.hint == "E  %s klauen" % w.spec["title"], "%s: in der Nähe steht der Hinweis „E … klauen“" % w.spec["title"])
		await t.press("interact")
		await t.wait(0.2)
		t.ok(rd.mounted == w and not pl.active and w.rider != null and w.rider.visible, "%s: E steigt auf, Fahrer sichtbar, Spieler zu Fuß aus" % w.spec["title"])
		t.ok(w.ride_pose != null and w.ride_pose.seat != null, "%s: Haltung des Fahrers ist gesetzt" % w.spec["title"])
		# 2. Fahren auf freier Strecke. Leute auf dem Platz zählen dabei nicht: Wer quer über die Strecke läuft, drückt das Rad weg und
		# macht die Messung zufällig (Auftrag 56).
		var mask: int = w.collision_mask
		w.collision_mask = mask & 1
		var start: Variant = _open_run(w, 28.0)
		t.ok(start != null, "%s: freie Strecke von 28 m gefunden" % w.spec["title"])
		if start != null:
			w.global_transform = start
			w.speed = 0.0
			w.distance = 0.0
			Input.action_press("move_forward")
			await t.wait(5.0)
			var v_mid := w.speed
			Input.action_release("move_forward")
			var dist := w.distance
			var limit := float(w.spec["max_speed"]) * 3.6
			t.ok(dist > 12.0, "%s: in 5 s Strecke %.1f m (soll über 12 m)" % [w.spec["title"], dist])
			t.ok(v_mid * 3.6 <= limit * 1.13 + 0.3 and v_mid * 3.6 > limit * 0.6, "%s: Tempo %.1f km/h, Grenze %.0f km/h" % [w.spec["title"], v_mid * 3.6, limit])
			t.ok(rd.mounted == w, "%s: kein Sturz auf freier Strecke" % w.spec["title"])
			# Rollen und Bremsen
			await t.wait(4.0)
			t.ok(w.speed < v_mid * 0.85, "%s: rollt aus (Tempo fällt von %.1f auf %.1f m/s)" % [w.spec["title"], v_mid, w.speed])
			# Kurve: das Rad lehnt sich, der Lenker schlägt ein
			Input.action_press("move_forward")
			await t.wait(2.0)
			Input.action_press("move_left")
			await t.wait(0.8)
			var leaned := absf(w.lean) > 0.03 and absf(w.steer) > 0.05
			Input.action_release("move_left")
			Input.action_release("move_forward")
			t.ok(leaned, "%s: lehnt sich in der Kurve (Neigung %.2f, Lenker %.2f)" % [w.spec["title"], w.lean, w.steer])
		# 3. Gegen eine Wand: nicht hindurch
		var wall_start: Variant = _wall_run(w)
		t.ok(wall_start != null, "%s: Strecke auf eine Wand zu gefunden" % w.spec["title"])
		if wall_start != null:
			w.global_transform = wall_start["xf"]
			w.speed = 0.0
			w.velocity = Vector3.ZERO
			var fwd := -w.global_transform.basis.z
			Input.action_press("move_forward")
			Input.action_press("sprint")
			await t.wait(7.0)
			Input.action_release("move_forward")
			Input.action_release("sprint")
			var along := (w.global_position - (wall_start["xf"] as Transform3D).origin).dot(fwd)
			t.ok(along < float(wall_start["dist"]) - 0.1, "%s: fährt nicht durch die Wand (%.1f m von %.1f m bis zur Wand)" % [w.spec["title"], along, wall_start["dist"]])
			t.ok(rd.mounted == null and pl.active, "%s: harter Aufprall wirft den Fahrer ab (Spieler zu Fuß)" % w.spec["title"])
			await t.wait(1.6)
		w.collision_mask = mask
		# 4. Absteigen
		if rd.mounted == null:
			_stand_near(w, 1.2)
			await t.wait(0.3)
			await t.press("interact")
			await t.wait(0.3)
		if rd.mounted == w:
			await t.press("interact")
			await t.wait(0.3)
		t.ok(rd.mounted == null and pl.active, "%s: E steigt wieder ab" % w.spec["title"])
		var dist_to := Vector2(pl.global_position.x - w.global_position.x, pl.global_position.z - w.global_position.z).length()
		t.ok(dist_to > 0.4 and dist_to < 3.5 and _capsule_free(pl), "%s: abgestiegen neben dem Fahrzeug auf freiem Boden (%.1f m)" % [w.spec["title"], dist_to])
		await t.wait(1.8)
		# zurück an den Ständer (sonst liegt es der nächsten Fahrt im Weg)
		w.global_transform = home
		w.settle()
		w.stand_up()
		pl.global_position = main.spawn_point


## Eine Startlage (Transform) mit freier Strecke `length` Meter geradeaus für das Fahrzeug, in der Nähe des Spielstarts.
func _open_run(w: TwoWheeler, length: float) -> Variant:
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var origin: Vector3 = main.spawn_point
	for ring in [0.0, 6.0, 12.0, 20.0, 30.0, 45.0, 60.0]:
		for a in 12:
			var base: Vector3 = origin + Vector3(cos(a * 0.52), 0, sin(a * 0.52)) * ring
			var ray := PhysicsRayQueryParameters3D.create(base + Vector3(0, 3, 0), base + Vector3(0, -3, 0), 1)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf((hit["position"] as Vector3).y) > 0.02:
				continue
			for h in 16:
				var yaw := h * TAU / 16.0
				var xf := Transform3D(Basis(Vector3.UP, yaw), (hit["position"] as Vector3) + Vector3(0, 0.05, 0))
				if _run_free(w, xf, length):
					return xf
	return null


## Strecke frei? Der Körper wird in Schritten von 1 m mit `test_move` entlang gefahren und braucht überall Boden darunter in gleicher Höhe.
func _run_free(w: TwoWheeler, xf: Transform3D, length: float) -> bool:
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var fwd := -xf.basis.z
	var saved := w.global_transform
	w.global_transform = xf
	var blocked := w.test_move(xf, fwd * length)
	w.global_transform = saved
	if blocked:
		return false
	# Unter Jolt übersieht der lange Schwung Körper, die das Fahrzeug am Start schon berührt: dieselbe Strecke zusätzlich mit Strahlen.
	var side := xf.basis.x * 0.45
	for off: Vector3 in [Vector3.ZERO, side, -side]:
		var from := xf.origin + off + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * (length + 1.0), 1)
		q.exclude = [w.get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	for i in range(0, int(length) + 1, 2):
		var p := xf.origin + fwd * float(i)
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1, 0), p + Vector3(0, -1, 0), 1)
		var g := space.intersect_ray(ray)
		if g.is_empty() or absf((g["position"] as Vector3).y - (xf.origin.y - 0.05)) > 0.2:
			return false
	return true


## Eine Lage 18 bis 30 m vor einer Wand (senkrecht dazu), freie Anfahrt. Gibt {xf, dist} zurück.
func _wall_run(w: TwoWheeler) -> Variant:
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var origin: Vector3 = main.spawn_point
	for ring in [0.0, 8.0, 16.0, 25.0, 40.0, 60.0, 80.0]:
		for a in 12:
			var base: Vector3 = origin + Vector3(cos(a * 0.52), 0, sin(a * 0.52)) * ring
			var ray := PhysicsRayQueryParameters3D.create(base + Vector3(0, 3, 0), base + Vector3(0, -3, 0), 1)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or absf((hit["position"] as Vector3).y) > 0.02:
				continue
			var pos: Vector3 = (hit["position"] as Vector3) + Vector3(0, 0.05, 0)
			for h in 36:
				var yaw := h * TAU / 36.0
				var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
				var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.8, 0), pos + Vector3(0, 0.8, 0) + fwd * 32.0, 1)
				var wall := space.intersect_ray(q)
				if wall.is_empty():
					continue
				var dist := pos.distance_to(wall["position"] as Vector3)
				var n: Vector3 = wall["normal"]
				if dist < 10.0 or absf(n.y) > 0.3 or absf(n.dot(-fwd)) < 0.8:
					continue
				var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
				if _run_free(w, xf, dist - 1.5):
					return {"xf": xf, "dist": dist}
	return null


func _capsule_free(pl) -> bool:
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, pl.global_position + Vector3(0, 0.95, 0))
	q.collision_mask = 1 | 4 | 8
	q.exclude = [pl.get_rid()]
	return space.intersect_shape(q, 1).is_empty()


## Den Spieler so neben das Fahrzeug stellen, dass genau dieses das nächste ist (Boden frei, Blick darauf).
func _stand_near(w: TwoWheeler, dist: float) -> void:
	var pl = main.player
	var rd: Riding = main.riding
	for r in [dist, dist + 0.4, dist + 0.8]:
		for a in 12:
			var off: Vector3 = Vector3(cos(a * 0.5236), 0, sin(a * 0.5236)) * r
			var pos: Vector3 = w.global_position + off
			var ray := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 1, 0), pos + Vector3(0, -1, 0), 1)
			var hit: Dictionary = pl.get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.is_empty():
				continue
			pl.global_position = (hit["position"] as Vector3) + Vector3(0, 0.08, 0)
			if not _capsule_free(pl):
				continue
			var d: Vector3 = w.global_position - pl.global_position
			pl.rotation.y = atan2(-d.x, -d.z)
			pl.pitch = 0.0
			pl.head.rotation.x = 0.0
			pl.velocity = Vector3.ZERO
			if rd.nearest_mountable() == w:
				return
