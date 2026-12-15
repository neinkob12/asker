class_name Glass
extends RefCounted
## Bausteine für die Oberfläche im Glas-Look: dunkle, leicht durchscheinende Flächen, klare helle Schrift.

const BG := Color(0.05, 0.06, 0.08, 0.66)
const BG_STRONG := Color(0.04, 0.05, 0.07, 0.86)
const EDGE := Color(1, 1, 1, 0.12)
const TEXT := Color(1, 1, 1, 0.94)
const DIM := Color(1, 1, 1, 0.58)
const MONEY_DIRTY := Color(0.97, 0.78, 0.36)
const MONEY_CLEAN := Color(0.58, 0.88, 0.64)
const GOODS := Color(0.74, 0.92, 0.5)
const JOINT := Color(0.95, 0.72, 0.52)
const DANGER := Color(0.95, 0.36, 0.3)
const ACCENT := Color(0.52, 0.72, 1.0)


static func style(color: Color = BG, radius := 12, margin := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1)
	s.border_color = EDGE
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.7
	s.content_margin_bottom = margin * 0.7
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	return s


static func panel(color: Color = BG, radius := 12, margin := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(color, radius, margin))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func label(text := "", size := 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_stylebox_override("normal", style(Color(1, 1, 1, 0.08), 9, 14))
	b.add_theme_stylebox_override("hover", style(Color(1, 1, 1, 0.17), 9, 14))
	b.add_theme_stylebox_override("pressed", style(Color(0.52, 0.72, 1.0, 0.35), 9, 14))
	b.add_theme_stylebox_override("disabled", style(Color(1, 1, 1, 0.03), 9, 14))
	b.custom_minimum_size = Vector2(0, 38)
	return b


static func bar(width: float, height: float, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(width, height)
	b.max_value = 100.0
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.1)
	bg.set_corner_radius_all(int(height / 2.0))
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(int(height / 2.0))
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


static func set_bar_color(b: ProgressBar, color: Color) -> void:
	(b.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color


## Zahl mit Euro und Tausenderpunkt: 1250 -> "1.250 €".
static func euro(v: float) -> String:
	var n := int(roundf(v))
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "."
		out += s[i]
	return ("−" if n < 0 else "") + out + " €"
