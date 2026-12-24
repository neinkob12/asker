class_name ShotSurface
extends RefCounted
## Woraus besteht das, was die Kugel getroffen hat (Auftrag 65)? Die Welt kennt keine Materialien an ihren Körpern, deshalb wird aus dem
## Körper, seiner Form und dem Ort geschlossen: Autos und Bahnen Blech, darüber Glas, Schaufenster und Hausfenster Glas (die Fenster
## stehen in `data/fassaden.bin`), dünne Pfosten Blech, Baumstämme Holz, am Boden Asphalt, Stein oder Erde, sonst Putz.

const CELL := 4.0
const WINDOW := Vector2(0.58, 1.88)              # halbe Breite und Höhe eines Fensters in Größe 1 (`tools/facade_kit.py`)
const PROPS := {"bench_grid": "metal", "bench": "wood", "bottle": "glass", "crate": "wood", "aframe": "wood", "chair": "wood", "table": "wood", "planter": "stone", "bin": "metal", "litter": "metal", "litter_park": "metal",
	"bollard": "metal", "bike": "metal", "cone": "plastic"}
const SHOP_GLASS := Vector2(0.55, 2.55)          # Höhe der Scheiben eines Ladens

static var _windows := {}                        # Zelle → [Ort, Richtung quer, halbe Breite, Höhe] …
static var _read := false


static func of(hit: Dictionary) -> String:
	var node := hit["collider"] as Node
	var pos: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	if node == null:
		return "stone"
	var cabin := Shot.cabin_of(node) != null
	if cabin or node.is_in_group("trams") or node.is_in_group("traffic_vehicles") or node.has_meta("parked_car") or node is Vehicle:
		var y := (node as Node3D).to_local(pos).y
		var big := cabin or node.is_in_group("trams") or _big(node)
		return "glass" if (y > 1.25 and y < 2.5 if big else y > 0.98 and y < 1.42) and absf(n.y) < 0.8 else "metal"
	if node.is_in_group("burn_wrecks") or node.is_in_group("twowheelers"):
		return "metal"
	if node is RigidBody3D and node.is_in_group("physprops"):
		return _prop(node)
	if WorldDepth.is_below(pos):
		return "stone"
	var shape := _shape(hit, node)
	if shape is CylinderShape3D and absf(n.y) < 0.7:
		return _post(node, (shape as CylinderShape3D).radius)
	for word: String in ["Staemme", "Baum"]:
		if node.name.contains(word):
			return "wood"
	if node.name.begins_with("StopScheibe"):       # Scheiben der Wartehäuschen (Auftrag 69, `anprall`)
		return "glass"
	if node.name.contains("Rollgitter") or node.name.contains("Stop") or node.name.contains("Haltestelle"):
		return "metal"
	if n.y > 0.7:
		return _ground(pos)
	return "glass" if _window(pos, n) else "stone"


static func _big(node: Node) -> bool:
	var veh: Variant = node.get("veh")
	return node.has_method("become_fire") or veh != null and String(veh.get("kind")) == "bus"


static func _shape(hit: Dictionary, node: Node) -> Shape3D:
	if not node is CollisionObject3D:
		return null
	var body := node as CollisionObject3D
	var i := int(hit.get("shape", 0))
	var n := 0
	for owner_id in body.get_shape_owners():
		var c := body.shape_owner_get_shape_count(owner_id)
		if i < n + c:
			return body.shape_owner_get_shape(owner_id, i - n)
		n += c
	return null


static func _post(node: Node, radius: float) -> String:
	if node.name.contains("Staemme") or node.name.contains("Baum") or (radius > 0.3 and radius < 0.6 and not node.name.contains("Mast")):
		return "wood"
	return "metal" if radius < 0.3 else "stone"


static func _prop(node: Node) -> String:
	var kind := str(node.get("kind") if node.get("kind") != null else node.name).to_lower()
	for key: String in PROPS:
		if kind.contains(key):
			return PROPS[key]
	return "plastic"


static func _ground(pos: Vector3) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var sfx := tree.root.get_node_or_null("Sfx") if tree != null else null
	if sfx == null or pos.y > 1.0:
		return "stone"
	match String(sfx.call("surface_at", pos)):
		"asphalt":
			return "asphalt"
		"grass":
			return "earth"
	return "stone"


static func _window(pos: Vector3, n: Vector3) -> bool:
	if pos.y > SHOP_GLASS.x and pos.y < SHOP_GLASS.y:
		var tree := Engine.get_main_loop() as SceneTree
		var fronts := tree.get_first_node_in_group("shop_fronts") if tree != null else null
		if fronts != null:
			for it: Dictionary in fronts.get("items"):
				var off := Vector2(pos.x - float(it["x"]), pos.z - float(it["z"]))
				if absf(off.x) > 9.0 or absf(off.y) > 9.0:
					continue
				var yaw := float(it.get("yaw", 0.0))
				if absf(off.x * cos(yaw) - off.y * sin(yaw)) < float(it.get("w", 4.0)) * 0.5 - 0.15 and absf(off.x * sin(yaw) + off.y * cos(yaw)) < 0.7:
					return true
	prepare()
	for w: Array in _windows.get(Vector2i(floori(pos.x / CELL), floori(pos.z / CELL)), []):
		var d: Vector3 = pos - (w[0] as Vector3)
		var across: Vector3 = w[1]
		if d.y > 0.02 and d.y < float(w[3]) and absf(d.dot(across)) < float(w[2]) and absf(d.dot(across.cross(Vector3.UP))) < 0.5 and absf(n.dot(across)) < 0.3:
			return true
	return false


## Alle Fenster der Häuser: Zelle (4 m) → [Ort unten in der Mitte, Richtung quer, halbe Breite, Höhe] … (Auftrag 67, brechende Scheiben).
static func windows() -> Dictionary:
	prepare()
	return _windows


## Fenster der Häuser einlesen (einmal, beim Laden).
static func prepare() -> void:
	if _read:
		return
	_read = true
	var raw := FileAccess.get_file_as_bytes("res://data/fassaden.bin")
	var head: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/fassaden.json"))
	if raw.size() < 8 or not head is Dictionary:
		return
	var names: Array = (head as Dictionary).get("teile", [])
	var frames := {}
	for i in names.size():
		var s := String(names[i])
		if s.begins_with("f_") and not s.begins_with("f_bank"):
			frames[i] = true
	var d := raw.slice(8 + raw.decode_u32(0) * 128).to_float32_array()
	for i in raw.decode_u32(4):
		var o := i * 11
		if not frames.has(int(d[o])):
			continue
		var at := Vector3(d[o + 1], d[o + 2], d[o + 3])
		var w := [at, Vector3(cos(d[o + 4]), 0, -sin(d[o + 4])), WINDOW.x * d[o + 5], WINDOW.y * d[o + 6]]
		var c := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		var seen := {}
		for off: Vector3 in [Vector3.ZERO, w[1] * float(w[2]), w[1] * -float(w[2])]:
			c = Vector2i(floori((at.x + off.x) / CELL), floori((at.z + off.z) / CELL))
			if not seen.has(c):
				seen[c] = true
				if not _windows.has(c):
					_windows[c] = []
				(_windows[c] as Array).append(w)
