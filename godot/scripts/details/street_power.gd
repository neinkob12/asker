extends Node3D
## Wasser und Strom am Straßenrand (Auftrag 67, docs/details.md):
##   Hydrant    reißt er ab (`pole_broken` aus `obstacles`), schießt eine Fontäne hoch (`fountain.gd`)
##   Laternen   lassen sich ausschießen; reißt ein Auto eine ab, flackern die nächsten kurz mit
##   Kasten     ein harter Stoß an einen Schaltkasten sprüht Funken, und die Laternen der Umgebung gehen eine nach der anderen aus
## Das Dunkelschalten macht `ObstaclePoles.smash_lamp`; repariert wird wie bei den Masten, wenn man weit weg ist.

const B := preload("res://scripts/details/street_balance.gd")

var fountains: Array[HydrantFountain] = []
var stats := {"fountains": 0, "shot_out": 0, "blackouts": 0, "pushed": 0}
var _sys: DetailsSystem
var _wind := Vector2.ZERO
var _boxes: Array[Vector3] = []          # Schaltkästen
var _dead_boxes := {}                    # Nummer → true
var _sparking: Array = []                # {at, left, next}
var _queue: Array = []                   # Laternen, die noch ausgehen: [Zeit, Eintrag]
var _flicker: Array = []                 # {light, base, left}
var _t := 0.0


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	var world: Node = sys.game.get("world")
	if world != null and world.get("placement") is Dictionary:
		for p: Dictionary in (world.get("placement") as Dictionary).get("props", []):
			if p["model"] == "cabinet":
				_boxes.append(WorldBuilder.at(p["x"], p["y"], float(p.get("h", WorldBuilder.CURB))))
	Events.on("pole_broken", _on_pole)
	Events.on("weapon_fired", _on_fired)
	Events.on("vehicle_crashed", _on_crashed)
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("pole_broken", _on_pole)
	Events.off("weapon_fired", _on_fired)
	Events.off("vehicle_crashed", _on_crashed)
	Events.off("weather_changed", _on_weather)


func _masts() -> ObstaclePoles:
	var o: Variant = (_sys.game.get("systems") as Dictionary).get("obstacles")
	return o.get("masts") as ObstaclePoles if o != null else null


func _on_weather(d: Dictionary) -> void:
	_wind = Vector2(0.8, 0.35) * float(d.get("wind", 0.0))


# ------------------------------------------------------------------------------------------------------ Hydrant

func _on_pole(d: Dictionary) -> void:
	var at: Vector3 = d["pos"]
	if String(d["kind"]) == "hydrant":
		burst(at)
	elif String(d["kind"]) == "lantern":
		_shake_lamps(at)


## Eine Fontäne an dieser Stelle (Bodenhöhe).
func burst(at: Vector3) -> HydrantFountain:
	while fountains.size() >= B.FOUNTAINS:
		(fountains.pop_front() as Node).queue_free()
	var f := HydrantFountain.new()
	add_child(f)
	f.setup(at, int(absf(at.x * 13.0 + at.z * 7.0)))
	fountains.append(f)
	stats["fountains"] += 1
	return f


func _physics_process(_delta: float) -> void:
	for f in fountains:
		if f.pressure > 0.1 and f.global_position.distance_to(_sys.player_pos()) < 90.0:
			stats["pushed"] += f.push(get_world_3d().direct_space_state)


# ------------------------------------------------------------------------------------------------------ Laternen

## Trifft der Schuss die Lampe einer Laterne? Die Masten haben oben keinen Körper, deshalb wird der Abstand des Strahls gerechnet.
func _on_fired(d: Dictionary) -> void:
	var dir: Vector3 = d.get("dir", Vector3.ZERO)
	var masts := _masts()
	if masts == null or bool(d.get("silent", false)) and String(d.get("weapon", "")) == "" or dir.length() < 0.5:
		return
	var from: Vector3 = d["pos"]
	dir = dir.normalized()
	var best := {}
	var best_t := INF
	for p: Dictionary in lanterns(from, B.LAMP_RANGE):
		var head: Vector3 = (p["xf"] as Transform3D) * WorldBuilder.LAMP_HEAD
		var t := (head - from).dot(dir)
		if t > 0.5 and t < best_t and (from + dir * t).distance_to(head) < B.LAMP_AIM:
			best = p
			best_t = t
	if best.is_empty():
		return
	var head: Vector3 = (best["xf"] as Transform3D) * WorldBuilder.LAMP_HEAD
	var ray := PhysicsRayQueryParameters3D.create(from, head - dir * 0.4, 1 | 4)
	var player: Node = _sys.game.get("player")
	if player is CollisionObject3D:
		ray.exclude = [(player as CollisionObject3D).get_rid()]
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and masts.smash_lamp(best):
		stats["shot_out"] += 1


