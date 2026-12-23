class_name Glass
extends RefCounted
## Bausteine für Fenster und Knöpfe (Menüs, Läden, Testmenü …). Seit Auftrag 56 (Strang hud) im Stil der neuen Anzeige: kantige Flächen
## im Dunkelton mit einer Linie in der Akzentfarbe, Knöpfe mit einer feinen Linie, die beim Zeigen hell werden, Schrift Barlow. Der Name „Glas“ ist
## geblieben, weil viele Teile ihn nutzen. Farben und Schriften kommen aus `UiStyle` (scripts/ui/ui_style.gd).

const EDGE := Color(1, 1, 1, 0.12)
# Alles aus der gewählten Farbwelt (`UiStyle`), hier nur unter den alten Namen
static var BG: Color:
	get: return Color(UiStyle.INK, 0.66)
static var BG_STRONG: Color:
	get: return Color(UiStyle.INK, 0.94)
static var TEXT: Color:
	get: return UiStyle.WHITE
static var DIM: Color:
	get: return UiStyle.DIM
static var MONEY_DIRTY: Color:
	get: return UiStyle.DIRTY
static var MONEY_CLEAN: Color:
	get: return UiStyle.CLEAN
static var GOODS: Color:
	get: return UiStyle.GOODS
static var JOINT: Color:
	get: return UiStyle.JOINT
static var DANGER: Color:
	get: return UiStyle.DANGER
static var ACCENT: Color:
	get: return UiStyle.INFO


## Fläche ohne Rundung (`radius` bleibt als Angabe erhalten, zählt aber nicht mehr); starke Flächen (Fenster) tragen oben eine Linie.
static func style(color: Color = BG, _radius := 12, margin := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(0)
	if color.a >= 0.8 and color.get_luminance() < 0.15:
		s.border_width_top = 3
		s.border_color = UiStyle.ACCENT
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = 18
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.7
	s.content_margin_bottom = margin * 0.7
	return s


static func panel(color: Color = BG, radius := 12, margin := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(color, radius, margin))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Text; ab 26 als kursiver Titel, ab 19 halbfett. Barlow läuft kleiner als die alte Schrift, deshalb ein bis zwei Punkte mehr.
static func label(text := "", size := 16, color: Color = TEXT) -> Label:
	if size >= 26:
		return UiStyle.text(text, size + 8, color, UiStyle.F.TITLE)
	return UiStyle.text(text, size + 1, color, UiStyle.F.BOLD if size >= 19 else UiStyle.F.TEXT)


static func button(text: String, size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UiStyle.font(UiStyle.F.BOLD))
	b.add_theme_font_size_override("font_size", size + 1)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", UiStyle.INK)
	b.add_theme_color_override("font_pressed_color", UiStyle.on(UiStyle.FILL))
	b.add_theme_color_override("font_hover_pressed_color", UiStyle.on(UiStyle.FILL))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_stylebox_override("normal", _button_rest())
	b.add_theme_stylebox_override("hover", style(UiStyle.WHITE, 0, 14))
	b.add_theme_stylebox_override("pressed", style(UiStyle.FILL, 0, 14))
	b.add_theme_stylebox_override("disabled", style(Color(1, 1, 1, 0.03), 0, 14))
	b.custom_minimum_size = Vector2(0, 38)
	return b


## Knopf in Ruhe: keine graue Fläche, nur eine feine Linie darunter; beim Zeigen wird er ganz hell.
static func _button_rest() -> StyleBoxFlat:
	var s := style(Color(1, 1, 1, 0.0), 0, 14)
	s.border_color = Color(1, 1, 1, 0.24)
	s.border_width_bottom = 2
	return s


## Schmaler Balken mit schrägen Enden.
static func bar(width: float, height: float, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(width, height)
	b.max_value = 100.0
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiStyle.TRACK
	bg.skew = Vector2(0.35, 0.0)
	bg.set_expand_margin_all(1.5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.skew = Vector2(0.35, 0.0)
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
