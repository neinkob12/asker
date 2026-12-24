class_name CarModels
extends RefCounted
## Lädt die Fahrzeug-GLB-Dateien (assets/vehicles/) und bereitet sie vor:
##  - `merged(name)`: Karosserie und Räder in einem Mesh (für geparkte Autos als MultiMesh)
##  - `parts(name)`: Karosserie-Mesh, Räder (Mesh + Lage + Radius) und Maße (für fahrbare Autos)

const BusModel := preload("res://scripts/bus_model.gd")
const NAMES := ["klein", "kombi", "limousine", "suv", "van", "taxi", "firetruck", "kompakt", "coupe", "mannschaftswagen", "minivan", "rettungswagen"]
## Radradius, Radstand etc. stehen im Modell (`tools/build_cars.py`); hier nur, was die Physik zusätzlich braucht (Auftrag 56: jedes
## Modell fährt anders): `power` Zugkraft (6500 = mittel), `top` Höchsttempo (m/s), `lat_g` Kurventempo und `steer` Lenkgeschwindigkeit
## (Faktoren), `stiff` Federhärte (Faktor), `tilt` Nicken und Wanken im Bild (Faktor).
const SPECS := {
	"klein": {"mass": 950.0, "power": 6100.0, "radius": 0.315, "top": 38.0, "lat_g": 1.0, "steer": 1.1, "stiff": 1.0, "tilt": 1.15},
	"kombi": {"mass": 1350.0, "power": 7700.0, "radius": 0.34, "top": 42.0, "lat_g": 0.98, "steer": 1.0, "stiff": 1.0, "tilt": 0.95},
	"limousine": {"mass": 1450.0, "power": 9200.0, "radius": 0.345, "top": 44.0, "lat_g": 1.04, "steer": 1.0, "stiff": 1.1, "tilt": 0.85},
	"suv": {"mass": 1850.0, "power": 8600.0, "radius": 0.385, "top": 41.0, "lat_g": 0.88, "steer": 0.88, "stiff": 0.9, "tilt": 1.35},
	"van": {"mass": 2200.0, "power": 7600.0, "radius": 0.36, "top": 38.0, "lat_g": 0.78, "steer": 0.78, "stiff": 0.88, "tilt": 1.4},
	"taxi": {"mass": 1450.0, "power": 8000.0, "radius": 0.345, "top": 42.0, "lat_g": 0.96, "steer": 0.95, "stiff": 0.95, "tilt": 1.0},
	"kompakt": {"mass": 1250.0, "power": 11200.0, "radius": 0.33, "top": 45.0, "lat_g": 1.18, "steer": 1.3, "stiff": 1.35, "tilt": 0.6},      # tiefergelegter Kompaktsportler
	"coupe": {"mass": 1400.0, "power": 13800.0, "radius": 0.35, "top": 50.0, "lat_g": 1.24, "steer": 1.25, "stiff": 1.4, "tilt": 0.55},       # Sportcoupé
	"firetruck": {"mass": 7500.0, "power": 5400.0, "radius": 0.5, "top": 34.0, "lat_g": 0.62, "steer": 0.62, "stiff": 0.95, "tilt": 1.3},   # Löschfahrzeug: schwer, kräftig, aber träge (tools/build_firetruck.py)
	"minivan": {"mass": 1900.0, "power": 8200.0, "radius": 0.35, "top": 41.0, "lat_g": 0.88, "steer": 0.88, "stiff": 0.95, "tilt": 1.25},      # Familienbus mit Schiebetüren
	"rettungswagen": {"mass": 3600.0, "power": 8600.0, "radius": 0.37, "top": 39.0, "lat_g": 0.72, "steer": 0.74, "stiff": 0.98, "tilt": 1.3},   # Rettungswagen (tools/build_ambulance.py, Auftrag 66)
	"mannschaftswagen": {"mass": 3100.0, "power": 8200.0, "radius": 0.37, "top": 40.0, "lat_g": 0.74, "steer": 0.76, "stiff": 0.95, "tilt": 1.35},   # Mannschaftswagen der Polizei (tools/build_teamvan.py)
	"bus_solo": {"mass": 11000.0, "power": 2700.0, "brake": 0.66, "radius": 0.48, "top": 24.0, "lat_g": 0.4, "steer": 0.55, "stiff": 1.0, "tilt": 0.9, "parts": false, "kind": "bus"},      # Linienbus (`bus_vehicle.gd`, Auftrag 67): nichts fällt ab
}

