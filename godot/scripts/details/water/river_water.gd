extends Node3D
## Der Rhein als Ort (Auftrag 67, docs/wasser.md): Teil `water` des Systems `details`. Bemerkt, was hineinfällt, und gibt es an die Zuständigen
## weiter: `RiverSwim` (Spieler), `RiverSwimmer` (Personen), `floaters.gd` (Autos und Dinge), `shore_rail.gd` (Geländer, Kaimauer),
## `SplashFx` (Spritzer, Ringe, Klang). Ohne diesen Teil (`-- --details=0`) steht wie früher die Wand am Ufer.

const B := preload("res://scripts/details/water/water_balance.gd")
const ShoreRail := preload("res://scripts/details/water/shore_rail.gd")
const Floaters := preload("res://scripts/details/water/floaters.gd")

var sys: Node
var game: Node
var rail: Node3D
var things: RefCounted
var swim := RiverSwim.new()
var fx: SplashFx
var area: Area3D
var people: Array[RiverSwimmer] = []
var physics_us := 0.0                       # geglättete Zeit je Physikschritt (µs)
var physics_peak := 0.0
var stats := {"fell": 0, "ashore": 0, "dead": 0}
var _was_y := INF
var _shade: ColorRect
var _care := 0.0


func setup(s: Node) -> void:
	sys = s
	game = s.game
	var world: Variant = game.get("world")
	var placement: Dictionary = world.placement if world != null else {}
	WaterArea.setup(placement.get("water", []))
	if not WaterArea.ready():
		return
	process_physics_priority = -5                # vor den Autos: Das Geländer muss weg sein, bevor eins dagegenstößt
	things = Floaters.new()
	things.game = game
	if SplashFx.current == null:
		fx = SplashFx.new()
		add_child(fx)
	rail = ShoreRail.new()
	add_child(rail)
	rail.setup(sys)
	_build_area()
	var layer := CanvasLayer.new()
	layer.layer = -1                             # unter der Anzeige
	_shade = ColorRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Color(0.03, 0.06, 0.055, 0.0)
	_shade.visible = false
	layer.add_child(_shade)
	add_child(layer)


func _exit_tree() -> void:
	WaterArea.clear()


func _build_area() -> void:
	area = Area3D.new()
	area.name = "Wasser"
	area.collision_layer = 0
	area.collision_mask = 4 | 8 | 16 | PhysProps.LAYER
	area.monitorable = false
	var deep := 14.0
	for part in Geometry2D.decompose_polygon_in_convex(WaterArea.ring):
		var pts := PackedVector3Array()
		for p: Vector2 in part:
			pts.append(Vector3(p.x, B.LEVEL, p.y))
			pts.append(Vector3(p.x, B.LEVEL - deep, p.y))
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = shape
		area.add_child(cs)
	area.body_entered.connect(_on_body)
	add_child(area)


func _on_body(b: Node3D) -> void:
	if b == game.get("player"):
		return
	if b is PhysicalBone3D or b is Pedestrian:
		var ped := b as Pedestrian
		var n: Node = b
		while ped == null and n != null:
			n = n.get_parent()
			ped = n as Pedestrian
		if ped != null and ped != _player_body():
			_person(ped)
		return
	if b is RigidBody3D or b.is_in_group("twowheelers"):
		things.call_deferred("add", b)


## Der Körper des Spielers, solange er fliegt (System `impact`).
func _player_body() -> Node:
	var you := _fall()
	return you.get("body") if you != null else null


func _fall() -> Object:
	var imp: Variant = game.systems.get("impact")
	return imp.get("you") if imp != null and is_instance_valid(imp) else null


func _person(ped: Pedestrian) -> void:
	for s in people:
		if s.id == ped.get_instance_id():
			return
	var v := ped.velocity
	if ped.state == Pedestrian.State.RAGDOLL:
		v = ped._pb("DEF-hips").linear_velocity
	SplashFx.splash(ped._hips_world(), absf(v.y) + 0.3 * Vector2(v.x, v.z).length(), 75.0, 0.9)
	stats["fell"] += 1
	PersonModel.soak(ped.model, 1.0)
	_begin_person.call_deferred(ped.get_instance_id())


func _begin_person(id: int) -> void:
	var ped := instance_from_id(id) as Pedestrian
	if ped == null or not ped.is_inside_tree():
		return
	var h := ped._hips_world()
	if h.y > B.LEVEL + 0.8 or not WaterArea.inside(h):              # im selben Bild schon wieder woanders (Neubesetzung)
		return
	people.append(RiverSwimmer.take(ped))
	Events.send("person_in_water", {"ped": ped, "pos": ped.global_position})


func _physics_process(delta: float) -> void:
	if not WaterArea.ready() or game == null or game.get("player") == null:
		return
	var t0 := Time.get_ticks_usec()
	var car := game.get("current_vehicle") as RigidBody3D
	if car != null and WaterArea.near(car.global_position, 12.0):
		rail.before_car(car, delta)
	for v in get_tree().get_nodes_in_group("vehicles") if Engine.get_physics_frames() % 2 == 0 else []:
		var rb := v as RigidBody3D
		if rb != null and rb != car and rb.linear_velocity.length_squared() > 9.0 and WaterArea.near(rb.global_position, 12.0):
			rail.before_car(rb, delta * 2.0)
	things.physics(delta, game.player_pos())
	_watch_player()
	var us := float(Time.get_ticks_usec() - t0)
	physics_us = lerpf(physics_us, us, 0.02)
	physics_peak = maxf(physics_peak, us)


