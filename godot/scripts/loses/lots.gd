class_name LooseLots
extends Node3D
## Was vor den Läden herumsteht (Auftrag 69, `ThrowList.LOTS`): Eier und Tomaten vor dem Supermarkt, Töpfe vor dem Blumenladen, Bier vor dem Kiosk,
## Farbdosen beim Haushaltswarenladen. Fest aus Tag und Laden gewürfelt; als Körper nur in der Nähe des Spielers, was genommen oder zerbrochen
## ist, fehlt bis zum nächsten Tag. Dazu fällt hier heraus, was Kisten, Kästen und Säcke verlieren.

## Essen liegt nie auf dem Pflaster, sondern in einer flachen Klappkiste (halb hoch): Plätze darin (quer, vor), Boden der Kiste
const IN_CRATE := ["egg", "tomato", "onion", "apple", "orange", "banana", "bread", "yogurt", "milk", "pickles", "tennis"]
const CRATE_SLOTS := [Vector2(-0.16, 0.05), Vector2(0.0, 0.05), Vector2(0.16, 0.05), Vector2(-0.16, -0.08), Vector2(0.0, -0.08), Vector2(0.16, -0.08)]
const WALL_FROM := 1.3                 # m hinter dem Türpunkt beginnt, was als Hauswand gilt
const WALL_RAY := 0.15                 # m: in Höhe des Sockels. Darüber ist bei offenem Raum eine Fuge zur Scheibe (0,35 m), dort fände man keine Wand
const CRATE_FLOOR := 0.05               # m: die Ware liegt auf Papier, so sieht man sie über den Rand
const CRATE_SCALE := Vector3(1.0, 0.5, 1.0)
const B := preload("res://scripts/loses/loses_balance.gd")

var spots: Array = []                    # {id, kind, pos, yaw, look}
var live := {}                           # id → Throwable
var taken := {}                          # id → Tag
var crates := {}                         # Gruppe → MeshInstance3D
var _again := {}                         # verstellte Stelle → Zeit, ab der es noch einmal versucht wird
var closed := {}                         # Kennung des Ladens → zu (Ereignis `laden_offen` von `hausleben`; ohne das System bleibt alles draußen)
var _clock := 0.0
var spilled := 0
var _sys: Node
var _t := 0.0
var _at := 0
var _day := -1
var _planned := 0                        # so viele Läden sind für heute geplant
var _more := false
var _warm := -1                          # laufender Auftrag, -1 = fertig


func setup(sys: Node) -> void:
	_sys = sys
	_warm = PoolWait.add(_warm_models, "Ladenmodelle für lose Dinge")      # im Hintergrund, vorher liegt nichts vor den Läden
	var ev := get_node("/root/Events")
	ev.call("on", "prop_crashed", _on_crashed)
	ev.call("on", "sack_torn", _on_torn)
	ev.call("on", "laden_offen", _on_shop_open)


static func _warm_models() -> void:
	var keys := ["klappkiste"]
	for kind: String in ThrowList.ITEMS:
		var view := String(ThrowList.ITEMS[kind]["view"])
		if view.begins_with("laden:"):
			keys.append(view.get_slice(":", 1))
	LosesModels.warm_shop(keys)


func _exit_tree() -> void:
	_drop_crates(Vector3.ZERO, true)
	if _warm >= 0:
		PoolWait.done(_warm)
		_warm = -1
	var ev := get_node("/root/Events")
	ev.call("off", "prop_crashed", _on_crashed)
	ev.call("off", "sack_torn", _on_torn)
	ev.call("off", "laden_offen", _on_shop_open)


func _today() -> int:
	return int(get_node("/root/GameState").get("day"))


## Der Plan des Tages; `count` Läden je Aufruf (0 = alle), der Rest kommt in den nächsten Schritten.
func _plan(count := 0) -> void:
	if _day != _today() or count == 0:
		_day = _today()
		_planned = 0
		spots.clear()
	var systems: Variant = _sys.get("game").get("systems")
	var shops: Variant = (systems as Dictionary).get("shops") if systems is Dictionary else null
	if shops == null or not shops.has_method("all_shops"):
		return
	var r := RandomNumberGenerator.new()
	var all: Array = shops.call("all_shops")
	var to := all.size() if count == 0 else mini(_planned + count, all.size())
	var from := _planned
	_planned = to
	_more = to < all.size()
	for si in range(from, to):
		var s: Object = all[si]
		var rows: Array = ThrowList.LOTS.get(String(s.get("kind")).to_lower(), [])
		var door: Variant = s.get("door_pos")
		if rows.is_empty() or not (door is Vector3):
			continue
		var id := String(s.get("shop_id"))
		r.seed = hash([id, _day, 691])
		var face: Vector3 = s.get("facing") if s.get("facing") is Vector3 else Vector3.ZERO
		var side := 1.0 if r.randf() < 0.5 else -1.0
		var n := 0
		for row: Array in rows:
			if r.randf() > float(row[2]):
				continue
			var base := side * (1.25 + 0.62 * n + r.randf() * 0.2)
			var crate := String(row[0]) in IN_CRATE
			var out := 0.23 + r.randf() * 0.04
			for i in mini(int(row[1]), CRATE_SLOTS.size()):
				spots.append({"id": "%s:%s%d" % [id, row[0], i], "kind": row[0], "door": door, "face": face, "side": base + (0.0 if crate else i * 0.17 * side), "out": out if crate else 0.14 + r.randf() * 0.14, "crate": "%s:%s" % [id, row[0]] if crate else "", "slot": i, "yaw": r.randf() * TAU, "look": r.randi() % 5})
			n += 1
			side = -side


