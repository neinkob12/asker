class_name CarGlass
extends RefCounted
## Die Scheiben eines fahrbaren Autos (Auftrag 63). Jede Scheibe zählt für sich: Die Frontscheibe ist Verbundglas (reißt als Spinnennetz, bekommt
## Löcher, hängt am Ende offen, fällt aber nie ganz heraus), alle anderen sind Einscheibenglas (krümeln und fallen heraus). Was man sieht:
##  - Sprünge, Einschüsse, Krümel und der Innenraum dahinter: `autoglas.gdshader` (die Fläche bleibt deckend, nie sieht man durch das Auto)
##  - Splitter, die im Rahmen stecken: echte kleine Dreiecke am Rand der offenen Scheibe (`shard_arrays`)
## Die Aufteilung der Glasfläche in Scheiben wird je Modell einmal gerechnet (`layout`). Heile Autos zahlen nichts: Sie behalten ihr Material.

const MAX_HITS := 16                # wie im Shader
const MAX_PANES := 20
const MAX_SPATS := 8
enum { WHOLE, CRAZED, OPEN }

static var _layouts := {}
static var _shard_mat: StandardMaterial3D

var layout := {}
var state: PackedInt32Array = []    # je Scheibe WHOLE, CRAZED (nur Einscheibenglas) oder OPEN
var hits: Array = []                # {pane, uv, reach, shot}
var spats: Array = []               # Blut innen an der Scheibe (Auftrag 67): Vector4(uv, Größe, Scheibe)
var material: ShaderMaterial        # erst ab dem ersten Schaden
var _next := 0


func setup(src: ArrayMesh, base_y: float) -> void:
	layout = layout_of(src, base_y)
	state.resize((layout["panes"] as Array).size())


func damaged() -> bool:
	return material != null


func clear() -> void:
	state.fill(WHOLE)
	hits.clear()
	spats.clear()
	_next = 0
	material = null


## Zustand für das Spiel: 0 heil, 1 gesprungen, 2 mindestens eine Scheibe offen.
func level() -> int:
	var l := 0 if hits.is_empty() else 1
	for s in state:
		l = maxi(l, s)
	return l


func pane_count() -> int:
	return state.size()


func laminated(p: int) -> bool:
	return bool(layout["panes"][p]["front"])


## Scheiben nach Abstand zu einem Punkt des Autos: [[Abstand, Scheibe, nächster Punkt], …], die nächste zuerst.
func by_distance(local: Vector3) -> Array:
	var out: Array = []
	var pts: PackedVector3Array = layout["verts"]
	for p in state.size():
		var best := INF
		var at := Vector3.ZERO
		for t: Vector3i in layout["panes"][p]["tris"]:
			for q: Vector3 in [pts[t.x], pts[t.y], pts[t.z], (pts[t.x] + pts[t.y] + pts[t.z]) / 3.0]:
				var d := q.distance_squared_to(local)
				if d < best:
					best = d
					at = q
		out.append([sqrt(best), p, at])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## Strahl im Raum des Autos gegen die Scheiben: {pane, point} oder leer.
## `side` 1: nur Scheiben, in die der Strahl hineingeht, -1: nur solche, durch die er hinausgeht, 0: alle.
func ray(from: Vector3, dir: Vector3, side := 0) -> Dictionary:
	var pts: PackedVector3Array = layout["verts"]
	var best := INF
	var out := {}
	for p in state.size():
		if side != 0 and (layout["panes"][p]["normal"] as Vector3).dot(dir) * side >= 0.0:
			continue
		for t: Vector3i in layout["panes"][p]["tris"]:
			var h: Variant = Geometry3D.ray_intersects_triangle(from, dir, pts[t.x], pts[t.y], pts[t.z])
			if h != null and from.distance_squared_to(h) < best:
				best = from.distance_squared_to(h)
				out = {"pane": p, "point": h}
	return out


func center(p: int) -> Vector3:
	return layout["panes"][p]["center"]


