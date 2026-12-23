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

# Farben: Die Werte stehen als Farbwelten in `UiPalettes`, hier liegt die gewählte. Nie einen Farbwert in eine Anzeige schreiben, immer eine
# dieser Rollen nehmen (Bedeutung der Rollen: scripts/ui/ui_palettes.gd). Gewechselt wird nur über `UiLook`.
static var palette := ""
static var WHITE: Color
static var DIM: Color
static var INK: Color                                    # Dunkelton
static var SHADE: Color                                  # Rand und Schatten hinter Schrift und Symbolen
static var ACCENT: Color
static var SECOND: Color                                 # Zweitton für Schrift
static var INFO: Color
static var FILL: Color                                   # Hauptknopf, Zähler
static var ROUTE: Color                                  # Weg und Wegpunkt
static var CLEAN: Color                                  # sauberes Geld
static var DIRTY: Color                                  # Schwarzgeld
static var GOODS: Color
static var JOINT: Color
static var DANGER: Color
static var LAW: Color                                    # Polizei
static var MISSION: Color
static var HEALTH: Color
static var ARMOR: Color
static var STAMINA: Color
static var FIRE: Color                                   # Brand und Restzeit
static var NOTE: Color                                   # freundlicher Hinweis im Text
static var LOSS: Color                                   # Schrift einer schlechten Mitteilung
static var BUBBLE: Color                                 # eigene Sprechblase im Handy
static var BUBBLE_IN: Color
static var SPOT: Color                                   # Scheibe hinter einem Symbol
static var GLASS: Color                                  # Glas des Handys
static var GLOW: Color                                   # Schein oben im Glas
static var CASE: Color
static var CASE_EDGE: Color
static var TRACK: Color                                  # leerer Teil eines Balkens
static var RAMP: Array
static var MAP: Dictionary                               # Ebenen der Karte
static var APPS: Dictionary                              # App im Handy -> Farbe
const LIGHT_BLUE := Color(0.15, 0.4, 1.0)               # Blaulicht um die Minikarte: Lichtfarben, in jeder Farbwelt gleich
const LIGHT_RED := Color(1.0, 0.12, 0.16)
const LOW_PRICE := Color(0.95, 0.5, 0.36)               # Ecke zahlt schlecht (Handy)
static var MOOD_BACK: Array
static var MARKERS: Dictionary                           # Art des Markers -> Farbe
static var KIND_COLORS: Dictionary                       # Art der Mitteilung -> Farbe
const FAINT := Color(1, 1, 1, 0.28)

const MARGIN := 38.0                                     # Abstand aller Anzeigen vom Bildrand

static var _fonts := {}
static var _scrims := {}


static func _static_init() -> void:
	apply_palette(UiPalettes.DEFAULT)


