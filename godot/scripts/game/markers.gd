class_name Markers
extends Node
## Marker für alle (Auftrag 54, Gerüst). Jedes System meldet `Events.send("marker_add", {id, pos | node, label, kind, icon?})` und
## `Events.send("marker_remove", {id})`; hier laufen sie zusammen. Minikarte und große Karte lesen `all()`.
## Missions-Marker (`kind == "mission"`) bekommen zusätzlich eine Lichtsäule mit Raute in der Welt (sichtbar auch durch Häuser)
## und am Bildrand einen Pfeil mit Entfernung, wenn sie nicht im Bild sind.
##
## Ein Marker mit `node` folgt dem Knoten und verschwindet von selbst, wenn der Knoten nicht mehr im Baum steht.

var _items: Dictionary = {}          # id -> {id, pos?, node?, label, kind}
var _beams: Dictionary = {}          # id -> Node3D
var _beam_mats: Dictionary = {}      # id -> Material der Säule (wird in der Nähe durchsichtiger)
var overlay: MarkerOverlay
var sys: Node
var _time := 0.0

const KINDS := ["mission", "shop", "police", "info", "customer", "supplier", "drop", "waypoint", "home"]     # customer bis drop: Handel, home: Wohnung (Auftrag 56)
const BEAM_ALPHA := 0.3
const BEAM_FADE_NEAR := 3.0                # näher als das ist die Säule fast unsichtbar
const BEAM_FADE_FAR := 15.0                # ab hier voll sichtbar


func setup(system: Node, layer: CanvasLayer) -> void:
	sys = system
	Events.on("marker_add", _on_add)
	Events.on("marker_remove", _on_remove)
	overlay = MarkerOverlay.new()
	overlay.markers = self
	overlay.sys = system
	layer.add_child(overlay)


func _on_add(d: Dictionary) -> void:
	add(d)


func _on_remove(d: Dictionary) -> void:
	remove(String(d.get("id", "")))


## Legt einen Marker an oder ersetzt den mit gleicher Kennung.
func add(d: Dictionary) -> void:
	var id := String(d.get("id", ""))
	if id == "" or (not d.has("pos") and not d.has("node")):
		return
	var kind := String(d.get("kind", "info"))
	if not KINDS.has(kind):
		kind = "info"
	var item := {"id": id, "label": String(d.get("label", "")), "kind": kind, "icon": String(d.get("icon", ""))}      # Auftrag 56: eigenes Symbol
	if d.has("node") and d["node"] != null:
		item["node"] = d["node"]
	else:
		item["pos"] = d["pos"]
	_items[id] = item
	_sync_beam(id)


func remove(id: String) -> void:
	_items.erase(id)
	_drop_beam(id)


func clear() -> void:
	for id in _items.keys():
		remove(String(id))


func has_marker(id: String) -> bool:
	_purge()
	return _items.has(id)


## Alle gültigen Marker als {id, pos (Vector3), label, kind}.
func all() -> Array:
	_purge()
	var out: Array = []
	for id in _items:
		var item: Dictionary = _items[id]
		var p := _pos_of(item)
		out.append({"id": id, "pos": p, "label": item["label"], "kind": item["kind"], "icon": item["icon"]})
	return out


func count() -> int:
	_purge()
	return _items.size()


func _pos_of(item: Dictionary) -> Vector3:
	if item.has("node"):
		return (item["node"] as Node3D).global_position
	return item["pos"] as Vector3


func _valid(item: Dictionary) -> bool:
	if not item.has("node"):
		return true
	var n: Variant = item["node"]
	return n != null and is_instance_valid(n) and (n as Node).is_inside_tree() and not (n as Node).is_queued_for_deletion()


func _purge() -> void:
	for id in _items.keys():
		if not _valid(_items[id]):
			remove(String(id))


# --- Lichtsäule in der Welt ---

