class_name HandMesh
extends RefCounted
## Geformte Teile der Ego-Hand (Auftrag 55): Fingerglieder mit runden Querschnitten und Nagel, Handfläche mit Wölbung des
## Handrückens, Daumenballen, Unterarm mit Muskelform, Ärmel mit Falten und Saum, Uhr, Armband, Ring. Alles sind `ArrayMesh`
## aus `ModelKit` (glatte Normalen), nach Maßen zwischengespeichert. Ursprung der Hand: Handgelenk, Finger zeigen nach −Z,
## der Unterarm liegt nach +Z, die Handfläche schaut nach −Y (Rücken +Y).

static var _cache := {}

## Gliedlängen der Finger (Zeige-, Mittel-, Ring-, kleiner Finger): [Grundglied, Mittelglied, Endglied] und Grundradius
const FINGER_LEN := [[0.040, 0.0235, 0.0195], [0.0445, 0.0265, 0.0205], [0.0415, 0.025, 0.0195], [0.033, 0.019, 0.0165]]
const FINGER_R := [0.0098, 0.0101, 0.0095, 0.0083]
const FINGER_X := [-0.0325, -0.0108, 0.0108, 0.0325]         # Lage der Fingerwurzeln quer (rechte Hand: Daumen bei −X)
const KNUCKLE_Z := -0.108                                    # Fingerwurzeln liegen auf dieser Höhe der Hand
const THUMB_LEN := [0.036, 0.0315, 0.0265]                    # Mittelhand, Grundglied, Endglied
const THUMB_R := [0.0125, 0.0108, 0.0098]
const THUMB_BASE := Vector3(0.037, -0.0095, -0.038)           # Wurzel des Daumens (X wird mit der Seite gespiegelt: Daumen innen)
const FOREARM_W := [[0.0, 0.0285], [0.06, 0.0305], [0.14, 0.0392], [0.24, 0.0405], [0.33, 0.0345], [0.375, 0.0285]]
const PALM_SECTIONS := [
	[0.012, 0.0265, 0.0145, -0.0155], [0.0, 0.0285, 0.0155, -0.0155], [-0.02, 0.0345, 0.0160, -0.0150], [-0.05, 0.041, 0.0170, -0.0125],
	[-0.08, 0.0445, 0.0155, -0.0112], [-0.104, 0.0452, 0.0135, -0.0112], [-0.114, 0.0425, 0.0108, -0.0102], [-0.12, 0.034, 0.0075, -0.0075],
	[-0.1235, 0.018, 0.004, -0.004],
]


static func _sec(z: float, w: float, top := 0.97, bottom := 0.9, n := 2.15) -> Dictionary:
	return {"z": z, "w": w, "yt": w * top, "yb": -w * bottom, "n": n}


static func _arm_w(z: float) -> float:
	# Stil: Der Unterarm wird zum Ellbogen hin voll dicker, am Handgelenk nur zum Teil (sonst steht er über die Hand hinaus)
	var k := HandStyle.f("arm")
	return _arm_w0(z) * lerpf(1.0 + (k - 1.0) * 0.5, k, smoothstep(0.0, 0.12, z))


static func _arm_w0(z: float) -> float:
	if HandStyle.flag("asset"):
		# Umriss des Modell-Unterarms (größter Abstand von der Achse), etwas Luft: Ärmel, Uhr und Armband liegen außen herum
		var prof: Array = asset()["profile"]
		for k in prof.size() - 1:
			var p0: Array = prof[k]
			var p1: Array = prof[k + 1]
			if z <= float(p1[0]):
				return lerpf(float(p0[1]), float(p1[1]), clampf((z - float(p0[0])) / (float(p1[0]) - float(p0[0])), 0.0, 1.0)) + (0.0045 if HandStyle.flag("tailored") else 0.002)
		return float((prof[prof.size() - 1] as Array)[1]) + 0.002
	for i in FOREARM_W.size() - 1:
		var a: Array = FOREARM_W[i]
		var b: Array = FOREARM_W[i + 1]
		if z >= float(a[0]) and z <= float(b[0]):
			var t := (z - float(a[0])) / (float(b[0]) - float(a[0]))
			return lerpf(float(a[1]), float(b[1]), smoothstep(0.0, 1.0, t))
	return float((FOREARM_W[FOREARM_W.size() - 1] as Array)[1])


# --- Eine Haut für die ganze Hand (Phase D, Strang hands2) ---
# Unterarm, Handfläche, Daumenballen, vier Finger und Daumen sind EIN `ArrayMesh` mit Knochen-Gewichten; am Gelenk gehen die Gewichte
# weich vom einen zum nächsten Knochen über, darum beugen die Finger glatt und es entstehen keine Löcher. Knochen: 0 Handgelenk (Wurzel),
# je Finger drei (1 + 3 * Finger + Glied), Daumen 13 bis 15. Die Ruhelage ist gestreckt, die Haltung kommt nur aus den Knochendrehungen.
const BONE_ROOT := 0
const BONE_THUMB := 13
const BONE_COUNT := 16
const BONE_FOREARM := 16         # nur die Modell-Hand: Unterarm als eigener Knochen, damit das Handgelenk abknicken kann
const WRIST_BLEND := [-0.02, 0.035]   # Bereich in Z, in dem die Haut vom Handknochen zum Unterarmknochen übergeht
const SKIN_SEGS := 8
## Querschnittsmaß entlang des Fingers (Anteil am Grundradius), Gelenke etwas dicker, Mittelstücke schlanker, Spitze schmal
const PROFILE_BASE := 1.16       # Fingerwurzel (verschmilzt mit den Nachbarn und der Handfläche)


# --- Modell-Hand (Stil mit `asset`): von Hand modellierter Low-Poly-Arm aus `data/hand_arm.json` (`tools/build_hands.py`) ---
static var _asset := {}


