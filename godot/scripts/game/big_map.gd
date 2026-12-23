class_name BigMap
extends Control
## Die große Karte (Taste M; Auftrag 54, neu mit 56 im Strang hud): der ganze Kiez, Norden oben, mit Straßennamen, Symbolen, Polizei,
## Weg und Legende. Mausrad holt heran, Ziehen verschiebt, ein Klick setzt den Wegpunkt (der Weg erscheint auch auf der Minikarte), ein
## Rechtsklick nimmt ihn weg. Wird in einem Menü-Fenster gezeigt.

var sys: Node
var markers: Markers
var nav: Navigator
var view: MapView
var zoom := 1.0                          # Bildpunkte je Meter
var fit_zoom := 1.0                      # ganze Karte im Bild
var center := Vector2.ZERO               # Welt (x, z) in der Bildmitte
var hover := ""
var _drag := false
var _moved := 0.0
var _place_label: Label


static func build(system: Node, marker_layer: Markers) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var vp: Vector2 = system.get_viewport().get_visible_rect().size
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	var title := UiStyle.text("KÖLNER SÜDSTADT", 38, UiStyle.WHITE, UiStyle.F.TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var where := UiStyle.text("", 20, UiStyle.SECOND, UiStyle.F.BOLD)
	where.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(where)
	box.add_child(head)
	var map := BigMap.new()
	map.sys = system
	map.markers = marker_layer
	map.nav = system.get("nav")
	map._place_label = where
	# so groß, wie das Fenster erlaubt; das Seitenverhältnis bleibt breit genug für die ganze Karte
	map.custom_minimum_size = Vector2(maxf(vp.x - 190.0, 420.0), maxf(vp.y - 246.0, 220.0))
	box.add_child(map)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	var legend := Legend.new()
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(legend)
	foot.add_child(UiStyle.text("Klick: Wegpunkt   Rechtsklick: löschen   Mausrad: Zoom   M: schließen", 16, UiStyle.DIM))
	box.add_child(foot)
	return box


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	view = MapView.new()
	add_child(view)


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	if size.x < 8.0:
		return
	var area := MapMath.AREA
	fit_zoom = minf(size.x / area.size.x, size.y / area.size.y)
	zoom = maxf(zoom, fit_zoom)
	if center == Vector2.ZERO:
		center = area.get_center()
		var p: Vector3 = sys.player_pos()
		# erst einmal ohne leeren Rand, um den Spieler herum
		zoom = maxf(size.x / area.size.x, size.y / area.size.y)
		center = Vector2(p.x, p.z)
		# von Anfang an etwas herangeholt, wenn das Fenster klein ist, sonst die ganze Karte
		if fit_zoom < 0.75:
			center = Vector2(p.x, p.z)
			zoom = 0.75
	refresh()


func _clamp() -> void:
	var a := MapMath.AREA
	var half := size * 0.5 / zoom
	for i in 2:
		var lo := a.position[i] + half[i]
		var hi := a.end[i] - half[i]
		center[i] = a.get_center()[i] if lo > hi else clampf(center[i], lo, hi)


func refresh() -> void:
	_clamp()
	var k := maxf(get_viewport().get_screen_transform().get_scale().x, 0.5)
	var px := Vector2i((size * k).ceil())
	if view.size != px:
		view.size = px
	if nav != null:
		view.set_route(nav.line, 4.5 / zoom, nav.color())
	view.set_view(center, zoom * k, 0.0, Vector2(px) * 0.5)
	queue_redraw()


func look_changed() -> void:
	refresh()


func to_map(p: Vector2) -> Vector2:
	return (p - center) * zoom + size * 0.5


func to_world(v: Vector2) -> Vector2:
	return (v - size * 0.5) / zoom + center


func zoom_at(v: Vector2, factor: float) -> void:
	var before := to_world(v)
	zoom = clampf(zoom * factor, fit_zoom, fit_zoom * GameBalance.BIGMAP_ZOOM_MAX)
	center += before - to_world(v)
	refresh()


func click(v: Vector2) -> void:
	if nav == null:
		return
	var w := to_world(v)
	if not MapMath.AREA.has_point(w):
		return
	# ein Klick auf ein Symbol setzt den Wegpunkt genau dorthin
	var m := _marker_at(v)
	if not m.is_empty() and m["kind"] != "waypoint":
		w = Vector2((m["pos"] as Vector3).x, (m["pos"] as Vector3).z)
	nav.set_waypoint(w)
	nav.tick(1.0)
	Sfx.play("click", -4.0)
	refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					zoom_at(b.position, 1.2)
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					zoom_at(b.position, 1.0 / 1.2)
			MOUSE_BUTTON_LEFT:
				if b.pressed:
					_drag = true
					_moved = 0.0
				else:
					if _drag and _moved < 5.0:
						click(b.position)
					_drag = false
			MOUSE_BUTTON_RIGHT:
				if b.pressed and nav != null:
					nav.clear_waypoint()
					nav.tick(1.0)
					refresh()
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag:
			_moved += mm.relative.length()
			if _moved >= 5.0:
				center -= mm.relative / zoom
				refresh()
		_look_at(mm.position)


## Was unter dem Zeiger liegt, steht oben rechts: Name des Ladens oder der Straße.
func _look_at(v: Vector2) -> void:
	var m := _marker_at(v)
	var text := String(m.get("label", ""))
	if text == "" and nav != null:
		var near := nav.net.nearest(to_world(v), true, false, 20.0)
		text = String(near.get("name", ""))
	if text != hover:
		hover = text
		if _place_label != null:
			_place_label.text = text
		queue_redraw()


func _marker_at(v: Vector2) -> Dictionary:
	var best := {}
	var d := 13.0
	for m in markers.all():
		var p := to_map(Vector2((m["pos"] as Vector3).x, (m["pos"] as Vector3).z))
		if p.distance_to(v) < d:
			d = p.distance_to(v)
			best = m
	return best


func _draw() -> void:
	draw_texture_rect(view.get_texture(), Rect2(Vector2.ZERO, size), false)
	if sys == null:
		return
	var taken: Array = []
	_draw_streets(taken)
	var late: Array = []
	var icons: Array = []
	for m in markers.all():
		if m["kind"] != "shop":
			late.append(m)
			continue
		var p := to_map(Vector2((m["pos"] as Vector3).x, (m["pos"] as Vector3).z))
		if not Rect2(Vector2.ZERO, size).has_point(p) or _near(p, icons, 17.0):
			continue
		icons.append(p)
		MapDraw.marker(self, "shop", p, 8.5, MapDraw.icon_of(m))
		if zoom > GameBalance.BIGMAP_LABEL_PX * 1.9:
			_label(p + Vector2(13, 6), String(m["label"]), 16, UiStyle.DIM, taken)
	for o in get_tree().get_nodes_in_group("officers"):
		var n := o as Node3D
		var p := to_map(Vector2(n.global_position.x, n.global_position.z))
		var look: Variant = n.get("look_yaw")
		if look != null:
			MapDraw.cone(self, p, Vector2(sin(float(look)), cos(float(look))), 17.0 * zoom, UiStyle.LAW)
		MapDraw.marker(self, "police", p, 8.0)
	for m in late:
		var p := to_map(Vector2((m["pos"] as Vector3).x, (m["pos"] as Vector3).z))
		MapDraw.marker(self, m["kind"], p, 10.0, MapDraw.icon_of(m))
		if String(m["label"]) != "":
			MapDraw.text(self, p + Vector2(15, 6), String(m["label"]), 18, MapDraw.color_of(m["kind"]))
	var pl: Vector3 = sys.player_pos()
	MapDraw.player(self, to_map(Vector2(pl.x, pl.z)), -sys.player_yaw(), 11.0)
	if WorldDepth.is_below(pl):
		MapDraw.text(self, to_map(Vector2(pl.x, pl.z)) + Vector2(0, 34), "UNTEN", 18, UiStyle.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if nav != null and nav.kind != "":
		UiStyle.draw_text(self, size - Vector2(16, 14), "%s   %s" % ["Wegpunkt" if nav.kind == "waypoint" else "Auftrag", MapMath.distance_text(nav.distance)], 24, nav.color().lightened(0.2),
				UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)


func _near(p: Vector2, list: Array, d: float) -> bool:
	for q in list:
		if (q as Vector2).distance_to(p) < d:
			return true
	return false


func _label(p: Vector2, s: String, fs: int, c: Color, taken: Array) -> void:
	var r := Rect2(p - Vector2(0, fs * 0.8), Vector2(UiStyle.text_width(s, fs, UiStyle.F.BOLD), fs))
	for t in taken:
		if (t as Rect2).intersects(r):
			return
	taken.append(r)
	UiStyle.draw_text(self, p, s, fs, c, UiStyle.F.BOLD)


## Straßennamen liegen auf der Straße; Hauptstraßen zuerst, kleine erst, wenn sie lang genug für den Namen sind.
func _draw_streets(taken: Array) -> void:
	if nav == null:
		return
	var list: Array = nav.net.labels.duplicate()
	list.sort_custom(func(a: Array, b: Array) -> bool: return int(a[4]) < int(b[4]))
	var f := UiStyle.font(UiStyle.F.BOLD)
	for l in list:
		var fs := clampi(int(13.0 + zoom * (4.0 if int(l[4]) < 2 else 2.6)), 13, 22)
		var w := f.get_string_size(String(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if float(l[5]) * zoom * 1.9 < w:
			continue
		var p := to_map(Vector2(float(l[1]), float(l[2])))
		var ang := deg_to_rad(float(l[3]))
		var ext := Vector2(absf(cos(ang)) * w + absf(sin(ang)) * fs, absf(sin(ang)) * w + absf(cos(ang)) * fs)
		var r := Rect2(p - ext * 0.5, ext)
		var free := Rect2(Vector2.ZERO, size).encloses(r)
		for t in taken:
			free = free and not (t as Rect2).intersects(r)
		if not free:
			continue
		taken.append(r)
		draw_set_transform(p, ang, Vector2.ONE)
		var at := Vector2(-w * 0.5, fs * 0.36)
		draw_string_outline(f, at, String(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(UiStyle.MAP["land"], 0.95))
		draw_string(f, at, String(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.WHITE if int(l[4]) < 2 else UiStyle.DIM)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Die Legende: je Art ein Zeichen mit Erklärung.
class Legend extends HBoxContainer:
	const ITEMS := [["player", "Du"], ["mission", "Auftrag"], ["info", "Person"], ["shop", "Laden"], ["customer", "Bestellung"], ["supplier", "Lieferant"],
		["drop", "Ablage"], ["police", "Polizei"], ["waypoint", "Ziel"]]

	func _init() -> void:
		add_theme_constant_override("separation", 7)
		for it in ITEMS:
			add_child(Swatch.new(String(it[0])))
			add_child(UiStyle.text(String(it[1]) + "   ", 17, UiStyle.DIM))


class Swatch extends Control:
	var kind := ""

	func _init(k: String) -> void:
		kind = k
		custom_minimum_size = Vector2(22, 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		if kind == "player":
			MapDraw.player(self, c, 0.0, 8.0)
		else:
			MapDraw.marker(self, kind, c + (Vector2(0, 7) if kind == "waypoint" else Vector2.ZERO), 8.0)
