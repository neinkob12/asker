extends SceneTree
## Prüfskript Weltrand und Festhängen: godot --headless --path godot --script tools/check_bounds.gd [-- --n=300 --seed=7 --verbose]
## Baut nur die Welt (ohne Passanten), setzt den echten Spieler (`Player`) an viele Startpunkte (bevorzugt nahe am Rand),
## läuft von dort in 8 Richtungen (rennend, abwechselnd mit Springen) bis in jede Ecke und prüft am Ende: Kommt der Spieler
## in mindestens einer Richtung wieder 2 m weit? Die Zahl der Fallen muss 0 sein (Exit-Code 1, wenn nicht).

const PROBE_SEC := 0.9
const WALK_SEC := 7.0
const DT := 1.0 / 60.0
var dt := DT                       # mit --props 1/240: Die Physik der Gegenstände läuft dann mit vierfacher Rate in Echtzeit

var net
var props := false          # --props: bewegliche Gegenstände (Tonnen, Kisten …) sind wach und werden vom Spieler geschoben
var player            # Player (ohne Typangabe: Autoloads sind beim Übersetzen eines Skripts mit --script noch nicht da)
var world             # WorldBuilder
var area := WorldArea.RECT      # Kartenfläche (Auftrag 56: Rechteck statt ±220 m)
const CELL := 1.0
var _no_edge := false
var _raw := false          # ohne die Bereinigung der Bodenkollision (zeigt die Fallen des alten Stands)
var _debug_at := ""
var reach := {}                 # Zelle -> Höhe, erreichbar zu Fuß vom Startpunkt des Spiels
var reach_list: Array = []


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - area.position.x) / CELL), floori((p.z - area.position.y) / CELL))


func _center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL + area.position.x, (c.y + 0.5) * CELL + area.position.y)


func _ground(x: float, z: float) -> float:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 2.5, z), Vector3(x, -2.0, z), 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return (hit["position"] as Vector3).y


## Zu Fuß erreichbare Fläche vom Startpunkt des Spiels aus (Breitensuche über ein Meterraster mit Vorwärtsprobe des Körpers).
func _flood() -> void:
	var sp: Dictionary = world.placement["spawn"]
	var start: Vector3 = world.at(float(sp["x"]), float(sp["y"]), 0.0)
	var queue: Array = [_cell(start)]
	reach[queue[0]] = _ground(start.x, start.z)
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		var a := _center(c)
		var ya: float = reach[c]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if reach.has(n) or n.x < 0 or n.y < 0 or n.x >= int(area.size.x / CELL) or n.y >= int(area.size.y / CELL):
				continue
			var b := _center(n)
			var yb := _ground(b.x, b.y)
			if is_nan(yb) or absf(yb - ya) > 0.4 or yb > 1.0 or yb < -0.6:
				continue
			var from := Transform3D(Basis.IDENTITY, Vector3(a.x, ya + 0.06, a.y))
			if player.test_move(from, Vector3(b.x - a.x, yb - ya, b.y - a.y)):
				continue
			reach[n] = yb
			queue.append(n)
	reach_list = queue


