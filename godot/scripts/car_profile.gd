class_name CarProfile
extends RefCounted
## Grobe Form eines Autos aus seinem Netz (Klettern): Höhe über die Länge, daraus wenige Kästen für Haube, Scheibe, Dach und Heck. Geparkte
## Autos und der Verkehr haben sonst einen einzigen Kasten in Dachhöhe; wer auf die Haube steigt, stünde in der Luft. Verfeinert wird ein
## Körper erst, wenn der Spieler neben ihm steht (`refine`), und nur einmal.

const SLICES := 24
const STEP := 0.17                 # Stufen darunter werden ein Kasten
const META := "car_profile"

static var _cache := {}


## {"z0", "dz", "top": je Scheibe die Höhe, "half": halbe Breite dort oben, "box": AABB}
static func of(model: String) -> Dictionary:
	if _cache.has(model):
		return _cache[model]
	var mesh: ArrayMesh = CarModels.merged(model)
	var bb := mesh.get_aabb()
	var top := PackedFloat32Array()
	var half := PackedFloat32Array()
	top.resize(SLICES)
	half.resize(SLICES)
	var dz := bb.size.z / SLICES
	var verts := PackedVector3Array()
	for s in mesh.get_surface_count():
		verts.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	for v in verts:
		if absf(v.x) < bb.size.x * 0.34:
			var k := clampi(floori((v.z - bb.position.z) / dz), 0, SLICES - 1)
			top[k] = maxf(top[k], v.y)
	for k in SLICES:                 # Scheiben ohne Ecken (lange Dreiecke) erben die Höhe daneben
		if top[k] < 0.3:
			top[k] = top[k - 1] if k > 0 else bb.size.y * 0.5
	for v in verts:
		var k := clampi(floori((v.z - bb.position.z) / dz), 0, SLICES - 1)
		if v.y > top[k] - 0.1:
			half[k] = maxf(half[k], absf(v.x))
	for k in SLICES:
		half[k] = clampf(half[k], bb.size.x * 0.3, bb.size.x * 0.49)
	_cache[model] = {"z0": bb.position.z, "dz": dz, "top": top, "half": half, "box": bb}
	return _cache[model]


## Kästen [Mitte, Größe] im Raum des Netzes: unten der Rumpf in voller Breite, darüber Haube, Scheiben und Dach.
static func boxes(model: String) -> Array:
	var p := of(model)
	var bb: AABB = p["box"]
	var top: PackedFloat32Array = p["top"]
	var half: PackedFloat32Array = p["half"]
	var belt := INF
	for t in top:
		belt = minf(belt, t)
	belt = minf(belt, 1.0)
	var y0 := 0.18
	var out: Array = [[Vector3(bb.get_center().x, (y0 + belt) * 0.5, bb.get_center().z), Vector3(bb.size.x * 0.96, belt - y0, bb.size.z)]]
	var k := 0
	while k < SLICES:
		var a := k
		var lo := top[k]
		var hi := top[k]
		var w := half[k]
		while k + 1 < SLICES and maxf(hi, top[k + 1]) - minf(lo, top[k + 1]) <= STEP:
			k += 1
			lo = minf(lo, top[k])
			hi = maxf(hi, top[k])
			w = maxf(w, half[k])
		k += 1
		var h := lerpf(lo, hi, 0.6)
		if h - belt > 0.03:
			var z0 := float(p["z0"]) + a * float(p["dz"])
			var z1 := float(p["z0"]) + k * float(p["dz"])
			out.append([Vector3(0.0, (belt + h) * 0.5, (z0 + z1) * 0.5), Vector3(w * 2.0, h - belt, z1 - z0)])
	return out


## Sichtbare Höhe des Blechs an einer Stelle (Raum des Netzes).
static func height_at(model: String, z: float) -> float:
	var p := of(model)
	return (p["top"] as PackedFloat32Array)[clampi(floori((z - float(p["z0"])) / float(p["dz"])), 0, SLICES - 1)]


## Modell eines Autos in der Welt, "" wenn es keins ist.
static func model_of(body: Object) -> String:
	if body == null or not is_instance_valid(body):
		return ""
	if body.has_meta("parked_car"):
		return String((body.get_meta("parked_car") as Dictionary)["model"])
	if body is Node and (body as Node).is_in_group("traffic_vehicles"):
		var veh: Variant = body.get("veh")
		if veh is Object and String(veh.get("kind")) not in ["bike", "scooter", "motorbike", "bus"]:
			return String(veh.get("model"))
	if body is Node and (body as Node).is_in_group("vehicles") and body.get("model") != null:
		return String(body.get("model"))
	return ""


## Aus dem einen Kasten eines geparkten oder fahrenden Autos werden mehrere. Der erste bleibt derselbe Knoten (das Streaming kennt ihn).
static func refine(body: Object) -> bool:
	if body == null or not is_instance_valid(body) or not body is CollisionObject3D or body.has_meta(META) or (body as Node).is_in_group("vehicles"):
		return false
	var model := model_of(body)
	if model == "" or not CarModels.NAMES.has(model):
		return false
	body.set_meta(META, true)
	var first: CollisionShape3D = null
	for c in (body as Node).get_children():
		if c is CollisionShape3D:
			if first == null:
				first = c
			else:
				c.queue_free()                    # der Aufbau in einem Stück: Haube und Dach kommen jetzt einzeln
	if first == null:
		return false
	var n := 0
	for b: Array in boxes(model):
		var shape: Shape3D
		var trunk: Shape3D = CarOutline.trunk(model, (b[0] as Vector3).y + (b[1] as Vector3).y * 0.5) if n == 0 else null
		if trunk != null:
			shape = trunk                         # der Rumpf behält seine runden Ecken
			b[0] = Vector3.ZERO
		else:
			shape = BoxShape3D.new()
			(shape as BoxShape3D).size = b[1]
		var cs := first
		if n > 0:
			cs = CollisionShape3D.new()
		cs.shape = shape
		cs.position = b[0]
		if n > 0:
			(body as Node).add_child(cs)
		n += 1
	return true