func uv_of(p: int, local: Vector3) -> Vector2:
	var e: Dictionary = layout["panes"][p]
	var d := local - (e["center"] as Vector3)
	return Vector2(d.dot(e["u"]), d.dot(e["v"]))


## Ein Treffer: `reach` = Reichweite der Risse (m). Einscheibenglas krümelt sofort ganz; ist es offen, passiert nichts mehr.
func hit(p: int, local: Vector3, reach: float, shot: bool) -> void:
	if p < 0 or p >= state.size() or (state[p] == OPEN and not laminated(p)):
		return
	_need_material()
	var e := {"pane": p, "uv": uv_of(p, local), "reach": reach, "shot": shot}
	if hits.size() < MAX_HITS:
		hits.append(e)
	else:
		hits[_next] = e
		_next = (_next + 1) % MAX_HITS
	if not laminated(p):
		state[p] = CRAZED
	_push()


## Blut spritzt von innen an die Scheibe `p` (Auftrag 67). Nur aufrufen, wenn Blut an ist.
func splash(p: int, local: Vector3, size: float) -> void:
	if p < 0 or p >= state.size():
		return
	dress()
	var uv := uv_of(p, local)
	if spats.size() >= MAX_SPATS:
		spats.pop_front()
	spats.append(Vector4(uv.x, uv.y, size, p))
	_push()


## Das Glas bekommt sein eigenes Material, auch ohne Schaden (Autos des Verkehrs, in die man hineinsieht).
func dress() -> ShaderMaterial:
	if material == null:
		_need_material()
		_push()
	return material


## Einschüsse in einer Scheibe.
func shots_in(p: int) -> int:
	var n := 0
	for h: Dictionary in hits:
		if int(h["pane"]) == p and bool(h["shot"]):
			n += 1
	return n


## Die Scheibe fällt heraus (Frontscheibe: das Netz reißt am stumpfen Treffer auf). true, wenn sie eben noch da war.
func open(p: int) -> bool:
	if p < 0 or p >= state.size() or state[p] == OPEN:
		return false
	_need_material()
	state[p] = OPEN
	if laminated(p) and not hits.any(func(h: Dictionary) -> bool: return int(h["pane"]) == p and not bool(h["shot"])):
		hit(p, center(p), 0.7, false)
	_push()
	return true


## Ein Glas-Material zum Vorwärmen des Shaders beim Laden (jedes beschädigte Auto bekommt sein eigenes).
static func pane_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Mats.shader("autoglas")
	return m


func _need_material() -> void:
	if material != null:
		return
	material = pane_material()
	CarScreen.copy_frame(layout["src"], material)            # Regen, Schmutz und Wischer wie auf der heilen Scheibe (Auftrag 67)
	material.set_shader_parameter("cab_min", layout["cab_min"])
	material.set_shader_parameter("cab_max", layout["cab_max"])
	material.set_shader_parameter("belt", layout["belt"])
	material.set_shader_parameter("bench", 1.0 if layout["bench"] else 0.0)
	material.set_shader_parameter("seat", layout["seat"])
	material.set_shader_parameter("rear", Vector2((layout["rear"] as Vector3).y, (layout["rear"] as Vector3).z))


func _push() -> void:
	var h := PackedVector4Array()
	h.resize(MAX_HITS)
	for i in hits.size():
		var e: Dictionary = hits[i]
		var uv: Vector2 = e["uv"]
		h[i] = Vector4(uv.x, uv.y, e["reach"], float(e["pane"]) + (0.5 if e["shot"] else 0.0))
	var p := PackedVector4Array()
	p.resize(MAX_PANES)
	for i in state.size():
		p[i] = Vector4(state[i], 1.0 if laminated(i) else 0.0, float(i) * 3.7 + 1.0, 0.0)
	material.set_shader_parameter("hits", h)
	material.set_shader_parameter("hit_count", hits.size())
	material.set_shader_parameter("panes", p)
	var b := PackedVector4Array(spats)
	b.resize(MAX_SPATS)
	material.set_shader_parameter("spat", b)
	material.set_shader_parameter("spat_count", spats.size())


