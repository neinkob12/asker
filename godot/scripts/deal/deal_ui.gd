class_name DealUi
extends RefCounted
## Bausteine der Fenster des Handels (Auftrag 56): Regler, Umbruch-Text, Knöpfe mit Tastenkappe, Trennlinien. Aussehen aus `UiStyle` und
## `Glass` (Strang hud): keine Kästen, Zeilen trennt eine feine Linie, die wichtigste Taste ist eine farbige Fläche.

const LINE := Color(1, 1, 1, 0.13)


static func slider(from: float, to: float, step: float, color: Color = Glass.ACCENT) -> HSlider:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(120, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var done := StyleBoxFlat.new()
	done.bg_color = color
	done.content_margin_top = 4
	done.content_margin_bottom = 3
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.2)
	track.content_margin_top = 4
	track.content_margin_bottom = 3
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", done)
	s.add_theme_stylebox_override("grabber_area_highlight", done)
	return s


static func text(t: String, size: int, width: float, color: Color = Glass.TEXT, lines := 1) -> Label:
	var l := Glass.label(t, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, size * 1.45 * lines)
	return l


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func wide(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func right(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


static func click(text_: String, cb: Callable, size := 16, height := 34.0) -> Button:
	var b := Glass.button(text_, size)
	b.custom_minimum_size.y = height
	_wire(b, cb)
	return b


static func _wire(b: Button, cb: Callable) -> void:
	b.pressed.connect(func() -> void:
		Sfx.play("click", -4.0)
		cb.call())


## Knopf mit Tastenkappe davor, ohne Fläche (die leuchtet erst beim Zeigen auf).
static func keyed(key: String, text_: String, cb: Callable, size := 16, height := 36.0) -> Button:
	var b := KeyButton.new()
	b.key = key
	_dress(b, text_, size, height)
	_wire(b, cb)
	return b


static func _dress(b: Button, text_: String, size: int, height: float) -> void:
	b.text = text_
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = height
	b.add_theme_font_override("font", UiStyle.font(UiStyle.F.BOLD))
	b.add_theme_font_size_override("font_size", size + 1)
	b.add_theme_color_override("font_color", UiStyle.WHITE)
	b.add_theme_color_override("font_hover_color", UiStyle.WHITE)
	b.add_theme_color_override("font_pressed_color", UiStyle.SECOND)
	b.add_theme_color_override("font_hover_pressed_color", UiStyle.SECOND)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_stylebox_override("normal", fill(Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover", fill(Color(1, 1, 1, 0.12)))
	b.add_theme_stylebox_override("pressed", fill(Color(1, 1, 1, 0.18)))
	b.add_theme_stylebox_override("disabled", fill(Color(0, 0, 0, 0)))


## Schlichte Füllung; `line` zieht unten eine Linie in dieser Farbe.
static func fill(color: Color, line := Color(0, 0, 0, 0), width := 1, margin := 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	if line.a > 0.0:
		s.border_color = line
		s.border_width_bottom = width
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


## Hauptknopf eines Fensters: Fläche in der Farbe der Farbwelt, Schrift dunkel oder hell nach Kontrast.
static func primary(b: Button) -> Button:
	b.add_theme_color_override("font_color", UiStyle.on(UiStyle.FILL))
	b.add_theme_color_override("font_hover_color", UiStyle.INK)
	b.add_theme_color_override("font_pressed_color", UiStyle.on(UiStyle.FILL))
	b.add_theme_stylebox_override("normal", fill(UiStyle.FILL, Color(0, 0, 0, 0), 0, 14))
	b.add_theme_stylebox_override("hover", fill(UiStyle.WHITE, Color(0, 0, 0, 0), 0, 14))
	b.add_theme_stylebox_override("pressed", fill(UiStyle.FILL.darkened(0.15), Color(0, 0, 0, 0), 0, 14))
	return b


## Umschalter (Sorte wählen): an = kräftige Linie und heller Grund in der Farbe.
static func mark(b: Button, on: bool, color: Color) -> void:
	b.add_theme_stylebox_override("normal", fill(Color(color, 0.24) if on else Color(1, 1, 1, 0.05), color if on else Color(color, 0.35), 3 if on else 1))


static func rule() -> Control:
	var r := ColorRect.new()
	r.color = LINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## Vertrauen als fünf kleine Sterne, `value` 0 bis 5 (halbe gehen).
static func stars(value: float, size := 18.0) -> Control:
	var s := Stars.new()
	s.value = value
	s.unit = size
	s.custom_minimum_size = Vector2(size * 5.0 + 8.0, size)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


## Farbtupfer einer Sorte.
static func dot(color: Color, size := 12.0) -> Control:
	var d := Dot.new()
	d.color = color
	d.custom_minimum_size = Vector2(size, size)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


## Sorten sind Blätter in ihrer Farbe.
class Dot extends Control:
	var color := Color.WHITE

	func _draw() -> void:
		HudIcons.draw(self, "leaf", size * 0.5, minf(size.x, size.y) * 1.55, color, 0.5)


class Stars extends Control:
	var value := 0.0
	var unit := 18.0

	func _draw() -> void:
		for i in 5:
			var full := clampf(value - i, 0.0, 1.0)
			var at := Vector2(unit * (i + 0.5) + 2.0 * i, size.y * 0.5)
			HudIcons.draw(self, "star", at, unit, Color(1, 1, 1, 0.2), 0.3)
			if full > 0.0:
				HudIcons.draw(self, "star", at, unit * (1.0 if full >= 1.0 else 0.72), UiStyle.MISSION, 0.0)


class KeyButton extends Button:
	var key := ""

	func _ready() -> void:
		var pad := 10.0 + maxf(24.0, UiStyle.text_width(key, 16, UiStyle.F.NUM) + 13.0) + 9.0
		for n in ["normal", "hover", "pressed", "disabled"]:
			get_theme_stylebox(n).content_margin_left = pad

	func _draw() -> void:
		var h := 24.0
		if disabled:
			draw_set_transform(Vector2.ZERO)
			var f := UiStyle.font(UiStyle.F.NUM)
			draw_rect(Rect2(10, (size.y - h) * 0.5, h, h), Color(1, 1, 1, 0.1))
			draw_string(f, Vector2(10 + (h - UiStyle.text_width(key, 16, UiStyle.F.NUM)) * 0.5, size.y * 0.5 + 6), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.35))
			return
		UiPrompt.draw_key(self, Vector2(10, (size.y - h) * 0.5), key, h)
