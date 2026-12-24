class_name Markers
extends Node
## Marker für alle (Auftrag 54, Gerüst). Jedes System meldet `Events.send("marker_add", {id, pos | node, label, kind, icon?})` und
## `Events.send("marker_remove", {id})`; hier laufen sie zusammen. Minikarte und große Karte lesen `all()`.
## Ziele (`GameBalance.WORLD_MARKER_KINDS`) stehen zusätzlich in der Welt (Auftrag 56, Strang hud): ein kleines Zeichen über dem Ziel in
## fester Bildschirmgröße mit einem feinen Strich zum Boden, weit weg etwas größer, in Armlänge weg. Am Boden liegt nur ein dünner Ring,
## der ab 30 m verschwindet. Keine Säule, nichts färbt Straße oder Leute ein. Nicht im Bild: ein Pfeil am Rand mit der Entfernung.
##
## Ein Marker mit `node` folgt dem Knoten und verschwindet von selbst, wenn der Knoten nicht mehr im Baum steht.

var _items: Dictionary = {}          # id -> {id, pos?, node?, label, kind}
var _world: Dictionary = {}          # id -> derselbe Eintrag, nur die Ziele in der Welt (Auftrag 56, Leistung)
var _held: Dictionary = {}           # id -> true, nur die Marker, die an einem Knoten hängen (Auftrag 67, Leistung)
var _rings: Dictionary = {}          # id -> MeshInstance3D, dünner Ring am Boden
var overlay: MarkerOverlay
var sys: Node

const KINDS := ["mission", "shop", "police", "info", "customer", "supplier", "drop", "waypoint", "home"]     # customer bis drop: Handel, home: Wohnung (Auftrag 56)
const RING_NEAR := 1.2                     # näher als das ist der Ring weg (man steht darauf)
const RING_FAR := 30.0                     # und weiter weg auch
const HEAD_NODE := 1.98                    # Höhe des Zeichens über einer Person
const HEAD_PLACE := 1.9                    # über einem Ort

static var _ring_mesh: TorusMesh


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
		_held[id] = true
	else:
		_held.erase(id)
		item["pos"] = d["pos"]
	_items[id] = item
	if GameBalance.WORLD_MARKER_KINDS.has(kind):
		_world[id] = item
	else:
		_world.erase(id)
	_sync_ring(id)


func remove(id: String) -> void:
	_items.erase(id)
	_held.erase(id)
	_world.erase(id)
	_drop_ring(id)


func clear() -> void:
	for id in _items.keys():
		remove(String(id))


func has_marker(id: String) -> bool:
	_purge()
	return _items.has(id)


## Alle gültigen Marker als {id, pos (Vector3), label, kind}. Mit `radius` fehlen Läden, die weiter weg sind (es gibt fast vierhundert).
func all(centre := Vector3.ZERO, radius := INF) -> Array:
	_purge()
	var out: Array = []
	for id in _items:
		var item: Dictionary = _items[id]
		if radius < INF and item["kind"] == "shop" and item.has("pos") and centre.distance_squared_to(item["pos"]) > radius * radius:
			continue
		if _is_dead(item):
			continue
		var p := _pos_of(item)
		out.append({"id": id, "pos": p, "label": item["label"], "kind": item["kind"], "icon": item["icon"], "follows": item.has("node")})
	return out


## Nur die Ziele, die in der Welt stehen (für das Bild, das jedes Mal neu zeichnet): spart das Zusammenstellen aller Laden-Marker.
func world_targets() -> Array:
	var out: Array = []
	for id in _world:
		var item: Dictionary = _world[id]
		if _valid(item) and not _is_dead(item):
			out.append({"id": id, "pos": _pos_of(item), "label": item["label"], "kind": item["kind"], "icon": item["icon"], "follows": item.has("node")})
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


## Tote stehen nicht mehr auf der Karte, egal wer sie angemeldet hat (Kunde, Kontakt, Lieferant; Auftrag 65).
func _is_dead(item: Dictionary) -> bool:
	return item.has("node") and item["node"] is Pedestrian and (item["node"] as Pedestrian).dead


func _purge() -> void:
	for id in _held.keys():                    # nur was an einer Figur hängt, kann verschwinden
		if not _valid(_items[id]):
			remove(String(id))


# --- Ring am Boden ---

func _sync_ring(id: String) -> void:
	_drop_ring(id)
	var item: Dictionary = _items[id]
	if not GameBalance.WORLD_MARKER_KINDS.has(item["kind"]) or sys == null or sys.game == null:
		return
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.56
		_ring_mesh.outer_radius = 0.6
		_ring_mesh.rings = 28
		_ring_mesh.ring_segments = 4
	var ring := MeshInstance3D.new()
	ring.name = "Marker_%s" % id.replace(":", "_")
	ring.mesh = _ring_mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3(1, 0.4, 1)
	var m := StandardMaterial3D.new()                 # mit Tiefentest: Beine, Autos und Bordsteine liegen davor
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = MapDraw.color_of(item["kind"])
	ring.material_override = m
	ring.visible = false
	sys.game.add_child(ring)
	ring.global_position = _pos_of(item) + Vector3(0, 0.05, 0)
	_rings[id] = ring


