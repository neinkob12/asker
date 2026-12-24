extends Node3D
## Teil `tueren` von `hausleben` (Auftrag 69): Haustüren gehen auf, wenn jemand kommt oder geht, im Flur springt das Licht an. Leute kommen mit dem Schlüssel nach Hause oder
## treten auf die Straße und gehen von da an ihrer Wege (`shops.adopt_stroller`). An jede Haustür kann man klopfen (E): Dann schaut oben vielleicht jemand heraus.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const Reserve := preload("res://scripts/wanted/figure_reserve.gd")
const KIND := "hausbewohner"


## Führt eine Figur durch die Tür: Die Hauswand ist ein fester Körper, die Figur geht deshalb kurz ohne Physik.
class DoorPass extends RefCounted:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var before: Object
	var done := Callable()
	var over := false

	func drive(o: Pedestrian, delta: float) -> bool:
		if over or o.dead or o.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.DEAD]:
			_leave(o)
			return false
		var d := to - from
		o.global_position = o.global_position.move_toward(to, 1.15 * delta)
		o.velocity = d.normalized() * 1.15
		o._turn_to(atan2(d.x, d.z), delta)
		o._set_move_anim(1.15)
		if o.global_position.distance_to(to) < 0.01:
			_leave(o)
			if done.is_valid():
				done.call()
		return true

	func _leave(o: Pedestrian) -> void:
		over = true
		if o.climber == self:
			o.climber = before


class Klopfer extends StaticBody3D:
	var part: Node
	var o := 0

	func interact_hint(_p: Node) -> String:
		return "E  Klopfen"

	func interact(_p: Node) -> void:
		part.call("knock", o)


var doors := {}                          # Nummer -> {node, angle, want, until, knock}
var _night := -1.0
var trips: Array[Dictionary] = []
var stats := {"out": 0, "in": 0, "knocks": 0}
var _sys: HauslebenSystem
var _teile: Node
var _mat: ShaderMaterial
var _quad: ArrayMesh
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _next := 6.0
var _knocks := {}


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_teile = sys.part("teile")
	_rng.seed = 6990
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/hausleben_tuer.gdshader")
	_quad = ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var r := Reserve._of(sys.game)
	if r != null and not (r.get("kinds") as Dictionary).has(KIND):
		r.call("add_kind", KIND, self, 1, "civil", 69900, func(_o: Pedestrian) -> void: pass)


func clear() -> void:
	for t in trips.duplicate():
		_drop(t)
	for d: Dictionary in doors.values():
		(d["node"] as Node).queue_free()
	doors.clear()
	for k: Node in _knocks.values():
		k.queue_free()
	_knocks.clear()
	_next = 6.0


func _size(o: int) -> Vector2:
	var s: Vector2 = _teile.scale_of(o)
	return Vector2(0.6 * s.x, float(_teile.door_look(o)[1]) - 0.19)


## Tür auf für `sec` Sekunden (mehrere Rufer: die längste Zeit gilt).
func open(o: int, sec: float) -> Dictionary:
	if not doors.has(o):
		var mi := MeshInstance3D.new()
		mi.mesh = _quad
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var xf: Transform3D = _teile.xf(o)
		var size := _size(o)
		xf.origin += Vector3(0, 0.19, 0) + (_teile.outward(o) as Vector3) * 0.012
		add_child(mi)
		mi.global_transform = Transform3D(xf.basis.scaled_local(Vector3(size.x * 2.0, size.y, 1.0)), xf.origin)
		mi.set_instance_shader_parameter("blatt", _teile.door_look(o)[0])
		doors[o] = {"node": mi, "angle": 0.0, "light": 0.0, "left": sec, "size": size}
		HausTon.at(self, "haustuer_auf", xf.origin + Vector3(0, 1, 0), -4.0, 30.0)
	var d: Dictionary = doors[o]
	if float(d["left"]) <= 0.0:
		HausTon.at(self, "haustuer_auf", (d["node"] as Node3D).global_position + Vector3(0, 1, 0), -4.0, 30.0)
	d["left"] = maxf(float(d["left"]), sec)
	return d


func pace() -> int:
	return 1 if not doors.is_empty() or not trips.is_empty() else 8


func tick(delta: float) -> void:
	if _teile == null or not _teile.ready_:
		return
	if absf(_sys.night - _night) > 0.004:
		_night = _sys.night
		_mat.set_shader_parameter("night", _night)
	for o: int in doors.keys():
		_swing(o, doors[o], delta)
	for t in trips.duplicate():
		_run(t, delta)
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		_knockers()
	_next -= delta
	if _next <= 0.0:
		_next = _rng.randf_range(B.DOOR_EVERY.x, B.DOOR_EVERY.y) * (2.6 if _sys.hour() < 6.0 or _sys.hour() > 22.5 else 1.0)
		if not _sys.crowded() and trips.size() < B.DOOR_MAX:
			_somebody("in" if _rng.randf() < B.DOOR_HOME else "out")