static var _merged: Dictionary = {}
static var _far: Dictionary = {}
static var _parts: Dictionary = {}
static var _scenes: Dictionary = {}


static func scene(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = (load("res://assets/vehicles/%s.glb" % name) as PackedScene)
	return (_scenes[name] as PackedScene).instantiate()


static func _fix_material(m: Material, lights_on_list: Array) -> Material:
	if m == null:
		return null
	if m.resource_name in ["paint", "door", "hatch"]:
		var lack := Mats.paint()
		lack.resource_name = m.resource_name      # `hatch`: Klappe, die `RescueCar` öffnen kann (Auftrag 66)
		return lack
	var sm := m as StandardMaterial3D
	if sm:
		if m.resource_name == "light_front":
			Mats.register_emissive(sm, 0.15, 2.5)
			lights_on_list.append(sm)
		elif m.resource_name == "light_rear":
			Mats.register_emissive(sm, 0.2, 0.9)
		elif m.resource_name == "window_lit":
			# Innenlicht der Bahn und des Busses: gedämpft, sonst blendet es weiß (Fehlerrunde)
			sm.albedo_color = Color(0.35, 0.33, 0.28)
			sm.emission = Color(1.0, 0.82, 0.55)
			Mats.register_emissive(sm, 0.0, 0.28)
		elif m.resource_name == "sign":
			sm.emission = Color(1.0, 0.62, 0.15)
			Mats.register_emissive(sm, 0.0, 0.5)
		elif m.resource_name == "glass":
			sm.metallic = 0.2
			sm.metallic_specular = 0.9
	return m


## Lack? Nicht jedes `ShaderMaterial` ist einer: Scheiben und Kunststoff haben seit Auftrag 67 auch eigene Shader (car_screen.gd).
static func is_paint(m: Material) -> bool:
	return m is ShaderMaterial and not m.resource_name in ["glass", "plastic"]


## Grobe Stufe (Knoten "Far" der GLB, Räder eingebacken); für geparkte Autos jenseits von rund 35 m.
static func far(name: String) -> ArrayMesh:
	return merged(name, "Far")


## Karosserie + Räder zu einem Mesh vereinen, nach Material gruppiert (`lod`: "" = nahe Stufe, "Far" = grobe).
static func merged(name: String, lod := "") -> ArrayMesh:
	var cache: Dictionary = _far if lod == "Far" else _merged
	if cache.has(name):
		return cache[name]
	var root := scene(name)
	var groups := {}
	var order: Array = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if (String(mi.name) == "Far") != (lod == "Far"):
			continue
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		var xf: Transform3D = (mi as MeshInstance3D).transform
		var parent := (mi as MeshInstance3D).get_parent()
		if parent != root and parent is Node3D:
			xf = (parent as Node3D).transform * xf
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s)
			var key := mat.resource_name if mat else "none"
			if not groups.has(key):
				groups[key] = {"mat": mat, "list": []}
				order.append(key)
			groups[key]["list"].append([mesh, s, xf])
	var out := ArrayMesh.new()
	var dummy: Array = []
	for key in order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in groups[key]["list"]:
			st.append_from(item[0], item[1], item[2])
		var arr := st.commit_to_arrays()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, _fix_material(groups[key]["mat"], dummy))
		out.surface_set_name(out.get_surface_count() - 1, key)
	root.free()
	if name in NAMES:
		CarScreen.dress(out, name, false)            # nur das Glas: bewegte Wischer hat das nahe Modell, und der Umriss (`car_outlines.json`) hängt an diesem Netz
	cache[name] = out
	return out


