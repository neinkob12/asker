class_name PhoneDevice
extends PanelContainer
## Das Gerät um den Inhalt des Handys (Auftrag 56, Strang hud): Metallrahmen, Seitentasten, Glas mit Kamera-Loch, oben Uhr, Empfang und
## Akku, unten der Strich zum Wischen. Nur Zeichnung; der Inhalt ist ein Kind mit den Rändern des Bildschirms.

const BEZEL := 9.0
const RADIUS := 46.0
const STATUS := 40.0                 # Höhe der Statuszeile
const FOOT := 20.0

var clock := "":
	set(v):
		if v != clock:
			clock = v
			queue_redraw()
var battery := -1.0:                 # Prozent, unter 0: voll und ohne Zahl
	set(v):
		if roundf(v) != roundf(battery):
			battery = v
			queue_redraw()
var _body: StyleBoxFlat
var _edge: StyleBoxFlat
var _frame: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var m := StyleBoxEmpty.new()
	m.content_margin_left = BEZEL + 10.0
	m.content_margin_right = BEZEL + 10.0
	m.content_margin_top = BEZEL + STATUS
	m.content_margin_bottom = BEZEL + FOOT
	add_theme_stylebox_override("panel", m)
	_body = StyleBoxFlat.new()
	_body.bg_color = Color("3b3742")
	_body.set_corner_radius_all(int(RADIUS))
	_body.corner_detail = 16
	_body.shadow_color = Color(0, 0, 0, 0.55)
	_body.shadow_size = 26
	_edge = StyleBoxFlat.new()
	_edge.draw_center = false
	_edge.set_corner_radius_all(int(RADIUS))
	_edge.corner_detail = 16
	_edge.set_border_width_all(2)
	_edge.border_color = Color("8d8794")
	_frame = StyleBoxFlat.new()                       # schwarzer Rand um das Glas
	_frame.draw_center = false
	_frame.set_corner_radius_all(int(RADIUS - 2))
	_frame.corner_detail = 16
	_frame.set_border_width_all(int(BEZEL))
	_frame.border_color = Color("08060b")


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	for b: Array in [[-3.0, 130.0, 34.0], [-3.0, 184.0, 62.0], [-3.0, 256.0, 62.0], [size.x - 1.0, 196.0, 92.0]]:        # Tasten an den Seiten
		draw_rect(Rect2(b[0], b[1], 4.0, b[2]), Color("26232b"))
		draw_rect(Rect2(b[0] + (0.0 if float(b[0]) < 0.0 else 3.0), b[1], 1.0, b[2]), Color("77717e"))
	draw_style_box(_body, r)
	# Glas: Verlauf von Nachtviolett nach fast Schwarz, oben ein Hauch Abendrot
	var glass := r.grow(-BEZEL + 2.0)
	var rad := RADIUS - BEZEL + 2.0
	var pts := PackedVector2Array()
	for c: Array in [[Vector2(glass.position.x + rad, glass.position.y + rad), PI], [Vector2(glass.end.x - rad, glass.position.y + rad), PI * 1.5],
			[Vector2(glass.end.x - rad, glass.end.y - rad), 0.0], [Vector2(glass.position.x + rad, glass.end.y - rad), PI * 0.5]]:
		for i in 11:
			pts.append((c[0] as Vector2) + Vector2.from_angle(float(c[1]) + PI * 0.5 * i / 10.0) * rad)
	draw_colored_polygon(pts, Color("120d1b"))
	var top := PackedVector2Array([glass.position + Vector2(0, rad), Vector2(glass.end.x, glass.position.y + rad), Vector2(glass.end.x, glass.position.y + 250), glass.position + Vector2(0, 250)])
	var warm := Color("3a1d3d")
	draw_colored_polygon(_cap(glass, rad), warm)
	draw_polygon(top, PackedColorArray([warm, warm, Color("120d1b"), Color("120d1b")]))
	draw_style_box(_frame, r.grow(-2.0))
	draw_style_box(_edge, r)
	# Statuszeile
	var y := BEZEL + 27.0
	UiStyle.draw_text(self, Vector2(BEZEL + 26.0, y), clock, 18, UiStyle.WHITE, UiStyle.F.NUM)
	draw_circle(Vector2(size.x * 0.5, BEZEL + 19.0), 9.0, Color.BLACK, true, -1.0, true)
	draw_circle(Vector2(size.x * 0.5, BEZEL + 19.0), 4.0, Color("1b2338"), true, -1.0, true)
	draw_circle(Vector2(size.x * 0.5 - 1.5, BEZEL + 17.5), 1.3, Color(0.7, 0.8, 1.0, 0.7), true, -1.0, true)
	var x := size.x - BEZEL - 26.0
	var level := 1.0 if battery < 0.0 else clampf(battery / 100.0, 0.0, 1.0)
	draw_rect(Rect2(x - 25, y - 12, 22, 11), Color(1, 1, 1, 0.75), false, 1.4)
	draw_rect(Rect2(x - 2, y - 9, 2.5, 5), Color(1, 1, 1, 0.75))
	draw_rect(Rect2(x - 23, y - 10, 18.0 * level, 7), UiStyle.DANGER if level < 0.2 else UiStyle.WHITE)
	x -= 32.0
	if battery >= 0.0:
		UiStyle.draw_text(self, Vector2(x, y), "%d %%" % ceili(battery), 16, UiStyle.WHITE, UiStyle.F.NUM_MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT)
		x -= UiStyle.text_width("%d %%" % ceili(battery), 16, UiStyle.F.NUM_MEDIUM) + 9.0
	for i in 4:                                       # Empfang
		draw_rect(Rect2(x - 20 + i * 5.2, y - 4 - i * 2.6, 3.4, 3 + i * 2.6), UiStyle.WHITE)
	# Strich zum Wischen
	draw_style_box(_pill(), Rect2(size.x * 0.5 - 62, size.y - BEZEL - 10, 124, 4))


