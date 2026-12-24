extends Node3D
## Danach (docs/anprall.md): Was kaputt ist, bleibt nicht einfach liegen. Sobald du weg bist, stehen Hütchen und Flatterband da, tagsüber arbeiten zwei Leute
## daran, und am nächsten Morgen um sieben ist es geflickt. Das Band reißt, wenn man hindurchfährt. Alles nur, wo niemand hinsieht.

const B := preload("res://scripts/anprall/anprall_balance.gd")
const R := 1.7

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
var cases: Array = []                    # {kind, pos, fixes, t, due, site}
var stats := {"sites": 0, "fixed": 0, "torn": 0, "workers": 0}
var _sys: AnprallSystem
var _next := 0.0
var _tape: StandardMaterial3D
var _seed := 69500


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	_tape = StandardMaterial3D.new()
	_tape.albedo_texture = sys.fx.tex("band")
	_tape.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tape.roughness = 0.6
	var store: Node = FigureReserve._of(sys.game)
	if store != null:
		store.call("add_kind", "bautrupp", self, 2, "worker", 69300, func(_o: Pedestrian) -> void: pass)


func report(kind: String, pos: Vector3, fix: Callable) -> void:
	for c: Dictionary in cases:
		if (c["pos"] as Vector3).distance_to(pos) < 4.0:
			(c["fixes"] as Array).append(fix)
			return
	var now := GameState.abs_hour()
	var day := floorf(now / 24.0)
	cases.append({"kind": kind, "pos": pos, "fixes": [fix], "t": 0.0, "due": (day + 1.0) * 24.0 + B.FIXED_HOUR, "site": {}})
	if cases.size() > B.CASES_MAX:
		for c: Dictionary in cases:
			if not _sys.near(c["pos"], 60.0):
				_finish(c)
				return


func tick(delta: float) -> void:
	for c: Dictionary in cases:
		c["t"] = float(c["t"]) + delta
	_next -= delta
	if _next > 0.0:
		_tear_check()
		return
	_next = 0.5
	var now := GameState.abs_hour()
	for c: Dictionary in cases.duplicate():
		var hidden := not _sys.near(c["pos"], B.SITE_FAR) and (not _sys.in_view(c["pos"]) or not _sys.near(c["pos"], 110.0))
		if now >= float(c["due"]) and hidden:
			_finish(c)
			continue
		if (c["site"] as Dictionary).is_empty():
			if hidden and float(c["t"]) > B.SITE_AFTER and _sites() < B.SITES_MAX and _sys.near(c["pos"], 220.0):
				_open(c)
		else:
			_staff(c)
			if not _sys.near(c["pos"], 260.0):
				_close(c)


func _sites() -> int:
	return cases.filter(func(c: Dictionary) -> bool: return not (c["site"] as Dictionary).is_empty()).size()


## Vier Hütchen und das Band dazwischen, auf dem Boden, wie er dort ist
func _open(c: Dictionary) -> void:
	var w := _sys.wreck_fx()
	var props: PhysProps = _sys.game.physprops
	if w == null or props == null:
		return
	stats["sites"] += 1
	var at: Vector3 = c["pos"]
	var feet: Array = []
	var cones: Array = []
	var space := get_world_3d().direct_space_state
	for i in 4:
		var d := Vector3(1 if i in [0, 3] else -1, 0, 1 if i < 2 else -1).normalized()
		var reach := R
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, 0.6, 0) + d * (R + 0.4), 1))
		if not hit.is_empty():
			reach = maxf(0.5, (hit["position"] as Vector3).distance_to(at + Vector3(0, 0.6, 0)) - 0.4)
		var p := at + d * reach
		p.y = w.floor_under(p, at.y + 0.3)
		feet.append(p)
		var cone := props.make_body("cone", Transform3D(Basis.IDENTITY, p + Vector3(0, 0.02, 0)))
		if cone != null:
			if cone.get_parent() == null:
				add_child(cone)
			cones.append(cone.get_instance_id())
	var bands: Array = []
	for i in 4:
		bands.append(_band(feet[i] + Vector3(0, 0.62, 0), feet[(i + 1) % 4] + Vector3(0, 0.62, 0)))
	c["site"] = {"feet": feet, "cones": cones, "bands": bands, "torn": false, "sent": 0, "peds": [], "talk": 0.0}
	WalkBlocks.put("anprall_%d" % hash(at), [PackedFloat32Array([at.x - 0.6, at.z, at.x + 0.6, at.z, R])])