func _initialize() -> void:
	var n := 300
	var seed_v := 7
	var verbose := false
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--n="):
			n = int(s.substr(4))
		elif s.begins_with("--seed="):
			seed_v = int(s.substr(7))
		elif s.begins_with("--at="):
			_debug_at = s.substr(5)
		elif s == "--noedge":
			_no_edge = true
		elif s == "--raw":
			_raw = true
		elif s == "--props":
			props = true
		elif s == "--verbose":
			verbose = true
	var env_root := Node3D.new()
	root.add_child(env_root)
	world = load("res://scripts/world_builder.gd").new()
	env_root.add_child(world)
	load("res://scripts/underground/underground_cover.gd").lay(env_root)          # ohne Station liegen Bauplatten auf ihren Treppen (Auftrag 62)
	world.build()
	if not _raw:
		var cleaned: int = load("res://scripts/world_bounds.gd").clean_ground(world)
		print("Bodenkollision bereinigt: ", cleaned, " Dreiecke entfernt")
		if not _no_edge:
			load("res://scripts/world_bounds.gd").build_edge(world)
	player = load("res://scripts/player.gd").new()
	root.add_child(player)
	player.input_enabled = true
	player.set_physics_process(false)     # läuft von Hand in _drive (sonst doppelt, sobald auf Physikschritte gewartet wird)
	if props:
		Engine.physics_ticks_per_second = 240
		dt = 1.0 / 240.0
		var pp = load("res://scripts/phys_props.gd").new()
		root.add_child(pp)
		pp.setup(world, null, func() -> Vector3: return player.global_position)
	net = load("res://scripts/safety_net.gd").new()
	net.player = player
	net.allow_rescue = false          # nur der kleine Hub zählt, das Zurücksetzen würde jede Falle verdecken
	root.add_child(net)
	net.set_physics_process(false)    # läuft von Hand in _drive
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await physics_frame
	await physics_frame
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_flood()
	print("Erreichbare Fläche: %d Zellen zu %.0f m (%.0f %% der Karte)" % [reach.size(), CELL, 100.0 * reach.size() * CELL * CELL / area.get_area()])
	if _debug_at != "":
		await _debug()
		quit()
		return
	var traps := 0
	var tried := 0
	var worst: Array = []
	while tried < n:
		var start := _pick_start(rng)
		if start == Vector3.INF:
			continue
		tried += 1
		for d in 8:
			var yaw := TAU * float(d) / 8.0 + rng.randf_range(-0.15, 0.15)
			var jumpy := (d % 2) == 1
			var end := await _walk_into(start, yaw, jumpy)
			if not await _can_leave(end):
				traps += 1
				worst.append([start, yaw, end])
				if verbose:
					await _report(end)
				print("  FALLE  Start ", _fmt(start), " Richtung ", int(rad_to_deg(yaw)), "° Ende ", _fmt(end), "  --at=%.3f,%.3f,%.3f,%d" % [start.x, start.z, rad_to_deg(yaw), 1 if jumpy else 0])
	if verbose:
		print("Welt ", area)
	print("%d Startpunkte, %d Läufe, %d Fallen" % [tried, tried * 8, traps])
	quit(1 if traps > 0 else 0)


func _fmt(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


func _pick_start(rng: RandomNumberGenerator) -> Vector3:
	if reach_list.is_empty():
		return Vector3.INF
	var x := rng.randf_range(area.position.x + 2.0, area.end.x - 2.0)
	var z := rng.randf_range(area.position.y + 2.0, area.end.y - 2.0)
	if rng.randf() < 0.5:          # die Hälfte der Starts nahe am Rand
		var side := rng.randi() % 4
		var off := rng.randf_range(1.0, 35.0)
		match side:
			0: x = area.end.x - off
			1: x = area.position.x + off
			2: z = area.end.y - off
			_: z = area.position.y + off
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	# Boden suchen: Strahl von knapp über der Straße nach unten, Treffer muss ebenerdig sein
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 2.5, z), Vector3(x, -2.0, z), 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var p: Vector3 = hit["position"]
	if p.y > 0.8 or p.y < -0.5:
		return Vector3.INF
	p.y += 0.05
	if _overlaps(p) or not reach.has(_cell(p)):
		return Vector3.INF
	return p


