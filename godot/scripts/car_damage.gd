class_name CarDamage
extends RefCounted
## Sichtbarer Schaden an der Karosserie eines fahrbaren Autos. Das Mesh des Autos wird je Fahrzeug kopiert; Beulen verschieben
## die Eckpunkte aller Teile gemeinsam (Lack, Glas, Kunststoff, Lichter), damit nichts auseinanderfällt. Dazu kommen
## eine aufgebogene Haube (vorn) bzw. Heckklappe (hinten) und eine hängende Stoßstange. Die Scheinwerfer bekommen je Seite ein
## eigenes Material, damit sie einzeln flackern oder ausfallen können. Alles ist reine Geometrie und läuft ohne Shader-Tricks.
##
## Koordinaten sind die des Autos: vorn ist −Z, rechts +X.

## Die Karosserie, wie sie gerade aussieht. Wer sie liest, bekommt sie fertig; `rebuild` merkt sich nur, dass sie veraltet ist (Auftrag 67).
var mesh: ArrayMesh:
	get:
		if shell != null:
			return shell
		if _stale:
			_stale = false
			_build()
		return mesh
var _stale := false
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
var dents: Array = []                    # [Ort, Richtung, Radius, Tiefe] je Beule; das feine Netz am Platz rechnet sie im Shader nach (`AutoFein`)
var _max_dent := 0.5
var glass := CarGlass.new()                   # Zustand jeder Scheibe (Auftrag 63)
var _charred := false
var shell: ArrayMesh                           # ausgebranntes Gerippe (Auftrag 66, `CarWreck`): Beulen ändern daran nichts mehr
var _lost := {}                               # abgefallene Teile: "bumper_f", "bumper_r", "door_l", "door_r"
var cut: PanelCut                              # Fugen des Modells (Auftrag 67), null = keine
var open_parts := {}                           # Teile, die lose am Scharnier hängen (`PanelRig`): nicht mehr im Netz der Karosserie
var panel_meshes := {}:                        # ... sondern hier, mit denselben Beulen; wie `mesh` erst gebaut, wenn jemand liest
	get:
		if _stale and shell == null:
			_stale = false
			_build()
		return panel_meshes
var _paint_color := Color.WHITE
var _paints: Array = []                       # Lack-Materialien (für `scorch`)


static var _source_cache := {}
static var _plate_cache := {}
var _plates: Array = []                       # Kennzeichen vorn und hinten (AABB): bleiben beim Beulen in einem Stück
const PLATE_COLORS := [Color(0.80, 0.80, 0.76), Color(0.01, 0.05, 0.35)]       # wie in `tools/build_cars.py`


## Wo die Kennzeichen sitzen (nach der Farbe im Modell). Ohne das zerriss jede Beule das Schild: Die Zeichen liegen nur 1 mm davor.
static func _plates_of(src: ArrayMesh) -> Array:
	var key := src.get_instance_id()
	if _plate_cache.has(key):
		return _plate_cache[key]
	var out: Array = []
	for s in src.get_surface_count():
		if src.surface_get_name(s) != "plastic":
			continue
		var arr := _source_arrays(src, s)
		if arr[Mesh.ARRAY_COLOR] == null:
			continue
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var found := [null, null]
		for i in cols.size():
			var c := cols[i]
			for want: Color in PLATE_COLORS:
				if absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) < 0.03:
					var k := 0 if verts[i].z < 0.0 else 1
					found[k] = AABB(verts[i], Vector3.ZERO) if found[k] == null else (found[k] as AABB).expand(verts[i])
		for b: Variant in found:
			if b != null and (b as AABB).size.x < 0.8:
				out.append(AABB((b as AABB).position - Vector3(0.022, 0.02, 0.03), (b as AABB).size + Vector3(0.044, 0.04, 0.06)))
	_plate_cache[key] = out
	return out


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
	_plates = _plates_of(src)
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
		if CarModels.is_paint(m):
			m = (m as ShaderMaterial).duplicate()
			(m as ShaderMaterial).set_shader_parameter("tint", paint)
			_paints.append(m)
			arrays[Mesh.ARRAY_COLOR] = _colors_of(arrays)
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
	glass.setup(src, base_y)
	hood_back_z = glass_min_z - 0.03
	trunk_front_z = glass_max_z + 0.03
	hood_y = base_y + size.y * 0.42
	trunk_y = hood_y
	rebuild()


## Etwas hat sich geändert: Gebaut wird erst, wenn jemand `mesh` liest. Ein Unfall ändert Beulen, Haube, Scheiben und Teile nacheinander und
## baute die Karosserie dafür bis zu viermal im selben Bild (je 3 bis 4 ms).
func rebuild() -> void:
	_stale = true