## Legt eine Farbwelt an. Schon gebaute Anzeigen färbt `UiLook.repaint` um.
static func apply_palette(id: String) -> void:
	var p := UiPalettes.full(id)
	palette = id
	WHITE = p["WHITE"]
	DIM = p["DIM"]
	INK = p["INK"]
	SHADE = p["SHADE"]
	ACCENT = p["ACCENT"]
	SECOND = p["SECOND"]
	INFO = p["INFO"]
	FILL = p["FILL"]
	ROUTE = p["ROUTE"]
	CLEAN = p["CLEAN"]
	DIRTY = p["DIRTY"]
	GOODS = p["GOODS"]
	JOINT = p["JOINT"]
	DANGER = p["DANGER"]
	LAW = p["LAW"]
	MISSION = p["MISSION"]
	HEALTH = p["HEALTH"]
	ARMOR = p["ARMOR"]
	STAMINA = p["STAMINA"]
	FIRE = p["FIRE"]
	NOTE = p["NOTE"]
	LOSS = p["LOSS"]
	BUBBLE = p["BUBBLE"]
	BUBBLE_IN = p["BUBBLE_IN"]
	SPOT = p["SPOT"]
	GLASS = p["GLASS"]
	GLOW = p["GLOW"]
	CASE = p["CASE"]
	CASE_EDGE = p["CASE_EDGE"]
	TRACK = Color(INK.darkened(0.2), 0.62) if id != UiPalettes.DEFAULT else Color(0.04, 0.02, 0.07, 0.62)
	RAMP = p["RAMP"]
	MAP = p["MAP"]
	APPS = p["APPS"]
	MARKERS = {"mission": MISSION, "shop": p["SHOP"], "police": LAW, "info": p["PEOPLE"], "waypoint": ROUTE, "customer": p["CUSTOMER"],
			"supplier": p["SUPPLIER"], "drop": p["DROP"], "home": p["HOME"]}
	KIND_COLORS = {"gain": CLEAN, "loss": DANGER, "warn": DIRTY, "info": WHITE}
	# Hintergrund der Brustbilder je Stimmung (sauer bis bestens: oben, unten)
	if id == UiPalettes.DEFAULT:
		MOOD_BACK = [[Color(0.62, 0.1, 0.2), Color(0.24, 0.05, 0.16)], [Color(0.72, 0.3, 0.24), Color(0.28, 0.1, 0.24)],
				[Color(0.45, 0.3, 0.62), Color(0.18, 0.11, 0.32)], [Color(0.95, 0.47, 0.42), Color(0.42, 0.18, 0.48)], [Color(1.0, 0.62, 0.36), Color(0.78, 0.25, 0.5)]]
	else:
		var calm := INK.lerp(SECOND, 0.4)
		var warm: Color = (RAMP[1] as Color).lerp(INK, 0.15)
		MOOD_BACK = [[DANGER.lerp(INK, 0.42), DANGER.lerp(INK, 0.8)], [DANGER.lerp(calm, 0.6), INK.lerp(calm, 0.3)], [calm, INK.lerp(calm, 0.35)],
				[calm.lerp(warm, 0.6), INK.lerp(warm, 0.35)], [(RAMP[1] as Color).lerp(RAMP[2], 0.35), (RAMP[0] as Color).lerp(INK, 0.2)]]
	_scrims.clear()


## Schriftfarbe, die auf der Fläche `fill` besser lesbar ist: der Dunkelton oder Weiß.
static func on(fill: Color) -> Color:
	return INK if contrast(fill, INK) >= contrast(fill, WHITE) else WHITE


## Kontrast zweier deckender Farben nach WCAG (1 bis 21).
static func contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722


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
	l.add_theme_color_override("font_shadow_color", Color(SHADE, 0.5))
	l.add_theme_color_override("font_outline_color", Color(SHADE, 0.72))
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
	if color.get_luminance() > 0.25:                             # dunkle Schrift steht auf einer hellen Fläche und braucht keinen Rand
		ci.draw_string_outline(f, at + Vector2(1, 2), content, align, width, size, o, Color(SHADE, 0.5 * a))
		ci.draw_string_outline(f, at, content, align, width, size, maxi(o - 1, 2), Color(SHADE, 0.72 * a))
	ci.draw_string(f, at, content, align, width, size, color)


static func text_width(content: String, size: int, which: F = F.TEXT) -> float:
	return font(which).get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Weicher dunkler Verlauf hinter Text: "left" (links dunkel), "right", "center" (Mitte dunkel, Ränder klar).
static func scrim(kind := "left", strength := 0.55) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = scrim_texture(kind, strength)
	s.set_meta("scrim", [kind, strength])                 # zum Umfärben beim Wechsel der Farbwelt
	return s


static func scrim_texture(kind: String, strength: float) -> Texture2D:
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
	return _scrims[key]


## Verlauf der Farbwelt von links (0) nach rechts (1): Tacho, Linien am Band.
static func ramp(t: float) -> Color:
	var a: Color = RAMP[0]
	var b: Color = RAMP[1]
	var c: Color = RAMP[2]
	return a.lerp(b, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else b.lerp(c, clampf(t * 2.0 - 1.0, 0.0, 1.0))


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
