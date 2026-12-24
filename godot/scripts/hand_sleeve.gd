class_name HandSleeve
extends RefCounted
## Ärmel der Ego-Arme aus einem Stück (Auftrag 67): Bündchen, Unterarm, Ellbogen, Oberarm und Schulter sind EIN Netz entlang einer weichen Linie
## durch Handgelenk, Ellbogen und Schulter, die hinter der Schulter zum Rumpf weiterläuft (hinter die Kamera, nie ein offenes Ende).
## Das Netz ist fest, `update` gibt dem Shader (`hand_aermel.gdshader`) je Bild nur die Linie: Ort und Drehung an `KNOTS` Stellen. Dort entstehen
## auch die Falten: an der Innenseite des Ellbogens stauen sie sich mit dem Beugen, am Bündchen liegt immer etwas Stoff.
## Beim T-Shirt (`tee`) gibt es zwei Flächen: Haut ab kurz vor dem Ellbogen und der kurze Ärmel am Oberarm.
## Beschreibung: docs/haende.md, „Ärmel aus einem Stück“.

const KNOTS := 24
const N_FORE := 9                 # Knoten vom Bündchen bis kurz vor den Ellbogen
const N_BEND := 6                 # … im Bogen des Ellbogens
const N_UPPER := 5                # … am Oberarm, der Rest läuft zum Rumpf
const SEGS := 40
const RINGS_PER_KNOT := 4
const BEND := 0.062               # so weit vor und hinter dem Ellbogen beginnt der Bogen (m)
const HEM := 15.6                 # T-Shirt: Saum an diesem Knoten
const TORSO := Vector3(-0.03, -0.16, 0.34)      # von der Schulter zum Rumpf (rechts; links gespiegelt)
const R_ELBOW := 0.0555
const R_UPPER := 0.063
const R_SHOULDER := 0.082

var side := 1
var z0 := 0.04
var mats: Array[ShaderMaterial] = []
var node: MeshInstance3D
var _pos := PackedVector3Array()
var _rot := PackedVector4Array()
var _twist := 0.0


static func build(kind: String, from: float) -> ArrayMesh:
	if kind == "tee":
		return _build_tee(from)
	var hoodie := kind == "hoodie"
	var cuff := 0.042 if hoodie else 0.032
	var clear := 0.0105 if hoodie else 0.0075
	var rows: Array = []                         # {k (Knoten, gebrochen), s (m ab Handgelenk), r, cuff}
	var fore := HandMesh.elbow_z() - BEND - from
	var knot_of := func(s: float) -> float: return (s - from) / fore * (N_FORE - 1)
	for q in [[0.012, -0.55], [0.0, 0.0], [0.0025, 0.72], [cuff * 0.33, 0.95], [cuff * 0.66, 0.95], [cuff - 0.003, 0.8], [cuff, 0.55], [cuff + 0.003, 0.9]]:
		var s := from + float(q[0])
		rows.append({"k": knot_of.call(s), "s": s, "r": HandMesh._arm_w(s) + clear * float(q[1]), "cuff": 1.0 if float(q[0]) < cuff - 0.0005 else 0.0})
	var at := from + cuff + 0.008
	while at < HandMesh.elbow_z() - BEND:
		rows.append({"k": knot_of.call(at), "s": at, "r": lerpf(HandMesh._arm_w(at) + clear, R_ELBOW, smoothstep(0.12, HandMesh.elbow_z(), at) * 0.85), "cuff": 0.0})
		at += 0.0065
	var last := float(rows[-1]["r"])
	var n := (KNOTS - N_FORE) * RINGS_PER_KNOT
	for i in n + 1:
		var k := float(N_FORE - 1) + float(KNOTS - N_FORE) * i / n
		var s := HandMesh.elbow_z() - BEND + (k - N_FORE + 1) * 0.024
		var r := lerpf(last, R_ELBOW, clampf((k - N_FORE + 1) / 2.0, 0.0, 1.0))
		r = lerpf(r, R_UPPER, smoothstep(N_FORE + 2.0, N_FORE + N_BEND + 2.0, k))
		r = lerpf(r, R_SHOULDER, smoothstep(N_FORE + N_BEND + 1.0, N_FORE + N_BEND + N_UPPER, k))
		rows.append({"k": minf(k, KNOTS - 1.001), "s": s, "r": r, "cuff": 0.0})
	return _surface(rows, null)