func _drop_ring(id: String) -> void:
	if _rings.has(id):
		var b: Variant = _rings[id]
		if b != null and is_instance_valid(b):
			(b as Node).name = "Weg"                      # der Nachfolger mit gleicher Kennung bekommt den Namen sofort
			(b as Node).queue_free()
		_rings.erase(id)


func _process(_delta: float) -> void:
	_purge()
	for id in _rings.keys():
		var item: Dictionary = _items.get(id, {})
		if item.is_empty():
			_drop_ring(String(id))
			continue
		var ring := _rings[id] as MeshInstance3D
		var at := _pos_of(item)
		var d := StepTypes.flat_distance(sys.player_pos(), at)
		ring.visible = d > RING_NEAR and d < RING_FAR and not _is_dead(item)
		if ring.visible:
			ring.global_position = at + Vector3(0, 0.05, 0)
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.8 * clampf((RING_FAR - d) / 12.0, 0.0, 1.0) * clampf((d - RING_NEAR) / 1.5, 0.0, 1.0)


func _exit_tree() -> void:
	Events.off("marker_add", _on_add)
	Events.off("marker_remove", _on_remove)
	for id in _rings.keys():
		_drop_ring(String(id))


## Zeichnet Zeichen, Entfernung und Randpfeile der Ziele über dem Bild.
class MarkerOverlay extends Control:
	const NAME_CONE := 0.17                    # der Name steht nur, wenn man ungefähr hinsieht (Anteil der Bildhöhe um die Mitte)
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
		for m in markers.world_targets():
			var pos: Vector3 = m["pos"]
			var dist := StepTypes.flat_distance(player_pos, pos)
			var color := MapDraw.color_of(m["kind"])
			var head := pos + Vector3(0, HEAD_NODE if m["follows"] else HEAD_PLACE, 0)
			var behind := cam.is_position_behind(head)
			var sp := cam.unproject_position(head)
			var inside := not behind and sp.x > 90.0 and sp.x < rect.x - 90.0 and sp.y > 30.0 and sp.y < rect.y - 30.0
			if inside:
				_sign(cam, m, pos, sp, dist, color, rect)
			else:
				var dir := MapMath.screen_dir(player_pos, yaw, pos)
				var p := MapMath.ring_point(rect, dir)
				MapDraw.arrow(self, p, dir, 12.0, color)
				var inward := -dir.normalized() * 28.0
				MapDraw.text(self, p + inward + Vector2(0, 5), _floor_text(pos) + MapMath.distance_text(dist), 16, color, HORIZONTAL_ALIGNMENT_CENTER)

	## Liegt das Ziel ein Stockwerk weiter (Straße oder U-Bahn), steht es dabei (Auftrag 62).
	func _floor_text(pos: Vector3) -> String:
		var me: Vector3 = sys.player_pos()
		if not WorldDepth.apart(me, pos):
			return ""
		return "unten · " if WorldDepth.is_below(pos) else "oben · "

	func _sign(cam: Camera3D, m: Dictionary, pos: Vector3, sp: Vector2, dist: float, color: Color, rect: Vector2) -> void:
		var a := clampf((dist - 1.6) / 2.4, 0.0, 1.0)          # in Armlänge weg, dort steht der Tastenhinweis
		if a <= 0.0:
			return
		var mark := lerpf(17.0, 27.0, clampf((dist - 6.0) / 60.0, 0.0, 1.0))
		var at := sp - Vector2(0, mark * 0.7 + 12.0)
		# feiner Strich vom Zeichen zum Ziel: bei Orten bis zum Boden, bei Leuten nur bis über den Kopf
		var foot := sp
		if not m["follows"] and not cam.is_position_behind(pos):
			foot = cam.unproject_position(pos)
		var from := at + Vector2(0, mark * 0.62)
		if foot.y > from.y + 2.0:
			draw_polyline_colors(PackedVector2Array([from, foot]), PackedColorArray([Color(color, 0.85 * a), Color(color, 0.1 * a)]), 1.5, true)
		HudIcons.draw(self, MapDraw.icon_of(m), at, mark, Color(color, a), 0.8 * a)
		if dist <= GameBalance.MARKER_MIN_DISTANCE:
			return
		var y := at.y - mark * 0.5 - 7.0
		MapDraw.text(self, Vector2(at.x, y), _floor_text(pos) + MapMath.distance_text(dist), 16, Color(1, 1, 1, 0.92 * a), HORIZONTAL_ALIGNMENT_CENTER)
		if String(m["label"]) != "" and at.distance_to(rect * 0.5) < rect.y * NAME_CONE:
			MapDraw.text(self, Vector2(at.x, y - 19.0), String(m["label"]), 18, Color(color, a), HORIZONTAL_ALIGNMENT_CENTER)