## Ein durchhängendes Stück Band
func _band(a: Vector3, b: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_tape)
	var n := (b - a).cross(Vector3.UP).normalized()
	var long := a.distance_to(b)
	for i in 8:
		for q: Array in [[i, 0], [i + 1, 0], [i + 1, 1], [i, 0], [i + 1, 1], [i, 1]]:
			var u := float(q[0]) / 8.0
			st.set_normal(n)
			st.set_uv(Vector2(u * long * 2.5, q[1]))
			st.add_vertex(a.lerp(b, u) + Vector3(0, -0.16 * sin(u * PI) - 0.075 * float(q[1]), 0) + n * 0.03 * sin(u * 9.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = 90.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Tagsüber arbeiten zwei Leute, solange der Spieler nah genug ist, sie zu sehen.
func _staff(c: Dictionary) -> void:
	var s: Dictionary = c["site"]
	var peds: Array = s["peds"]
	for k in range(peds.size() - 1, -1, -1):
		if instance_from_id(peds[k]) == null:
			peds.remove_at(k)
	var h := GameState.hour
	var want := h >= B.WORK_FROM and h < B.WORK_TO and _sys.near(c["pos"], B.SITE_SEEN)
	var crowd := cases.reduce(func(sum: int, o: Dictionary) -> int: return sum + ((o["site"] as Dictionary).get("peds", []) as Array).size(), 0) as int
	if want and int(s["sent"]) < 2 and not s.has("left") and crowd < 4 and not _sys.near(c["pos"], B.SITE_FAR):
		var i := int(s["sent"])                        # einer je halbe Sekunde: Eine Figur zu bauen kostet einige ms
		s["sent"] = i + 1
		_seed += 1
		var foot: Vector3 = (s["feet"] as Array)[i * 2]
		var at: Vector3 = (foot.lerp(c["pos"], 0.45) if i == 0 else foot + (foot - c["pos"]).normalized() * 0.7) + Vector3(0, 0.05, 0)
		var store: Node = FigureReserve._of(_sys.game)
		var ped: Pedestrian = store.call("take", "bautrupp", at) if store != null else null       # fertig aus dem Vorrat, sonst frisch gebaut
		if ped == null:
			ped = Pedestrian.new()
			add_child(ped)
			ped.setup(_seed, {}, "worker")
			ped.global_position = at
		ped.set_meta("keep_live", true)
		ped.begin_act("hips" if i == 0 else "coffee")
		ped.act_time = 1.0e9
		ped.stand_timer = 1.0e9
		ped.face(ped.yaw_to(c["pos"]))
		peds.append(ped.get_instance_id())
		stats["workers"] += 1
	elif not peds.is_empty() and (not want or s["torn"]):
		for id: int in peds:
			var ped := instance_from_id(id) as Pedestrian
			if ped != null and not ped.dead and not _sys.in_view(ped.global_position):
				ped.queue_free()
		s["sent"] = 0
	s["talk"] = maxf(0.0, float(s["talk"]) - 0.5)
	if float(s["talk"]) <= 0.0 and not peds.is_empty() and _sys.near(c["pos"], 5.0):
		var ped := instance_from_id(peds[0]) as Pedestrian
		if ped != null and ped.state == Pedestrian.State.STAND:
			ped.face(ped.yaw_to(_sys.eye()))
			if _sys.say("Arbeiter", B.WORK_LINES, ped):
				s["talk"] = 40.0


## Wer durchs Band fährt oder läuft, reißt es ab; dann flattert es nicht mehr, sondern liegt da.
func _tear_check() -> void:
	var me := _sys.eye()
	for c: Dictionary in cases:
		var s: Dictionary = c["site"]
		if s.is_empty() or s["torn"] or Vector2(me.x - c["pos"].x, me.z - c["pos"].z).length() > R * 0.9 + (1.2 if _sys.game.current_vehicle != null else 0.0) or absf(me.y - c["pos"].y) > 2.5:
			continue
		s["torn"] = true
		s["left"] = true
		stats["torn"] += 1
		for i in 4:
			var mi: MeshInstance3D = s["bands"][i]
			var a: Vector3 = s["feet"][i]
			var b: Vector3 = s["feet"][(i + 1) % 4]
			var tw := create_tween()
			tw.tween_property(mi, "position:y", -0.6, 0.35).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(mi, "position:x", (b - a).x * 0.15, 0.35)
		for id: int in s["peds"]:
			var ped := instance_from_id(id) as Pedestrian
			if ped != null and _sys.game.current_vehicle != null:
				ped.remove_meta("keep_live")
				ped.panic(me)


func _close(c: Dictionary) -> void:
	var s: Dictionary = c["site"]
	if s.is_empty():
		return
	for id: int in (s["cones"] as Array) + (s["peds"] as Array):
		var n := instance_from_id(id) as Node
		if n != null:
			n.queue_free()
	for b: Node in s["bands"]:
		b.queue_free()
	WalkBlocks.drop("anprall_%d" % hash(c["pos"]))
	c["site"] = {}


func _finish(c: Dictionary) -> void:
	_close(c)
	cases.erase(c)
	stats["fixed"] += 1
	for f: Callable in c["fixes"]:
		f.call()


func clear() -> void:
	for c: Dictionary in cases:
		_close(c)
		for f: Callable in c["fixes"]:
			f.call()
	cases.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Gegenfahren", "Bautrupp sofort: absperren", func() -> String:
		var n := 0
		for c: Dictionary in cases:
			if (c["site"] as Dictionary).is_empty() and _sites() < B.SITES_MAX:
				_open(c)
				n += 1
		return "%d Stellen abgesperrt" % n if n > 0 else "Nichts kaputt")
	add.call("Gegenfahren", "Alles sofort flicken", func() -> String:
		var n := cases.size()
		for c: Dictionary in cases.duplicate():
			_finish(c)
		return "%d Schäden geflickt" % n)