const SHOW_BUDGET_US := 4000
static var _waiting: Array = []        # [CarDamage, MeshInstance3D]: Autos, deren Bild noch nachgezogen wird


## Zeigt den neuen Stand am Auto: noch vor dem nächsten Bild. Beschädigt ein Knall viele Autos zugleich, kommt das erste sofort dran und
## die übrigen in den nächsten Bildern, sonst stünde das Spiel kurz. Lose Türen und Hauben (`PanelRig`) ziehen im selben Schritt mit.
## `now`: sofort, für ein Teil, das gerade auf- oder zugeht (sonst fehlte es ein Bild lang).
func show_on(mi: MeshInstance3D, now := false) -> void:
	if now:
		_waiting = _waiting.filter(func(w: Array) -> bool: return w[0] != self)
		_show(self, mi)
		return
	for w: Array in _waiting:
		if w[0] == self:
			return
	_waiting.append([self, mi])
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(_show_waiting):
		tree.process_frame.connect(_show_waiting)


static func _show_waiting() -> void:
	var t0 := Time.get_ticks_usec()
	while not _waiting.is_empty():
		var w: Array = _waiting.pop_front()
		if is_instance_valid(w[1]):
			_show(w[0], w[1])
			if Time.get_ticks_usec() - t0 > SHOW_BUDGET_US:
				break
	if _waiting.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_show_waiting)


static func _show(damage: CarDamage, mi: MeshInstance3D) -> void:
	mi.mesh = damage.mesh
	var rig := mi.get_node_or_null("Klappen")
	if rig != null:
		rig.call("take_meshes")


func _build() -> void:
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
	var shards: Array = []
	var off := {}
	if cut != null and not (open_parts.is_empty() and _lost.is_empty()):
		off = open_parts.duplicate()
		off.merge(_lost)
	var pieces := {}
	panel_meshes.clear()
	for sf in _surfaces:
		var arrays: Array = sf["arrays"]
		var cur: PackedVector3Array = sf["cur"]
		var mat: Material = sf["mat"]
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
		if sf["name"] == "plastic" and (front_lim > -INF or rear_lim < INF or any_lost):
			_plates_stiff(sf, shaped)
		arrays[Mesh.ARRAY_VERTEX] = shaped
		if sf["mat"] is ShaderMaterial and arrays[Mesh.ARRAY_COLOR] != null and _paints.has(sf["mat"]):
			arrays[Mesh.ARRAY_COLOR] = _worn_colors(sf, shaped)
		if sf["name"] == "glass" and glass.damaged() and not _charred:
			mat = glass.material
			arrays[Mesh.ARRAY_TEX_UV] = glass.layout["uv"]
			arrays[Mesh.ARRAY_TEX_UV2] = glass.layout["uv2"]
			shards = glass.shard_arrays(shaped)
		if not off.is_empty():
			for kind: String in open_parts:
				var part := cut.panel_arrays(sf["name"], arrays, kind)
				if sf["name"] == "glass" and glass.damaged():
					part = glass.without_open(part)
				if part.is_empty():
					continue
				if not pieces.has(kind):
					pieces[kind] = []
					panel_meshes[kind] = ArrayMesh.new()
				(pieces[kind] as Array).append(part)
				PanelCut._add(panel_meshes[kind], part, sf["name"], mat)
			arrays = arrays.duplicate()
			arrays[Mesh.ARRAY_INDEX] = cut.body_index(sf["name"], arrays[Mesh.ARRAY_INDEX], cur.size(), off)
			if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var s := out.get_surface_count() - 1
		out.surface_set_name(s, sf["name"])
		if mat != null:
			out.surface_set_material(s, mat)
	for kind: String in pieces:
		PanelCut.add_liner(panel_meshes[kind], pieces[kind], PanelCut.liner_tint(kind, _paint_color))
	if not shards.is_empty():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shards)
		out.surface_set_name(out.get_surface_count() - 1, "splitter")
		out.surface_set_material(out.get_surface_count() - 1, CarGlass.shard_material())
	mesh = out