## Für den Spielstand (und zurück mit `restore`).
func capture() -> Dictionary:
	var h: Array = []
	for e: Dictionary in hits:
		h.append([e["pane"], snappedf(e["uv"].x, 0.001), snappedf(e["uv"].y, 0.001), snappedf(e["reach"], 0.01), 1 if e["shot"] else 0])
	var out := {"state": Array(state), "hits": h}
	if not spats.is_empty():
		out["blood"] = spats.map(func(e: Vector4) -> Array: return [snappedf(e.x, 0.001), snappedf(e.y, 0.001), snappedf(e.z, 0.01), int(e.w)])
	return out


func restore(d: Dictionary) -> void:
	clear()
	var s: Array = d["state"] if d.get("state") is Array else []
	for e: Variant in (d["hits"] if d.get("hits") is Array else []):
		if not e is Array or (e as Array).size() < 5 or hits.size() >= MAX_HITS:
			continue
		var p := int(e[0])
		if p >= 0 and p < state.size():
			hits.append({"pane": p, "uv": Vector2(float(e[1]), float(e[2])), "reach": clampf(float(e[3]), 0.05, 2.0), "shot": int(e[4]) == 1})
	for i in mini(s.size(), state.size()):
		state[i] = clampi(int(s[i]), WHOLE, OPEN)
	for e: Variant in (d["blood"] if d.get("blood") is Array else []):
		if e is Array and (e as Array).size() >= 4 and spats.size() < MAX_SPATS:
			spats.append(Vector4(float(e[0]), float(e[1]), clampf(float(e[2]), 0.02, 0.6), clampi(int(e[3]), 0, maxi(state.size() - 1, 0))))
	if level() > 0 or not spats.is_empty():
		_need_material()
		_push()


# ------------------------------------------------------------------------------------------------------ Splitter im Rahmen

## Flächen ohne die herausgefallenen Scheiben: für lose Türen, durch deren leeren Rahmen man wirklich hindurchsieht (Auftrag 67).
func without_open(arr: Array) -> Array:
	if arr.is_empty() or not state.has(OPEN):
		return arr
	var pane: PackedVector2Array = layout["uv2"]
	if arr[Mesh.ARRAY_TEX_UV2] != null:
		pane = arr[Mesh.ARRAY_TEX_UV2]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var left := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var p := int(pane[idx[t]].x + 0.5)
		if state[p] != OPEN or laminated(p):
			left.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if left.is_empty():
		return []
	var out := arr.duplicate()
	out[Mesh.ARRAY_INDEX] = left
	return out


## Splitter am Rand der offenen Scheiben, auf den (verbeulten) Punkten `shaped` der Glasfläche. Leer, wenn keine Scheibe offen ist.
func shard_arrays(shaped: PackedVector3Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	for p in state.size():
		if state[p] != OPEN or laminated(p):
			continue
		rng.seed = 6300 + p * 97
		for e: Vector3i in layout["panes"][p]["edges"]:
			var a := shaped[e.x]
			var b := shaped[e.y]
			var along := b - a
			var length := along.length()
			if length < 0.004:
				continue
			along /= length
			var nrm := along.cross(shaped[e.z] - a).normalized()
			var out_n: Vector3 = layout["panes"][p]["normal"]
			if nrm.dot(out_n) < 0.0:
				nrm = -nrm
			var inward := nrm.cross(along).normalized()
			if inward.dot(shaped[e.z] - a) < 0.0:
				inward = -inward
			var x := 0.0
			while x < length:
				var wide := minf(rng.randf_range(0.018, 0.055), length - x)
				var deep := 0.012 + 0.085 * pow(rng.randf(), 3.0)
				if rng.randf() < 0.86:
					var lift := nrm * 0.004
					var q0 := a + along * x + lift - inward * 0.004
					var q1 := a + along * (x + wide) + lift - inward * 0.004
					var tip := a + along * (x + wide * rng.randf_range(0.1, 0.9)) + inward * deep + lift
					if (q1 - q0).cross(tip - q0).dot(nrm) > 0.0:         # Vorderseite im Uhrzeigersinn
						var swap := q0
						q0 = q1
						q1 = swap
					var tone := rng.randf_range(0.55, 1.0)
					for q: Vector3 in [q0, q1, tip]:
						v.append(q)
						n.append((nrm + inward * rng.randf_range(-0.2, 0.2)).normalized())
						c.append(Color(0.36, 0.45, 0.44) * tone if q != tip else Color(0.66, 0.74, 0.73))
				x += wide
	if v.is_empty():
		return []
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_COLOR] = c
	return out