func _swing(o: int, d: Dictionary, delta: float) -> void:
	d["left"] = float(d["left"]) - delta
	var want := 1.0 if float(d["left"]) > 0.0 else 0.0
	var was: float = d["angle"]
	d["angle"] = move_toward(was, want, delta * (1.15 if want > 0.5 else 0.75 + 1.4 * (1.0 - was)))
	d["light"] = move_toward(float(d["light"]), 1.0 if float(d["angle"]) > 0.02 else 0.0, delta * 9.0)
	var a := smoothstep(0.0, 1.0, float(d["angle"]))
	var size: Vector2 = d["size"]
	(d["node"] as MeshInstance3D).set_instance_shader_parameter("stand", Vector4(a, d["light"], size.x, size.y))
	if was > 0.0 and float(d["angle"]) <= 0.0:
		HausTon.at(self, "haustuer_zu", (d["node"] as Node3D).global_position + Vector3(0, 1, 0), -2.0, 40.0)
		(d["node"] as Node).queue_free()
		doors.erase(o)


# --- Kommen und gehen ----------------------------------------------------------------------------------------------------------------------------

## Eine Haustür, die man sehen kann und vor der Platz ist.
func _pick(from: float, to: float) -> int:
	var me := _sys.player_pos()
	var list := Array(_teile.near("tuer", me, to))
	list.shuffle()
	for o: int in list:                             # die erste passende: Jede Prüfung kostet eine Frage an die Physik
		var at: Vector3 = _teile.pos(o)
		var d := at.distance_to(me)
		if d > from and absf(at.y - me.y) < 1.5 and not doors.has(o) and (me - at).dot(_teile.outward(o)) > d * 0.15 and _clear(o):
			return o
	return -1


## Vor der Tür ist Gehweg und nichts im Weg.
func _clear(o: int) -> bool:
	var xf: Transform3D = _teile.xf(o)
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.5
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, xf * Vector3(0, 1.15, 1.0))
	q.collision_mask = 1
	return _sys.game.player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _figure(at: Vector3, yaw: float) -> Pedestrian:
	var ped: Pedestrian = Reserve.civilian(_sys.game, KIND, self, 69900 + _rng.randi() % 900, at)
	ped.set_meta("keep_live", true)
	_sys.trade(ped)
	ped.look_yaw = yaw
	ped.face(yaw)
	return ped


func _somebody(way: String, near := B.DOOR_RANGE.x) -> bool:
	var o := _pick(near, B.DOOR_RANGE.y)
	if o < 0:
		return false
	var xf: Transform3D = _teile.xf(o)
	var yaw: float = xf.basis.get_euler().y
	if way == "out":
		trips.append({"way": way, "o": o, "phase": "open", "t": 0.0, "ped": null})
		open(o, 3.4)
		return true
	# nach Hause: beginnt außer Sicht auf dem Gehweg
	var map := (_sys.game as Node3D).get_world_3d().navigation_map if _sys.game is Node3D else RID()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:   # noch keine Karte (erste Bilder nach dem Laden)
		return false
	var cam := get_viewport().get_camera_3d()
	for i in 6:
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var start := NavPoints.closest(map, xf * Vector3(side * _rng.randf_range(14.0, 26.0), 0, _rng.randf_range(1.2, 2.6)))
		if start.distance_to(_sys.player_pos()) < 9.0 or absf(start.y - xf.origin.y) > 1.0 or cam != null and cam.is_position_in_frustum(start + Vector3(0, 1, 0)) and start.distance_to(cam.global_position) < 45.0:
			continue
		var ped := _figure(start + Vector3(0, 0.05, 0), yaw + PI * 0.5 * side)
		ped.walk_path(PackedVector3Array([xf * Vector3(0, 0, 1.05)]), _rng.randf_range(1.2, 1.5))
		trips.append({"way": way, "o": o, "phase": "walk", "t": 0.0, "ped": ped, "health": ped.health})
		return true
	return false


