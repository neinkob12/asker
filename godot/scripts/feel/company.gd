extends Node
## Nie allein (Auftrag 56): Ist in einer Straße eine Weile niemand in der Nähe, geht jemand aus der Ferne ein paar Häuser weiter um die Ecke,
## und im Hof der Wohnung steht eine Person aus der Nachbarschaft. Es entsteht niemand neu: Übernommen wird immer ein ferner Passant, den
## gerade keiner sieht, und nach dem Verlassen des Hofs geht er wieder unter die Leute. `rec` und Pool bleiben, wie sie sind.

const YARD := [Vector3(-4.4, 0.0, 9.0), Vector3(-2.4, 0.0, 10.6), Vector3(6.5, 0.0, 9.6), Vector3(12.0, 0.0, 9.0)]     # lokale Plätze im Hof, abseits des Wegs vom Tor zur Haustür

var sys: Node
var game: Node
var neighbour: Pedestrian = null
var stats := {"brought": 0, "yard": 0, "way": 0}
var _place := Vector3.ZERO
var _tick := 0.0
var _alone := 0.0
var _greet := 0.0
var _stuck := 0.0                        # so lange läuft der Spieler schon gegen jemanden
var _map: RID
var _rng := RandomNumberGenerator.new()


func setup(s: Node) -> void:
	sys = s
	game = s.game
	_rng.seed = 5607


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or not game.game_ready:
		return
	_tick = FeelBalance.COMPANY_TICK
	var here: Vector3 = game.player_pos()
	_yard(here)
	_make_way(here)
	if game.busy_scene or sys.indoors() or sys.stars() > 0 or (game.systems.has("home") and game.systems["home"].in_yard):
		_alone = 0.0
		return
	var r2 := FeelBalance.COMPANY_NEAR * FeelBalance.COMPANY_NEAR
	for ped in game.peds.peds:             # ohne Typ: Schon das Zuweisen einer freigegebenen Figur an `Pedestrian` wäre ein Skriptfehler
		if is_instance_valid(ped) and (ped as Pedestrian).global_position.distance_squared_to(here) < r2:
			_alone = 0.0
			return
	_alone += FeelBalance.COMPANY_TICK
	if _alone < FeelBalance.COMPANY_ALONE:
		return
	if _bring(here):
		_alone = 0.0
		stats["brought"] += 1


# ------------------------------------------------------------------------------------------------ Auf der Straße

func _bring(here: Vector3) -> bool:
	if not _map.is_valid():
		_map = game.peds.region.get_world_3d().navigation_map
	# Vor dem Spieler, in seiner Laufrichtung, aber noch um die Ecke oder hinter ihm
	var v: Vector3 = game.current_vehicle.linear_velocity if game.current_vehicle != null else game.player.velocity
	v.y = 0.0
	if v.length() > 9.0:
		return false                         # mit dem Auto ist man vorbei, bevor es jemand merkt
	var spot := NavPoints.random_point_near(_map, here + v * 3.0, 13.0, FeelBalance.COMPANY_FROM)
	if spot.distance_to(here) < 13.0 or absf(spot.y - here.y) > 3.0 or not _hidden(spot):
		return false
	var ped := _someone_far(here)
	if ped == null:
		return false
	_move(ped, spot)
	ped.go_to(NavPoints.random_point_near(_map, here + v * 4.0, 5.0, 12.0), Pedestrian.WALK_SPEED * _rng.randf_range(0.95, 1.15))
	_stroll_after(ped)
	return true


func _stroll_after(ped: Pedestrian) -> void:
	var c := _stroll.bind(ped)
	if not ped.arrived.is_connected(c):
		ped.arrived.connect(c, CONNECT_ONE_SHOT)


func _stroll(ped: Pedestrian) -> void:
	if is_instance_valid(ped) and ped.state == Pedestrian.State.STAND and not ped.has_meta("feel"):
		ped.state = Pedestrian.State.PAUSE       # kurz stehen, dann weiter wie alle
		ped.state_time = 0.0


## Außer Sicht: nicht im Bild oder von einer Hauswand verdeckt.
func _hidden(p: Vector3) -> bool:
	if not sys.in_view(p + Vector3(0, 1.0, 0)):
		return true
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, p + Vector3(0, 1.4, 0), 1)
	return not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _someone_far(here: Vector3) -> Pedestrian:
	for ped_v in game.peds.peds:             # erst prüfen, dann als Pedestrian lesen (freigegebene Figuren)
		if not is_instance_valid(ped_v):
			continue
		var ped: Pedestrian = ped_v
		if ped.state not in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE] or ped.role != "civil" or ped.dead \
				or ped.is_protected() or ped.has_meta("feel") or ped.has_meta("crew") or ped.has_meta("interactable") \
				or ped.is_in_group("customers") or ped.is_in_group("life_people") or not ped.has_meta("pool_rec"):
			continue
		var d := ped.global_position.distance_to(here)
		if d > 90.0 or d > 55.0 and not sys.in_view(ped.global_position + Vector3(0, 1.0, 0)):
			return ped
	return null