static func shard_material() -> StandardMaterial3D:
	if _shard_mat == null:
		_shard_mat = StandardMaterial3D.new()
		_shard_mat.vertex_color_use_as_albedo = true
		_shard_mat.roughness = 0.18
		_shard_mat.metallic_specular = 0.8
	return _shard_mat


# ------------------------------------------------------------------------------------------------------ Aufteilung in Scheiben

## Zerlegt die Glasfläche eines Modells in einzelne Scheiben: zusammenhängende Dreiecke (Punkte auf 0,5 mm verschweißt).
static func layout_of(src: ArrayMesh, base_y: float) -> Dictionary:
	var key := src.get_instance_id()
	if _layouts.has(key):
		return _layouts[key]
	var out := {"panes": [], "verts": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "src": src}
	_layouts[key] = out
	for s in src.get_surface_count():
		if src.surface_get_name(s) == "glass":
			_split(out, src.surface_get_arrays(s))
			break
	var a := Vector3.ONE * INF
	var b := -a
	var belt := INF
	for p: Dictionary in out["panes"]:
		for t: Vector3i in p["tris"]:
			for i in 3:
				var q: Vector3 = out["verts"][t[i]]
				a = a.min(q)
				b = b.max(q)
				if absf((p["normal"] as Vector3).x) > 0.6:
					belt = minf(belt, q.y)
	if a.x > b.x:
		a = Vector3(-0.7, base_y + 0.8, -0.9)
		b = Vector3(0.7, base_y + 1.2, 1.4)
	belt = belt if belt < INF else a.y
	out["belt"] = belt
	out["cab_min"] = Vector3(a.x + 0.05, base_y + 0.12, a.z)
	out["cab_max"] = Vector3(b.x - 0.05, b.y + 0.05, minf(b.z, a.z + 3.4))
	out["bench"] = b.z - a.z > 2.2
	_seats(out, a, b)
	return out


## Wo die Köpfe der Leute sitzen (Auftrag 67): vorn knapp vor dem hinteren Ende der vorderen Seitenscheibe (dort steht die B-Säule), sonst
## säße der Fahrer hinter dem Pfosten; hinten auf der Bank. `seat`/`rear`: x Abstand von der Mitte, y Höhe, z Länge.
static func _seats(out: Dictionary, a: Vector3, b: Vector3) -> void:
	var roof := b.y
	var belt := float(out["belt"])
	var pillar := a.z + 1.35
	var first := INF
	for p: Dictionary in out["panes"]:
		if absf((p["normal"] as Vector3).x) < 0.6 or float(p["area"]) < 0.08 or (p["center"] as Vector3).z >= first:
			continue
		first = (p["center"] as Vector3).z
		pillar = -INF
		for t: Vector3i in p["tris"]:
			for i in 3:
				pillar = maxf(pillar, (out["verts"][t[i]] as Vector3).z)
	var x := (b.x - 0.05) * 0.5
	var z := clampf(pillar - 0.19, a.z + 0.92, a.z + 1.24)
	out["seat"] = Vector3(x, minf(roof - 0.15, belt + 0.30), z)
	out["rear"] = Vector3(x, minf(roof - 0.18, belt + 0.26), minf((out["cab_max"] as Vector3).z - 0.62, z + 0.98))


