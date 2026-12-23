class_name MapView
extends SubViewport
## Die gezeichnete Karte (Auftrag 56, Strang hud): Straßen, Häuser, Grün, Wasser und Gleise als Flächen aus `data/map_view.bin`
## (`tools/build_map_vector.py`), in jeder Auflösung scharf. Gezeichnet wird in ein eigenes kleines Bild, und nur, wenn sich der
## Ausschnitt ändert (`set_view`). Minikarte und große Karte nehmen `get_texture()`. Zehn Zeichenaufrufe je Bild der Karte.

const PATH := "res://data/map_view.bin"
static var _layers: Array = []             # [{name, mesh}]

var world: Node2D
var _ground: ColorRect
var route_node: Node2D
var route := PackedVector2Array()
var route_width := 5.0
var route_color := UiStyle.ROUTE
var center := Vector2.ZERO                 # Welt (x, z), die auf `anchor` liegt
var zoom := 2.0                            # Bildpunkte je Meter
var angle := 0.0
var anchor := Vector2.ZERO
var redraws := 0                           # wie oft gezeichnet wurde (Messung)


func _init() -> void:
	disable_3d = true
	transparent_bg = false
	msaa_2d = Viewport.MSAA_4X
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var bg := ColorRect.new()                 # Grund; die Farben der Ebenen stehen in `UiStyle.MAP`, in der Reihenfolge der Datei
	bg.color = UiStyle.MAP["land"]
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_ground = bg
	world = Node2D.new()
	world.draw.connect(_draw_world)
	add_child(world)
	route_node = Node2D.new()
	route_node.draw.connect(_draw_route)
	world.add_child(route_node)


static func layers() -> Array:
	if not _layers.is_empty():
		return _layers
	var raw := FileAccess.get_file_as_bytes(PATH)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "KMAP":
		return _layers
	var n := raw.decode_u32(4)
	var head: Dictionary = JSON.parse_string(raw.slice(8, 8 + n).get_string_from_utf8())
	var at := 8 + n
	for l in head["layers"]:
		var nv := int(l["verts"])
		var ni := int(l["idx"])
		var flat := raw.slice(at, at + nv * 8).to_float32_array()
		at += nv * 8
		var idx := raw.slice(at, at + ni * 4).to_int32_array()
		at += ni * 4
		if nv == 0:
			continue
		var verts := PackedVector3Array()
		verts.resize(nv)
		for i in nv:
			verts[i] = Vector3(flat[i * 2], flat[i * 2 + 1], 0.0)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_layers.append({"name": String(l["name"]), "mesh": m})
	return _layers


func _draw_world() -> void:
	for l in layers():
		world.draw_mesh(l["mesh"], null, Transform2D.IDENTITY, UiStyle.MAP.get(l["name"], Color.WHITE))


func _draw_route() -> void:
	if route.size() < 2:
		return
	route_node.draw_polyline(route, Color(UiStyle.INK, 0.75), route_width * 1.6)
	route_node.draw_polyline(route, route_color, route_width)
	for p in route:                                          # runde Ecken
		route_node.draw_circle(p, route_width * 0.5, route_color)


## Der Weg auf der Karte (Weltpunkte x, z); `width_m` ist die Breite in Metern.
func set_route(line: PackedVector2Array, width_m: float, color: Color) -> void:
	if line == route and is_equal_approx(width_m, route_width) and color == route_color:
		return
	route = line
	route_width = width_m
	route_color = color
	route_node.queue_redraw()


## Ausschnitt setzen und einmal neu zeichnen: `at` (Welt) liegt auf dem Bildpunkt `anchor_px`, `rot` dreht die Karte.
func set_view(at: Vector2, px_per_m: float, rot: float, anchor_px: Vector2) -> void:
	center = at
	zoom = px_per_m
	angle = rot
	anchor = anchor_px
	world.transform = Transform2D(rot, Vector2(px_per_m, px_per_m), 0.0, anchor_px).translated_local(-at)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	redraws += 1


## Nach dem Wechsel der Farbwelt (`UiLook.repaint`): Ebenen neu malen, der Ausschnitt bleibt.
func look_changed() -> void:
	_ground.color = UiStyle.MAP["land"]
	world.queue_redraw()
	route_node.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
