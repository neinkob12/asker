class_name FindsGround
extends RefCounted
## Bodenkunde für das Kleinleben (Auftrag 56): Höhe und Belag an jeder Stelle, Punkte am Bordstein, Punkte an Hauskanten, was
## besetzt ist. Alles aus den Weltdaten abgeleitet (Bodenkacheln, placement.json, lanes.json), nichts ist fest eingetragen:
## Wächst die Karte, wächst es mit. `collect` läuft im Hauptthread (liest Netze), `build` darf im Hintergrund rechnen.

const B := preload("res://scripts/finds/finds_balance.gd")
const BIN := 4.0
const SPECIAL := ["rail", "groove", "trackbed"]

var tris: PackedVector3Array = []        # je drei Ecken
var kinds: PackedByteArray = []          # Belag je Dreieck (Index in `names`)
var names: PackedStringArray = []
var bins := {}                           # Vector2i -> PackedInt32Array (Dreiecke)
var curbs := {}                          # Zelle -> Array von [Ort (Vector3, Kante oben), Richtung zur Fahrbahn (Vector3), Übergang?]
var walls := {}                          # Zelle -> Array von [Ort am Boden, Normale nach außen, Kante-Nr, Lauf entlang]
var curb_near := {}                      # 4-m-Fach -> true (Bordstein in der Nähe)
var edges: Array = []                    # Hauskanten: [Anfang, Richtung, Länge, Normale, belegte Strecken]
var _home := PackedVector2Array()       # Einfahrt und Hof der eigenen Wohnung
var solids := {}                         # 8-m-Fach -> Array von PackedVector2Array (Grundrisse)
var taken := {}                          # 2-m-Fach -> Array von [x, z, Radius]
var doors := {}                          # 8-m-Fach -> Array von Vector2
var track_bins := {}                     # 8-m-Fach -> Array von [a, b]
var tree_bins := {}                      # 8-m-Fach -> Array von Vector2
var placement := {}
var lanes := {}
var facade: PackedFloat32Array = []
var bounds := 220.0


static func key(p: Vector2, size: float) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.y / size))


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / B.CELL), floori(p.z / B.CELL))


## Hauptthread: Bodennetze und Dateien lesen.
func collect(world: Node) -> void:
	placement = world.get("placement")
	bounds = float(placement.get("bounds", 220.0))
	for path in ["Ground", "Haltestelle/Platform"]:
		var root := world.get_node_or_null(path) as Node3D
		if root == null:
			continue
		var list: Array = [root] if root is MeshInstance3D else root.get_children()
		for n in list:
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var xf := Transform3D.IDENTITY
			var up: Node = mi
			while up != null and up != world and up is Node3D:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			for s in mi.mesh.get_surface_count():
				var nm := String(mi.mesh.call("surface_get_name", s)) if mi.mesh is ArrayMesh else ""
				if path != "Ground":
					nm = "platform"
				var k := names.find(nm)
				if k < 0:
					k = names.size()
					names.append(nm)
				var a := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				var idx: Variant = a[Mesh.ARRAY_INDEX]
				if idx == null or (idx as PackedInt32Array).is_empty():
					tris.append_array(v)
				else:
					var w := PackedVector3Array()
					for i in idx:
						w.append(v[i])
					tris.append_array(w)
				while kinds.size() * 3 < tris.size():
					kinds.append(k)
	var f := FileAccess.open("res://data/lanes.json", FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			lanes = parsed
	var g := FileAccess.open("res://data/facade_instances.bin", FileAccess.READ)
	if g != null:
		facade = g.get_buffer(g.get_length()).to_float32_array()


## Hintergrund: alles in Fächer sortieren.
func build() -> void:
	_index_ground()
	_index_solids()
	_index_taken()
	_find_curbs()
	_find_walls()


func _index_ground() -> void:
	for t in kinds.size():
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		if absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) < 0.00002:
			continue                       # senkrecht: zählt nicht als Boden
		for x in range(floori(minf(a.x, minf(b.x, c.x)) / BIN), floori(maxf(a.x, maxf(b.x, c.x)) / BIN) + 1):
			for z in range(floori(minf(a.z, minf(b.z, c.z)) / BIN), floori(maxf(a.z, maxf(b.z, c.z)) / BIN) + 1):
				var k := Vector2i(x, z)
				if not bins.has(k):
					bins[k] = PackedInt32Array()
				bins[k].append(t)


## Oberste Fläche an einer Stelle: [Höhe, Belag] oder [-99, ""], wenn dort kein Boden ist.
func ground(x: float, z: float) -> Array:
	var best := -99.0
	var kind := ""
	var list: PackedInt32Array = bins.get(Vector2i(floori(x / BIN), floori(z / BIN)), PackedInt32Array())
	for t in list:
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
		var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
		var w := 1.0 - u - v
		if u < -0.0005 or v < -0.0005 or w < -0.0005:
			continue
		var y := u * a.y + v * b.y + w * c.y
		if y > best:
			best = y
			kind = names[kinds[t]]
	return [best, kind]