## Laternen um einen Punkt (Einträge von `ObstaclePoles`).
func lanterns(at: Vector3, radius: float) -> Array:
	var out: Array = []
	var masts := _masts()
	if masts == null:
		return out
	var r := ceili(radius / 16.0)
	var c := ObstaclePoles.cell(at)
	for x in range(c.x - r, c.x + r + 1):
		for z in range(c.y - r, c.y + r + 1):
			for p: Dictionary in masts.cells.get(Vector2i(x, z), []):
				if p["kind"] == "lantern" and not p["down"] and (p["pos"] as Vector3).distance_to(at) < radius:
					out.append(p)
	return out


## Reißt eine Laterne ab, zuckt das Licht der nächsten.
func _shake_lamps(at: Vector3) -> void:
	var world: Node = _sys.game.get("world")
	var budget: Object = world.get("lamp_budget") if world != null else null
	if budget == null:
		return
	var near: Array = (budget.get("lamps") as Array).filter(func(l: Dictionary) -> bool: return is_instance_valid(l["light"]) and (l["pos"] as Vector3).distance_to(at) < B.NEIGHBOUR_RADIUS)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).distance_to(at) < (b["pos"] as Vector3).distance_to(at))
	for l: Dictionary in near.slice(1, 1 + B.NEIGHBOURS):
		_flicker.append({"light": l["light"], "left": B.NEIGHBOUR_TIME, "phase": fmod((l["pos"] as Vector3).x, 7.0)})


# ------------------------------------------------------------------------------------------------------ Schaltkasten

func _on_crashed(d: Dictionary) -> void:
	if float(d.get("severity", 0.0)) < B.BOX_SEVERITY:
		return
	var at: Vector3 = d["pos"]
	for i in _boxes.size():
		if not _dead_boxes.has(i) and Vector2(_boxes[i].x - at.x, _boxes[i].z - at.z).length() < B.BOX_REACH:
			blow_box(i)


## Kurzschluss im Kasten `i`.
func blow_box(i: int) -> void:
	_dead_boxes[i] = true
	stats["blackouts"] += 1
	_sparking.append({"at": _boxes[i] + Vector3(0, 0.7, 0), "left": B.BOX_SPARKS, "next": 0.0})
	var list := lanterns(_boxes[i], B.BLACKOUT_RADIUS)
	var at := _boxes[i]
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).distance_to(at) < (b["pos"] as Vector3).distance_to(at))
	for k in mini(list.size(), B.BLACKOUT_MAX):
		_queue.append([_t + 0.4 + k * B.BLACKOUT_STEP, list[k]])


# ------------------------------------------------------------------------------------------------------ Takt

func tick(delta: float) -> void:
	_t += delta
	for f in fountains:
		f.tick(delta, _wind)
		f.wash(delta, _sys.player_pos())
	if not fountains.is_empty() and fountains[0].done:
		(fountains.pop_front() as Node).queue_free()
	if not _queue.is_empty() and float(_queue[0][0]) <= _t:
		var masts := _masts()
		if masts != null:
			masts.smash_lamp(_queue[0][1], false)
		_queue.pop_front()
	for s: Dictionary in _sparking:
		s["left"] = float(s["left"]) - delta
		s["next"] = float(s["next"]) - delta
		if float(s["next"]) <= 0.0:
			var share := float(s["left"]) / B.BOX_SPARKS
			s["next"] = lerpf(0.9, 0.12, share) * randf_range(0.5, 1.5)
			var masts := _masts()
			if masts != null:
				masts.fx.buzz(s["at"], 0.6 + 0.9 * share)
	if not _sparking.is_empty() and float(_sparking[0]["left"]) <= 0.0:
		_sparking.pop_front()
	for e: Dictionary in _flicker:
		e["left"] = float(e["left"]) - delta
		if is_instance_valid(e["light"]):
			var light: OmniLight3D = e["light"]
			var dark := float(e["left"]) > 0.0 and sin(_t * 43.0 + float(e["phase"])) + sin(_t * 71.0 + float(e["phase"]) * 3.0) > 0.2
			var key := 0 if dark else 0xFFFFFFFF
			if light.light_cull_mask != key:
				light.light_cull_mask = key
	if not _flicker.is_empty() and float(_flicker[0]["left"]) <= 0.0:
		_flicker = _flicker.filter(func(e: Dictionary) -> bool: return float(e["left"]) > 0.0)


func clear() -> void:
	for f in fountains:
		f.queue_free()
	fountains.clear()
	_queue.clear()
	_sparking.clear()
	_dead_boxes.clear()
	for e: Dictionary in _flicker:
		if is_instance_valid(e["light"]):
			(e["light"] as OmniLight3D).light_cull_mask = 0xFFFFFFFF
	_flicker.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Wasserfontäne hier", func() -> String:
		var pl: Node3D = _sys.game.get("player")
		var at := _sys.player_pos() - pl.global_basis.z * 5.0
		burst(Vector3(at.x, at.y, at.z))
		return "Wasser marsch")
	add.call("Details", "Strom aus", func() -> String:
		var n := 0
		for p: Dictionary in lanterns(_sys.player_pos(), B.BLACKOUT_RADIUS).slice(0, B.BLACKOUT_MAX):
			_queue.append([_t + n * B.BLACKOUT_STEP, p])
			n += 1
		return "%d Laternen gehen aus" % n)