## Länge am Arm (m ab Handgelenk) zum Knoten `k` hinter dem Unterarm, für Falten und Muster
static func _s_of(k: float) -> float:
	return HandMesh.elbow_z() - BEND + (k - N_FORE + 1) * 0.024


## Stelle am Arm (m), an der der kurze Ärmel endet
static func hem() -> float:
	return _s_of(HEM)


static func _build_tee(from: float) -> ArrayMesh:
	var skin: Array = []
	var fore := HandMesh.elbow_z() - BEND - from
	for i in 8:
		var s := from + fore * i / 8.0
		skin.append({"k": float(i) / 8.0 * (N_FORE - 1), "s": s, "r": HandMesh._arm_w(s) - lerpf(0.012, 0.0045, minf(i / 4.0, 1.0)), "cuff": 0.0})      # beginnt in der Haut der Hand, kommt dann heraus
	var last := HandMesh._arm_w(HandMesh.elbow_z() - BEND) - 0.0045
	var k := float(N_FORE - 1)
	while k < KNOTS - 1:
		var r := lerpf(last, 0.0445, smoothstep(N_FORE - 1.0, N_FORE + 3.0, k))
		r = lerpf(r, 0.055, smoothstep(N_FORE + 3.0, N_FORE + N_BEND + 3.0, k))
		if k < HEM + 1.0:
			skin.append({"k": k, "s": _s_of(k), "r": r, "cuff": 0.0})
		k += 0.25
	var cloth: Array = [{"k": HEM + 0.3, "s": hem() + 0.007, "r": 0.054, "cuff": 1.0}, {"k": HEM, "s": hem(), "r": 0.061, "cuff": 1.0}, {"k": HEM + 0.06, "s": hem() + 0.0015, "r": 0.0635, "cuff": 0.0}]
	k = HEM + 0.3
	while k < KNOTS - 1:
		cloth.append({"k": k, "s": _s_of(k), "r": lerpf(0.064, R_SHOULDER, smoothstep(HEM, N_FORE + N_BEND + N_UPPER + 1.0, k)), "cuff": 0.0})
		k += 0.25
	return _surface(cloth, _surface(skin, null))