func _overlaps(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
	q.collision_mask = 1 | 4 | 8
	return not player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _drive(yaw: float, sec: float, forward: bool, jumps: bool, strafe := 0.0) -> void:
	player.rotation.y = yaw
	if forward:
		Input.action_press("move_forward")
	else:
		Input.action_release("move_forward")
	if strafe > 0.0:
		Input.action_press("move_right")
	elif strafe < 0.0:
		Input.action_press("move_left")
	Input.action_press("sprint")
	var frames := int(sec / dt)
	var every := maxi(int(round(1.0 / 60.0 / dt)), 1)
	for i in frames:
		if jumps and i % (40 * every) == 5 * every:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		player._physics_process(dt)
		net._physics_process(dt)
		if _debug_at != "" and i % (30 * every) == 0:
			print("   Spur ", i, " ", _fmt(player.global_position), " v=", player.velocity)
		if props:
			await physics_frame
	Input.action_release("jump")
	Input.action_release("move_forward")
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("sprint")


func _place(p: Vector3) -> void:
	net.stuck_time = 0.0
	net._nudged = false
	player.global_position = p
	player.velocity = Vector3.ZERO
	player.was_on_floor = true


func _walk_into(start: Vector3, yaw: float, jumps: bool) -> Vector3:
	_place(start)
	await _drive(yaw, 0.2, false, false)          # kurz absetzen
	# Richtung -Z ist vorn: yaw dreht die Blickrichtung, `forward` läuft dorthin
	await _drive(yaw, WALK_SEC, true, jumps)
	return player.global_position


## Kommt der Spieler von `p` aus in mindestens einer der acht Richtungen mindestens 2 m weit (ohne Springen und mit)?
func _can_leave(p: Vector3) -> bool:
	for jumps in [false, true]:
		for d in 8:
			_place(p)
			await _drive(0.0, 0.1, false, false)
			var from: Vector3 = player.global_position
			var yaw := TAU * float(d) / 8.0
			await _drive(yaw, PROBE_SEC, true, jumps)
			var moved: float = Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
			if moved >= 2.0 and player.global_position.y > from.y - 2.5:
				return true
	return false


## `--at=x,z,Gradrichtung`: ein Lauf einzeln mit Ausgabe, wo der Körper steht und was ihn berührt (zum Suchen der Ursache).
func _debug() -> void:
	var a := _debug_at.split(",")
	var start := Vector3(float(a[0]), 0.0, float(a[1]))
	start.y = _ground(start.x, start.z) + 0.05
	var end := await _walk_into(start, deg_to_rad(float(a[2])), a.size() > 3 and a[3] == "1")   # vierter Wert 1 = springend
	print("Ende ", _fmt(end), " kann weg: ", await _can_leave(end), " freie Richtungen: ", net.free_directions(), " Hübe: ", net.nudges, " Geister: ", net.unghosts)
	for d in 8:
		_place(end)
		await _drive(0.0, 0.1, false, false)
		var from: Vector3 = player.global_position
		await _drive(TAU * float(d) / 8.0, 0.6, true, false)
		print("  Richtung ", d * 45, "°: ", _fmt(player.global_position - from))
	_place(end)
	player.velocity = Vector3.ZERO
	var colliders := []
	for step in 8:
		var from: Vector3 = player.global_position
		var col: KinematicCollision3D = player.move_and_collide(Vector3(0.05 * cos(step * 0.785), 0, 0.05 * sin(step * 0.785)))
		if col != null:
			colliders.append("%d: %s n=%s" % [step, (col.get_collider() as Node).get_path() if col.get_collider() is Node else "?", col.get_normal()])
		player.global_position = from
	for c in colliders:
		print("  Kontakt ", c)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for h in [0.1, 0.5, 1.2]:
		for step in 8:
			var o: Vector3 = end + Vector3(0, h, 0)
			var dir := Vector3(cos(step * 0.785), 0, sin(step * 0.785))
			var q := PhysicsRayQueryParameters3D.create(o, o + dir * 2.0, 1 | 4 | 8)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				print("  Strahl h=%.1f Richtung %d: %.2f m  %s" % [h, step * 45, o.distance_to(hit["position"]), (hit["collider"] as Node).get_path()])
	_dump_near(end)
	_place(end)
	for ang in [0.0, 1.57, 3.14, 4.71]:
		var dv := Vector3(cos(ang), 0, sin(ang))
		var col: KinematicCollision3D = player.move_and_collide(dv * 0.3, true)
		print("  move_and_collide ", ang, " -> ", "Treffer " + str((col.get_collider() as Node).get_path()) + " n=" + str(col.get_normal()) + " rest=" + str(col.get_remainder()) if col != null else "frei")
		player.velocity = dv * 6.0
		player.move_and_slide()
		print("    move_and_slide v=6 -> ", _fmt(player.global_position), " real_v=", player.get_real_velocity(), " floor=", player.is_on_floor(), " n=", player.get_slide_collision_count(), " wall=", player.is_on_wall())
		for ci in player.get_slide_collision_count():
			var cc: KinematicCollision3D = player.get_slide_collision(ci)
			print("      ", (cc.get_collider() as Node).get_path(), " n=", cc.get_normal(), " pos=", cc.get_position(), " tiefe=", cc.get_depth(), " Rest=", cc.get_remainder())
		_place(end)
	print("  Layer ", player.collision_layer, " Maske ", player.collision_mask, " safe ", player.safe_margin, " motion_mode ", player.motion_mode, " wall_min ", player.wall_min_slide_angle, " slide_on_ceiling ", player.slide_on_ceiling, " max_slides ", player.max_slides)
	print("  Boden unter dem Körper: ", _ground(end.x, end.z), " ; Körper y ", end.y, " floor ", player.is_on_floor())
	_place(end)
	player.rotation.y = 0.0
	Input.action_press("move_forward")
	for i in 6:
		player._physics_process(dt)
		print("  Bild ", i, " v=", player.velocity, " pos=", _fmt(player.global_position), " floor=", player.is_on_floor(), " rot=", player.rotation.y, " act=", player.can_act(), " down=", player.get_node("/root/GameState").down)
	Input.action_release("move_forward")
	print("  Bodenhöhen um den Körper (0,2 m Raster, z nach unten):")
	for dz in range(-3, 4):
		var line := "   "
		for dx in range(-3, 4):
			line += " %6.3f" % _ground(end.x + dx * 0.2, end.z + dz * 0.2)
		print(line)
	var sq := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	sq.shape = cap
	sq.transform = Transform3D(Basis.IDENTITY, end + Vector3(0, 0.88, 0))
	sq.collision_mask = 1 | 4 | 8
	print("  Überlappung: ", space.intersect_shape(sq, 8).size(),)
	for dy in [0.0, 0.002, 0.01, 0.05]:
		for off in [Vector3.ZERO, Vector3(0.3, 0, 0), Vector3(0, 0, 0.3), Vector3(-0.5, 0, -0.5), Vector3(2, 0, 0)]:
			_place(end + Vector3(0, dy, 0) + off)
			await _drive(0.0, 0.5, true, false)
			print("  Lift %.3f Versatz %s -> bewegt %s" % [dy, off, _fmt(player.global_position - (end + Vector3(0, dy, 0) + off))])
	var tile := world.get_node("Ground").get_node("t_3_2") as MeshInstance3D
	var mesh := tile.mesh as ArrayMesh
	for sidx in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(sidx)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri := 0
		var n_tri := (ix.size() if ix.size() > 0 else vs.size()) / 3
		for t in n_tri:
			var pa := vs[ix[t * 3]] if ix.size() > 0 else vs[t * 3]
			var pb := vs[ix[t * 3 + 1]] if ix.size() > 0 else vs[t * 3 + 1]
			var pc := vs[ix[t * 3 + 2]] if ix.size() > 0 else vs[t * 3 + 2]
			var cen := (pa + pb + pc) / 3.0
			if absf(cen.x - end.x) < 1.2 and absf(cen.z - end.z) < 1.2:
				tri += 1
				print("  Fläche %d (%s) Dreieck %s %s %s  Fläche=%.4f" % [sidx, mesh.surface_get_material(sidx).resource_name, pa, pb, pc, (pb - pa).cross(pc - pa).length() * 0.5])
		print("  Oberfläche ", sidx, ": ", tri, " Dreiecke in der Nähe")
	for sidx in mesh.get_surface_count():
		var m := mesh.surface_get_material(sidx)
		print("  Oberfläche %d Material %s, Dreiecke %d" % [sidx, m.resource_name if m else "-", mesh.surface_get_array_len(sidx)])


## Zeigt bei einer Falle, wie weit jede Probe kam (nur mit --verbose).
func _report(p: Vector3) -> void:
	_place(p)
	await _drive(0.0, 0.3, true, false)
	print("    Zustand: can_act=%s active=%s down=%s standing_up=%.2f vel=%s pos=%s floor=%s kollisionen=%d" % [player.can_act(), player.active, player.get_node("/root/GameState").down, player.standing_up, player.velocity, _fmt(player.global_position), player.is_on_floor(), player.get_slide_collision_count()])
	for i in player.get_slide_collision_count():
		var c: KinematicCollision3D = player.get_slide_collision(i)
		print("      Kontakt ", (c.get_collider() as Node).get_path(), " n=", c.get_normal(), " tiefe=", c.get_depth())
	if player.get_slide_collision_count() > 0:
		var body := player.get_slide_collision(0).get_collider() as Node
		for ch in body.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is ConcavePolygonShape3D:
				var f: PackedVector3Array = ((ch as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
				var xf: Transform3D = (ch as CollisionShape3D).global_transform
				for t in f.size() / 3:
					var a: Vector3 = xf * f[t * 3]
					var b: Vector3 = xf * f[t * 3 + 1]
					var c: Vector3 = xf * f[t * 3 + 2]
					var cen := (a + b + c) / 3.0
					if minf(a.x, minf(b.x, c.x)) - 0.6 < p.x and p.x < maxf(a.x, maxf(b.x, c.x)) + 0.6 and minf(a.z, minf(b.z, c.z)) - 0.6 < p.z and p.z < maxf(a.z, maxf(b.z, c.z)) + 0.6:
						var area2 := (b - a).cross(c - a).length()
						var lg := maxf((b - a).length(), maxf((c - b).length(), (a - c).length()))
						print("      Dreieck (%.3f,%.3f,%.3f) (%.3f,%.3f,%.3f) (%.3f,%.3f,%.3f) Höhe=%.3f" % [a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, area2 / lg])
	for jumps in [false, true]:
		for d in 8:
			_place(p)
			await _drive(0.0, 0.1, false, false)
			var from: Vector3 = player.global_position
			await _drive(TAU * float(d) / 8.0, PROBE_SEC, true, jumps)
			print("    Probe sprung=%s Richtung %d: %s  (Start %s, Boden %s)" % [jumps, d * 45, _fmt(player.global_position - from), _fmt(from), player.is_on_floor()])


## Listet die Dreiecke aller Körper in der Nähe (nur für --at): Fläche, Lage, Normale.
func _dump_near(p: Vector3) -> void:
	for body in player.get_tree().root.find_children("*", "StaticBody3D", true, false):
		for ch in body.get_children():
			if ch is CollisionShape3D:
				var sh := (ch as CollisionShape3D).shape
				var xf: Transform3D = (ch as CollisionShape3D).global_transform
				if sh is BoxShape3D:
					var local := xf.affine_inverse() * p
					var h := (sh as BoxShape3D).size * 0.5
					if absf(local.x) < h.x + 1.2 and absf(local.z) < h.z + 1.2 and absf(local.y) < h.y + 1.0:
						print("  Kasten ", body.get_path(), " Mitte ", xf.origin, " Größe ", (sh as BoxShape3D).size, " Dreh ", xf.basis.get_euler())
				elif sh is ConcavePolygonShape3D:
					var f: PackedVector3Array = (sh as ConcavePolygonShape3D).get_faces()
					for t in f.size() / 3:
						var a: Vector3 = xf * f[t * 3]
						var b: Vector3 = xf * f[t * 3 + 1]
						var c: Vector3 = xf * f[t * 3 + 2]
						var lo := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
						var hi := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
						if lo.x - 1.0 < p.x and p.x < hi.x + 1.0 and lo.z - 1.0 < p.z and p.z < hi.z + 1.0 and hi.y > 0.2 and hi.x - lo.x < 8.0 and hi.z - lo.z < 8.0 and (hi.y - lo.y) > 0.05:
							print("  Dreieck ", body.get_path(), " ", a, b, c)
