class_name UiStyle
extends RefCounted
## Der gemeinsame Stil aller Anzeigen (Auftrag 56, Strang hud): Schriften, Farben, Abstände, Schatten. Regeln in godot/docs/hud.md.
## Leitlinie: keine Kästen. Schrift und Symbole stehen frei auf dem Bild und tragen einen weichen Schatten; wo viel Text steht,
## liegt ein Verlauf dahinter, der ins Bild ausläuft (`scrim`). Kanten sind schräg oder gerade, nie rund.

const FONT_DIR := "res://assets/fonts/"
## TEXT Fließtext, BOLD Betontes, NUM Zahlen und Kurzwörter, TITLE große Titel (kursiv, sehr fett)
enum F { TEXT, BOLD, NUM, NUM_MEDIUM, TITLE }
const FILES := {
	F.TEXT: "BarlowSemiCondensed-Medium.ttf", F.BOLD: "BarlowSemiCondensed-SemiBold.ttf", F.NUM: "BarlowCondensed-Bold.ttf",
	F.NUM_MEDIUM: "BarlowCondensed-SemiBold.ttf", F.TITLE: "BarlowCondensed-ExtraBoldItalic.ttf",
}

# Farben: Bedeutung zuerst, die Abendfarben (Pink, Orange, Violett) nur als Akzent
const WHITE := Color(1.0, 0.985, 0.96)
const DIM := Color(0.93, 0.9, 0.93, 0.86)
const FAINT := Color(1, 1, 1, 0.28)
const INK := Color(0.055, 0.035, 0.085)                  # Nachtviolett, fast schwarz
const PINK := Color(1.0, 0.27, 0.53)
const ORANGE := Color(1.0, 0.56, 0.24)
const VIOLET := Color(0.5, 0.3, 0.95)
const CLEAN := Color(0.56, 0.93, 0.62)                   # sauberes Geld
const DIRTY := Color(1.0, 0.77, 0.32)                    # Schwarzgeld
const GOODS := Color(0.74, 0.92, 0.42)
const JOINT := Color(0.98, 0.76, 0.56)
const DANGER := Color(1.0, 0.27, 0.24)
const LAW := Color(0.36, 0.64, 1.0)                      # Polizei
const MISSION := Color(1.0, 0.83, 0.3)
const HEALTH := Color(0.5, 0.86, 0.5)
const ARMOR := Color(0.45, 0.72, 1.0)
const STAMINA := Color(1.0, 0.86, 0.5)
const TRACK := Color(0.04, 0.02, 0.07, 0.62)

const MARGIN := 38.0                                     # Abstand aller Anzeigen vom Bildrand
const KIND_COLORS := {"gain": CLEAN, "loss": DANGER, "warn": DIRTY, "info": WHITE}

static var _fonts := {}
static var _scrims := {}


static func font(which: F) -> Font:
	if not _fonts.has(which):
		var path: String = FONT_DIR + String(FILES[which])
		var f: Font = load(path) as Font if ResourceLoader.exists(path) else ThemeDB.fallback_font
		if f != ThemeDB.fallback_font and f is FontFile:
			(f as FontFile).fallbacks = [ThemeDB.fallback_font]          # Zeichen, die Barlow nicht hat (etwa ein Stern im Text)
		_fonts[which] = f
	return _fonts[which]