func _move(ped: Pedestrian, p: Vector3) -> void:
	ped.velocity = Vector3.ZERO
	ped.global_position = p + Vector3(0, 0.05, 0)
	ped.reset_physics_interpolation()


## Wer im Weg steht (Tor, Haustür, enger Gehweg) und angelaufen wird, macht nach einer Sekunde Platz: zur freien Seite, sonst nach hinten.
func _make_way(here: Vector3) -> void:
	var pl: Player = game.player
	var ped: Pedestrian = null
	if game.player_mode() == "" and Input.is_action_pressed("move_forward") and Vector2(pl.get_real_velocity().x, pl.get_real_velocity().z).length() < 0.8:
		for i in pl.get_slide_collision_count():
			var c := pl.get_slide_collision(i).get_collider() as Pedestrian
			if c != null and c.state in [Pedestrian.State.STAND, Pedestrian.State.WANDER, Pedestrian.State.PAUSE] and not c.dead and not c.is_protected() \
					and (c.role == "civil" and not c.has_meta("interactable") and not c.is_in_group("customers")):
				ped = c
	if ped == null:
		_stuck = 0.0
		return
	_stuck += FeelBalance.COMPANY_TICK
	if _stuck < 1.0:
		return
	_stuck = 0.0
	var ahead := -pl.global_basis.z
	var side := ahead.cross(Vector3.UP)
	if (ped.global_position - here).dot(side) < 0.0:
		side = -side
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for way: Vector3 in [side * 1.1, -side * 1.1, ahead * 2.6 + side * 0.8, ahead * 3.0]:
		var from := ped.global_position + Vector3(0, 0.9, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + way * 1.3, 1)
		if space.intersect_ray(q).is_empty():
			ped.walk_path(PackedVector3Array([ped.global_position + way]))
			_stroll_after(ped)
			stats["way"] += 1
			return


# ------------------------------------------------------------------------------------------------ Im Hof

func _yard(here: Vector3) -> void:
	var home: Variant = game.systems.get("home")
	if home == null:
		return
	if neighbour != null and (not is_instance_valid(neighbour) or neighbour.is_queued_for_deletion()):
		neighbour = null
	var centre: Vector3 = home.to_world(Vector3(3.0, 0.0, 7.0))
	var d := here.distance_to(centre)
	if neighbour == null:
		if d < 45.0 and not home.in_yard and sys.stars() == 0 and not GameState.down:
			_settle(home, here)
		return
	if d > 70.0 or neighbour.dead:
		_free_neighbour(not neighbour.dead)
		return
	if neighbour.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE]:
		# Erschrocken oder angerempelt: zurück an den Platz. Frei herumlaufen darf hier niemand, sonst steht wer in der Haustür
		neighbour.walk_path(PackedVector3Array([_place]))
	if neighbour.state != Pedestrian.State.STAND:
		return
	_greet = maxf(_greet - FeelBalance.COMPANY_TICK, 0.0)
	if _greet <= 0.0 and home.in_yard and here.distance_to(neighbour.global_position) < 5.5 and sys.quiet() and sys.can_see(neighbour, game.player.global_position + Vector3(0, 1.5, 0)):
		_greet = FeelBalance.COMPANY_GREET
		neighbour.look_yaw = atan2(here.x - neighbour.global_position.x, here.z - neighbour.global_position.z)
		neighbour.stand_yaw = neighbour.look_yaw
		sys.say("Nachbarschaft", String(FeelLines.NEIGHBOUR[_rng.randi() % FeelLines.NEIGHBOUR.size()]), neighbour)


func _settle(home: Node, here: Vector3) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4 | 8
	for local: Vector3 in YARD:
		var p: Vector3 = home.to_world(local)
		if not _hidden(p):
			continue
		q.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
		if not game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			continue
		var ped := _someone_far(here)
		if ped == null:
			return
		_move(ped, p)
		ped.set_meta("feel", true)
		ped.look_yaw = home.yaw_to(Vector2(0.2, -1.0)) + PI
		ped.stand_still(false)
		neighbour = ped
		_place = p
		stats["yard"] += 1
		return


func _free_neighbour(move: bool) -> void:
	var ped := neighbour
	neighbour = null
	ped.remove_meta("feel")
	if move:
		# Der Hof liegt nicht im Netz der Stadt: Wer hier stand, taucht auf dem nächsten Gehweg wieder auf (der Spieler ist weit weg)
		_move(ped, NavPoints.closest(game.peds.region.get_world_3d().navigation_map, ped.global_position))
		ped.state = Pedestrian.State.PAUSE
		ped.state_time = 0.0


func reset_state() -> void:
	if neighbour != null and is_instance_valid(neighbour):
		_free_neighbour(true)
	neighbour = null
	_alone = 0.0
