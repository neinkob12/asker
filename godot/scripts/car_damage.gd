class_name CarDamage
extends RefCounted
## Sichtbarer Schaden an der Karosserie eines fahrbaren Autos. Das Mesh des Autos wird je Fahrzeug kopiert; Beulen verschieben
## die Eckpunkte aller Teile gemeinsam (Lack, Glas, Kunststoff, Lichter), damit nichts auseinanderfällt. Dazu kommen
## eine aufgebogene Haube (vorn) bzw. Heckklappe (hinten) und eine hängende Stoßstange. Die Scheinwerfer bekommen je Seite ein
## eigenes Material, damit sie einzeln flackern oder ausfallen können. Alles ist reine Geometrie und läuft ohne Shader-Tricks.
##
## Koordinaten sind die des Autos: vorn ist −Z, rechts +X.

var mesh: ArrayMesh
var light_materials: Array = [null, null]       # [links, rechts]; StandardMaterial3D mit Leuchten
var rear_material: StandardMaterial3D          # Rückleuchten dieses Autos (Auftrag 56: Bremslicht)
var size := Vector3.ONE
var base_y := 0.0
var hood_back_z := 0.0       # hinter dieser Linie (nach vorn) liegt die Haube
var hood_y := 0.0            # Höhe, ab der Karosserie zur Haube zählt
var trunk_front_z := 0.0
var trunk_y := 0.0

var _surfaces: Array = []    # {arrays, orig, cur, mat, name, indices}
var _bend_front := 0.0       # 0..1 aufgebogene Haube und hängende Stoßstange
var _bend_rear := 0.0
var _bend_side := 1.0        # welche Seite der Stoßstange hängt (−1 links, 1 rechts)
var _rear_side := 1.0
var _max_dent := 0.5
var glass_material: StandardMaterial3D        # eigene Kopie je Auto, damit Sprünge nur dieses Auto betreffen
var _glass_base := Color(1, 1, 1, 1)
var _lost := {}                               # abgefallene Teile: "bumper_f", "bumper_r", "door_l", "door_r"
var _paint_color := Color.WHITE
var _paints: Array = []                       # Lack-Materialien (für `scorch`)


static var _source_cache := {}


## Auftrag 56 (`tempo`): Mesh-Felder eines Automodells nur einmal lesen. `surface_get_arrays` holt sie von der Grafikkarte zurück, und die
## muss dafür leerlaufen: ein Ruckler bei jedem Auto, das im Spiel entsteht (klauen, angefahren).
static func _source_arrays(src: ArrayMesh, surface: int) -> Array:
	var key := "%d:%d" % [src.get_instance_id(), surface]
	if not _source_cache.has(key):
		_source_cache[key] = [src, src.surface_get_arrays(surface)]      # hält das Modell fest, damit seine Nummer nicht neu vergeben wird
	return (_source_cache[key][1] as Array).duplicate()