## Teile eines fahrbaren Autos: {"body": Mesh, "wheels": [{id, pos, radius, steer, mesh}], "size": Vector3, "wheelbase": ...}
static func parts(name: String) -> Dictionary:
	if _parts.has(name):
		return _parts[name]
	if name == BusModel.NAME:
		_parts[name] = BusModel.parts()
		return _parts[name]
	var root := scene(name)
	var info := {"body": null, "wheels": [], "size": Vector3.ONE}
	var dummy: Array = []
	var body := root.find_child("Body", true, false) as MeshInstance3D
	var body_mesh := (body.mesh as ArrayMesh)
	_replace_materials(body_mesh, dummy)
	if name in NAMES:
		body_mesh = CarScreen.dress(body_mesh, name, true)
	CarGlass.map_panes(body_mesh)              # Auftrag 67: vor der ersten Benutzung
	info["body"] = body_mesh
	info["size"] = body_mesh.get_aabb().size
	info["aabb"] = body_mesh.get_aabb()
	for child in body.get_parent().get_children():
		if child.name.begins_with("Wheel_"):
			var wm := (child as MeshInstance3D).mesh as ArrayMesh
			_replace_materials(wm, dummy)
			var id := String(child.name).substr(6)
			info["wheels"].append({
				"id": id, "pos": (child as Node3D).position, "mesh": wm,
				"radius": wm.get_aabb().size.y * 0.5, "steer": id.begins_with("f"),
				"left": (child as Node3D).position.x < 0.0,
			})
	root.free()
	_parts[name] = info
	return info


## Wechselt einzelne geparkte Autos der Karte gegen die seltenen neuen Modelle aus (Auftrag 56), fest aus dem Index: Sie stehen nicht in
## `placement.json`. Nur an Plätzen längerer Modelle, damit nichts über die Lücke ragt.
const PARKED_RARE := {"coupe": 17, "kompakt": 11, "minivan": 9}       # etwa jedes wievielte lange Auto
static func parked_model(model: String, index: int) -> String:
	if model != "kombi" and model != "limousine":
		return model
	var h := absi(hash(index * 7349 + 20261221))
	if h % int(PARKED_RARE["coupe"]) == 0:
		return "coupe"
	if (h >> 8) % int(PARKED_RARE["kompakt"]) == 0:
		return "kompakt"
	if (h >> 16) % int(PARKED_RARE["minivan"]) == 0:
		return "minivan"
	return model


## Bremslicht: die Rückleuchten des Modells als eigenes Mesh, 6 mm vor der Karosserie (null, wenn das Modell keine hat). Je Modell einmal.
static var _brake_meshes: Dictionary = {}
static func brake_mesh(name: String) -> ArrayMesh:
	if _brake_meshes.has(name):
		return _brake_meshes[name]
	var body: ArrayMesh = parts(name)["body"]
	var out: ArrayMesh = null
	for s in body.get_surface_count():
		var mat := body.surface_get_material(s)
		if mat == null or mat.resource_name != "light_rear":
			continue
		var arr := body.surface_get_arrays(s)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in pos.size():
			pos[i] += nrm[i] * 0.006
		var slim: Array = []
		slim.resize(Mesh.ARRAY_MAX)
		slim[Mesh.ARRAY_VERTEX] = pos
		slim[Mesh.ARRAY_NORMAL] = nrm
		slim[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		if out == null:
			out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, slim)
	_brake_meshes[name] = out
	return out


## Die vier Ecken der Karosserie auf Leuchtenhöhe (für Warnblinker), gemessen am Modell: [vorn links, vorn rechts, hinten links, hinten rechts].
static var _corners: Dictionary = {}
static func corners(name: String) -> Array:
	if _corners.has(name):
		return _corners[name]
	var body: ArrayMesh = parts(name)["body"]
	var best := [-INF, -INF, -INF, -INF]
	var out := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for s in body.get_surface_count():
		for v in body.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if v.y < 0.55 or v.y > 0.9:
				continue
			var k := (0 if v.z < 0.0 else 2) + (0 if v.x < 0.0 else 1)
			var d := absf(v.x) + absf(v.z)
			if d > best[k]:
				best[k] = d
				out[k] = v
	_corners[name] = out
	return out


## Wie weit die Karosserie an Punkten (Länge z, Höhe y) nach rechts reicht, für Folien und Schriften auf der Flanke (0 = kein Blech).
## Einmal über alle Dreiecke, je Punkt das äußerste.
static func flank(name: String, points: Array[Vector2]) -> PackedFloat32Array:
	return _reach(name, points, 0)


## Dasselbe nach vorn: wie weit vorn (−z) das Blech an den Punkten (Seite x, Höhe y) steht, als positive Zahl.
static func nose(name: String, points: Array[Vector2]) -> PackedFloat32Array:
	return _reach(name, points, 1)