func step(delta: float) -> void:
	_t += delta
	_clock += delta
	if _t < 0.1:
		return
	_t = 0.0
	if _warm >= 0:
		if not WorkerThreadPool.is_task_completed(_warm):
			return
		PoolWait.done(_warm)
		_warm = -1
	if _day != _today():
		_drop_all()
		taken.clear()
		_plan(60)
	elif _more:
		_plan(60)
	if spots.is_empty():
		return
	var me := _sys.call("player_pos") as Vector3
	for id: String in live.keys():
		var t: Variant = live[id]
		if not is_instance_valid(t) or (t as Node).is_queued_for_deletion():
			live.erase(id)
			taken[id] = _day
		elif (t as Node3D).global_position.distance_squared_to(me) > B.LOT_DROP * B.LOT_DROP:
			(t as Node).queue_free()
			live.erase(id)
	_drop_crates(me)
	for shop: String in closed:
		if closed[shop] == "gleich":
			_put_away(shop, true)
	var car: Variant = _sys.get("game").get("current_vehicle")
	if car is Node3D and is_instance_valid(car):
		_ram(car)
	if live.size() >= B.LOT_MAX:
		return
	for k in mini(160, spots.size()):
		_at = (_at + 1) % spots.size()
		var s: Dictionary = spots[_at]
		if live.has(s["id"]) or taken.has(s["id"]) or float(_again.get(s["id"], 0.0)) > _clock or (s["door"] as Vector3).distance_squared_to(me) > B.LOT_RANGE * B.LOT_RANGE:
			continue
		if closed.has(String(s["id"]).get_slice(":", 0)):
			continue
		if _set_out(s):
			return                                       # höchstens einer je Durchgang
		_again[s["id"]] = _clock + 12.0                      # da steht gerade jemand oder etwas: später noch einmal


## Stellt ein Ding neben die Tür an die Hauswand. Gibt false zurück, wenn dort kein Platz ist.
func _set_out(s: Dictionary) -> bool:
	var face: Vector3 = s["face"]
	if face.length() < 0.5:
		return false
	var across := face.cross(Vector3.UP)
	var space := get_world_3d().direct_space_state
	var from: Vector3 = s["door"] + face * 0.9 + Vector3(0, 0.7, 0)
	var way := PhysicsRayQueryParameters3D.create(from, from + across * float(s["side"]), 1 | 4 | PhysProps.LAYER | 128)
	if not space.intersect_ray(way).is_empty():
		return false
	# an die Hauswand rücken: Sie liegt rund 1,74 m hinter dem Türpunkt. Was der Strahl davor trifft, ist ein Tisch oder ein Ständer
	var line: Vector3 = s["door"] + across * float(s["side"]) + Vector3(0, WALL_RAY, 0)
	var back := PhysicsRayQueryParameters3D.create(line + face * 1.0, line - face * 2.4, 1 | PhysProps.LAYER | 128)
	var wall := space.intersect_ray(back)
	if wall.is_empty() or (wall["normal"] as Vector3).dot(face) < 0.8 or ((wall["position"] as Vector3) - line).dot(face) > -WALL_FROM:
		return false
	var p := (wall["position"] as Vector3) - Vector3(0, WALL_RAY, 0) + face * float(s["out"])
	var down := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.9, 0), p + Vector3(0, -0.8, 0), 1 | PhysProps.LAYER | 128)
	var hit := space.intersect_ray(down)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.9 or (hit["position"] as Vector3).y > (s["door"] as Vector3).y + 0.3:
		return false
	# steht dort schon ein Zeitungsständer, eine Auslage, ein Schild oder jemand?
	if s["crate"] == "" or not crates.has(s["crate"]):
		var room := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.5, 0.9, 0.24) if s["crate"] != "" else Vector3(0.12, 0.9, 0.1)
		room.shape = box
		room.transform = Transform3D(Basis(across, Vector3.UP, -face), (hit["position"] as Vector3) + face * 0.07 + Vector3(0, 0.55, 0))
		room.collision_mask = 0xFFFFFFFF & ~2                     # alles außer dem Spieler
		if not space.intersect_shape(room, 1).is_empty():
			return false
	var th: Node = _sys.call("throwing")
	if th == null:
		return false
	var at := (hit["position"] as Vector3) + Vector3(0, 0.012, 0)
	if s["crate"] != "":
		_crate(s["crate"], Transform3D(Basis(across, Vector3.UP, -face), hit["position"]))
		var slot: Vector2 = CRATE_SLOTS[s["slot"]]
		at = (crates[s["crate"]] as Node3D).global_position + across * slot.x + face * slot.y + Vector3(0, CRATE_FLOOR + 0.012, 0)
	var t := Throwable.create(s["kind"], s["look"])
	t.stays = true
	t.set_meta("lot", s["id"])
	(th.get("container") as Node).add_child(t)
	t.add_collision_exception_with(th.get("sys").get("player"))
	t.global_transform = Transform3D(Basis(Vector3.UP, s["yaw"]), at)
	t.set_meta("lot_at", at)
	live[s["id"]] = t
	return true


