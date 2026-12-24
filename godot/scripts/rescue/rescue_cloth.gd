class_name RescueCloth
extends MeshInstance3D
## Tuch über einem Liegenden (Abdecktuch oder Decke auf der Trage). Die Höhe kommt aus den Knochen, wie er wirklich liegt, darum passt es in jeder
## Haltung. `spread` 0..1: Es wird von den Füßen her ausgebreitet, die vordere Kante hängt in den Händen.

const NX := 19
const NZ := 40
const HOLD := 0.34                         # m: so hoch halten die Hände die Kante
## Knochen -> [nächster Knochen, Dicke am ersten, Dicke am zweiten]
const LIMBS := [
	["DEF-hips", "DEF-spine.002", 0.125, 0.13], ["DEF-spine.002", "DEF-neck", 0.135, 0.085], ["DEF-neck", "DEF-head", 0.08, 0.125], ["DEF-head", "scheitel", 0.13, 0.145],
	["DEF-upper_arm.L", "DEF-forearm.L", 0.065, 0.055], ["DEF-forearm.L", "DEF-hand.L", 0.055, 0.045], ["DEF-hand.L", "", 0.06, 0.06],
	["DEF-upper_arm.R", "DEF-forearm.R", 0.065, 0.055], ["DEF-forearm.R", "DEF-hand.R", 0.055, 0.045], ["DEF-hand.R", "", 0.06, 0.06],
	["DEF-thigh.L", "DEF-shin.L", 0.105, 0.075], ["DEF-shin.L", "DEF-foot.L", 0.075, 0.055], ["DEF-foot.L", "DEF-toe.L", 0.07, 0.10],
	["DEF-thigh.R", "DEF-shin.R", 0.105, 0.075], ["DEF-shin.R", "DEF-foot.R", 0.075, 0.055], ["DEF-foot.R", "DEF-toe.R", 0.07, 0.10],
]

var half := 0.47                           # halbe Breite
var z0 := -1.08                            # Kopfende
var z1 := 1.0
var floor_y := 0.004                       # Höhe der Unterlage im eigenen Raum
var _h := PackedFloat32Array()
var _shown := -1.0


## `bones` Name -> Lage im Raum des Tuchs (Kopf bei −Z, Boden bei 0)
func drape(bones: Dictionary) -> void:
	_h.resize(NX * NZ)
	_shown = -1.0
	for i in NX:
		for k in NZ:
			var x := lerpf(-half, half, float(i) / (NX - 1))
			var z := lerpf(z0, z1, float(k) / (NZ - 1))
			var top := floor_y
			for l: Array in LIMBS:
				if not bones.has(l[0]):
					continue
				var a: Vector3 = bones[l[0]]
				var b: Vector3 = bones.get(l[1], a)
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var t := clampf(Vector2(x - a.x, z - a.z).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var c := a.lerp(b, t)
				var r := lerpf(l[2], l[3], t) + 0.032
				var d := Vector2(x - c.x, z - c.z).length()
				if d < r:
					top = maxf(top, c.y + sqrt(r * r - d * d))
			_h[i * NZ + k] = top
	# Stoff spannt: jeder Punkt liegt wenigstens so hoch wie das Mittel seiner Nachbarn, nur an den Rändern fällt er
	for turn in 7:
		var was := _h.duplicate()
		for i in range(1, NX - 1):
			for k in range(1, NZ - 1):
				var n := i * NZ + k
				_h[n] = maxf(was[n], (was[n - 1] + was[n + 1] + was[n - NZ] + was[n + NZ]) * 0.25)


func height(x: float, z: float) -> float:
	var i := clampi(roundi((x + half) / (2.0 * half) * (NX - 1)), 0, NX - 1)
	return _h[i * NZ + clampi(roundi((z - z0) / (z1 - z0) * (NZ - 1)), 0, NZ - 1)]


## Vordere Kante im eigenen Raum
func edge(v: float) -> float:
	return lerpf(z1, z0, v)


func spread(v: float) -> void:
	if absf(v - _shown) < 0.004 and not (v >= 1.0 and _shown < 1.0):
		return
	_shown = v
	var p := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var front := edge(v)
	var held := 1.0 - smoothstep(0.9, 1.0, v)
	for i in NX:
		var x := lerpf(-half, half, float(i) / (NX - 1))
		for k in NZ:
			# alles vor der Kante hängt noch gerafft in den Händen
			var u := float(k) / (NZ - 1)
			var z := lerpf(front, z1, u)
			var y := height(x, z)
			y = maxf(y, lerpf(y, HOLD - 0.06 * absf(sin(x * 9.0)), held * pow(1.0 - clampf((z - front) / 0.5, 0.0, 1.0), 2.0)))
			var rim := maxf(1.0 - (half - absf(x)) / 0.12, 0.0)
			y += rim * 0.012 * (1.0 + sin(z * 23.0 + x * 5.0)) + 0.003 * sin(z * 31.0 + x * 19.0)
			p.append(Vector3(x + signf(x) * rim * 0.014 * sin(z * 14.0), y, z))
			uv.append(Vector2(float(i) / (NX - 1), u))
	for i in NX:
		for k in NZ:
			var n := i * NZ + k
			var dx := p[mini(i + 1, NX - 1) * NZ + k] - p[maxi(i - 1, 0) * NZ + k]
			var dz := p[i * NZ + mini(k + 1, NZ - 1)] - p[i * NZ + maxi(k - 1, 0)]
			nm.append(dz.cross(dx).normalized() if dz.length() > 0.0001 else Vector3.UP)
			if i > 0 and k > 0:
				ix.append_array([n - NZ - 1, n - 1, n, n - NZ - 1, n, n - NZ])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := mesh as ArrayMesh
	if m == null:
		m = ArrayMesh.new()
		mesh = m
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func paint(color: Color, rough := 0.85, metal := 0.0) -> void:
	var s := StandardMaterial3D.new()
	s.albedo_color = color
	s.roughness = rough
	s.metallic = metal
	s.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = s


## Knochen einer Figur im Raum `space`
static func bones_of(ped: Pedestrian, space: Transform3D) -> Dictionary:
	var out := {}
	var inv := space.affine_inverse()
	BodyHit.drawn(ped.skeleton, func() -> void:
		for l: Array in LIMBS:
			for n: String in [l[0], l[1]]:
				var i := ped.skeleton.find_bone(n) if n != "" else -1
				if i >= 0:
					out[n] = inv * (ped.skeleton.global_transform * ped.skeleton.get_bone_global_pose(i).origin))
	if out.has("DEF-head") and out.has("DEF-neck"):
		out["scheitel"] = (out["DEF-head"] as Vector3) + ((out["DEF-head"] as Vector3) - (out["DEF-neck"] as Vector3)).normalized() * 0.16
	return out


## Abdecktuch über `ped`, fertig ausgebreitet
static func over(ped: Pedestrian, space: Transform3D, v := 1.0) -> RescueCloth:
	var c := RescueCloth.new()
	c.name = "Tuch"
	c.paint(Color(0.80, 0.82, 0.84), 0.45, 0.25)
	c.drape(bones_of(ped, space))
	c.spread(v)
	return c
