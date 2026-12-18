class_name CarModels
extends RefCounted
## Lädt die Fahrzeug-GLB-Dateien (assets/vehicles/) und bereitet sie vor:
##  - `merged(name)`: Karosserie und Räder in einem Mesh (für geparkte Autos als MultiMesh)
##  - `parts(name)`: Karosserie-Mesh, Räder (Mesh + Lage + Radius) und Maße (für fahrbare Autos)

const NAMES := ["klein", "kombi", "limousine", "suv", "van", "taxi"]
## Radradius, Radstand etc. stehen im Modell; hier nur, was die Physik zusätzlich braucht.
const SPECS := {
	"klein": {"mass": 950.0, "power": 5200.0, "radius": 0.30},
	"kombi": {"mass": 1300.0, "power": 6500.0, "radius": 0.32},
	"limousine": {"mass": 1450.0, "power": 8000.0, "radius": 0.32},
	"suv": {"mass": 1800.0, "power": 9000.0, "radius": 0.37},
	"van": {"mass": 2200.0, "power": 8500.0, "radius": 0.34},
	"taxi": {"mass": 1450.0, "power": 7500.0, "radius": 0.32},
}

## Unterordner von assets/vehicles/ mit den Autos aus dem Kenney Car Kit (CC0, umgewandelt mit tools/build_kenney_cars.py).
## "kenney" = Autos aus dem Kenney Car Kit (zum Ausprobieren an, sie sehen kantiger aus; Vergleich in tools/shot_cars.gd). Leer = die alten eigenen Modelle. Gilt nur für Namen, zu denen es dort eine Datei gibt (Bus und Bahn bleiben).
static var folder := ""

## Fahrgefühl der Kenney-Autos auf den alten Modellen: Die Physik rechnet mit diesem Radradius (m), das sichtbare Rad bleibt, wie es ist
## (Auto steht und fährt etwas höher, größere Räder rollen ruhiger über Bordstein und Gleise). 0 = jedes Auto rechnet mit seinem eigenen Rad.
static var physics_wheel_radius := 0.405

static var _merged: Dictionary = {}
static var _far: Dictionary = {}
static var _parts: Dictionary = {}
static var _scenes: Dictionary = {}


## Wählt den Ordner um (nur für Vorschau und Vergleich) und leert die Zwischenspeicher.
static func use_folder(f: String) -> void:
	folder = f
	_merged.clear()
	_far.clear()
	_parts.clear()
	_scenes.clear()


static func _path(name: String) -> String:
	if folder != "":
		var p := "res://assets/vehicles/%s/%s.glb" % [folder, name]
		if ResourceLoader.exists(p):
			return p
	return "res://assets/vehicles/%s.glb" % name


static func scene(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = (load(_path(name)) as PackedScene)
	return (_scenes[name] as PackedScene).instantiate()


static func _fix_material(m: Material, lights_on_list: Array) -> Material:
	if m == null:
		return null
	if m.resource_name == "paint":
		return Mats.paint()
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
	cache[name] = out
	return out


## Teile eines fahrbaren Autos: {"body": Mesh, "wheels": [{id, pos, radius, steer, mesh}], "size": Vector3, "wheelbase": ...}
static func parts(name: String) -> Dictionary:
	if _parts.has(name):
		return _parts[name]
	var root := scene(name)
	var info := {"body": null, "wheels": [], "size": Vector3.ONE}
	var dummy: Array = []
	var body := root.find_child("Body", true, false) as MeshInstance3D
	var body_mesh := (body.mesh as ArrayMesh)
	_replace_materials(body_mesh, dummy)
	info["body"] = body_mesh
	info["size"] = body_mesh.get_aabb().size
	info["aabb"] = body_mesh.get_aabb()
	for child in body.get_parent().get_children():
		if child.name.begins_with("Wheel_"):
			var wm := (child as MeshInstance3D).mesh as ArrayMesh
			_replace_materials(wm, dummy)
			var id := String(child.name).substr(6)
			var mesh_r := wm.get_aabb().size.y * 0.5
			info["wheels"].append({
				"id": id, "pos": (child as Node3D).position, "mesh": wm,
				"radius": mesh_r, "phys_radius": maxf(mesh_r, physics_wheel_radius), "steer": id.begins_with("f"),
				"left": (child as Node3D).position.x < 0.0,
			})
	root.free()
	_parts[name] = info
	return info


static func _replace_materials(mesh: ArrayMesh, lights: Array) -> void:
	for s in mesh.get_surface_count():
		mesh.surface_set_material(s, _fix_material(mesh.surface_get_material(s), lights))