func setup(src: ArrayMesh, paint: Color, aabb: AABB) -> void:
	size = aabb.size
	_paint_color = paint
	base_y = aabb.position.y
	_max_dent = Balance.CAR_DENT_MAX
	var glass_min_z := 1e9
	var glass_max_z := -1e9
	for s in src.get_surface_count():
		var arrays := _source_arrays(src, s)
		var name := src.surface_get_name(s)
		var mat := src.surface_get_material(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if name == "glass":
			for v in verts:
				glass_min_z = minf(glass_min_z, v.z)
				glass_max_z = maxf(glass_max_z, v.z)
		if name == "light_front":
			# links und rechts trennen: Dreiecke nach der Seite ihres Schwerpunkts
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for side in [-1.0, 1.0]:
				var part := PackedInt32Array()
				for t in floori(idx.size() / 3.0):
					var cx := (verts[idx[t * 3]].x + verts[idx[t * 3 + 1]].x + verts[idx[t * 3 + 2]].x) / 3.0
					if (cx < 0.0) == (side < 0.0):
						part.append(idx[t * 3])
						part.append(idx[t * 3 + 1])
						part.append(idx[t * 3 + 2])
				var a2 := arrays.duplicate()
				a2[Mesh.ARRAY_INDEX] = part
				var m2: Material = mat.duplicate() if mat != null else null
				light_materials[0 if side < 0.0 else 1] = m2
				_surfaces.append({"arrays": a2, "orig": verts.duplicate(), "cur": verts.duplicate(), "mat": m2, "name": name})
			continue
		var m: Material = mat
		if m is ShaderMaterial:
			m = (m as ShaderMaterial).duplicate()
			(m as ShaderMaterial).set_shader_parameter("tint", paint)
			_paints.append(m)
			arrays[Mesh.ARRAY_COLOR] = _colors_of(arrays)
		elif name == "glass" and m is StandardMaterial3D:
			m = (m as StandardMaterial3D).duplicate()
			glass_material = m as StandardMaterial3D
			_glass_base = glass_material.albedo_color
		elif name == "light_rear" and m is StandardMaterial3D:
			m = (m as StandardMaterial3D).duplicate()
			rear_material = m as StandardMaterial3D
		_surfaces.append({"arrays": arrays, "orig": verts.duplicate(), "cur": verts.duplicate(), "mat": m, "name": name})
	for sf in _surfaces:
		var o: PackedVector3Array = sf["orig"]
		if o.size() > 0:
			var b := AABB(o[0], Vector3.ZERO)
			for v in o:
				b = b.expand(v)
			sf["box"] = b
	if glass_min_z > 1e8:
		glass_min_z = -size.z * 0.15
		glass_max_z = size.z * 0.3
	hood_back_z = glass_min_z - 0.03
	trunk_front_z = glass_max_z + 0.03
	hood_y = base_y + size.y * 0.42
	trunk_y = hood_y
	rebuild()


func rebuild() -> void:
	var out := ArrayMesh.new()
	# Leistung (20.12.2026): Nur Punkte, die das Biegen oder ein fehlendes Teil überhaupt treffen kann, laufen durch `_bent`;
	# der Rest wird übernommen. Vorher lief jeder Punkt (rund 6000 je Auto) zweimal je Unfall durch eine Skriptfunktion.
	var front_lim := -INF
	if _bend_front > 0.001:
		front_lim = maxf(hood_back_z, -size.z * 0.5 + 0.42)
	var rear_lim := INF
	if _bend_rear > 0.001:
		rear_lim = minf(trunk_front_z, size.z * 0.5 - 0.42)
	var any_lost := not _lost.is_empty()
	for sf in _surfaces:
		var arrays: Array = sf["arrays"]
		var cur: PackedVector3Array = sf["cur"]
		var shaped: PackedVector3Array
		if any_lost:
			shaped = PackedVector3Array()
			shaped.resize(cur.size())
			for i in cur.size():
				shaped[i] = _bent(cur[i])
		else:
			shaped = cur.duplicate()
			if front_lim > -INF or rear_lim < INF:
				for i in cur.size():
					var v := cur[i]
					if v.z < front_lim or v.z > rear_lim:
						shaped[i] = _bent_core(v)
		arrays[Mesh.ARRAY_VERTEX] = shaped
		if sf["mat"] is ShaderMaterial and arrays[Mesh.ARRAY_COLOR] != null and _paints.has(sf["mat"]):
			arrays[Mesh.ARRAY_COLOR] = _worn_colors(sf, shaped)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var s := out.get_surface_count() - 1
		out.surface_set_name(s, sf["name"])
		if sf["mat"] != null:
			out.surface_set_material(s, sf["mat"])
	mesh = out


static func _colors_of(arrays: Array) -> PackedColorArray:
	if arrays[Mesh.ARRAY_COLOR] != null:
		return (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()      # die Felder des Modells teilen sich alle Autos
	var col := PackedColorArray()
	col.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	col.fill(Color.WHITE)
	return col


## Vertex-Farben des Lacks: Alpha 1 = heil, 0 = ab `CRUMPLE_FULL` Verschiebung ganz zerbeult. Der Lack-Shader nimmt dort die Normale der
## Dreiecksfläche statt der weichen aus dem Modell, sonst spiegelte die Beule wie heiles Blech. Heile Autos kosten nur einen Vergleich.
const CRUMPLE_FULL := 0.07
func _worn_colors(sf: Dictionary, shaped: PackedVector3Array) -> PackedColorArray:
	var orig: PackedVector3Array = sf["orig"]
	var col: PackedColorArray = (sf["arrays"] as Array)[Mesh.ARRAY_COLOR]
	if shaped == orig:
		if bool(sf.get("worn", false)):
			sf["worn"] = false
			for i in col.size():
				col[i].a = 1.0
		return col
	sf["worn"] = true
	for i in col.size():
		var d := shaped[i].distance_squared_to(orig[i])
		col[i].a = 1.0 if d < 0.000001 else 1.0 - minf(sqrt(d) / CRUMPLE_FULL, 1.0)
	return col


## Beule: Punkte im Umkreis von `local_point` rutschen in Stoßrichtung (`local_dir`) und knittern leicht.
## `now` false: das Mesh erst beim nächsten `rebuild` (oder `set_bend`) neu bauen (ein Unfall baut so nur einmal).
func dent(local_point: Vector3, local_dir: Vector3, amount: float, now := true) -> void:
	var radius := 0.55 + amount * 0.016
	var depth := minf(amount * 0.0065, _max_dent)
	var dir := local_dir.normalized()
	for sf in _surfaces:
		var cur: PackedVector3Array = sf["cur"]
		var orig: PackedVector3Array = sf["orig"]
		# Teile, deren Hülle (mit größtmöglicher Beule) die Kugel nicht erreicht, bleiben unberührt
		var box: AABB = sf.get("box", AABB())
		if box.size != Vector3.ZERO and not box.grow(radius + _max_dent).has_point(local_point):
			continue
		for i in cur.size():
			var v := cur[i]
			var d := v.distance_to(local_point)
			if d >= radius:
				continue
			var f := 1.0 - d / radius
			f = f * f * (3.0 - 2.0 * f)
			var h := _wave(orig[i])
			var move := dir * depth * f + Vector3(h.x, h.y * 0.5, h.z) * depth * 0.28 * f
			var nv := v + move
			# nie weiter als _max_dent vom Original entfernt
			var off := nv - orig[i]
			if off.length() > _max_dent:
				nv = orig[i] + off.normalized() * _max_dent
			cur[i] = nv
		sf["cur"] = cur
	if now:
		rebuild()


## Größte Verschiebung eines Punktes gegenüber dem heilen Auto (m), ohne Biegen von Haube und Stoßstange.
func max_displacement() -> float:
	var m := 0.0
	for sf in _surfaces:
		var cur: PackedVector3Array = sf["cur"]
		var orig: PackedVector3Array = sf["orig"]
		for i in cur.size():
			m = maxf(m, cur[i].distance_to(orig[i]))
	return m


## Größte Verschiebung inklusive Biegen (so, wie es gezeichnet wird).
func max_shown_displacement() -> float:
	var m := 0.0
	for sf in _surfaces:
		var cur: PackedVector3Array = sf["cur"]
		var orig: PackedVector3Array = sf["orig"]
		for i in cur.size():
			m = maxf(m, _bent(cur[i]).distance_to(orig[i]))
	return m


## Alles wieder heil.
func reset() -> void:
	for sf in _surfaces:
		sf["cur"] = (sf["orig"] as PackedVector3Array).duplicate()
	_bend_front = 0.0
	_bend_rear = 0.0
	_lost.clear()
	for m in _paints:
		(m as ShaderMaterial).set_shader_parameter("tint", _paint_color)
	rebuild()


## Aufgebogene Haube und Stoßstange: `front`/`rear` von 0 (heil) bis 1 (hängt); `side` bestimmt, welches Ende der Stoßstange sinkt.
func set_bend(front: float, rear: float, side: float) -> void:
	_bend_front = clampf(front, 0.0, 1.0)
	_bend_rear = clampf(rear, 0.0, 1.0)
	if absf(side) > 0.05:
		_bend_side = signf(side)
		_rear_side = -signf(side)
	rebuild()


## Glas: 0 heil, 1 gesprungen, 2 zerstört. **Die Scheiben bleiben undurchsichtig und dunkel** (Rückmeldung des Spielers, mehrfach):
## Sprünge sind helle Risse auf dunklem Grund (Textur mit Dreifach-Projektion, braucht keine UV), nie durchsichtig, nie milchig weiß.
func set_glass_state(level: int) -> void:
	if glass_material == null:
		return
	var gm := glass_material
	gm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	match level:
		0:
			gm.albedo_color = _glass_base
			gm.albedo_texture = null
			gm.uv1_triplanar = false
			gm.roughness = 0.1
		1:
			_apply_cracks(gm, false)
			gm.roughness = 0.45
		_:
			_apply_cracks(gm, true)
			gm.roughness = 0.8


func _apply_cracks(gm: StandardMaterial3D, dense: bool) -> void:
	gm.albedo_color = Color.WHITE
	gm.albedo_texture = _crack_texture(dense)
	gm.uv1_triplanar = true
	gm.uv1_world_triplanar = false
	gm.uv1_scale = Vector3(0.7, 0.7, 0.7)         # eine Wiederholung etwa alle 1,4 m (Wagenkoordinaten)


static var _crack_cache: Dictionary = {}


## Dunkle Scheibe mit hellen Rissen (Spinnennetz um zwei bis drei Einschlagpunkte); fest aus einem Schlüssel gewürfelt, nur einmal gebaut.
static func _crack_texture(dense: bool) -> ImageTexture:
	if _crack_cache.has(dense):
		return _crack_cache[dense]
	var edge := 256
	var base := Color(0.045, 0.05, 0.058) if dense else Color(0.13, 0.15, 0.17)
	var line := Color(0.46, 0.5, 0.55) if dense else Color(0.68, 0.73, 0.78)
	var img := Image.create(edge, edge, false, Image.FORMAT_RGBA8)
	img.fill(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90417 if dense else 51233
	var centers := 3 if dense else 2
	for _c in centers:
		var cx := rng.randf_range(0.2, 0.8) * edge
		var cy := rng.randf_range(0.2, 0.8) * edge
		var rays := rng.randi_range(10, 14) if dense else rng.randi_range(6, 9)
		for r in rays:
			var ang := TAU * (float(r) + rng.randf_range(-0.3, 0.3)) / float(rays)
			var length := rng.randf_range(0.22, 0.55) * edge
			var x := cx
			var y := cy
			var steps := 6
			for st in steps:
				var a := ang + rng.randf_range(-0.22, 0.22)
				var nx := x + cos(a) * length / float(steps)
				var ny := y + sin(a) * length / float(steps)
				_crack_line(img, x, y, nx, ny, line)
				x = nx
				y = ny
		# ein bis zwei Ringe um den Einschlag
		for ring in (3 if dense else 2):
			var rad := (0.07 + 0.07 * float(ring)) * edge
			var seg := 14
			var px := cx + rad
			var py := cy
			for k in range(1, seg + 1):
				var a2 := TAU * float(k) / float(seg)
				var rr := rad * rng.randf_range(0.85, 1.12)
				var qx := cx + cos(a2) * rr
				var qy := cy + sin(a2) * rr
				if rng.randf() < 0.8:
					_crack_line(img, px, py, qx, qy, line)
				px = qx
				py = qy
	var tex := ImageTexture.create_from_image(img)
	_crack_cache[dense] = tex
	return tex


## Linie in das Bild (die Textur wiederholt sich: Koordinaten laufen um).
static func _crack_line(img: Image, x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	var w := img.get_width()
	var n := maxi(1, int(maxf(absf(x1 - x0), absf(y1 - y0))))
	for i in n + 1:
		var t := float(i) / float(n)
		var px := posmod(int(round(lerpf(x0, x1, t))), w)
		var py := posmod(int(round(lerpf(y0, y1, t))), w)
		img.set_pixel(px, py, col)


## Ein Teil ist abgefallen: Die Karosserie bekommt dort eine glatte Lücke (Stoßstange flach abgeschnitten, Tür eingedrückt).
func lose_part(kind: String) -> void:
	_lost[kind] = true
	rebuild()


func has_lost(kind: String) -> bool:
	return _lost.has(kind)


## Ausgebrannt: jede Fläche bekommt Ruß statt Lack, Lampen und Glas; wo Scheiben waren, sind dunkle Löcher.
func char_all(soot: Material, hole: Material) -> void:
	for sf in _surfaces:
		sf["mat"] = hole if sf["name"] in ["glass", "light_front", "light_rear"] else soot
	rebuild()


func _bent(v: Vector3) -> Vector3:
	var p := _bent_core(v)
	if not _lost.is_empty():
		p = _gaps(p)
	return p


func _gaps(v: Vector3) -> Vector3:
	var p := v
	var fz := -size.z * 0.5
	var rz := size.z * 0.5
	var low := base_y + size.y * 0.4
	if _lost.has("bumper_f") and p.z < fz + 0.34 and p.y < low:
		p.z = fz + 0.34
	if _lost.has("bumper_r") and p.z > rz - 0.34 and p.y < low:
		p.z = rz - 0.34
	var door_lo := hood_back_z + 0.35
	var door_hi := trunk_front_z - 0.35
	if p.z > door_lo and p.z < door_hi and p.y > base_y + 0.3 and p.y < base_y + size.y * 0.62:
		var lim := size.x * 0.5 - 0.15
		if _lost.has("door_l") and p.x < -lim:
			p.x = -lim
		if _lost.has("door_r") and p.x > lim:
			p.x = lim
	return p


func _bent_core(v: Vector3) -> Vector3:
	var p := v
	if _bend_front > 0.001:
		# Haube: biegt sich ab der Windschutzscheibe nach oben, je weiter vorn, desto stärker
		if p.z < hood_back_z and p.y > hood_y:
			var w := clampf((hood_back_z - p.z) / 0.9, 0.0, 1.0)
			var ang := _bend_front * 0.5 * w
			var rz := p.z - hood_back_z
			var ry := p.y - hood_y
			p.y = hood_y + ry * cos(ang) - rz * sin(ang)
			p.z = hood_back_z + ry * sin(ang) + rz * cos(ang)
		# Stoßstange: tief unten und ganz vorn, ein Ende sinkt, das Ganze rückt etwas zur Seite
		var front_z := -size.z * 0.5
		if p.z < front_z + 0.42 and p.y < base_y + size.y * 0.42:
			var along := clampf(p.x * _bend_side / (size.x * 0.4) * 0.5 + 0.5, 0.0, 1.0)
			var ends := clampf((front_z + 0.42 - p.z) / 0.42, 0.0, 1.0)
			p.y -= 0.17 * _bend_front * along * along * ends
			p.x += 0.05 * _bend_front * _bend_side * ends
			p.z += 0.06 * _bend_front * along * ends
	if _bend_rear > 0.001:
		if p.z > trunk_front_z and p.y > trunk_y:
			var w2 := clampf((p.z - trunk_front_z) / 0.7, 0.0, 1.0)
			var ang2 := _bend_rear * 0.45 * w2
			var rz2 := p.z - trunk_front_z
			var ry2 := p.y - trunk_y
			p.y = trunk_y + ry2 * cos(ang2) + rz2 * sin(ang2)
			p.z = trunk_front_z - ry2 * sin(ang2) + rz2 * cos(ang2)
		var rear_z := size.z * 0.5
		if p.z > rear_z - 0.42 and p.y < base_y + size.y * 0.42:
			var along2 := clampf(p.x * _rear_side / (size.x * 0.4) * 0.5 + 0.5, 0.0, 1.0)
			var ends2 := clampf((p.z - (rear_z - 0.42)) / 0.42, 0.0, 1.0)
			p.y -= 0.17 * _bend_rear * along2 * along2 * ends2
			p.x += 0.05 * _bend_rear * _rear_side * ends2
	return p


## Knitterfalten: ein weiches Wellenfeld im Raum (Falten von 15 bis 40 cm) statt eines Wurfs je Punkt. Leuchten, Dichtungen und Zierleisten
## liegen nur Millimeter über dem Blech: Sie wandern so mit ihm mit, statt darin zu versinken.
static func _wave(v: Vector3) -> Vector3:
	return Vector3(
		sin(v.y * 19.0 + v.z * 13.0 + 1.7) * 0.6 + sin(v.z * 27.0 - v.y * 9.0) * 0.4,
		sin(v.z * 17.0 + v.x * 15.0 + 0.6) * 0.6 + sin(v.x * 25.0 + v.z * 8.0) * 0.4,
		sin(v.x * 18.0 - v.y * 14.0 + 2.9) * 0.6 + sin(v.y * 26.0 + v.x * 10.0) * 0.4)