static func _cap(g: Rect2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c: Array in [[Vector2(g.position.x + rad, g.position.y + rad), PI], [Vector2(g.end.x - rad, g.position.y + rad), PI * 1.5]]:
		for i in 11:
			out.append((c[0] as Vector2) + Vector2.from_angle(float(c[1]) + PI * 0.5 * i / 10.0) * rad)
	return out


static func _pill() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1, 0.6)
	s.set_corner_radius_all(2)
	return s


## Knopf einer App unten: farbiges Symbolfeld mit Namen, bei Ungelesenem mit rotem Zähler.
class AppButton extends Button:
	var icon_name := ""
	var title := ""
	var tone := Color.WHITE
	var active := false:
		set(v):
			active = v
			queue_redraw()
	var badge := 0:
		set(v):
			badge = v
			queue_redraw()

	func _init(symbol: String, label: String, color: Color) -> void:
		icon_name = symbol
		title = label
		tone = color
		custom_minimum_size = Vector2(60, 72)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_ALL
		for n in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(n, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, 25)
		var hot := is_hovered() or has_focus()
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(14)
		s.corner_detail = 10
		s.bg_color = tone if active or hot else tone.darkened(0.45)
		if has_focus():
			s.set_border_width_all(2)
			s.border_color = UiStyle.WHITE
		draw_style_box(s, Rect2(c - Vector2(24, 24), Vector2(48, 48)))
		HudIcons.draw(self, icon_name, c, 30.0, UiStyle.INK if active or hot else Color(1, 1, 1, 0.92), 0.0)
		UiStyle.draw_text(self, Vector2(c.x, 66), title, 15, UiStyle.WHITE if active else UiStyle.DIM, UiStyle.F.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
		if badge > 0:
			draw_circle(c + Vector2(21, -18), 10.5, UiStyle.DANGER, true, -1.0, true)
			var t := str(mini(badge, 99))
			draw_string(UiStyle.font(UiStyle.F.NUM), c + Vector2(21 - UiStyle.text_width(t, 15, UiStyle.F.NUM) * 0.5, -12.6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
