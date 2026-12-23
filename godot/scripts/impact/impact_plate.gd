extends AnimatableBody3D
## „Blech“ (Auftrag 65): die Karosserie als fester Stoßkörper für Menschen. Sie folgt einem Fahrzeug, solange jemand davor, darauf oder
## daneben fällt, und stößt nur Ragdolls an (eigene Ebene, einseitig: der Körper prallt vom Wagen ab, die Rückwirkung rechnet `impact`).
## Haube, Scheibe, Dach und Heck kommen aus der echten Form (`CarProfile`), Bus und Unbekanntes sind ein hoher Kasten.

const LAYER := 64
const BOTTOM := 0.29                 # Unterkante des Blechs über der Straße (m)
const CHAMFER := 0.22                # so weit sind die Ecken vorn und hinten gerundet (m)

static var _shapes := {}             # Modell -> Array[ConvexPolygonShape3D]

var car: Node3D
var car_id := 0
var left := 0.0
var offset := Transform3D.IDENTITY


static func create(vehicle: Node3D, model: String, half: Vector3) -> AnimatableBody3D:
	var p: AnimatableBody3D = (load("res://scripts/impact/impact_plate.gd") as GDScript).new()
	p.name = "Blech"
	p.car = vehicle
	p.car_id = vehicle.get_instance_id()
	p.collision_layer = LAYER
	p.collision_mask = 0
	p.sync_to_physics = false
	var mat := PhysicsMaterial.new()
	mat.friction = 0.08
	p.physics_material_override = mat
	for s in shapes_of(model, half):
		var cs := CollisionShape3D.new()
		cs.shape = s
		p.add_child(cs)
	var mi: Variant = vehicle.get("body_mi")
	if mi is Node3D and model != "":
		p.offset = Transform3D(Basis.IDENTITY, (mi as Node3D).position)
	return p


## Höhe der Haubenkante vorn (oder hinten): was tiefer liegt, trifft sie zuerst.
static func edge_of(model: String, half: Vector3, front := true) -> float:
	if model == "" or not CarModels.NAMES.has(model):
		return half.y * 2.0
	var top: PackedFloat32Array = CarProfile.of(model)["top"]
	return maxf(top[1], top[2]) if front else maxf(top[top.size() - 2], top[top.size() - 3])


static func shapes_of(model: String, half: Vector3) -> Array:
	var key := model if model != "" and CarModels.NAMES.has(model) else "%.1f,%.1f,%.1f" % [half.x, half.y, half.z]
	if _shapes.has(key):
		return _shapes[key]
	var out: Array = []
	if key != model:
		out.append(_hull([[-half.z, half.x - CHAMFER, BOTTOM, half.y * 2.0], [-half.z + CHAMFER, half.x, BOTTOM, half.y * 2.0],
				[half.z - CHAMFER, half.x, BOTTOM, half.y * 2.0], [half.z, half.x - CHAMFER, BOTTOM, half.y * 2.0]]))
		_shapes[key] = out
		return out
	var pr := CarProfile.of(model)
	var top: PackedFloat32Array = pr["top"]
	var hw: PackedFloat32Array = pr["half"]
	var box: AABB = pr["box"]
	var z0: float = pr["z0"]
	var dz: float = pr["dz"]
	var n := top.size()
	var full := box.size.x * 0.48
	var roof := 0.0
	for t in top:
		roof = maxf(roof, t)
	var belt := minf(edge_of(model, half), edge_of(model, half, false))
	# Rumpf bis zur Gürtellinie: volle Breite, Ecken gerundet, die Nase oben etwas zurück
	var z1 := z0 + dz * n
	out.append(_hull([[z0, full - CHAMFER, BOTTOM + 0.1, belt - 0.12], [z0 + 0.1, full - CHAMFER * 0.6, BOTTOM, belt], [z0 + CHAMFER, full, BOTTOM, belt],
			[z1 - CHAMFER, full, BOTTOM, belt], [z1 - 0.1, full - CHAMFER * 0.6, BOTTOM, belt], [z1, full - CHAMFER, BOTTOM + 0.1, belt - 0.12]]))
	# Aufbau in Stücken, jedes für sich gewölbt: Haube, Kabine (Scheibe schräg), Heck
	var cab := belt + (roof - belt) * 0.35
	var a := 0
	while a < n and top[a] < cab:
		a += 1
	var b := n - 1
	while b > a and top[b] < cab:
		b -= 1
	for part in [[1, a], [maxi(a - 1, 0), mini(b + 1, n - 1)], [b, n - 2]]:
		var rows: Array = []
		for k in range(int(part[0]), int(part[1]) + 1):
			if top[k] > belt + 0.01:
				rows.append([z0 + dz * (k + 0.5), hw[k], belt - 0.05, top[k]])
		if rows.size() >= 2:
			out.append(_hull(rows))
	_shapes[key] = out
	return out


## Gewölbter Körper aus Querschnitten [z, halbe Breite, unten, oben].
static func _hull(rows: Array) -> ConvexPolygonShape3D:
	var pts := PackedVector3Array()
	for r in rows:
		for sx: float in [-1.0, 1.0]:
			pts.append(Vector3(sx * r[1], r[2], r[0]))
			pts.append(Vector3(sx * r[1], r[3], r[0]))
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	return s


## Lage für den nächsten Schritt der Physik (`vel` = Tempo des Wagens, 0 für Fahrzeuge, die nur gesetzt werden).
func follow(vel: Vector3, spin: Vector3, dt: float) -> void:
	var xf := car.global_transform.orthonormalized()
	if spin.length() > 0.001:
		xf.basis = Basis(spin.normalized(), spin.length() * dt) * xf.basis
	xf.origin += vel * dt
	global_transform = xf * offset