## Kennzeichen beim Biegen: Halter, Schild und Zeichen liegen nur einen Millimeter übereinander. Jeder Punkt für sich gebogen, stachen die
## Lagen durcheinander (zerfetztes Schild). Darum folgt das ganze Schild seinen beiden Enden. Ist die Stoßstange ab, ist es mit weg.
func _plates_stiff(sf: Dictionary, shaped: PackedVector3Array) -> void:
	var orig: PackedVector3Array = sf["orig"]
	var cur: PackedVector3Array = sf["cur"]
	if not sf.has("plates"):
		var lists: Array = []
		for plate: AABB in _plates:
			var list := PackedInt32Array()
			for i in orig.size():
				if plate.has_point(orig[i]):
					list.append(i)
			lists.append(list)
		sf["plates"] = lists
	for k in _plates.size():
		var list: PackedInt32Array = sf["plates"][k]
		if list.is_empty():
			continue
		var plate: AABB = _plates[k]
		var c := plate.get_center()
		var gone := _lost.has("bumper_f" if c.z < 0.0 else "bumper_r") and c.y < base_y + size.y * 0.4
		var moved := cur[list[0]] - orig[list[0]]
		var half := Vector3(plate.size.x * 0.5, 0, 0)
		var left := _bent(c - half + moved) - (c - half)
		var right := _bent(c + half + moved) - (c + half)
		for i in list:
			shaped[i] = c if gone else orig[i] + left.lerp(right, (orig[i].x - plate.position.x) / plate.size.x)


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
	dents.append([local_point, dir, radius, depth])
	var shifts: Array = []
	for plate: AABB in _plates:
		shifts.append(_plate_shift(plate, local_point, dir, radius, depth))
	for sf in _surfaces:
		var cur: PackedVector3Array = sf["cur"]
		var orig: PackedVector3Array = sf["orig"]
		# Teile, deren Hülle (mit größtmöglicher Beule) die Kugel nicht erreicht, bleiben unberührt
		var box: AABB = sf.get("box", AABB())
		if box.size != Vector3.ZERO and not box.grow(radius + _max_dent).has_point(local_point):
			continue
		var stiff: Array = _plates if String(sf["name"]) in ["plastic", "metal"] else []
		for i in cur.size():
			var nv := cur[i]
			var whole := -1
			for k in stiff.size():
				if (stiff[k] as AABB).has_point(orig[i]):
					whole = k
					break
			if whole >= 0:                            # Kennzeichen: alle Punkte gleich weit, verschoben, nie zerrissen
				nv += shifts[whole]
			else:
				var d := nv.distance_to(local_point)
				if d >= radius:
					continue
				nv += _dent_move(orig[i], d, dir, radius, depth)
			# nie weiter als _max_dent vom Original entfernt
			var off := nv - orig[i]
			if off.length() > _max_dent:
				nv = orig[i] + off.normalized() * _max_dent
			cur[i] = nv
		sf["cur"] = cur
	if now:
		rebuild()


## Verschiebung eines Punktes im Abstand `d` vom Treffer.
static func _dent_move(at: Vector3, d: float, dir: Vector3, radius: float, depth: float) -> Vector3:
	var f := maxf(1.0 - d / radius, 0.0)
	f = f * f * (3.0 - 2.0 * f)
	var h := _wave(at)
	return dir * depth * f + Vector3(h.x, h.y * 0.5, h.z) * depth * 0.28 * f


## So weit rückt ein Kennzeichen: wie die Stelle seiner Fläche, die am wenigsten nachgibt (sonst stäche dort das Blech hindurch), und eine
## Spur weniger, denn zwischen den Messpunkten wellt sich das Blech.
static func _plate_shift(plate: AABB, local_point: Vector3, dir: Vector3, radius: float, depth: float) -> Vector3:
	var c := plate.get_center()
	var way := signf(c.z)
	var best := Vector3.ZERO
	var out := -INF
	var hit := false
	for x: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		for y: float in [-0.5, 0.0, 0.5]:
			var q := c + Vector3(x * plate.size.x, y * plate.size.y, 0.0)
			var d := q.distance_to(local_point)
			hit = hit or d < radius
			var m := _dent_move(q, d, dir, radius, depth)
			if m.z * way > out:
				out = m.z * way
				best = m
	return best + Vector3(0, 0, way * 0.008) if hit else Vector3.ZERO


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
	shell = null
	if _charred:
		_charred = false
		for sf in _surfaces:
			sf["mat"] = sf["clean"]
	glass.clear()
	dents.clear()
	for sf in _surfaces:
		sf["cur"] = (sf["orig"] as PackedVector3Array).duplicate()
	_bend_front = 0.0
	_bend_rear = 0.0
	_lost.clear()
	open_parts.clear()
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


## Alle Scheiben auf einen Stand: 0 heil, 1 gesprungen, 2 zerstört (Spielstände ohne einzelne Scheiben, Explosion). Danach zeigt `mesh` den neuen
## Stand. Einzelne Treffer: `glass.hit`, `glass.open`, dann `rebuild`. Die Fläche bleibt in jedem Zustand deckend.
func set_glass_state(level: int) -> void:
	glass.clear()
	for p in glass.pane_count():
		var c := glass.center(p)
		if glass.laminated(p) and level > 0:
			glass.hit(p, c + Vector3(-0.32, 0.04, 0.0), 0.45 + 0.25 * level, false)
			if level > 1:
				glass.hit(p, c + Vector3(0.38, -0.08, 0.0), 0.5, false)
		elif level > 1:
			glass.open(p)
	rebuild()


