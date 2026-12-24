class_name WorkJob
extends RefCounted
## Arbeit mit echten Handgriffen für alle Dienste (Auftrag 69). Die Figuren führt `RescueActor` aus Auftrag 66 (hingehen, greifen, tragen, Hände per
## Zwei-Knochen-Rechnung am Ding); dieses Objekt gibt ihm die Orte, Griffe und Dinge dazu. Schritte sind dieselben Daten wie in `rescue_tasks.gd`:
##   {"do": "go", "at": Platz} · {"do": "act", "time": s, "hands": {…}} · {"do": "take"/"put", "prop": …} · {"do": "hold", "thing": …, "to": …} · {"do": "call", "what": …}
## Plätze, Griffe und Rufe sind hier Funktionen: `spots[n] = func() -> Dictionary {at, yaw}`, `grips[n] = func(actor) -> Dictionary {at, style}`.

const RB := preload("res://scripts/rescue/rescue_balance.gd")
const Job := preload("res://scripts/rescue/rescue_job.gd")

var sys: BetriebSystem
var world: Node3D                        # für Physik und Wegenetz
var crew: Array[RescueActor] = []
var spots := {}
var grips := {}
var calls := {}
var props := {}                          # Name -> Node3D
var prop_grips := {}                     # Name -> Vector3 (Griff im Raum des Dings)
var prop_turns := {}                     # Name -> Basis
var places := {}                         # Name -> Callable -> Transform3D
var gauges := {}                         # Ding -> Callable -> float (gemessener Stand) ; sonst `things`
var things := {}
var on_thing := {}                       # Ding -> Callable(Wert)
var car_xf := Transform3D(Basis.IDENTITY, Vector3(0, -500, 0))      # Wagen, um den man herumgeht
var hl := 0.0
var hw := 0.0
var aborted := ""
var rides := {}                          # RescueActor -> Dictionary: steht auf etwas, das sich bewegt (`ride`)
var hauls := {}                          # RescueActor -> Dictionary: geschobenes Ding (`haul`)
# was `RescueActor` sonst noch anspricht
var fire: Object = null
var pressing := false
var pushed := 0.0


func hire(kind: String, at: Vector3, yaw := 0.0) -> RescueActor:
	var ped := sys.staff.staff(kind, at)
	ped.face(yaw)
	ped.stand_still(false)
	var a := RescueActor.new()
	crew.append(a)
	a.setup(self, ped, ["a", "b", "c", "d"][crew.size() - 1])
	return a


## Übernimmt eine Figur, die es schon gibt.
func adopt(ped: Pedestrian) -> RescueActor:
	var a := RescueActor.new()
	crew.append(a)
	a.setup(self, ped, ["a", "b", "c", "d"][crew.size() - 1])
	return a


func fire_all() -> void:
	for a in crew:
		dismiss(a)
	crew.clear()


func dismiss(a: RescueActor) -> void:
	drop_haul(a)
	var ped := a.ped
	a.release()
	if is_instance_valid(ped):
		for n: Node in ped.get_meta("work_props", []):
			if is_instance_valid(n):
				n.queue_free()
		if ped.has_meta("work_props"):
			ped.remove_meta("work_props")
		a.pose.carry.clear()


# ------------------------------------------------------------------------------------------------------ Schieben und Ziehen

## `a` nimmt ein Ding auf Rädern in beide Hände: {node, ahead, lean, axle: Vector3, hands: [links, rechts], loop}. Es fährt vor ihm her und kippt an.
func haul(a: RescueActor, h: Dictionary) -> void:
	h["from"] = (h["node"] as Node3D).global_transform
	h["k"] = -0.7 if h.has("up") else 0.0          # erst greifen die Hände zu, dann hebt er
	h["tilt"] = 0.0
	hauls[a] = h


func drop_haul(a: RescueActor) -> Dictionary:
	var h: Dictionary = hauls.get(a, {})
	hauls.erase(a)
	if not h.is_empty():
		a.pose.free_hands()
		var s: Variant = h.get("sound")
		if s != null and is_instance_valid(s):
			(s as Node).queue_free()
	return h