## Ein Laden schließt auf oder zu (`laden_offen {shop, open, pos, jumped}`). Nach einem Zeitsprung wird still umgestellt.
func _on_shop_open(d: Dictionary) -> void:
	var shop := String(d.get("shop", ""))
	if bool(d.get("open", true)):
		closed.erase(shop)
		for id: String in _again.keys():
			if id.begins_with(shop + ":"):
				_again.erase(id)
		return
	closed[shop] = "gleich"
	_put_away(shop, not bool(d.get("jumped", false)))


## Über Nacht kommt die Auslage herein. Sieht der Spieler gerade hin, wartet das, bis er wegschaut. Was er bewegt hat, bleibt liegen,
## und Weggeräumtes gilt nicht als genommen: Morgens steht es wieder da.
func _put_away(shop: String, wait: bool) -> void:
	var mine := shop + ":"
	var ids := live.keys().filter(func(id: String) -> bool: return id.begins_with(mine))
	var boxes := crates.keys().filter(func(id: String) -> bool: return id.begins_with(mine))
	if wait:
		for id: String in ids:
			if is_instance_valid(live[id]) and _watched((live[id] as Node3D).global_position):
				return
		for id: String in boxes:
			if _watched((crates[id] as Node3D).global_position):
				return
	for id: String in ids:
		var t: Variant = live[id]
		if is_instance_valid(t) and (t as Node3D).global_position.distance_to((t as Node).get_meta("lot_at")) < 0.4:
			(t as Node).queue_free()
			live.erase(id)
	for id: String in boxes:
		WalkBlocks.drop("loses:" + id)
		(crates[id] as Node).queue_free()
		crates.erase(id)
	closed[shop] = "zu"