func height(x: float, z: float) -> float:
	return ground(x, z)[0]


func _add_solid(poly: PackedVector2Array) -> void:
	var lo := poly[0]
	var hi := poly[0]
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	for x in range(floori(lo.x / 8.0), floori(hi.x / 8.0) + 1):
		for z in range(floori(lo.y / 8.0), floori(hi.y / 8.0) + 1):
			_push(solids, Vector2i(x, z), poly)


func _push(d: Dictionary, k: Variant, v: Variant) -> void:
	if not d.has(k):
		d[k] = []
	d[k].append(v)


static func _poly(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2(float(flat[i]), -float(flat[i + 1])))
	return out


func _index_solids() -> void:
	_index_home()
	for f in placement.get("footprints", []):
		var p := _poly(f)
		if p.size() >= 3:
			_add_solid(p)
	var gate: Dictionary = placement.get("gate", {})
	for key_name in ["fill", "block"]:
		for f in gate.get(key_name, []):
			if f is Array and (f as Array).size() >= 6:
				_add_solid(_poly(f))
	var st: Dictionary = placement.get("stops", {})
	for f in st.get("solids", []):
		if f is Array and (f as Array).size() >= 6:
			_add_solid(_poly(f))


func inside(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for poly in solids.get(key(p, 8.0), []):
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


## Wie `inside`, dazu Einfahrt, Durchfahrt und Hof der eigenen Wohnung: Dort legt der Plan nichts hin (sonst steht ein Rad im Weg des Autos), auch keine Kritzeleien an die Wände.
func closed(x: float, z: float) -> bool:
	return _home.size() >= 3 and Geometry2D.is_point_in_polygon(Vector2(x, z), _home) or inside(x, z)


## Hof und Einfahrt in Karten-Lage; `ax` ist die Achse am Haus entlang, z läuft vom Haus in den Hof (tools/home_yard.py).
func _index_home() -> void:
	var h: Dictionary = placement.get("home", {})
	if h.is_empty():
		return
	var o := Vector2(float(h["x"]), float(h["y"]))
	var ax := Vector2(float(h["ax"][0]), float(h["ax"][1]))
	var az := Vector2(ax.y, -ax.x)
	var x1 := float(h["garage"][1])
	for c: Vector2 in [Vector2(-21.5, 4.4), Vector2(-17.9, 4.4), Vector2(-17.9, 0.0), Vector2(x1, 0.0), Vector2(x1, float(h["lot"][1])), Vector2(-5.6, float(h["lot"][1])), Vector2(-5.6, 9.2), Vector2(-21.5, 9.2)]:
		var q := o + ax * c.x + az * c.y
		_home.append(Vector2(q.x, -q.y))


func take(x: float, z: float, r: float) -> void:
	_push(taken, key(Vector2(x, z), 2.0), Vector3(x, z, r))


func is_taken(x: float, z: float, r: float) -> bool:
	return _hits(taken, x, z, r)


static func _hits(d: Dictionary, x: float, z: float, r: float) -> bool:
	var kx := floori(x / 2.0)
	var kz := floori(z / 2.0)
	for ix in range(kx - 1, kx + 2):
		for iz in range(kz - 1, kz + 2):
			for o in d.get(Vector2i(ix, iz), []):
				var dx: float = o.x - x
				var dz: float = o.y - z
				if dx * dx + dz * dz < (o.z + r) * (o.z + r):
					return true
	return false


func _index_taken() -> void:
	var sizes := {"bench": 0.0, "bikestand": 0.5, "bin240": 0.45, "litter": 0.3, "litter_park": 0.42, "lantern": 0.22, "cabinet": 0.0, "glasscont": 0.95, "planter": 0.8,
			"planter2": 0.8, "planterbox": 0.9, "ticket": 0.35, "column": 0.85, "sign_round": 0.2, "sign_square": 0.2, "sign_triangle": 0.2, "table": 0.5, "chair": 0.35, "mailbox": 0.4, "hydrant": 0.25, "bollard": 0.2, "veh_bike": 0.6, "manhole": 0.0,
			"parasol": 0.3}
	for p in placement.get("props", []):
		var m := String(p["model"])
		var x := float(p["x"])
		var z := -float(p["y"])
		if m.begins_with("bench") or m == "cabinet":
			var a := Vector2(cos(float(p["yaw"]) + PI * 0.5), -sin(float(p["yaw"]) + PI * 0.5))
			for s in [-0.6, 0.0, 0.6]:
				take(x + a.x * s, z + a.y * s, 0.36)
			continue
		var r: float = sizes.get(m, 0.5)
		if r > 0.0:
			take(x, z, r)
	for t in placement.get("trees", []):
		take(float(t["x"]), -float(t["y"]), 0.35)
		_push(tree_bins, key(Vector2(float(t["x"]), -float(t["y"])), 8.0), Vector2(float(t["x"]), -float(t["y"])))
	for c in placement.get("cars", []):
		var a := Vector2(cos(float(c["yaw"])), -sin(float(c["yaw"])))
		for s in [-1.7, -0.6, 0.6, 1.7]:
			take(float(c["x"]) + a.x * s, -float(c["y"]) + a.y * s, 1.0)
	var front: Dictionary = placement.get("shopfront", {})
	var fk: Array = front.get("kinds", [])
	var fg: Dictionary = front.get("ground", {})
	for it in front.get("items", []):
		var name := String(fk[int(it[0])])
		if fg.has(name):
			take(float(it[1]), -float(it[2]), maxf(float(fg[name][0]), 0.3) + 0.1)
	for t in (placement.get("stops", {}) as Dictionary).get("taken", []):
		if float(t[2]) < 1.0:
			take(float(t[0]), -float(t[1]), float(t[2]))
	for m in (placement.get("stops", {}) as Dictionary).get("masts", []):
		take(float(m[0]), -float(m[1]), 0.3)
	var pl: Dictionary = placement.get("plaza", {})
	if pl.has("fountain_world"):
		var fr := float((pl["fountain"] as Dictionary)["radius"]) + 0.3
		var c := Vector2(float(pl["fountain_world"][0]), -float(pl["fountain_world"][1]))
		for i in 24:
			take(c.x + cos(i * TAU / 24.0) * (fr - 0.9), c.y + sin(i * TAU / 24.0) * (fr - 0.9), 0.95)
		take(c.x, c.y, 1.3)
	for d in placement.get("doors", []):
		_push(doors, key(Vector2(float(d[0]), -float(d[1])), 8.0), Vector2(float(d[0]), -float(d[1])))
	var tracks: Variant = lanes.get("tracks", [])
	for t in tracks:
		var list: Array = t if t is Array else []
		for i in range(0, list.size() - 3, 2):
			var a := Vector2(float(list[i]), float(list[i + 1]))
			var b := Vector2(float(list[i + 2]), float(list[i + 3]))
			var seen := {}
			var n := maxi(1, ceili(a.distance_to(b) / 3.0))
			for k in n + 1:
				seen[key(a.lerp(b, float(k) / n), 8.0)] = true
			for k in seen:
				_push(track_bins, k, [a, b])


func door_near(x: float, z: float, r: float) -> bool:
	var p := Vector2(x, z)
	var k := key(p, 8.0)
	for ix in range(k.x - 1, k.x + 2):
		for iz in range(k.y - 1, k.y + 2):
			for d in doors.get(Vector2i(ix, iz), []):
				if p.distance_squared_to(d) < r * r:
					return true
	return false


func track_near(x: float, z: float, r: float) -> bool:
	var p := Vector2(x, z)
	var k := key(p, 8.0)
	for ix in range(k.x - 1, k.x + 2):
		for iz in range(k.y - 1, k.y + 2):
			for s in track_bins.get(Vector2i(ix, iz), []):
				if Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_squared_to(p) < r * r:
					return true
	return false


func tree_near(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	var k := key(p, 8.0)
	for ix in range(k.x - 1, k.x + 2):
		for iz in range(k.y - 1, k.y + 2):
			for d in tree_bins.get(Vector2i(ix, iz), []):
				if p.distance_squared_to(d) < 25.0:
					return true
	return false


## Senkrechte Bordstein-Flächen geben die Kante und die Richtung zur Fahrbahn.
func _find_curbs() -> void:
	var want := names.find("curb")
	var seen := {}
	for t in kinds.size():
		if kinds[t] != want:
			continue
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		var n := (b - a).cross(c - a)
		if n.length() < 0.00001 or absf(n.normalized().y) > 0.3:
			continue
		# die waagerechte Oberkante des Dreiecks
		var hi := maxf(a.y, maxf(b.y, c.y))
		var top: Array = []
		for p in [a, b, c]:
			if p.y > hi - 0.01:
				top.append(p)
		if top.size() < 2 or hi < 0.1:
			continue
		var p0: Vector3 = top[0]
		var p1: Vector3 = top[1]
		var dir := Vector3(p1.x - p0.x, 0, p1.z - p0.z)
		var ln := dir.length()
		if ln < 0.05:
			continue
		dir /= ln
		var out := Vector3(-dir.z, 0, dir.x)
		var mid := (p0 + p1) * 0.5
		if height(mid.x + out.x * 0.2, mid.z + out.z * 0.2) > hi - 0.06:
			out = -out
		var road := height(mid.x + out.x * 0.2, mid.z + out.z * 0.2)
		if road > hi - 0.06 or road < -1.0:
			continue
		# Raster von ~1 m entlang der Kante, je Rasterplatz nur ein Punkt (kurze Stücke in Kurven liegen dicht)
		var steps := maxi(1, roundi(ln / B.CURB_STEP))
		for i in steps:
			var p := p0 + dir * ln * ((i + 0.5) / steps)
			var k := Vector2i(roundi(p.x / 0.8), roundi(p.z / 0.8))
			if seen.has(k):
				continue
			seen[k] = true
			if absf(p.x) > bounds - 2.0 or absf(p.z) > bounds - 2.0 or inside(p.x, p.z):
				continue
			var back := ground(p.x - out.x * 0.5, p.z - out.z * 0.5)
			if float(back[0]) < hi - 0.03:
				continue
			var crossing := false
			for d in [0.7, 1.2, 1.7]:
				if ground(p.x + out.x * d, p.z + out.z * d)[1] == "marking":
					crossing = true
			p.y = hi
			_push(curbs, cell_of(p), [p, out, crossing])
			curb_near[key(Vector2(p.x, p.z), 4.0)] = true


func near_curb(x: float, z: float, r: int) -> bool:
	var k := key(Vector2(x, z), 4.0)
	for ix in range(k.x - r, k.x + r + 1):
		for iz in range(k.y - r, k.y + r + 1):
			if curb_near.has(Vector2i(ix, iz)):
				return true
	return false


## Hauskanten an der Straße, dazu welche Stücke der Wand Fenster, Türen oder Ladenteile belegen (für Graffiti und Plakate).
func _find_walls() -> void:
	var edge_bins := {}
	for f in placement.get("footprints", []):
		var poly := _poly(f)
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var ln := a.distance_to(b)
			if ln < 1.2:
				continue
			var d := (b - a) / ln
			var n := Vector2(d.y, -d.x)
			var m := a.lerp(b, 0.5)
			if Geometry2D.is_point_in_polygon(m + n * 0.05, poly):
				n = -n
			var id := -1
			var steps := maxi(1, floori(ln / B.WALL_STEP))
			for s in steps:
				var along := ln * (s + 0.5) / steps
				var p := a + d * along
				if absf(p.x) > bounds - 2.0 or absf(p.y) > bounds - 2.0 or not near_curb(p.x, p.y, 2):
					continue
				var o := p + n * 0.35
				if closed(o.x, o.y) or inside(p.x + n.x * 1.1, p.y + n.y * 1.1):
					continue
				var g := ground(o.x, o.y)
				if g[1] != "sidewalk" and g[1] != "plaza":
					continue
				if id < 0:
					id = edges.size()
					edges.append([a, d, ln, n, []])
					for q in range(0, ceili(ln / 2.0) + 1):
						_push(edge_bins, key(a + d * minf(q * 2.0, ln), 4.0), id)
				var at := Vector3(p.x, float(g[0]), p.y)
				_push(walls, cell_of(at), [at, Vector3(n.x, 0, n.y), id, along])
	# Bauteile im Erdgeschoss und Ladenteile auf die Kanten verteilen
	for i in range(0, facade.size() - 5, 6):
		var kind := int(facade[i])
		if facade[i + 2] < 1.0 and kind <= 8:
			_block(edge_bins, Vector2(facade[i + 1], facade[i + 3]), 1.12 * facade[i + 5] if kind >= 4 and kind <= 6 else 0.85, kind <= 3)
	var front: Dictionary = placement.get("shopfront", {})
	for it in front.get("items", []):
		_block(edge_bins, Vector2(float(it[1]), -float(it[2])), 0.6, false)


func _block(edge_bins: Dictionary, p: Vector2, half: float, window: bool) -> void:
	var k := key(p, 4.0)
	var done := {}
	for ix in range(k.x - 1, k.x + 2):
		for iz in range(k.y - 1, k.y + 2):
			for id in edge_bins.get(Vector2i(ix, iz), []):
				if done.has(id):
					continue
				done[id] = true
				var e: Array = edges[id]
				var rel: Vector2 = p - (e[0] as Vector2)
				var along := rel.dot(e[1])
				var off := absf(rel.dot(e[3]))
				if off < 0.7 and along > -half and along < float(e[2]) + half:
					(e[4] as Array).append(Vector3(along - half, along + half, 1.0 if window else 0.0))


## Ist die Wand auf der Strecke frei von Fenstern und Türen? `low`: Es steht nur etwas davor, Fenster stören nicht.
func wall_free(id: int, from: float, to: float, low := false) -> bool:
	var e: Array = edges[id]
	if from < 0.15 or to > float(e[2]) - 0.15:
		return false
	for b in e[4]:
		if from < b.y and to > b.x and not (low and b.z > 0.5):
			return false
	return true