static func _surface(rows: Array, into: ArrayMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: Dictionary in rows:
		for j in SEGS + 1:
			var a := TAU * j / SEGS
			st.set_uv(Vector2(cos(a), sin(a)))
			st.set_uv2(Vector2(row["s"], row["cuff"]))
			st.set_normal(Vector3(cos(a), sin(a), 0))
			st.add_vertex(Vector3(row["r"], 0.0, row["k"]))        # Der Shader rechnet daraus den Ort
	for r in rows.size() - 1:
		for j in SEGS:
			var a0 := r * (SEGS + 1) + j
			for v in [a0, a0 + SEGS + 1, a0 + 1, a0 + 1, a0 + SEGS + 1, a0 + SEGS + 2]:
				st.add_index(v)
	return st.commit(into)


func _init(i: int, parent: Node3D, mesh: ArrayMesh, m: Array[ShaderMaterial], from: float) -> void:
	side = i
	z0 = from
	mats = m
	_pos.resize(KNOTS)
	_rot.resize(KNOTS)
	node = MeshInstance3D.new()
	node.name = "SleeveL" if i == 0 else "SleeveR"
	node.mesh = mesh
	for n in m.size():
		node.set_surface_override_material(n, m[n])
	node.layers = 2
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
	parent.add_child(node)
	for x in mats:
		x.set_shader_parameter("seite", -1.0 if i == 0 else 1.0)
		x.set_shader_parameter("ellbogen", HandMesh.elbow_z())
	mats[-1].set_shader_parameter("anfang", from if mats.size() == 1 else hem())


## Neue Lage: Handgelenk `w`, Ellbogen `e`, Schulter `sh` im Raum der Hände, `fore` die Drehung des Unterarms (dreht mit der Hand mit).
func update(w: Vector3, e: Vector3, sh: Vector3, fore: Basis) -> void:
	var fz := (e - w).normalized()
	var up := sh - e
	var up_len := maxf(up.length(), 0.05)
	var uz := up / up_len
	# Innenseite der Armbeuge; am gestreckten Arm ist sie oben
	var inner := (uz - fz) + Vector3(0, 0.12, 0)
	var iy := (inner - fz * inner.dot(fz)).normalized()
	# Drehung der Hand gegen die Armbeuge: am Handgelenk ganz, am Ellbogen nicht mehr
	var hy := (fore.y - fz * fore.y.dot(fz)).normalized()
	var tw := iy.signed_angle_to(hy, fz)
	while tw - _twist > PI:
		tw -= TAU
	while tw - _twist < -PI:
		tw += TAU
	if absf(tw) > 4.4:
		tw = wrapf(tw, -PI, PI)
	_twist = tw
	var cut := minf(BEND, up_len * 0.45)
	var bend_a := e - fz * BEND
	var bend_b := e + uz * cut
	var a0 := w + fz * z0
	for k in N_FORE:
		var u := float(k) / (N_FORE - 1)
		_knot(k, a0.lerp(bend_a, u), fz, iy.rotated(fz, tw * (1.0 - smoothstep(0.0, 1.0, u))))
	var y := iy
	var z := fz
	for k in N_BEND:
		var u := float(k + 1) / N_BEND
		var tan_v := ((e - bend_a) * (1.0 - u) + (bend_b - e) * u).normalized()
		y = _carry(y, z, tan_v)
		z = tan_v
		_knot(N_FORE + k, bend_a.lerp(e, u).lerp(e.lerp(bend_b, u), u), z, y)
	for k in N_UPPER:
		var u := float(k + 1) / (N_UPPER + 1)
		y = _carry(y, z, uz)
		z = uz
		_knot(N_FORE + N_BEND + k, bend_b.lerp(sh, u), z, y)
	# über die Schulter zum Rumpf
	var from: Vector3 = _pos[N_FORE + N_BEND + N_UPPER - 1]
	var to := sh + TORSO * Vector3(-1.0 if side == 0 else 1.0, 1, 1)
	var rest := KNOTS - N_FORE - N_BEND - N_UPPER
	for k in rest:
		var u := float(k + 1) / rest
		var tan_v := ((sh - from) * (1.0 - u) + (to - sh) * u).normalized()
		y = _carry(y, z, tan_v)
		z = tan_v
		_knot(N_FORE + N_BEND + N_UPPER + k, from.lerp(sh, u).lerp(sh.lerp(to, u), u), z, y)
	for x in mats:
		x.set_shader_parameter("orte", _pos)
		x.set_shader_parameter("drehungen", _rot)
		x.set_shader_parameter("beugung", clampf(fz.angle_to(uz) / 2.2, 0.0, 1.0))


static func _carry(y: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var ax := from.cross(to)
	return y if ax.length() < 0.00001 else y.rotated(ax.normalized(), from.angle_to(to))


func _knot(k: int, p: Vector3, z: Vector3, y: Vector3) -> void:
	_pos[k] = p
	var yy := (y - z * y.dot(z)).normalized()
	var q := Basis(yy.cross(z), yy, z).get_rotation_quaternion()
	if k > 0:
		var l := _rot[k - 1]
		if l.x * q.x + l.y * q.y + l.z * q.z + l.w * q.w < 0.0:
			q = -q
	_rot[k] = Vector4(q.x, q.y, q.z, q.w)