## Ein Teil ist abgefallen: Die Karosserie bekommt dort eine glatte Lücke (Stoßstange flach abgeschnitten, Tür eingedrückt).
func lose_part(kind: String) -> void:
	_lost[kind] = true
	rebuild()


func has_lost(kind: String) -> bool:
	return _lost.has(kind)


## Der Lack dieses einen Autos (Auftrag 66: die Folie der Fahrdienste liegt im Lack, `HailBrand.dress`).
func paints() -> Array:
	return _paints


## Ausgebrannt: jede Fläche bekommt Ruß statt Lack, Lampen und Glas; wo Scheiben waren, sind dunkle Löcher.
func char_all(soot: Material, hole: Material) -> void:
	if not _charred:
		for sf in _surfaces:
			sf["clean"] = sf["mat"]
	_charred = true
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
	if cut != null:
		return p                              # Türen fehlen wirklich (Auftrag 67), dahinter liegt der Innenraum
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
	# Haube und Heckklappe knicken in der Mitte hoch wie ein Zelt; an Scharnier, Vorderkante und Kotflügeln bleiben sie fest. (Auftrag 63: Vorher
	# drehte sich alles oberhalb von `hood_y` hoch, auch die obere Hälfte von Grill und Scheinwerfern: schwarze Flächen, einen halben Meter hoch.)
	var low := base_y + size.y * 0.42
	if _bend_front > 0.001:
		p = _buckle(p, _bend_front, hood_back_z, -1.0, hood_y)
		# Stoßstange: tief unten und ganz vorn, ein Ende sinkt, das Ganze rückt etwas zur Seite
		var front_z := -size.z * 0.5
		if p.z < front_z + 0.42 and p.y < low:
			var along := clampf(p.x * _bend_side / (size.x * 0.4) * 0.5 + 0.5, 0.0, 1.0)
			var ends := clampf((front_z + 0.42 - p.z) / 0.42, 0.0, 1.0) * smoothstep(low, low - 0.2, p.y)
			p.y -= 0.17 * _bend_front * along * along * ends
			p.x += 0.05 * _bend_front * _bend_side * ends
			p.z += 0.06 * _bend_front * along * ends
	if _bend_rear > 0.001:
		p = _buckle(p, _bend_rear, trunk_front_z, 1.0, trunk_y)
		var rear_z := size.z * 0.5
		if p.z > rear_z - 0.42 and p.y < low:
			var along2 := clampf(p.x * _rear_side / (size.x * 0.4) * 0.5 + 0.5, 0.0, 1.0)
			var ends2 := clampf((p.z - (rear_z - 0.42)) / 0.42, 0.0, 1.0) * smoothstep(low, low - 0.2, p.y)
			p.y -= 0.17 * _bend_rear * along2 * along2 * ends2
			p.x += 0.05 * _bend_rear * _rear_side * ends2
	return p


## Knick einer Klappe zwischen Scharnier (`hinge`) und Wagenende (`dir` −1 vorn, 1 hinten): stetig, am Rand null.
func _buckle(p: Vector3, amount: float, hinge: float, dir: float, y0: float) -> Vector3:
	var t := (p.z - hinge) * dir / maxf(size.z * 0.5 - hinge * dir, 0.2)
	if t <= 0.0 or p.y <= y0:
		return p
	t = minf(t, 1.0)
	var up := smoothstep(y0, y0 + 0.16, p.y)
	var ridge := pow(sin(PI * pow(t, 0.85)), 1.5)
	var across := 1.0 - smoothstep(0.26, 0.44, absf(p.x) / size.x)
	p.y += amount * 0.20 * ridge * across * up
	p.z -= dir * amount * 0.07 * t * up
	return p


## Knitterfalten: ein weiches Wellenfeld im Raum (Falten von 15 bis 40 cm) statt eines Wurfs je Punkt. Leuchten, Dichtungen und Zierleisten
## liegen nur Millimeter über dem Blech: Sie wandern so mit ihm mit, statt darin zu versinken.
static func _wave(v: Vector3) -> Vector3:
	return Vector3(
		sin(v.y * 19.0 + v.z * 13.0 + 1.7) * 0.6 + sin(v.z * 27.0 - v.y * 9.0) * 0.4,
		sin(v.z * 17.0 + v.x * 15.0 + 0.6) * 0.6 + sin(v.x * 25.0 + v.z * 8.0) * 0.4,
		sin(v.x * 18.0 - v.y * 14.0 + 2.9) * 0.6 + sin(v.y * 26.0 + v.x * 10.0) * 0.4)