func tick_hauls(delta: float) -> void:
	for a: RescueActor in hauls:
		var h: Dictionary = hauls[a]
		if not a.ok() or not is_instance_valid(h["node"]):
			continue
		var node: Node3D = h["node"]
		if a.ped.global_position.y > float(h.get("y", -INF)) + 0.12:     # gestiegen: Bordstein, oder die Physik hat ihn auf ein Hindernis gehoben
			var low := ground(a.ped.global_position + Vector3.DOWN * 0.7)
			if a.ped.global_position.y > low + 0.3:
				a.ped.global_position.y = low
				a.ped.velocity.y = 0.0
		h["y"] = a.ped.global_position.y
		var speed: float = a.ped.speed_now
		h["k"] = minf(float(h["k"]) + delta / 0.55, 1.0)
		h["tilt"] = move_toward(float(h["tilt"]), float(h["lean"]) if speed > 0.25 or float(h["k"]) < 1.0 else float(h["lean"]) * 0.35, delta * 1.6)
		var want := haul_at(a, h)
		var k := PoseLib.smooth01(float(h["k"]))
		node.global_transform = (h["from"] as Transform3D).interpolate_with(want, k) if k < 1.0 else want
		var f := Basis(Vector3.UP, a.ped.look_yaw)
		var hands: Array = h["hands"]
		for i in 2:
			var side: String = ["L", "R"][i]
			var out := f.x * (1.0 if i == 0 else -1.0)
			if h.has("up"):                                  # Kiste vor dem Bauch: Handflächen seitlich dagegen
				a.pose.hold(side, "haul", node.global_transform * (hands[i] as Vector3), (-out + Vector3.UP * 0.35).normalized(), (f.z + Vector3.DOWN * 0.2).normalized(), 0.3)
				continue
			a.pose.hold(side, "haul", node.global_transform * (hands[i] as Vector3), (Vector3.DOWN + f.z * 0.3).normalized(), (f.z - out * 0.15 + Vector3.DOWN * 0.4).normalized(), 0.95)
		var s: Variant = h.get("sound")
		if s != null and is_instance_valid(s):
			(s as AudioStreamPlayer3D).volume_db = lerpf(-50.0, float(h.get("db", -9.0)), clampf(speed / 1.2, 0.0, 1.0))


## `a` steht auf etwas, das sich bewegt: {frame: Callable -> Transform3D, at, to: Vector3 (im Raum von frame), speed, yaw}. Seine Schritte laufen weiter.
func ride(a: RescueActor, r: Dictionary) -> void:
	rides[a] = r


func tick_rides(delta: float) -> void:
	for a: RescueActor in rides.keys():
		var r: Dictionary = rides[a]
		if not a.ok():
			rides.erase(a)
			continue
		var frame: Transform3D = (r["frame"] as Callable).call()
		r["at"] = (r["at"] as Vector3).move_toward(r["to"], float(r["speed"]) * delta)
		a.goal = {}
		a.ped.velocity = Vector3.ZERO
		a.ped.global_position = frame * (r["at"] as Vector3)
		a.ped.face(frame.basis.get_euler().y + float(r["yaw"]))


func ridden(a: RescueActor) -> bool:
	return not rides.has(a) or (rides[a]["at"] as Vector3).distance_to(rides[a]["to"]) < 0.02


func haul_at(a: RescueActor, h: Dictionary) -> Transform3D:
	var f := Basis(Vector3.UP, a.ped.look_yaw)
	var at := a.ped.global_position + f.z * float(h["ahead"])
	at.y = ground(at) + float(h.get("up", 0.0)) if not h.has("floor") else (h["floor"] as Callable).call()
	if not h.has("floor") and not h.has("up"):          # auf der Bordsteinkante höchstens so viel höher oder tiefer, wie die Arme reichen
		at.y = clampf(at.y, a.ped.global_position.y - 0.08, a.ped.global_position.y + 0.06)
	var axle: Vector3 = h["axle"]
	return Transform3D(f * Basis(h.get("turn", Basis.IDENTITY)), at) * Transform3D(Basis.IDENTITY, axle) * Transform3D(Basis(Vector3.RIGHT, -float(h["tilt"])), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -axle)


# ------------------------------------------------------------------------------------------------------ Was `RescueActor` fragt

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func prop(n: String) -> Node3D:
	var p: Variant = props.get(n)
	return p if p != null and is_instance_valid(p) else null


func prop_grip(n: String) -> Vector3:
	return prop_grips.get(n, Vector3.ZERO)


func prop_turn(n: String) -> Basis:
	return prop_turns.get(n, Basis.IDENTITY)


func spot(n: String) -> Dictionary:
	return (spots[n] as Callable).call()


func grip(n: String, who: RescueActor) -> Dictionary:
	if n.begins_with("prop:"):
		var p := prop(n.substr(5))
		return {"at": p.global_transform * prop_grip(n.substr(5)) if p != null else who.ped.global_position + Vector3.UP, "style": "handle"}
	return (grips[n] as Callable).call(who)


func place(n: String) -> Transform3D:
	return (places[n] as Callable).call()


func lifted(n: String) -> void:
	(props[n] as Node3D).visible = true