## Freistehende Schrift: feiner Rand und weicher Versatz-Schatten, lesbar auf hellem Himmel wie auf dunklem Asphalt.
static func apply(l: Control, size: int, color: Color, which: F = F.TEXT) -> void:
	l.add_theme_font_override("font", font(which))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.01, 0.05, 0.5))
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.05, 0.72))
	l.add_theme_constant_override("outline_size", clampi(int(size * 0.2), 3, 8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", clampi(int(size * 0.24), 4, 10))


static func text(content := "", size := 18, color: Color = WHITE, which: F = F.TEXT) -> Label:
	var l := Label.new()
	l.text = content
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply(l, size, color, which)
	return l


## Schrift direkt zeichnen (für `_draw`), mit demselben Schatten. `at` ist die Grundlinie.
static func draw_text(ci: CanvasItem, at: Vector2, content: String, size: int, color: Color, which: F = F.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f := font(which)
	var a := color.a
	if align != HORIZONTAL_ALIGNMENT_LEFT and width < 0.0:
		var w := f.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		at.x -= w * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
		align = HORIZONTAL_ALIGNMENT_LEFT
	var o := clampi(int(size * 0.24), 3, 9)
	ci.draw_string_outline(f, at + Vector2(1, 2), content, align, width, size, o, Color(0.03, 0.01, 0.05, 0.5 * a))
	ci.draw_string_outline(f, at, content, align, width, size, maxi(o - 1, 2), Color(0.03, 0.01, 0.05, 0.72 * a))
	ci.draw_string(f, at, content, align, width, size, color)


static func text_width(content: String, size: int, which: F = F.TEXT) -> float:
	return font(which).get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Weicher dunkler Verlauf hinter Text: "left" (links dunkel), "right", "center" (Mitte dunkel, Ränder klar).
static func scrim(kind := "left", strength := 0.55) -> StyleBoxTexture:
	var key := "%s%.2f" % [kind, strength]
	if not _scrims.has(key):
		var g := Gradient.new()
		var dark := Color(INK.r, INK.g, INK.b, strength)
		var none := Color(INK.r, INK.g, INK.b, 0.0)
		match kind:
			"right":
				g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
				g.colors = PackedColorArray([none, Color(dark, strength * 0.6), dark])
			"center":
				g.offsets = PackedFloat32Array([0.0, 0.28, 0.72, 1.0])
				g.colors = PackedColorArray([none, dark, dark, none])
			_:
				g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
				g.colors = PackedColorArray([dark, Color(dark, strength * 0.6), none])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 128
		t.height = 4
		t.fill_to = Vector2(1, 0)
		_scrims[key] = t
	var s := StyleBoxTexture.new()
	s.texture = _scrims[key]
	return s


## Die Abendfarben als Verlauf (0 violett, 0.5 pink, 1 orange).
static func sunset(t: float) -> Color:
	return VIOLET.lerp(PINK, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else PINK.lerp(ORANGE, clampf(t * 2.0 - 1.0, 0.0, 1.0))


## Schräger Balken (Parallelogramm) mit Füllung `frac`; `slant` ist der Versatz der Oberkante in Pixeln.
static func draw_bar(ci: CanvasItem, r: Rect2, frac: float, color: Color, slant := 3.0, track: Color = TRACK) -> void:
	ci.draw_colored_polygon(slab(r.grow(1.5), slant), track)
	frac = clampf(frac, 0.0, 1.0)
	if r.size.x * frac > 0.6:
		ci.draw_colored_polygon(slab(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), slant), color)


static func slab(r: Rect2, slant: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(slant, 0), Vector2(r.end.x + slant, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Eingefärbter Text für `RichTextLabel`: Wörter aus `words` (Wort -> Farbe) und Beträge bekommen ihre Farbe.
static func colorize(content: String, words: Dictionary) -> String:
	var marks: Array = []                              # [Anfang, Ende, Farbe]
	var low := content.to_lower()
	var keys := words.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a).length() > String(b).length())
	for k in keys:
		var word := String(k)
		if word.length() < 2:
			continue
		var at := low.find(word.to_lower())
		while at >= 0:
			var end := at + word.length()
			var whole := (at == 0 or not _is_letter(content[at - 1])) and (end >= content.length() or not _is_letter(content[end]))
			var free := whole
			for m in marks:
				if at < int(m[1]) and end > int(m[0]):
					free = false
			if free:
				marks.append([at, end, words[k]])
			at = low.find(word.to_lower(), end)
	var rx := RegEx.create_from_string("\\d[\\d.]*\\s?(€|g\\b)")
	for m in rx.search_all(content):
		marks.append([m.get_start(), m.get_end(), DIRTY if m.get_string(1) == "€" else GOODS])
	marks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := ""
	var pos := 0
	for m in marks:
		if int(m[0]) < pos:
			continue
		out += content.substr(pos, int(m[0]) - pos).replace("[", "[lb]") + "[color=#%s]%s[/color]" % [(m[2] as Color).to_html(false), content.substr(int(m[0]), int(m[1]) - int(m[0])).replace("[", "[lb]")]
		pos = int(m[1])
	return out + content.substr(pos).replace("[", "[lb]")


static func _is_letter(c: String) -> bool:
	return c.to_lower() != c.to_upper() or c == "ß" or (c >= "0" and c <= "9")
