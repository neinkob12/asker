class_name PhysicsCheats
extends RefCounted
## Testmenü-Einträge der Physik (Auftrag 55, Gruppe „Physik“): Autos, Unfälle, Totalschaden, Gegenstände, Sturz, Wegschleudern.
## `main.gd` ruft `register(game)` einmal auf; die Einträge hängen sich über das Ereignis `cheats_collect` ein (docs/testmenue.md).
## Nichts davon gehört ins fertige Spiel, es ist nur zum Ausprobieren.

const MAP_LIMIT := WorldArea.FAR         # jenseits davon liegt ein Ladeninnenraum (weit abseits der Karte): dort nichts erzeugen

static var _model_index := 0
static var _last_car: Node = null


static func register(game: Node) -> void:
	var ref: WeakRef = weakref(game)                     # nicht `game` selbst: nach einem Neuladen hält die Lambda sonst ein gelöschtes Objekt fest
	Events.on("cheats_collect", func(d: Dictionary) -> void: _collect(ref.get_ref() as Node, d))


static func _collect(game: Node, d: Dictionary) -> void:
	if not is_instance_valid(game):
		return   # ein früheres Spiel (Prüfläufe starten mehrere nacheinander): sein Eintrag hängt noch am Ereignis
	var add: Callable = d["add"]
	add.call("Physik", "Auto vor dir erzeugen", func() -> String: return spawn_car(game))
	add.call("Physik", "Auto: schwer beschädigen (55)", func() -> String: return hurt_car(game, 55.0))
	add.call("Physik", "Totalschaden-Test (Brand, Explosion)", func() -> String: return total_wreck(game))
	add.call("Physik", "Reifen vorn links platzen lassen", func() -> String: return burst_tire(game))
	add.call("Physik", "Kistenstapel vor dir", func() -> String: return crate_stack(game))
	add.call("Physik", "Nächsten Passanten wegschleudern", func() -> String: return fling_ped(game))
	add.call("Physik", "Sturz-Test (aus 6 m fallen)", func() -> String: return drop_player(game, 6.0))


## Leer, wenn der Test jetzt geht; sonst der Grund (im Laden, in einer Blende).
static func _blocked(game: Node) -> String:
	var p: Vector3 = game.player_pos()
	if maxf(absf(p.x), absf(p.z)) > MAP_LIMIT:
		return "Geh erst aus dem Laden"
	if game.busy_scene:
		return "Gerade nicht möglich"
	return ""


static func _ahead(game: Node, dist: float) -> Vector3:
	var p: Vector3 = game.player_pos()
	var fwd: Vector3 = -(game.player as Node3D).global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var pos := p + fwd * dist
	var space: PhysicsDirectSpaceState3D = (game as Node3D).get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 6, 0), pos + Vector3(0, -6, 0), 1))
	if not hit.is_empty():
		pos.y = (hit["position"] as Vector3).y
	return pos


static func spawn_car(game: Node) -> String:
	var why := _blocked(game)
	if why != "":
		_last_car = null
		return why
	var model: String = CarModels.NAMES[_model_index % CarModels.NAMES.size()]
	_model_index += 1
	var pos := _ahead(game, 8.0)
	var xf := Transform3D(Basis(Vector3.UP, (game.player as Node3D).rotation.y), pos)
	_last_car = game.spawn_vehicle(model, Color.from_hsv(fmod(_model_index * 0.137, 1.0), 0.55, 0.7), xf)
	return "Auto steht vor dir (%s)" % model


static func _target_car(game: Node) -> Node:
	if game.current_vehicle != null:
		return game.current_vehicle
	if _last_car != null and is_instance_valid(_last_car):
		return _last_car
	return null


static func hurt_car(game: Node, amount: float) -> String:
	var v := _target_car(game)
	if v == null:
		return "Kein Auto da (erst „Auto vor dir erzeugen“)"
	v.apply_damage(amount, Vector3(0, 0.6, -v.size.z * 0.4))
	return "Auto beschädigt (%d von 100)" % int(v.damage)


static func total_wreck(game: Node) -> String:
	var v := _target_car(game)
	if v == null:
		v = spawn_car_node(game)
	if v == null:
		return "Kein Auto da (%s)" % _blocked(game)
	v.apply_damage(100.0, Vector3(0, 0.6, -v.size.z * 0.4))
	return "Totalschaden: in %.0f s brennt es, nach %.0f s knallt es vielleicht" % [PhysicsBalance.FIRE_DELAY, PhysicsBalance.FIRE_DELAY + PhysicsBalance.EXPLODE_DELAY]


static func spawn_car_node(game: Node) -> Node:
	spawn_car(game)
	return _last_car


static func burst_tire(game: Node) -> String:
	var v := _target_car(game)
	if v == null:
		return "Kein Auto da (erst „Auto vor dir erzeugen“)"
	CarFx.burst_tire(v, 0)
	return "Reifen vorn links ist platt"


static func crate_stack(game: Node) -> String:
	var props: Node = game.physprops
	if props == null:
		return "Keine Gegenstände in dieser Welt"
	var why := _blocked(game)
	if why != "":
		return why
	var pos := _ahead(game, 5.0)
	for k in 4:
		var xf := Transform3D(Basis(Vector3.UP, 0.13 * float(k)), pos + Vector3(0, 0.31 * k + 0.02, 0))
		props.make_body("crate", xf)
	return "Vier Kisten gestapelt"


static func fling_ped(game: Node) -> String:
	var best: Node3D = null
	var best_d := 40.0
	var p: Vector3 = game.player_pos()
	for n in game.get_tree().get_nodes_in_group("pedestrians"):
		var q := n as Node3D
		if q == null or not q.has_method("start_ragdoll"):
			continue
		var dd := q.global_position.distance_to(p)
		if dd < best_d:
			best_d = dd
			best = q
	if best == null:
		return "Kein Passant in der Nähe"
	var dir := (best.global_position - p)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	Ragdoll.apply_impact(best, dir * 9.0 + Vector3(0, 2.0, 0), best.global_position + Vector3(0, 0.9, 0))
	return "Passant weggeschleudert"


static func drop_player(game: Node, height: float) -> String:
	if game.current_vehicle != null:
		return "Erst aussteigen"
	var why := _blocked(game)
	if why != "":
		return why
	(game.player as Node3D).global_position += Vector3(0, height, 0)
	return "Du fällst aus %.0f m" % height