func settle_prop(n: String, xf: Transform3D) -> void:
	var p := prop(n)
	if p != null:
		p.global_transform = xf


func value(thing: String) -> float:
	return float((gauges[thing] as Callable).call()) if gauges.has(thing) else float(things.get(thing, 0.0))


func moving(thing: String) -> bool:
	return things.has("t_" + thing)


func force(thing: String, to: float) -> void:
	things.erase("t_" + thing)
	things.erase("f_" + thing)
	_set_thing(thing, to)


func _set_thing(thing: String, v: float) -> void:
	things[thing] = v
	if on_thing.has(thing):
		(on_thing[thing] as Callable).call(v)


func advance(thing: String, to: float, secs: float, delta: float) -> void:
	var key := "t_" + thing
	if not things.has(key):
		things[key] = 0.0
		things["f_" + thing] = value(thing)
	things[key] = float(things[key]) + delta / maxf(secs, 0.05)
	if float(things[key]) >= 1.0:
		force(thing, to)
	else:
		_set_thing(thing, lerpf(float(things["f_" + thing]), to, PoseLib.smooth01(float(things[key]))))


func partner_ready(_me: RescueActor, _thing: String, _waited: float) -> bool:
	return true


func way_time() -> float:
	return 0.0


func press_wave() -> float:
	return 0.0


func note_grip(_role: String, _n: String, _err: float) -> void:
	pass


func missed(_a: RescueActor) -> void:
	pass


## `RescueActor` ruft das mit „weg“, wenn jemand weit vor seinem Platz hängen bleibt: Dreimal darf er sich noch durchdrängeln.
func abort(why: String) -> void:
	if why == "weg":
		for a in crew:
			if a.ok() and a.step().get("do", "") == "go" and (a.t > RB.GO_TIMEOUT or a._shoved > RB.STUCK_FAR) and int(a.ped.get_meta("work_push", 0)) < 3:
				a.ped.set_meta("work_push", int(a.ped.get_meta("work_push", 0)) + 1)
				a.t = 0.0
				a._shoved = 0.0
				a._ghost = 3.0
				return
	aborted = why


func call_event(what: String, who: RescueActor) -> void:
	(calls[what] as Callable).call(who)


func ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -0.8, 0), 1)
	var h := world.get_world_3d().direct_space_state.intersect_ray(q)
	return float(h["position"].y) if not h.is_empty() else p.y


func stand_free(at: Vector3) -> bool:
	var l := car_xf.affine_inverse() * at
	if absf(l.x) < hw + 0.2 and absf(l.z) < hl + 0.2:
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 1.0, 0.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
	q.collision_mask = 1 | 4
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array([from])
	var inv := car_xf.affine_inverse()
	if flat(from, to) > 4.0:
		var map := world.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			var p := NavigationServer3D.map_get_path(map, from, to, true, Pedestrian.NAV_ALL)
			if p.size() > 1 and flat(p[p.size() - 1], to) < 2.5:
				for k in range(1, p.size() - 1):
					var l := inv * p[k]
					if absf(l.x) > hw + RB.CAR_GAP or absf(l.z) > hl + RB.CAR_GAP:
						pts.append(p[k])
	pts.append(to)
	var out := PackedVector3Array([pts[0]])
	for k in pts.size() - 1:
		for c: Vector3 in _around(out[out.size() - 1], pts[k + 1]):
			out.append(c)
		out.append(pts[k + 1])
	return out


## Ecken, um die man gehen muss, damit die Strecke nicht durch den Wagen führt (wie `RescueJob._around`)
func _around(a: Vector3, b: Vector3) -> Array:
	var inv := car_xf.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var hx := hw + RB.CAR_GAP
	var hz := hl + RB.CAR_GAP
	var pa := Vector2(la.x, la.z)
	var pb := Vector2(lb.x, lb.z)
	if hl <= 0.0 or not Job._cuts(pa, pb, hx - 0.12, hz - 0.12):
		return []
	var corners: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var best: Array = []
	var cost := INF
	for i in 4:
		for dir: int in [1, -1]:
			var chain: Array[Vector2] = []
			for n in 3:
				chain.append(corners[posmod(i + dir * n, 4)])
				var l := pa.distance_to(chain[0]) + chain[-1].distance_to(pb)
				for k in chain.size() - 1:
					l += chain[k].distance_to(chain[k + 1])
				if l < cost and not Job._cuts(pa, chain[0], hx - 0.12, hz - 0.12) and not Job._cuts(chain[-1], pb, hx - 0.12, hz - 0.12):
					cost = l
					best = chain.duplicate()
	return best.map(func(p: Vector2) -> Vector3: return car_xf * Vector3(p.x, 0, p.y))