static func asset() -> Dictionary:
	var file := HandStyle.text("file", "hand_arm")
	if not _asset.has(file):
		_asset[file] = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
	return _asset[file]


## Halbe Dicke der Glieder einer Kette, wenn das Modell eigene Maße mitbringt, sonst leer (dann gelten `HandGrip.FINGER_R`).
static func asset_radii(c: int) -> Array:
	return (asset()["radii"] as Array)[c] if HandStyle.flag("asset") and asset().has("radii") else []


## Punkt `k` (0 bis 2 Gelenke, 3 Spitze) der Kette `c` (0 bis 3 Finger, 4 Daumen) im Raum der Hand, für die linke Hand gespiegelt.
static func _asset_point(c: int, k: int, sx: float) -> Vector3:
	var a: Array = ((asset()["chains"] as Array)[c] as Array)[k]
	return Vector3(float(a[0]) * sx, float(a[1]), float(a[2]))


## Ausrichtung eines Knochens, der von `a` nach `b` zeigt: −Z entlang des Glieds, Y möglichst zum Handrücken, X ist die Beugeachse.
static func _asset_basis(a: Vector3, b: Vector3) -> Basis:
	var z := (a - b).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Basis(x, z.cross(x), z)


## Zahl der Knochen einer Hand im gewählten Stil (die Modell-Hand hat zusätzlich den Unterarm).
static func bone_count() -> int:
	return BONE_COUNT + 1 if HandStyle.flag("asset") else BONE_COUNT


## Länge des Unterarms bis zum Ellbogen (dort setzt der Oberarm an).
static func elbow_z() -> float:
	return float(asset()["elbow_z"]) if HandStyle.flag("asset") else 0.36


## Gliedlängen und Grundradius eines Fingers bzw. des Daumens im gewählten Stil (`HandStyle`).
static func finger_len(i: int) -> Array:
	if HandStyle.flag("asset"):
		return [_asset_point(i, 0, 1.0).distance_to(_asset_point(i, 1, 1.0)), _asset_point(i, 1, 1.0).distance_to(_asset_point(i, 2, 1.0)), _asset_point(i, 2, 1.0).distance_to(_asset_point(i, 3, 1.0))]
	var k := HandStyle.f("flen")
	var a: Array = FINGER_LEN[i]
	return [float(a[0]) * k, float(a[1]) * k, float(a[2]) * k]


static func finger_r(i: int) -> float:
	if not asset_radii(i).is_empty():
		return float(asset_radii(i)[0])
	return float(FINGER_R[i]) * (1.45 if HandStyle.flag("asset") else HandStyle.f("thick"))


static func thumb_len() -> Array:
	var k := lerpf(1.0, HandStyle.f("flen"), 0.5)
	return [float(THUMB_LEN[0]) * k, float(THUMB_LEN[1]) * k, float(THUMB_LEN[2]) * k]


static func bone_of_finger(finger: int, joint: int) -> int:
	return 1 + 3 * finger + joint


static func bone_of_thumb(joint: int) -> int:
	return BONE_THUMB + joint


