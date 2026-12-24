class_name Minimap
extends Control
## Minikarte unten links (Auftrag 54, neu mit 56 im Strang hud): gezeichnete Karte (`MapView`), die sich mit der Blickrichtung dreht
## (vorne ist oben, der Spieler steht etwas unter der Mitte), mit Weg, Symbolen, Polizei samt Blickkegel und Norden. Im Fahrzeug zeigt sie
## mehr Umgebung. Wird der Spieler gesucht, pulsiert der Rahmen blau und rot. Gezeichnet wird höchstens `GameBalance.MINIMAP_REFRESH`-mal
## je Sekunde und nur nach Bewegung. Alle Lagen kommen aus `MapMath`.

const CUT := 13.0                      # Schräge der Ecken oben links und unten rechts
const PLAYER_AT := Vector2(0.5, 0.62)  # wo der Spieler auf der Karte steht
const RIM := 13.0
const CONE_M := 17.0

var sys: Node
var markers: Markers
var nav: Navigator
var view: MapView
var view_meters := GameBalance.MINIMAP_VIEW_FOOT          # so viele Meter zeigt die Karte in der Breite
var wanted := 0
var draws := 0
var _refresh := 0.0
var _t := 0.0
var _last := ""


func _init() -> void:
	custom_minimum_size = GameBalance.MINIMAP_SIZE
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view = MapView.new()
	add_child(view)


func _ready() -> void:
	Events.on("wanted_level", _on_wanted)


func _exit_tree() -> void:
	Events.off("wanted_level", _on_wanted)


func _on_wanted(d: Dictionary) -> void:
	wanted = int(d.get("level", 0))


func _process(delta: float) -> void:
	if sys == null:
		return
	_t += delta
	var mode: String = sys.player_mode()
	var goal := GameBalance.MINIMAP_VIEW_FOOT
	if mode == "car":
		goal = GameBalance.MINIMAP_VIEW_CAR
	elif mode == "bike":
		goal = lerpf(GameBalance.MINIMAP_VIEW_FOOT, GameBalance.MINIMAP_VIEW_CAR, 0.5)
	view_meters = lerpf(view_meters, goal, clampf(delta * GameBalance.MINIMAP_ZOOM_SPEED, 0.0, 1.0))
	if absf(view_meters - goal) < 0.2:
		view_meters = goal
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = GameBalance.MINIMAP_REFRESH
		update_view()


func px_per_meter() -> float:
	return size.x / view_meters


## Zeichnet neu, wenn sich etwas geändert hat (Lage, Blick, Zoom, Weg, Größe, Polizei in der Nähe).
func update_view(force := false) -> void:
	var p: Vector3 = sys.player_pos()
	var yaw: float = sys.player_yaw()
	var k := get_viewport().get_screen_transform().get_scale().x if is_inside_tree() else 1.0
	var px := Vector2i((size * maxf(k, 0.5)).ceil())
	var busy := wanted > 0 or not shown_officers(get_tree()).is_empty()
	var key := "%s%.1f %.1f %.3f %.1f %s %d %d" % ["u" if WorldDepth.is_below(p) else "", p.x, p.z, yaw, view_meters, px, nav.line.size() if nav != null else 0, int(_t * 12.0) if busy else int(_t * 2.0)]
	if key == _last and not force:
		return
	_last = key
	if view.size != px:
		view.size = px
	var scale_px := float(px.x) / size.x
	view.set_route(nav.line if nav != null else PackedVector2Array(), 5.0 / px_per_meter(), nav.color() if nav != null else UiStyle.ROUTE)
	view.set_view(Vector2(p.x, p.z), px_per_meter() * scale_px, MapMath.map_rotation(yaw), Vector2(px) * PLAYER_AT)
	draws += 1
	queue_redraw()


func outline(grow := 0.0) -> PackedVector2Array:
	var a := -grow
	var w := size.x + grow
	var h := size.y + grow
	var c := CUT + grow * 0.4
	return PackedVector2Array([Vector2(a + c, a), Vector2(w, a), Vector2(w, h - c), Vector2(w - c, h), Vector2(a, h), Vector2(a, a + c)])


## Punkt auf der Karte; liegt er außerhalb, wird er an den Rand gezogen. {pos, inside}
func place(v: Vector2, center: Vector2) -> Dictionary:
	var lo := Vector2(RIM, RIM)
	var hi := size - lo
	if v.x >= lo.x and v.y >= lo.y and v.x <= hi.x and v.y <= hi.y:
		return {"pos": v, "inside": true}
	var d := v - center
	var t := 1.0
	if d.x < 0.0:
		t = minf(t, (lo.x - center.x) / d.x)
	elif d.x > 0.0:
		t = minf(t, (hi.x - center.x) / d.x)
	if d.y < 0.0:
		t = minf(t, (lo.y - center.y) / d.y)
	elif d.y > 0.0:
		t = minf(t, (hi.y - center.y) / d.y)
	return {"pos": center + d * t, "inside": false}