func _watched(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 30.0 and cam.is_position_in_frustum(p + Vector3(0, 0.1, 0))


func _crate(id: String, at: Transform3D) -> void:
	if crates.has(id):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = LosesModels.shop_mesh("klappkiste")
	mi.visibility_range_end = B.LOT_DROP + 6.0
	add_child(mi)
	mi.global_transform = Transform3D(at.basis.orthonormalized().scaled_local(CRATE_SCALE), at.origin)
	crates[id] = mi
	# Boden und Ränder nur für Wurfdinge und Getragenes (Ebene der `PhysProps`), Autos kennen die Ebene nicht
	var body := StaticBody3D.new()
	body.collision_layer = PhysProps.LAYER
	body.collision_mask = 0
	for w: Array in [[Vector3(0.54, 0.04, 0.38), Vector3(0, CRATE_FLOOR - 0.02, 0)], [Vector3(0.54, 0.12, 0.02), Vector3(0, 0.06, 0.18)], [Vector3(0.54, 0.12, 0.02), Vector3(0, 0.06, -0.18)],
			[Vector3(0.02, 0.12, 0.38), Vector3(0.26, 0.06, 0)], [Vector3(0.02, 0.12, 0.38), Vector3(-0.26, 0.06, 0)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[0]
		shape.shape = box
		shape.position = w[1]
		body.add_child(shape)
	add_child(body)
	body.add_collision_exception_with(_sys.get("game").get("player"))
	body.global_transform = Transform3D(at.basis.orthonormalized(), at.origin)
	mi.tree_exiting.connect(body.queue_free)
	WalkBlocks.put("loses:" + id, [WalkBlocks.from_box(mi.global_transform, mi.mesh.get_aabb())])


## Ein Auto fährt durch die Auslage: Die Kiste ist weg, was darin lag, kullert davon.
func _ram(car: Node3D) -> void:
	var v: Vector3 = car.get("linear_velocity")
	if v.length() < 2.0:
		return
	for id: String in crates.keys():
		var mi := crates[id] as Node3D
		var off := car.global_transform.affine_inverse() * mi.global_position
		if absf(off.x) > 1.25 or absf(off.z) > 2.7:
			continue
		(_sys.get("audio") as LosesAudio).play_at("plastic", mi.global_position, 2.0)
		for s: Dictionary in spots:
			if s["crate"] == id:
				var t: Variant = live.get(s["id"])
				if is_instance_valid(t):
					(t as RigidBody3D).sleeping = false
					(t as RigidBody3D).linear_velocity = v * 0.6 + Vector3(sin(float(s["yaw"])), 2.0, cos(float(s["yaw"])))
				taken[s["id"]] = _day
		WalkBlocks.drop("loses:" + id)
		mi.queue_free()
		crates.erase(id)


func _drop_crates(me: Vector3, all := false) -> void:
	for id: String in crates.keys():
		var mi := crates[id] as Node3D
		if all or mi.global_position.distance_squared_to(me) > B.LOT_DROP * B.LOT_DROP:
			WalkBlocks.drop("loses:" + id)
			mi.queue_free()
			crates.erase(id)


func _drop_all() -> void:
	_drop_crates(Vector3.ZERO, true)
	for id: String in live:
		if is_instance_valid(live[id]):
			(live[id] as Node).queue_free()
	live.clear()


func clear() -> void:
	_again.clear()
	_drop_all()
	taken.clear()
	_day = -1


func save() -> Dictionary:
	return {"day": _today(), "taken": taken.keys()}


func load_state(d: Dictionary) -> void:
	clear()
	if int(d.get("day", -1)) == _today() and d.get("taken") is Array:
		_day = _today()
		_plan()
		for id in d["taken"]:
			taken[String(id)] = _day


# ------------------------------------------------------------------------------------------------ Verschüttetes

## Eine geworfene Kiste schlägt auf: Ihr Inhalt rollt davon.
func _on_crashed(d: Dictionary) -> void:
	var row: Dictionary = ThrowList.WORLD.get(String(d.get("kind", "")), {})
	var body := d.get("body") as Node3D
	if row.is_empty() or body == null or body.has_meta("leer") or float(d.get("speed", 0.0)) < 3.0:
		return
	for kind: String in row.get("papers", []):
		_sys.call("scatter", kind, body.global_position + Vector3(0, 0.4, 0), (d["vel"] as Vector3) * 0.3 + Vector3(0, 1.5, 0), 2, 1.5)
	if not row.has("spill"):
		return
	body.set_meta("leer", true)
	spill.call_deferred(row["spill"], body.global_position, d["vel"], String(d["kind"]) == "fruitcrate", body.get_instance_id())


func spill(what: Array, at: Vector3, vel: Vector3, crate: bool, from_id := 0) -> void:
	var th: Node = _sys.call("throwing")
	if th == null:
		return
	spilled += 1
	var body := instance_from_id(from_id) as Node3D
	var n := 0
	for row: Array in what:
		for i in int(row[1]):
			var a := n * 2.4
			var t: Throwable = th.call("spawn", row[0], at + Vector3(cos(a) * 0.16, 0.18 + 0.05 * n, sin(a) * 0.16), Vector3.ZERO, n)
			if body is PhysicsBody3D:
				t.add_collision_exception_with(body)
			t.linear_velocity = Vector3(vel.x * 0.35 + cos(a) * 1.4, 1.2 + 0.25 * n, vel.z * 0.35 + sin(a) * 1.4)
			t.angular_velocity = Vector3(sin(a), 0.4, cos(a)) * 9.0
			n += 1
	if crate and body != null:                            # die Kiste ist danach leer
		for c in body.find_children("*", "MeshInstance3D", true, false):
			var fm: GDScript = load("res://scripts/finds/finds_models.gd")
			fm.call("load_all")
			(c as MeshInstance3D).mesh = fm.call("mesh_of", "crate_empty")
			(c as MeshInstance3D).material_override = null
			(c as Node3D).scale *= Vector3(1.4, 0.55, 1.3)


func _on_torn(d: Dictionary) -> void:
	for kind: String in ThrowList.WORLD["sack"]["papers"]:
		_sys.call("scatter", kind, (d["pos"] as Vector3) + Vector3(0, 0.35, 0), (d.get("vel", Vector3.ZERO) as Vector3) * 0.4 + Vector3(0, 2.2, 0), 3, 2.0)


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Lose Dinge", "Obst rollt über den Boden", func() -> String:
		var p: Node3D = _sys.get("game").get("player")
		spill([["orange", 5], ["apple", 5], ["tomato", 3]], p.global_position - p.global_transform.basis.z * 2.0 + Vector3(0, 0.8, 0), -p.global_transform.basis.z * 4.0, false)
		return "Dreizehn Früchte rollen vor dir los")