## Gemerkt je Modell und Punkten (Auftrag 67): Jeder Streifenwagen maß Grill und Tür neu aus, rund 10 ms je Messung mitten in der Verfolgung.
## Die Vorlagen beim Laden (`TrafficSystem._build_templates`) füllen den Speicher.
static var _reached: Dictionary = {}
static func _reach(name: String, points: Array[Vector2], way: int) -> PackedFloat32Array:
	var key := [name, way, PackedVector2Array(points)]
	if not _reached.has(key):
		_reached[key] = _measure_reach(name, points, way)
	return (_reached[key] as PackedFloat32Array).duplicate()


static func _measure_reach(name: String, points: Array[Vector2], way: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(points.size())
	if points.is_empty():
		return out
	var from := points[0]                               # Hülle aller Punkte: Dreiecke daneben fallen sofort weg
	var to := points[0]
	for p in points:
		from = from.min(p)
		to = to.max(p)
	var body: ArrayMesh = parts(name)["body"]
	for s in body.get_surface_count():
		var arr := body.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		var n := idx.size() if not idx.is_empty() else vs.size()
		for k in range(0, n, 3):
			var a := vs[idx[k] if not idx.is_empty() else k]
			var b := vs[idx[k + 1] if not idx.is_empty() else k + 1]
			var c := vs[idx[k + 2] if not idx.is_empty() else k + 2]
			if way == 1:                                # nach vorn: (x, y, z) wird zu (−z, y, x)
				a = Vector3(-a.z, a.y, a.x)
				b = Vector3(-b.z, b.y, b.x)
				c = Vector3(-c.z, c.y, c.x)
			if a.x <= 0.3 or b.x <= 0.3 or c.x <= 0.3:
				continue
			var pa := Vector2(a.z, a.y)
			var pb := Vector2(b.z, b.y)
			var pc := Vector2(c.z, c.y)
			var area := (pb - pa).cross(pc - pa)
			if absf(area) < 0.00001:
				continue
			var lo := pa.min(pb).min(pc)
			var hi := pa.max(pb).max(pc)
			if hi.x < from.x or lo.x > to.x or hi.y < from.y or lo.y > to.y:
				continue
			for i in points.size():
				var p := points[i]
				if p.x < lo.x or p.x > hi.x or p.y < lo.y or p.y > hi.y:
					continue
				var u := (pb - p).cross(pc - p) / area
				var w := (pc - p).cross(pa - p) / area
				if u < -0.001 or w < -0.001 or u + w > 1.001:
					continue
				out[i] = maxf(out[i], a.x * u + b.x * w + c.x * (1.0 - u - w))
	return out


const FOIL := 0.006                       # so weit liegt die Folie vor dem Blech (m)

## Folie auf beiden Flanken zwischen den Höhen `y0` und `y1`: die Blechdreiecke selbst, an den Kanten sauber abgeschnitten. Sie folgt damit
## jeder Wölbung und endet genau am Radkasten (vorher ein grobes Raster: am Kotflügel fehlten ganze Felder, und Blech stach durch).
static func flank_strip(name: String, y0: float, y1: float, half_length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body: ArrayMesh = parts(name)["body"]
	for s in body.get_surface_count():
		if not is_paint(body.surface_get_material(s)):
			continue
		var arr := body.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
		for k in range(0, idx.size(), 3):
			var side := signf(vs[idx[k]].x)
			var poly: Array = []
			var out := 0.0
			var near := INF
			for t in 3:
				var i := idx[k + t]
				poly.append([vs[i], ns[i]])
				out += ns[i].x * side / 3.0
				near = minf(near, vs[i].x * side)
			if out < 0.35 or near < 0.4:
				continue
			poly = _clip_foil(poly, 2, -half_length, 1.0)
			poly = _clip_foil(poly, 2, half_length, -1.0)
			poly = _clip_foil(poly, 1, y0, 1.0)
			poly = _clip_foil(poly, 1, y1, -1.0)
			for t in range(1, poly.size() - 1):
				for c: Array in [poly[0], poly[t], poly[t + 1]]:
					st.set_normal(c[1])
					st.add_vertex((c[0] as Vector3) + (c[1] as Vector3) * FOIL)
	return st.commit()


static func _clip_foil(poly: Array, axis: int, at: float, side: float) -> Array:
	var out: Array = []
	for i in poly.size():
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		var da := ((a[0] as Vector3)[axis] - at) * side
		var db := ((b[0] as Vector3)[axis] - at) * side
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			var t := da / (da - db)
			out.append([(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t).normalized()])
	return out


static func _replace_materials(mesh: ArrayMesh, lights: Array) -> void:
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, _fix_material(mesh.surface_get_material(s), lights))