## Scheibenkoordinaten (UV) gleich in das Modell schreiben (Auftrag 67), solange es noch niemand benutzt: So zeigt jedes Auto Einschüsse und
## Leute, indem es nur dem Glas ein anderes Material gibt. Von `CarModels.parts` je Modell einmal gerufen.
static func map_panes(mesh: ArrayMesh) -> void:
	for s in mesh.get_surface_count():
		if mesh.surface_get_name(s) != "glass" or mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var lay := layout_of(mesh, mesh.get_aabb().position.y)
		var mat := mesh.surface_get_material(s)
		var arr := mesh.surface_get_arrays(s)
		arr[Mesh.ARRAY_TEX_UV] = lay["uv"]
		arr[Mesh.ARRAY_TEX_UV2] = lay["uv2"]
		arr[Mesh.ARRAY_TANGENT] = null
		mesh.surface_remove(s)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var last := mesh.get_surface_count() - 1
		mesh.surface_set_name(last, "glass")
		mesh.surface_set_material(last, mat)
		# Das vereinfachte Netz für Tiefe und Schatten aus dem Import gehört zu den alten Flächen: Bliebe es, zeichnete Vulkan die Scheiben nicht
		mesh.shadow_mesh = null
		return


static func _split(out: Dictionary, arr: Array) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var weld := PackedInt32Array()
	var ids := {}
	for v in vs:
		var k := Vector3i((v * 2000.0).round())
		if not ids.has(k):
			ids[k] = ids.size()
		weld.append(ids[k])
	var parent: Array = range(ids.size())
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	for t in range(0, idx.size(), 3):
		var r0: int = find.call(weld[idx[t]])
		parent[find.call(weld[idx[t + 1]])] = r0
		parent[find.call(weld[idx[t + 2]])] = r0
	var groups := {}
	for t in range(0, idx.size(), 3):
		var r: int = find.call(weld[idx[t]])
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(Vector3i(idx[t], idx[t + 1], idx[t + 2]))
	var uv := PackedVector2Array()
	uv.resize(vs.size())
	var uv2 := PackedVector2Array()
	uv2.resize(vs.size())
	var panes: Array = out["panes"]
	for g: Array in groups.values():
		var mid := Vector3.ZERO
		var nrm := Vector3.ZERO
		var area := 0.0
		var edges := {}
		for t: Vector3i in g:
			var ar := (vs[t.y] - vs[t.x]).cross(vs[t.z] - vs[t.x]).length()
			area += ar
			mid += (vs[t.x] + vs[t.y] + vs[t.z]) / 3.0 * ar
			nrm += (ns[t.x] + ns[t.y] + ns[t.z]) * ar
			for e: Vector3i in [Vector3i(t.x, t.y, t.z), Vector3i(t.y, t.z, t.x), Vector3i(t.z, t.x, t.y)]:
				var w := Vector2i(mini(weld[e.x], weld[e.y]), maxi(weld[e.x], weld[e.y]))
				if edges.has(w):
					edges[w] = null                     # zwei Dreiecke teilen sie: innen
				else:
					edges[w] = e
		if area <= 0.0:
			continue
		mid /= area
		nrm = nrm.normalized()
		var n := mini(panes.size(), MAX_PANES - 1)
		var right := Vector3.UP.cross(nrm)
		right = right.normalized() if right.length() > 0.1 else Vector3.RIGHT
		var up := nrm.cross(right).normalized()
		var rim: Array = edges.values().filter(func(e: Variant) -> bool: return e != null)
		if n == panes.size():
			panes.append({"tris": g, "center": mid, "normal": nrm, "u": right, "v": up, "edges": rim, "area": area * 0.5, "front": nrm.z < -0.3 and absf(mid.x) < 0.35})
		else:
			(panes[n]["tris"] as Array).append_array(g)
		var pane: Dictionary = panes[n]
		for t: Vector3i in g:
			for i in 3:
				var d := vs[t[i]] - (pane["center"] as Vector3)
				uv[t[i]] = Vector2(d.dot(pane["u"]), d.dot(pane["v"]))
				uv2[t[i]] = Vector2(n, 0)
	out["verts"] = vs
	out["uv"] = uv
	out["uv2"] = uv2