func _sync_beam(id: String) -> void:
	_drop_beam(id)
	var item: Dictionary = _items[id]
	if not GameBalance.WORLD_MARKER_KINDS.has(item["kind"]) or sys == null or sys.game == null:
		return
	var root := Node3D.new()
	root.name = "Marker_%s" % id.replace(":", "_")
	var color := MapDraw.color_of(item["kind"])
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = GameBalance.BEAM_RADIUS * 0.6
	cyl.bottom_radius = GameBalance.BEAM_RADIUS
	cyl.height = GameBalance.BEAM_HEIGHT
	cyl.radial_segments = 8
	cyl.rings = 1
	beam.mesh = cyl
	beam.position.y = GameBalance.BEAM_HEIGHT * 0.5
	var beam_mat := _glow(Color(color.r, color.g, color.b, BEAM_ALPHA))
	beam_mat.no_depth_test = false                  # die Säule steht in der Welt; durch Häuser zeigen Raute und Bildrand-Pfeil den Weg
	beam.material_override = beam_mat
	_beam_mats[id] = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var gem := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24                            # Auftrag 56: klein und schlank, wächst mit der Entfernung (siehe `_process`)
	sphere.height = 0.74
	sphere.radial_segments = 4
	sphere.rings = 2
	gem.mesh = sphere
	gem.name = "Raute"
	gem.position.y = 2.7
	gem.material_override = _glow(Color(color.r, color.g, color.b, 0.95))
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(gem)
	sys.game.add_child(root)
	root.global_position = _pos_of(item)
	_beams[id] = root


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true                 # sichtbar auch hinter Häusern
	m.albedo_color = c
	m.render_priority = 5
	return m


func _drop_beam(id: String) -> void:
	_beam_mats.erase(id)
	if _beams.has(id):
		var b: Variant = _beams[id]
		if b != null and is_instance_valid(b):
			(b as Node).queue_free()
		_beams.erase(id)


func _process(delta: float) -> void:
	_time += delta
	_purge()
	for id in _beams.keys():
		var item: Dictionary = _items.get(id, {})
		if item.is_empty():
			_drop_beam(String(id))
			continue
		var root := _beams[id] as Node3D
		root.global_position = _pos_of(item)
		var mat := _beam_mats.get(id, null) as StandardMaterial3D
		if mat != null and sys != null:
			var d := StepTypes.flat_distance(sys.player_pos(), root.global_position)
			mat.albedo_color.a = BEAM_ALPHA * clampf((d - BEAM_FADE_NEAR) / (BEAM_FADE_FAR - BEAM_FADE_NEAR), 0.08, 1.0)
		var gem := root.get_node_or_null("Raute") as Node3D
		if gem != null:
			gem.rotation.y = _time * 1.6
			gem.position.y = 2.7 + sin(_time * 2.2) * 0.12
			if sys != null:
				gem.scale = Vector3.ONE * clampf(StepTypes.flat_distance(sys.player_pos(), root.global_position) / 14.0, 1.0, 3.0)


func _exit_tree() -> void:
	Events.off("marker_add", _on_add)
	Events.off("marker_remove", _on_remove)
	for id in _beams.keys():
		_drop_beam(String(id))


## Zeichnet Entfernung und Randpfeile der Missions-Marker über dem Bild.
class MarkerOverlay extends Control:
	var markers: Markers
	var sys: Node

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		visible = sys != null and sys.game != null and sys.game.game_ready and not sys.game.menus.is_open()
		if visible:
			queue_redraw()

	func _draw() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null or markers == null:
			return
		var player_pos: Vector3 = sys.player_pos()
		var fwd := -cam.global_transform.basis.z
		var yaw := atan2(-fwd.x, -fwd.z)
		var rect := get_viewport_rect().size
		for m in markers.all():
			if not GameBalance.WORLD_MARKER_KINDS.has(m["kind"]):
				continue
			var pos: Vector3 = m["pos"]
			var dist := StepTypes.flat_distance(player_pos, pos)
			var color := MapDraw.color_of(m["kind"])
			var head := pos + Vector3(0, 4.4, 0)
			var behind := cam.is_position_behind(head)
			var sp := cam.unproject_position(head)
			var inside := not behind and sp.x > 90.0 and sp.x < rect.x - 90.0 and sp.y > 30.0 and sp.y < rect.y - 30.0
			if inside:
				if dist > GameBalance.MARKER_MIN_DISTANCE:
					MapDraw.text(self, sp + Vector2(0, -24), String(m["label"]), 18, color, HORIZONTAL_ALIGNMENT_CENTER)
					MapDraw.text(self, sp + Vector2(0, -6), MapMath.distance_text(dist), 16, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
			else:
				var dir := MapMath.screen_dir(player_pos, yaw, pos)
				var p := MapMath.ring_point(rect, dir)
				MapDraw.arrow(self, p, dir, 12.0, color)
				var inward := -dir.normalized() * 28.0
				MapDraw.text(self, p + inward + Vector2(0, 5), MapMath.distance_text(dist), 16, color, HORIZONTAL_ALIGNMENT_CENTER)