func _watch_player() -> void:
	var p: CharacterBody3D = game.player
	if p.ride == swim:
		_was_y = p.global_position.y
		return
	var riding: Variant = game.get("riding")
	if riding != null and riding.mounted != null:
		var w: CharacterBody3D = riding.mounted
		if w.global_position.y < B.LEVEL + 0.2 and WaterArea.inside(w.global_position):
			var at := w.global_position
			var v := w.velocity
			riding.eject()
			p.global_position = at + w.global_basis.x * -0.9 + Vector3(0, -0.4, 0)
			p.rotation.y = w.rotation.y
			p.set_active(true)
			p.velocity = v * 0.5
			things.add(w)
		return
	var you := _fall()
	if you != null and you.active() and float(you.time) > 0.2:
		var h: Vector3 = you.hips()
		if h.y < B.LEVEL + 0.1 and WaterArea.inside(h) and not GameState.down:
			SplashFx.splash(h, 5.0, 75.0, 0.9)
			p.global_position = Vector3(h.x, B.LEVEL - 1.5, h.z)
			you.cancel(true)
			_was_y = p.global_position.y
	if not p.active or p.ride != null:
		_was_y = INF
		return
	var y := p.global_position.y
	if y < B.LEVEL and _was_y >= B.LEVEL and _was_y != INF and WaterArea.inside(p.global_position):
		SplashFx.splash(p.global_position, absf(p.velocity.y), 75.0, 0.8)
	_was_y = y
	if y < B.LEVEL and RiverSwim.can_start(p):
		swim.start(game)


## Jedes Bild: Bild unter Wasser, Leute aufräumen, Geländer flicken.
func tick(delta: float) -> void:
	if _shade == null:
		return
	var a := swim.under * 0.93 if game.player.ride == swim else 0.0
	if a > 0.0 or _shade.visible:
		_shade.visible = a > 0.0
		_shade.color.a = a
	rail.tick(delta, game.player_pos())
	PersonModel.dry(delta / B.WET_TIME)
	_care -= delta
	if _care > 0.0:
		return
	_care = 0.4
	var cam := get_viewport().get_camera_3d()
	var i := people.size() - 1
	var alive := 0
	var gone := 0
	while i >= 0:
		var s := people[i]
		var ped := instance_from_id(s.id) as Pedestrian
		if ped == null or ped.is_queued_for_deletion() or s.phase == "done":
			if s.phase == "done" and ped != null:
				stats["ashore"] += 1
				PersonModel.soak(ped.model, 1.0)
				if ped.role != "officer":
					ped.flee_from = ped.global_position - (WaterArea.shore(ped.global_position)["land"] as Vector3) * 3.0
					ped._begin_flee()
			people.remove_at(i)
			i -= 1
			continue
		s.seen = cam != null and cam.global_position.distance_to(ped.global_position) < B.FAR and cam.is_position_in_frustum(ped.global_position + Vector3(0, 1, 0))
		if s.phase == "dead":
			gone += 1
			if not s.seen and (s.age > B.DEAD_FLOAT or gone > B.DEAD_MAX) or s.age > B.DEAD_FLOAT * 4.0:
				stats["dead"] += 1
				ped.climber = null
				ped.remove_meta("keep_live")
				ped._fade_and_respawn()
				people.remove_at(i)
		elif s.phase == "swim":
			alive += 1
			if not s.seen and (alive > B.PED_MAX or s.t > 6.0):
				s.put_ashore(ped)
		i -= 1


func clear() -> void:
	if things == null:
		return
	if game.player != null and game.player.ride == swim:
		swim.leave(false)
	things.clear()
	rail.clear()
	for s in people:
		var ped := instance_from_id(s.id) as Pedestrian
		if ped != null and s.phase != "done":
			s.put_ashore(ped)
	people.clear()
	if fx != null:
		fx.clear()


func cheats(add: Callable, place: Callable) -> void:
	if not WaterArea.ready():
		return
	place.call("Rheinufer", func() -> String:
		_shore_spot(24.0)
		return "Am Geländer, der Fluss liegt vor dir")
	add.call("Details", "Ins Wasser", func() -> String:
		_shore_spot(24.0)
		var sh := WaterArea.shore(game.player.global_position)
		game.player.global_position = (sh["at"] as Vector3) - (sh["land"] as Vector3) * 5.0 + Vector3(0, 0.6, 0)
		return "Schwimm zu einer Leiter")
	add.call("Details", "Auto vor dem Geländer", func() -> String:
		_shore_spot(28.0)
		var sh := WaterArea.shore(game.player.global_position)
		var at: Vector3 = (sh["at"] as Vector3) + (sh["land"] as Vector3) * 9.0
		game.spawn_vehicle("kombi", Color(0.16, 0.3, 0.42), Transform3D(Basis.looking_at(-(sh["land"] as Vector3)), at + Vector3(0, 0.5, 0)), Vector3.ZERO)
		return "Einsteigen und Gas geben")


## Der Spieler ans Ufer, Blick aufs Wasser. `s` Meter vom Südende.
func _shore_spot(s: float) -> void:
	var f := WaterArea.frame(s)
	var p: CharacterBody3D = game.player
	p.global_position = (f["at"] as Vector3) + (f["land"] as Vector3) * 2.6 + Vector3(0, 0.3, 0)
	p.rotation.y = atan2((f["land"] as Vector3).x, (f["land"] as Vector3).z)
	p.velocity = Vector3.ZERO