## Maßstab des Querschnitts bei Abstand `d` von der Wurzel, glatt zwischen Stützpunkten.
static func _scale_at(lens: Array, d: float) -> float:
	var l0 := float(lens[0])
	var l1 := float(lens[1])
	var l2 := float(lens[2])
	var tip := HandStyle.f("tip")       # Dicke an der Fingerkuppe: 0,78 läuft spitz zu, nahe 1 bleibt der Finger stumpf
	var pts := [[-0.014, PROFILE_BASE], [0.0, PROFILE_BASE], [l0 * 0.45, 1.0], [l0, 1.04], [l0 + l1 * 0.5, 0.9], [l0 + l1, 0.94],
		[l0 + l1 + l2 * 0.5, lerpf(0.85, 0.95, (tip - 0.78) / 0.22)], [l0 + l1 + l2, tip]]
	for i in pts.size() - 1:
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		if d <= float(b[0]):
			var t := clampf((d - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
			return lerpf(float(a[1]), float(b[1]), smoothstep(0.0, 1.0, t))
	return tip


## Gewichte eines Punktes im Abstand `d` entlang einer Kette aus drei Gliedern: [Wurzelknochen, Glied 1, 2, 3] (Summe 1).
static func _chain_weights(lens: Array, d: float, root_blend: float) -> Array:
	var l0 := float(lens[0])
	var l1 := float(lens[1])
	var b0 := l0 * 0.3
	var b1 := l1 * 0.3
	var sm0 := smoothstep(l0 - b0, l0 + b0, d)
	var sm1 := smoothstep(l0 + l1 - b1, l0 + l1 + b1, d)
	var smr := smoothstep(-root_blend, root_blend, d)
	return [1.0 - smr, smr * (1.0 - sm0), smr * maxf(sm0 - sm1, 0.0), smr * sm1]


## Eine Kette (Finger oder Daumen) als Rohr entlang −Z ab `origin`; `r` Grundradius. `thumb` = Nagel dreht sich etwas zur Seite (hier nicht).
static func _add_chain(out: Dictionary, origin: Vector3, lens: Array, r: float, bones: Array, root_blend: float, wide := 1.0) -> void:
	var ex := HandStyle.f("n")
	var nails := HandStyle.f("nails")
	var creases := HandStyle.f("crease")
	var total := float(lens[0]) + float(lens[1]) + float(lens[2])
	var l2 := float(lens[2])
	var ds: Array = [-0.014, -0.006, 0.0]
	var start := 0.0
	for k in 3:
		var l := float(lens[k])
		for f in [1.0 / 3.0, 2.0 / 3.0]:
			ds.append(start + l * f)
		start += l
		if k < 2:
			ds.append(start)
	var secs: Array = []
	for d in ds:
		var w := r * _scale_at(lens, float(d))
		secs.append({"z": -float(d), "w": w * wide, "yt": w * 0.95, "yb": -w * 0.85, "n": ex})
	var rt := r * HandStyle.f("tip")
	for ph in ([52.0] if HandStyle.flag("flat") else [38.0, 66.0, 86.0]):      # kantig: stumpfe Kuppe aus einem Ring
		var rad := deg_to_rad(ph)
		var w := rt * cos(rad)
		secs.append({"z": -total - 0.9 * rt * sin(rad), "w": w * (1.0 + (wide - 1.0) * 1.15), "yt": w * 0.9, "yb": -w * 0.8, "n": ex})
	var cap := 0.2 if HandStyle.flag("flat") else 0.9
	secs.append({"z": -total - cap * rt, "w": 0.0002, "yt": 0.0001, "yb": -0.0001, "n": 2.0})
	var kit := ModelKit.new()
	var l0 := float(lens[0])
	var l01 := l0 + float(lens[1])
	kit.tube(secs, HandStyle.i("fsegs") + (4 if wide > 1.0 else 0), func(p: Vector3, n: Vector3) -> Color:
		var d := -p.z
		var v := 1.0
		var tint := Color.WHITE
		if n.y < -0.25:
			tint = Color(1.0, 0.94, 0.91)           # Beugeseite etwas rosiger
		# Beugefalten an den Gelenken (Handfläche stark, Rücken leicht)
		var crease := exp(-pow((d - l0) / 0.0025, 2.0)) + exp(-pow((d - l01) / 0.0022, 2.0))
		v -= crease * (0.09 if n.y < 0.0 else 0.045) * creases
		var a := 0.0
		if n.y > 0.5:
			a = smoothstep(0.55, 0.85, n.y) * smoothstep(total - l2 * 0.68, total - l2 * 0.5, d) * (1.0 - smoothstep(total + 0.1 * l2, total + 0.3 * l2, d))
		return Color(v * tint.r, v * tint.g, v * tint.b, a * nails))
	var xf := Transform3D(Basis.IDENTITY, origin)
	for i in kit.verts.size():
		var d := -kit.verts[i].z
		var w := _chain_weights(lens, d, root_blend)
		_push_skin(out, xf * kit.verts[i], xf.basis * kit.norms[i], kit.cols[i], [BONE_ROOT, bones[0], bones[1], bones[2]], w)
	_push_indices(out, kit.idx, kit.verts.size())


static func _push_skin(out: Dictionary, p: Vector3, n: Vector3, c: Color, b: Array, w: Array) -> void:
	out["v"].append(p)
	out["n"].append(n)
	out["c"].append(c)
	for k in 4:
		out["b"].append(int(b[k]))
		out["w"].append(float(w[k]))


## Indizes der zuletzt angehängten `count` Ecken mit Versatz anfügen (der Aufrufer hat sie in der gleichen Reihenfolge angehängt).
static func _push_indices(out: Dictionary, idx: PackedInt32Array, count: int) -> void:
	var base: int = out["v"].size() - count
	for j in idx:
		out["i"].append(base + j)


## Ein fertiges Mesh (Unterarm, Handfläche, Daumenballen) mit Verschiebung, ganz an der Wurzel.
static func _add_static(out: Dictionary, mesh: ArrayMesh, xf: Transform3D) -> void:
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for i in vs.size():
		_push_skin(out, xf * vs[i], xf.basis * ns[i], cs[i], [BONE_ROOT, 0, 0, 0], [1.0, 0.0, 0.0, 0.0])
	_push_indices(out, arr[Mesh.ARRAY_INDEX], vs.size())


## Die ganze Haut einer Hand (`side` 0 links, 1 rechts) als ein Mesh mit Knochen; nach Seite und Tattoo zwischengespeichert.
static func skinned(side: int, tattoo := false) -> ArrayMesh:
	var key := "%s:skin:%d:%s" % [HandStyle.id, side, tattoo]
	if _cache.has(key):
		return _cache[key]
	var sx := -1.0 if side == 0 else 1.0
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()}
	if HandStyle.flag("asset"):
		_cache[key] = _asset_mesh(out, sx)
		return _cache[key]
	_add_static(out, forearm(tattoo), Transform3D.IDENTITY)       # (Modell-Stil kehrt schon oben zurück)
	_add_static(out, palm(tattoo), Transform3D.IDENTITY)
	var pw := HandStyle.f("palm_w")
	var pt := HandStyle.f("palm_t")
	_add_static(out, thenar(0.0165 * pw, 0.0125 * pt, 0.032), Transform3D(Basis(Vector3.UP, sx * deg_to_rad(14.0)), Vector3(-sx * 0.027 * pw, -0.0105 * pt, -0.042)))
	for i in 4:
		var o := finger_origin(i, sx)
		_add_chain(out, o, finger_len(i), finger_r(i), [bone_of_finger(i, 0), bone_of_finger(i, 1), bone_of_finger(i, 2)], 0.011)
	_add_chain(out, thumb_origin(sx), thumb_len(), float(THUMB_R[0]) * HandStyle.f("thick"), [bone_of_thumb(0), bone_of_thumb(1), bone_of_thumb(2)], 0.016)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out["v"]
	arrays[Mesh.ARRAY_NORMAL] = out["n"]
	arrays[Mesh.ARRAY_COLOR] = out["c"]
	arrays[Mesh.ARRAY_BONES] = out["b"]
	arrays[Mesh.ARRAY_WEIGHTS] = out["w"]
	arrays[Mesh.ARRAY_INDEX] = out["i"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3(-0.12, -0.12, -0.30), Vector3(0.24, 0.24, 0.72))
	_cache[key] = m
	return m


## Haut aus dem Modell: Ecken, Normalen und Gewichte aus den Daten; die linke Hand ist die gespiegelte rechte.
static func _asset_mesh(out: Dictionary, sx: float) -> ArrayMesh:
	var d := asset()
	if d.has("mesh"):
		return _real_mesh(String(d["mesh"]), sx)
	var vs: Array = d["v"]
	var ns: Array = d["n"]
	var bs: Array = d["b"]
	var ws: Array = d["w"]
	var cs: Array = d.get("c", [])                 # feinere Hände: Abdunklung in Falten und Nagelmaske
	for k in vs.size():
		var v: Array = vs[k]
		var n: Array = ns[k]
		var b: Array = (bs[k] as Array).duplicate()
		var w: Array = (ws[k] as Array).duplicate()
		# Handgelenk: Was am Wurzelknochen hängt und Richtung Ellbogen liegt, geht weich an den Unterarmknochen über
		var share := smoothstep(float(WRIST_BLEND[0]), float(WRIST_BLEND[1]), float(v[2]))
		var root_at := -1
		for q in b.size():
			if int(b[q]) == BONE_ROOT:        # die Daten sind Kommazahlen: `find(0)` fände sie nicht
				root_at = q
		if share > 0.0 and root_at >= 0 and b.size() < 4:
			var w0 := float(w[root_at])
			w[root_at] = w0 * (1.0 - share)
			b.append(BONE_FOREARM)
			w.append(w0 * share)
		while b.size() < 4:
			b.append(0)
			w.append(0.0)
		_push_skin(out, Vector3(float(v[0]) * sx, float(v[1]), float(v[2])), Vector3(float(n[0]) * sx, float(n[1]), float(n[2])), _asset_color(cs, k, n), b, w)
	var idx: Array = d["i"]
	for t in range(0, idx.size(), 3):
		out["i"].append(int(idx[t]))
		out["i"].append(int(idx[t + 2] if sx < 0.0 else idx[t + 1]))       # Spiegeln dreht den Umlauf um
		out["i"].append(int(idx[t + 1] if sx < 0.0 else idx[t + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out["v"]
	arrays[Mesh.ARRAY_NORMAL] = out["n"]
	arrays[Mesh.ARRAY_COLOR] = out["c"]
	arrays[Mesh.ARRAY_BONES] = out["b"]
	arrays[Mesh.ARRAY_WEIGHTS] = out["w"]
	arrays[Mesh.ARRAY_INDEX] = out["i"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3(-0.16, -0.16, -0.34), Vector3(0.32, 0.32, 0.82))
	return m


## Echte Hand aus der Binärdatei von `tools/build_hands_real.py`: Zahl der Ecken und Dreiecke, dann Lage, Normale, Tangente (4), UV, drei Knochen,
## drei Gewichte, Dreiecke. Die linke Hand ist gespiegelt (auch Tangente und Umlauf).
static func _real_mesh(path: String, sx: float) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	var n := f.get_32()
	var tris := f.get_32()
	var fv := f.get_buffer(n * 12).to_float32_array()
	var fn := f.get_buffer(n * 12).to_float32_array()
	var tangents := f.get_buffer(n * 16).to_float32_array()
	var fu := f.get_buffer(n * 8).to_float32_array()
	var fb := f.get_buffer(n * 12).to_int32_array()
	var fw := f.get_buffer(n * 12).to_float32_array()
	var idx := f.get_buffer(tris * 12).to_int32_array()
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	v.resize(n)
	nn.resize(n)
	uv.resize(n)
	bones.resize(n * 4)
	weights.resize(n * 4)
	for k in n:
		var z := fv[k * 3 + 2]
		v[k] = Vector3(fv[k * 3] * sx, fv[k * 3 + 1], z)
		nn[k] = Vector3(fn[k * 3] * sx, fn[k * 3 + 1], fn[k * 3 + 2])
		uv[k] = Vector2(fu[k * 2], fu[k * 2 + 1])
		tangents[k * 4] *= sx
		tangents[k * 4 + 3] *= sx
		var share := smoothstep(float(WRIST_BLEND[0]), float(WRIST_BLEND[1]), z)
		for q in 3:
			var w := fw[k * 3 + q]
			bones[k * 4 + q] = fb[k * 3 + q]
			if fb[k * 3 + q] == BONE_ROOT and w > 0.0:
				bones[k * 4 + 3] = BONE_FOREARM
				weights[k * 4 + 3] = w * share
				w *= 1.0 - share
			weights[k * 4 + q] = w
	if sx < 0.0:
		for t in range(0, idx.size(), 3):
			var keep := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = keep
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nn
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3(-0.16, -0.16, -0.34), Vector3(0.32, 0.32, 0.82))
	return m


static func _asset_color(cs: Array, k: int, n: Array) -> Color:
	if cs.is_empty():
		return Color(1, 1, 1, 0)
	var c: Array = cs[k]
	var s := float(c[0])
	var inner := clampf(-float(n[1]), 0.0, 1.0)        # Innenseite etwas rosiger, Falten rötlich statt grau
	return Color(s, s * lerpf(1.0, 0.95, maxf(inner, (1.0 - s) * 2.0)), s * lerpf(1.0, 0.92, maxf(inner, (1.0 - s) * 2.0)), float(c[1]))


static func finger_origin(i: int, sx: float) -> Vector3:
	if HandStyle.flag("asset"):
		return _asset_point(i, 0, sx)
	return Vector3(float(FINGER_X[i]) * sx * HandStyle.f("palm_w"), 0.0, KNUCKLE_Z + [0.0, -0.003, 0.0, 0.007][i])


static func thumb_origin(sx: float) -> Vector3:
	if HandStyle.flag("asset"):
		return _asset_point(4, 0, sx)
	return Vector3(-sx * THUMB_BASE.x * HandStyle.f("palm_w"), THUMB_BASE.y * HandStyle.f("palm_t"), THUMB_BASE.z)


## Skelett einer Hand: Wurzel am Handgelenk, Finger- und Daumenknochen in Ruhelage (gestreckt, Drehung 0). Das Mesh gehört ihm
## (`skin` aus den Ruhelagen). Gibt das Skelett zurück; der Aufrufer hängt das Mesh darunter.
static func skeleton(side: int) -> Skeleton3D:
	var sx := -1.0 if side == 0 else 1.0
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	sk.add_bone("Wrist")
	if HandStyle.flag("asset"):
		_asset_skeleton(sk, sx)
		return sk
	for i in 4:
		var lens: Array = finger_len(i)
		var o := finger_origin(i, sx)
		var up := BONE_ROOT
		var offs := [o, Vector3(0, 0, -float(lens[0])), Vector3(0, 0, -float(lens[1]))]
		for j in 3:
			sk.add_bone("F%d_%d" % [i, j])
			var bi := bone_of_finger(i, j)
			sk.set_bone_parent(bi, up)
			sk.set_bone_rest(bi, Transform3D(Basis.IDENTITY, offs[j]))
			up = bi
	var tl: Array = thumb_len()
	var parent := BONE_ROOT
	var toffs := [thumb_origin(sx), Vector3(0, 0, -float(tl[0])), Vector3(0, 0, -float(tl[1]))]
	for j in 3:
		sk.add_bone("T%d" % j)
		var bi := bone_of_thumb(j)
		sk.set_bone_parent(bi, parent)
		sk.set_bone_rest(bi, Transform3D(Basis.IDENTITY, toffs[j]))
		parent = bi
	sk.reset_bone_poses()
	return sk


## Skelett der Modell-Hand: Gelenke aus den Daten, jeder Knochen entlang seines Glieds ausgerichtet. Die Haltungen aus `Hands`
## sind für gestreckte Finger entlang −Z gedacht; `fix` (Meta am Skelett, je Knochen ein Quaternion) ist die Ruhedrehung, vor die
## `Hands` seine Beugung setzt. Der Daumen des Modells steht in Ruhe schon abgespreizt (so wie die alte offene Haltung mit
## `THUMB_OPEN_YAW`), darum wird diese Spreizung aus seiner Ruhedrehung herausgerechnet.
static func _asset_skeleton(sk: Skeleton3D, sx: float) -> void:
	var fix: Array = [Quaternion.IDENTITY]
	for c in 5:
		var parent := BONE_ROOT
		var parent_xf := Transform3D.IDENTITY
		for j in 3:
			sk.add_bone(("T%d" % j) if c == 4 else ("F%d_%d" % [c, j]))
			var bi := 1 + 3 * c + j
			var a := _asset_point(c, j, sx)
			var global := Transform3D(_asset_basis(a, _asset_point(c, j + 1, sx)), a)
			var local := parent_xf.affine_inverse() * global
			sk.set_bone_parent(bi, parent)
			sk.set_bone_rest(bi, local)
			var q := local.basis.get_rotation_quaternion()
			if c == 4 and j == 0:
				q = q * Quaternion(Vector3.UP, sx * deg_to_rad(HandsBalance.THUMB_OPEN_YAW)).inverse()
			fix.append(q)
			parent = bi
			parent_xf = global
	sk.add_bone("Forearm")                       # Geschwister der Hand: steht still, wenn die Hand im Gelenk dreht (siehe `Hands._solve_arm`)
	sk.set_bone_rest(BONE_FOREARM, Transform3D.IDENTITY)
	fix.append(Quaternion.IDENTITY)
	sk.set_meta("fix", fix)
	sk.reset_bone_poses()


## Höhe der Handrücken-Oberfläche an der Stelle (x, z) – für aufgesetzte Tattoos.
static func palm_top(x: float, z: float) -> float:
	for i in PALM_SECTIONS.size() - 1:
		var a: Array = PALM_SECTIONS[i]
		var b: Array = PALM_SECTIONS[i + 1]
		if z <= float(a[0]) and z >= float(b[0]):
			var t := (z - float(a[0])) / (float(b[0]) - float(a[0]))
			var w := lerpf(float(a[1]), float(b[1]), t) * HandStyle.f("palm_w")
			var yt := lerpf(float(a[2]), float(b[2]), t) * HandStyle.f("palm_t")
			var u := clampf(absf(x) / maxf(w, 0.001), 0.0, 0.999)
			return yt * pow(1.0 - pow(u, 2.3), 1.0 / 2.3)
	return 0.012


## Handfläche und Handrücken (Handgelenk bis Fingerwurzeln); mit `tattoo` kleine Punkte und ein Strich auf dem Rücken.
static func palm(tattoo := false) -> ArrayMesh:
	var key := "%s:palm:%s" % [HandStyle.id, tattoo]
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	for s in PALM_SECTIONS:
		var a: Array = s
		secs.append({"z": a[0], "w": float(a[1]) * HandStyle.f("palm_w"), "yt": float(a[2]) * HandStyle.f("palm_t"), "yb": float(a[3]) * HandStyle.f("palm_t"), "n": maxf(2.5, HandStyle.f("n") * 0.8)})
	var kit := ModelKit.new()
	var fn := func(p: Vector3, n: Vector3) -> Color:
		var v := 1.0
		var tint := Color(1.0, 1.0, 1.0)
		if n.y < -0.3:
			tint = Color(1.0, 0.93, 0.9)                # Handfläche heller und rosiger
			v -= 0.05 * smoothstep(-0.075, -0.045, p.z) * (1.0 - smoothstep(-0.07, -0.03, p.z))   # Beugefalte
		else:
			v -= 0.06 * smoothstep(-0.095, -0.108, p.z)  # Knöchel dunkler
		return Color(v * tint.r, v * tint.g, v * tint.b, 0.0)
	kit.tube(secs, HandStyle.i("psegs"), fn)
	if tattoo:
		var ink := Color(0.3, 0.36, 0.5)
		for k in 3:
			var x := -0.014 + 0.014 * k
			var z := -0.078
			kit.cyl(Vector3(x, palm_top(x, z) - 0.0002, z), 1, 0.0045, 0.0012, ink, 8)
		kit.box(Vector3(0.0, palm_top(0.0, -0.05) - 0.0002, -0.05), Vector3(0.034, 0.0012, 0.0045), ink, 0.0)
		kit.box(Vector3(0.0, palm_top(0.0, -0.034) - 0.0002, -0.034), Vector3(0.026, 0.0012, 0.0035), ink, 0.0)
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Daumenballen: flacher Ellipsoid an der Daumenseite der Handfläche (Mitte im Ursprung, `rx` quer, `ry` Dicke, `rz` Länge).
static func thenar(rx := 0.0165, ry := 0.0125, rz := 0.032) -> ArrayMesh:
	var key := "%s:thenar:%.4f:%.4f" % [HandStyle.id, rx, ry]
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	for k in 9:
		var a := PI * float(k) / 8.0
		var s := sin(a)
		secs.append({"z": rz * cos(a), "w": maxf(rx * s, 0.0002), "yt": maxf(ry * s, 0.0002), "yb": -maxf(ry * s, 0.0002), "n": 2.0})
	var kit := ModelKit.new()
	kit.tube(secs, maxi(HandStyle.i("psegs") - 6, 5), func(_p: Vector3, n: Vector3) -> Color:
		return Color(1.0, 0.95, 0.92, 0.0) if n.y < 0.0 else Color.WHITE)
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Unterarm aus Haut vom Handgelenk (z = 0) bis zum Ellbogen (z ≈ 0.4) mit Muskelbauch; Tattoo-Bänder, wenn gewünscht.
static func forearm(tattoo := false) -> ArrayMesh:
	var key := "%s:forearm:%s" % [HandStyle.id, tattoo]
	if _cache.has(key):
		return _cache[key]
	var secs: Array = []
	var zs := [0.012, 0.045, 0.07, 0.0895, 0.0905, 0.1075, 0.1085, 0.14, 0.19, 0.24, 0.29, 0.335, 0.37, 0.39, 0.4]
	for z in zs:
		var w := _arm_w(minf(float(z), 0.375))
		if float(z) > 0.375:
			w = lerpf(0.0285 * HandStyle.f("arm"), 0.0003, smoothstep(0.375, 0.4, float(z)))
		secs.append(_sec(float(z), w, 0.6, 0.6, 2.3))
	var kit := ModelKit.new()
	kit.tube(secs, HandStyle.i("asegs"), func(p: Vector3, n: Vector3) -> Color:
		var v := 1.0
		if tattoo and n.y > -0.3:
			if (p.z > 0.0895 and p.z < 0.0905) or (p.z > 0.1075 and p.z < 0.1085) or (p.z > 0.0905 and p.z < 0.1075 and absi(int(floor(p.x * 700.0))) % 2 == 0):
				return Color(0.34, 0.4, 0.54, 0.0)
		# leichte Sehnenzeichnung am Handgelenk: zwei dunkle Linien auf dem Rücken
		if n.y > 0.5 and p.z < 0.05 and absf(absf(p.x) - 0.007) < 0.0035:
			v -= 0.035
		return Color(v, v, v, 0.0))
	var m := kit.to_mesh()
	_cache[key] = m
	return m


## Ärmel (ohne Cache: hängt von der Farbe ab). `kind` "jacket" oder "hoodie"; `z0` Beginn (Handgelenkseite, 0.04 = lang,
## größere Werte = hochgekrempelt). Enthält Saum, Falten und die Kuppe am Ellbogen.
static func sleeve(kind: String, sleeve_col: Color, cuff_col: Color, z0: float) -> ArrayMesh:
	if HandStyle.flag("tailored"):
		return _sleeve_folds(kind, sleeve_col, cuff_col, z0)
	var hoodie := kind == "hoodie"
	var clear := (0.0155 if hoodie else 0.0105) * HandStyle.f("arm")
	var secs: Array = []
	var zs: Array = [z0 - 0.006, z0, z0 + 0.008, z0 + 0.02, z0 + 0.034]
	var z := z0 + 0.05
	while z < 0.36:
		zs.append(z)
		z += 0.032
	zs.append_array([0.36, 0.38])
	for zz in zs:
		var zf := float(zz)
		var w := _arm_w(minf(zf, 0.375)) + clear
		var amp := 0.0
		var frq := 3.0
		var near := clampf(1.0 - (zf - z0) / 0.2, 0.0, 1.0)           # Falten stauen sich am Handgelenk
		amp = ((0.05 if hoodie else 0.036) * near + 0.012) * (0.0 if HandStyle.flag("flat") else 1.0)
		frq = 5.0 if hoodie else 4.0
		if zf <= z0 - 0.005:
			w = _arm_w(z0) + 0.0008                                     # innen am Handgelenk anliegend
			amp = 0.0
		elif zf <= z0 + 0.001:
			w = _arm_w(z0) + clear * 0.55                               # Saumkante
			amp = 0.0
		elif zf < z0 + 0.034:
			w = _arm_w(zf) + clear * (0.8 if hoodie else 0.65)           # Bündchen liegt enger
			amp = 0.0
		var sec := _sec(zf, w, 0.8, 0.8, 2.25)
		sec["amp"] = amp
		sec["freq"] = frq
		sec["ph"] = zf * 38.0
		secs.append(sec)
	# Ellbogenkuppe
	for k in 3:
		var ang := deg_to_rad(40.0 + 24.0 * k)
		secs.append(_sec(0.38 + 0.045 * sin(ang), (_arm_w(0.36) + clear) * cos(ang) + 0.001, 0.8, 0.8, 2.2))
	var kit := ModelKit.new()
	var sleeve_c := sleeve_col
	var cuff_c := cuff_col
	kit.tube(secs, HandStyle.i("asegs") + 2, func(p: Vector3, _n: Vector3) -> Color:
		var fold := 0.5 + 0.5 * sin(atan2(p.y, p.x) * (5.0 if hoodie else 4.0) + p.z * 38.0)
		var near := clampf(1.0 - (p.z - z0) / 0.2, 0.0, 1.0)
		var shade := 1.0 - 0.12 * fold * (0.35 + near * 0.65)
		var c := sleeve_c
		if p.z < z0 + 0.036:
			var rib := 0.5 + 0.5 * sin(p.z * 520.0 + atan2(p.y, p.x) * 0.0)
			c = cuff_c.lerp(cuff_c * 0.82, rib * (0.6 if hoodie else 0.35))
			c.a = 1.0
			shade = 1.0 - 0.05 * rib
		# Naht am Unterarm unten
		if absf(atan2(p.y, p.x) + PI * 0.5) < 0.12 and p.z > z0 + 0.04:
			shade -= 0.08
		return Color(c.r * shade, c.g * shade, c.b * shade, 0.0))
	return kit.to_mesh()


## Ärmel mit echten Falten (Auftrag 66): Der Stoff liegt am Bündchen an, staut sich davor in schrägen Wülsten, läuft in der Mitte fast
## glatt und knautscht in der Armbeuge wieder. Die Falten sind Form, nicht nur Farbe; jede liegt nur halb um den Arm.
static func _sleeve_folds(kind: String, sleeve_col: Color, cuff_col: Color, z0: float) -> ArrayMesh:
	var hoodie := kind == "hoodie"
	var clear := 0.0125 if hoodie else 0.0085
	var real := HandStyle.flag("real")
	var segs := 56 if real else HandStyle.i("asegs")
	var folds: Array = []                              # {z, a (Mitte am Umfang), tilt, h, w}
	var rng := RandomNumberGenerator.new()
	rng.seed = 6607
	for k in 7:
		folds.append({"z": z0 + 0.05 + 0.0185 * k, "a": 2.4 * k + 0.6, "tilt": rng.randf_range(-0.016, 0.016), "h": (0.0062 if hoodie else 0.005) * (1.0 - 0.1 * k), "w": 0.0085})
	for k in 6:
		folds.append({"z": 0.235 + 0.021 * k, "a": 2.6 * k + 1.9, "tilt": rng.randf_range(-0.02, 0.02), "h": 0.0032 + 0.0006 * k, "w": 0.0105})
	var zs: Array = []
	var cuff := 0.036 if hoodie else 0.03
	for q in [[-0.004, -0.9], [0.0, 0.35], [0.003, 0.62], [cuff - 0.003, 0.72], [cuff, 0.5], [cuff + 0.004, 0.85]]:
		zs.append([z0 + float(q[0]), float(q[1])])
	var z := z0 + cuff + 0.011
	while z < 0.352:
		zs.append([z, 1.0])
		z += 0.005 if real else (0.0085 if segs > 16 else 0.013)
	zs.append([0.36, 1.0])
	zs.append([0.38, 0.9])
	var vs: Array = []
	var hs: Array = []
	for q in zs:
		var row: Array = []
		var hrow: Array = []
		var zf := float(q[0])
		var body := zf > z0 + cuff + 0.002
		for j in segs:
			var a := TAU * j / segs
			var h := 0.0
			if body:
				for f: Dictionary in folds:
					var da := wrapf(a - float(f["a"]), -PI, PI)
					var around := maxf(cos(da * 0.62), 0.0) if absf(da) < 2.4 else 0.0
					var dz := (zf - float(f["z"]) - float(f["tilt"]) * sin(da)) / float(f["w"])
					h += float(f["h"]) * around * (exp(-dz * dz) - 0.45 * exp(-pow(dz - 1.35, 2.0)))
			var hang := 0.0035 * smoothstep(0.1, 0.24, zf) * maxf(-sin(a), 0.0)       # unten hängt der Stoff etwas
			var r := _arm_w(minf(zf, 0.375)) + clear * float(q[1]) + h + hang
			# leicht flach wie der Unterarm selbst
			row.append(Vector3(cos(a) * r, sin(a) * r * 0.86, zf))
			hrow.append(h)
		vs.append(row)
		hs.append(hrow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in zs.size():
		var zf := float(zs[r][0])
		var in_cuff := zf < z0 + cuff - 0.001
		for j in segs:
			var c := cuff_col if in_cuff else sleeve_col
			var s := 1.0
			if in_cuff:
				s = 1.0 if real else (0.9 if j % 2 == 0 else 1.0)       # Rippen (echte Hand: aus dem Shader)
			else:
				s = clampf(0.9 + float(hs[r][j]) * 34.0, 0.62, 1.06)     # Täler dunkler
				if zf < z0 + cuff + 0.006:
					s = 0.68                                          # Schatten in der Naht
				elif j == int(segs * 0.75):
					s *= 0.84                                         # Naht unten am Arm
			st.set_color(Color(c.r * s, c.g * s, c.b * s, 1.0))
			st.set_uv(Vector2(cos(TAU * j / segs), sin(TAU * j / segs)))          # Stoffmuster: Winkel um den Arm (ohne Naht) …
			st.set_uv2(Vector2(zf, 1.0 if in_cuff else 0.0))                    # … Lage am Arm, Bündchen
			st.add_vertex(vs[r][j])
	for r in zs.size() - 1:
		for j in segs:
			var a0 := r * segs + j
			var a1 := r * segs + (j + 1) % segs
			for q in [a0, a0 + segs, a1, a1, a0 + segs, a1 + segs]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()


## Höhe zu Breite des Handgelenks: die Hände nach echter Anatomie sind dort runder.
static func _wrist_flat() -> float:
	return 0.82 if HandStyle.text("file", "") in ["hand_natur", "hand_kante", "hand_echt"] else 0.6


## Uhr am Handgelenk (Band, Gehäuse, Zifferblatt mit Leuchtzeichen); Ursprung wie die Hand, Band bei z = 0.03.
static func watch(strap: Color, case_col: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	if HandStyle.flag("real"):
		return _real_watch(kit, strap, case_col)
	var secs: Array = []
	for z in [0.0175, 0.019, 0.046, 0.0475]:
		var w := _arm_w(float(z)) + (0.0008 if (float(z) < 0.018 or float(z) > 0.047) else 0.0022)
		secs.append(_sec(float(z), w, _wrist_flat(), _wrist_flat(), 2.3))
	kit.tube(secs, 14, func(_p: Vector3, _n: Vector3) -> Color: return strap)
	var top := _arm_w(0.03) * _wrist_flat() + 0.0022
	kit.box(Vector3(0, top + 0.0032, 0.0325), Vector3(0.034, 0.0075, 0.036), case_col, 0.0022)
	kit.cyl(Vector3(0, top + 0.0073, 0.0325), 1, 0.0138, 0.0016, Color(0.05, 0.06, 0.08, ModelKit.POLY), 14)
	kit.box(Vector3(0.0, top + 0.0083, 0.0325), Vector3(0.0016, 0.0008, 0.011), Color(0.8, 0.85, 0.8, ModelKit.POLY), 0.0)     # Zeiger
	kit.box(Vector3(0.0035, top + 0.0083, 0.0325), Vector3(0.007, 0.0008, 0.0016), Color(0.8, 0.85, 0.8, ModelKit.POLY), 0.0)
	kit.box(Vector3(0.0188, top + 0.0032, 0.0325), Vector3(0.004, 0.003, 0.004), case_col, 0.0008)                               # Krone
	return kit.to_mesh()


## Uhr der echten Hand: schmales Band, das an der Haut liegt, rundes Gehäuse mit Lünette, Glas, Zeigern und Krone.
static func _real_watch(kit: ModelKit, strap: Color, case_col: Color) -> ArrayMesh:
	var secs: Array = []
	for q in [[0.0195, 0.0004], [0.0202, 0.0024], [0.0225, 0.0032], [0.0365, 0.0032], [0.0388, 0.0024], [0.0395, 0.0004]]:
		var w := _arm_w(float(q[0])) - 0.0045 + float(q[1])
		secs.append(_sec(float(q[0]), w, _wrist_flat(), _wrist_flat(), 2.2))
	kit.tube(secs, 36, func(_p: Vector3, _n: Vector3) -> Color: return strap)
	var top := (_arm_w(0.0295) - 0.0045) * _wrist_flat() + 0.0015
	var c := Vector3(0, top, 0.0295)
	kit.cyl(c + Vector3(0, 0.0035, 0), 1, 0.0178, 0.0065, case_col, 32)
	kit.cyl(c + Vector3(0, 0.0072, 0), 1, 0.0168, 0.0016, Color(0.10, 0.11, 0.12, ModelKit.METAL), 32)
	kit.cyl(c + Vector3(0, 0.0079, 0), 1, 0.0142, 0.0008, Color(0.03, 0.045, 0.05, ModelKit.POLY), 32)
	for k in 12:
		var a := TAU * k / 12.0
		kit.box(c + Vector3(sin(a) * 0.0122, 0.0084, cos(a) * 0.0122), Vector3(0.0011, 0.0004, 0.0011), Color(0.8, 0.82, 0.76, ModelKit.POLY), 0.0)
	kit.box(c + Vector3(0, 0.0086, -0.0045), Vector3(0.0009, 0.0005, 0.0095), Color(0.85, 0.87, 0.82, ModelKit.POLY), 0.0)
	kit.box(c + Vector3(0.003, 0.0086, 0), Vector3(0.0065, 0.0005, 0.0012), Color(0.85, 0.87, 0.82, ModelKit.POLY), 0.0)
	kit.box(c + Vector3(0.0188, 0.0035, 0), Vector3(0.0028, 0.003, 0.003), case_col, 0.0008)
	return kit.to_mesh()


## Armband (Schnur mit zwei Perlen) am Handgelenk.
static func bracelet(col: Color, bead: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	var secs: Array = []
	for z in [0.0165, 0.0175, 0.0285, 0.0295]:
		secs.append(_sec(float(z), _arm_w(float(z)) + (0.0004 if (float(z) < 0.017 or float(z) > 0.029) else 0.0016), 0.6, 0.6, 2.3))
	kit.tube(secs, 12, func(_p: Vector3, _n: Vector3) -> Color: return col)
	var top := _arm_w(0.023) * 0.6 + 0.0016
	for k in 2:
		kit.cyl(Vector3(-0.004 + 0.008 * k, top + 0.002, 0.023), 1, 0.0036, 0.0045, bead, 8)
	return kit.to_mesh()


## Ring um ein Fingerglied (Radius `r`), mit flachem Siegel oben.
static func ring(r: float, col: Color) -> ArrayMesh:
	var kit := ModelKit.new()
	var secs: Array = []
	for z in [-0.004, -0.0035, 0.0035, 0.004]:
		secs.append(_sec(float(z), r + (0.0004 if absf(float(z)) > 0.0037 else 0.0014), 0.97, 0.9, 2.15))
	kit.tube(secs, 12, func(_p: Vector3, _n: Vector3) -> Color: return col)
	kit.box(Vector3(0, r * 0.97 + 0.0022, 0.0), Vector3(0.0105, 0.0035, 0.0095), col, 0.0012)
	return kit.to_mesh()