func _draw() -> void:
	var shape := outline()
	draw_colored_polygon(outline(3.0), Color(UiStyle.INK, 0.62))
	var uv := PackedVector2Array()
	for v in shape:
		uv.append(v / size)
	draw_colored_polygon(shape, Color(1, 1, 1, 0.94), uv, view.get_texture())
	if sys == null:
		return
	var player: Vector3 = sys.player_pos()
	var yaw: float = sys.player_yaw()
	var ppm := px_per_meter()
	var center := size * PLAYER_AT
	# Norden: kleiner Buchstabe am Rand
	var north := MapMath.to_view(player + Vector3(0, 0, -100.0), player, yaw, 10.0, center)
	var np: Vector2 = place(north, center)["pos"]
	# Polizei: Kegel unter den Symbolen
	var cops: Array = []
	for n: Node3D in shown_officers(get_tree()):
		var v := MapMath.to_view(n.global_position, player, yaw, ppm, center)
		var at := place(v, center)
		if at["inside"] or wanted > 0:
			cops.append([at, n])
			if at["inside"]:
				MapDraw.cone(self, v, _dir_of(n, yaw), CONE_M * ppm, UiStyle.LAW if wanted == 0 else UiStyle.DANGER)
	var taken: Array = []
	var late: Array = []
	for m in markers.all(player, size.length() / ppm + 5.0):
		var kind: String = m["kind"]
		if kind == "mission" or kind == "waypoint" or kind == "police":
			late.append(m)
			continue
		var v := MapMath.to_view(m["pos"], player, yaw, ppm, center)
		if not place(v, center)["inside"] or _crowded(v, taken):
			continue
		taken.append(v)
		MapDraw.marker(self, kind, v, 7.0, MapDraw.icon_of(m))
	for c in cops:
		_dot(c[0]["pos"], UiStyle.LAW)
	for m in late:
		var at := place(MapMath.to_view(m["pos"], player, yaw, ppm, center), center)
		if m["kind"] == "police" and not at["inside"] and wanted == 0:
			continue
		MapDraw.marker(self, m["kind"], at["pos"], 7.5, MapDraw.icon_of(m))
	MapDraw.player(self, center, 0.0, 8.0)
	if WorldDepth.is_below(player):
		UiStyle.draw_text(self, center + Vector2(0, 28), "UNTEN", 17, UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)       # Auftrag 62
	draw_circle(np, 8.0, Color(UiStyle.INK, 0.8), true, -1.0, true)
	UiStyle.draw_text(self, np + Vector2(0, 5.5), "N", 15, UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	if nav != null and nav.kind != "" and nav.distance > 12.0:
		var tw := UiStyle.text_width(MapMath.distance_text(nav.distance), 19, UiStyle.F.NUM)
		draw_colored_polygon(PackedVector2Array([Vector2(size.x - 27 - tw, size.y), Vector2(size.x - 20 - tw, size.y - 27), Vector2(size.x, size.y - 27), Vector2(size.x, size.y - 12), Vector2(size.x - 12, size.y)]),
				Color(UiStyle.INK, 0.82))
		UiStyle.draw_text(self, Vector2(size.x - 14, size.y - 7), MapMath.distance_text(nav.distance), 19, nav.color().lightened(0.25), UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_frame()


## Beamte, die auf eine Karte gehören: Tote, Bewusstlose und Schwerverletzte verschwinden im selben Augenblick (Auftrag 65).
static func shown_officers(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for o in tree.get_nodes_in_group("officers"):
		var p := o as Pedestrian
		if p == null or (p.visible and not Patrol.is_fallen(p)):
			out.append(o as Node3D)
	return out


func _dot(p: Vector2, c: Color) -> void:
	draw_circle(p, 5.0, Color(UiStyle.INK, 0.9), true, -1.0, true)
	draw_circle(p, 3.6, c.lightened(0.15), true, -1.0, true)


func _crowded(v: Vector2, taken: Array) -> bool:
	for t in taken:
		if (t as Vector2).distance_squared_to(v) < 220.0:
			return true
	return false


## Blickrichtung eines Polizisten auf der gedrehten Karte.
func _dir_of(n: Node3D, yaw: float) -> Vector2:
	var look: Variant = n.get("look_yaw")
	var w := Vector2(sin(float(look)), cos(float(look))) if look != null else Vector2(-n.global_transform.basis.z.x, -n.global_transform.basis.z.z)
	return w.normalized().rotated(yaw)


func _draw_frame() -> void:
	var line := outline()
	line.append(line[0])
	if wanted > 0:
		# weiches Blaulicht: links blau, rechts rot, im Wechsel
		var s := sin(_t * 7.0)
		var blue := Color(UiStyle.LIGHT_BLUE, 0.12 + 0.34 * maxf(s, 0.0))
		var red := Color(UiStyle.LIGHT_RED, 0.12 + 0.34 * maxf(-s, 0.0))
		var w := size.x * 0.42
		var c := CUT
		draw_polygon(PackedVector2Array([Vector2(0, c), Vector2(c, 0), Vector2(w, 0), Vector2(w, size.y), Vector2(0, size.y)]),
				PackedColorArray([blue, Color(blue, blue.a * 0.9), Color(blue, 0), Color(blue, 0), blue]))
		draw_polygon(PackedVector2Array([Vector2(size.x - w, 0), Vector2(size.x, 0), Vector2(size.x, size.y - c), Vector2(size.x - c, size.y), Vector2(size.x - w, size.y)]),
				PackedColorArray([Color(red, 0), red, red, Color(red, red.a * 0.9), Color(red, 0)]))
		draw_polyline(line, UiStyle.LAW.lerp(UiStyle.DANGER, 0.5 - 0.5 * s), 2.5, true)
	else:
		draw_polyline(line, Color(1, 1, 1, 0.3), 1.5, true)