func _run(t: Dictionary, delta: float) -> void:
	t["t"] = float(t["t"]) + delta
	var o: int = t["o"]
	var xf: Transform3D = _teile.xf(o)
	var ped: Variant = t["ped"]
	if ped != null and (not is_instance_valid(ped) or _upset(ped, t)):
		_street(t)
		return
	if ped != null and (ped as Pedestrian).cam_dist > 10.0:
		(ped as Pedestrian).lod_every = maxi((ped as Pedestrian).lod_every, 2)
	match String(t["phase"]):
		"open":
			if float(t["t"]) > 0.7:
				var p := _figure(xf * Vector3(0, 0.19, -0.75), xf.basis.get_euler().y)
				t["ped"] = p
				t["health"] = p.health
				t["phase"] = "through"
				_through(p, xf * Vector3(0, 0.19, -0.75), xf * Vector3(0, 0.16, 0.95), func() -> void: t["phase"] = "gone")
		"gone":
			stats["out"] += 1
			_street(t)
		"walk":
			var q := (ped as Pedestrian).global_position
			if Vector2(q.x - (xf * Vector3(0, 0, 1.05)).x, q.z - (xf * Vector3(0, 0, 1.05)).z).length() < 0.55:
				(ped as Pedestrian).stand_still(false)
				(ped as Pedestrian).stand_yaw = xf.basis.get_euler().y + PI
				t["phase"] = "key"
				t["t"] = 0.0
			elif float(t["t"]) > 40.0 or q.distance_to(_sys.player_pos()) > 70.0:
				_drop(t)
		"key":                                               # Schlüssel suchen
			if float(t["t"]) > 1.6 and not t.has("opened"):
				t["opened"] = true
				open(o, 3.6)
			if float(t["t"]) > 2.5:
				t["phase"] = "through"
				_through(ped, (ped as Pedestrian).global_position, xf * Vector3(0, 0.19, -0.9), func() -> void: t["phase"] = "home")
		"home":
			stats["in"] += 1
			_drop(t)


func _through(p: Pedestrian, from: Vector3, to: Vector3, done: Callable) -> void:
	var pass_ := DoorPass.new()
	pass_.from = from
	pass_.to = to
	pass_.before = p.climber
	pass_.done = done
	p.climber = pass_


func _upset(p: Pedestrian, t: Dictionary) -> bool:
	return p.dead or p.health < float(t["health"]) - 0.5 or p.state in [Pedestrian.State.FLEE, Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.DEAD]


## Ab hier gehört die Figur der Straße.
func _street(t: Dictionary) -> void:
	trips.erase(t)
	var ped: Variant = t["ped"]
	if ped == null or not is_instance_valid(ped):
		return
	var p := ped as Pedestrian
	if p.climber is DoorPass:
		p.climber = (p.climber as DoorPass).before
	p.remove_meta("keep_live")
	if p.has_meta("reserve"):
		p.remove_meta("reserve")
	if _sys.shops != null and _sys.shops.has_method("adopt_stroller") and not _upset(p, t):
		_sys.shops.call("adopt_stroller", p)
	elif p.dead or _upset(p, t):
		p.reparent(_sys.game.peds if _sys.game.peds is Node else self)
	else:
		p.queue_free()


func _drop(t: Dictionary) -> void:
	trips.erase(t)
	var ped: Variant = t["ped"]
	if ped == null or not is_instance_valid(ped):
		return
	var p := ped as Pedestrian
	if p.climber is DoorPass:
		p.climber = (p.climber as DoorPass).before
	p.remove_meta("keep_live")
	var r := Reserve._of(_sys.game)
	if r != null and p.has_meta("reserve"):
		r.call("give", p)
	else:
		p.queue_free()


# --- Klopfen -------------------------------------------------------------------------------------------------------------------------------------------

func _knockers() -> void:
	var me := _sys.player_pos()
	for o: int in _knocks.keys():
		if (_teile.pos(o) as Vector3).distance_to(me) > 9.0:
			(_knocks[o] as Node).queue_free()
			_knocks.erase(o)
	for o: int in _teile.near("tuer", me, 6.0):
		if _knocks.has(o) or absf((_teile.pos(o) as Vector3).y - me.y) > 1.5:
			continue
		var k := Klopfer.new()
		k.part = self
		k.o = o
		k.collision_layer = 1
		k.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 1.9, 0.10)
		cs.shape = box
		k.add_child(cs)
		add_child(k)
		k.global_transform = (_teile.xf(o) as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0.03))
		_knocks[o] = k


func knock(o: int) -> void:
	stats["knocks"] += 1
	HausTon.at(self, "klopfen", (_teile.pos(o) as Vector3) + Vector3(0, 1.4, 0), 0.0, 30.0)
	var hands: Variant = _sys.game.player.get("hands")
	if hands is Node and (hands as Node).has_method("shove"):
		(hands as Node).call("shove")
	Events.send("tuer_geklopft", {"pos": _teile.pos(o)})
	var bew := _sys.part("bewohner")
	if bew != null and _rng.randf() < 0.7:
		bew.call("answer_door", "knock")


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Hausleben", "Jemand kommt aus dem Haus", func() -> String: return "Gleich geht eine Haustür auf" if _somebody("out", 4.0) else "Hier ist keine freie Haustür")
	add.call("Hausleben", "Jemand kommt nach Hause", func() -> String: return "Jemand ist auf dem Weg nach Hause" if _somebody("in", 4.0) else "Hier ist keine freie Haustür")
