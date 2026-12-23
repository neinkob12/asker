class_name UiLook
extends RefCounted
## Schalter für das Aussehen der Oberfläche: „Farbe“ (Farbwelten aus `UiPalettes`) und „Rad-Form“ (`WheelForm`) im Pausenmenü unter
## Einstellungen, gemerkt pro Gerät (`user://aussehen.cfg`), nicht im Spielstand. `-- --farbe=B --form=2` setzt beides beim Start (Buchstabe
## bzw. Nummer, Kennung oder Name). In Prüfskripten (`--script`) gilt immer der Standard, damit Bilder vergleichbar bleiben.

const PATH := "user://aussehen.cfg"


## Vor dem Bau der Anzeige: gemerkte Wahl oder Startargument anlegen.
static func start(main: Node) -> void:
	var pal := UiPalettes.DEFAULT
	var form := WheelForm.DEFAULT
	var cfg := ConfigFile.new()
	if main.get_tree().get_script() == null and cfg.load(PATH) == OK:
		pal = String(cfg.get_value("aussehen", "farbe", pal))
		form = String(cfg.get_value("aussehen", "form", form))
	if main.args.has("farbe"):
		pal = UiPalettes.find(String(main.args["farbe"]))
	if main.args.has("form"):
		form = WheelForm.find(String(main.args["form"]))
	UiStyle.apply_palette(pal if UiPalettes.has(pal) else UiPalettes.DEFAULT)
	WheelView.form_id = form if WheelForm.ALL.has(form) else WheelForm.DEFAULT


static func setup(main: Node) -> void:
	main.menus.add_pause_toggle("Farbe", func() -> int: return UiPalettes.ORDER.find(UiStyle.palette), func(v: int) -> void:
		switch_palette(main.get_tree(), UiPalettes.ORDER[v])
		_save(), UiPalettes.labels())
	main.menus.add_pause_toggle("Rad-Form", func() -> int: return WheelForm.ALL.keys().find(WheelView.form_id), func(v: int) -> void:
		WheelView.form_id = WheelForm.ALL.keys()[v]
		_save(), WheelForm.labels())


static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("aussehen", "farbe", UiStyle.palette)
	cfg.set_value("aussehen", "form", WheelView.form_id)
	cfg.save(PATH)


## Wechselt die Farbwelt im laufenden Spiel und färbt alles um, was schon steht.
static func switch_palette(tree: SceneTree, id: String) -> void:
	if id == UiStyle.palette:
		return
	var before := UiPalettes.flat(UiStyle.palette)
	var after := UiPalettes.flat(id)
	var swap := {}                                 # alte Farbe -> neue
	var track := _key(UiStyle.TRACK)
	var pressed := _key(UiStyle.FILL.darkened(0.15))
	UiStyle.apply_palette(id)
	swap[track] = UiStyle.TRACK
	swap[pressed] = UiStyle.FILL.darkened(0.15)
	for role: String in before:
		if not swap.has(_key(before[role])):
			swap[_key(before[role])] = after[role]
	for layer in tree.root.find_children("*", "CanvasLayer", true, false):
		repaint(layer, swap)
	HudPortrait.recolor()
	tree.call_group("ui_look", "look_changed")


static func _key(c: Color) -> int:
	return Color(c, 1.0).to_rgba32()


const FONT_COLORS := ["font_color", "default_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_outline_color", "font_shadow_color"]
const BOXES := ["panel", "normal", "hover", "pressed", "disabled", "focus", "fill", "background", "slider", "grabber", "grabber_area", "grabber_area_highlight"]
const OWN := ["color", "_color", "accent", "tone", "route_color"]          # Farben, die sich Anzeigen beim Bauen merken


static func repaint(n: Node, swap: Dictionary) -> void:
	if n is Control:
		var c := n as Control
		for name: String in FONT_COLORS:
			if c.has_theme_color_override(name):
				var was := c.get_theme_color(name)
				if swap.has(_key(was)):
					c.add_theme_color_override(name, Color(swap[_key(was)] as Color, was.a))
		var filled := false
		for name: String in BOXES:
			if not c.has_theme_stylebox_override(name):
				continue
			var box := c.get_theme_stylebox(name)
			if box is StyleBoxFlat:
				var f := box as StyleBoxFlat
				if name == "normal" and f.bg_color.a > 0.9:
					filled = true
				f.bg_color = _swapped(f.bg_color, swap)
				f.border_color = _swapped(f.border_color, swap)
				if name == "pressed" and c is Button and f.bg_color.a > 0.9:
					c.add_theme_color_override("font_pressed_color", UiStyle.on(f.bg_color))
					c.add_theme_color_override("font_hover_pressed_color", UiStyle.on(f.bg_color))
			elif box is StyleBoxTexture and box.has_meta("scrim"):
				(box as StyleBoxTexture).texture = UiStyle.scrim_texture(box.get_meta("scrim")[0], box.get_meta("scrim")[1])
		if filled and c is Button:                       # Hauptknopf: Schrift nach der neuen Fläche
			c.add_theme_color_override("font_color", UiStyle.on((c.get_theme_stylebox("normal") as StyleBoxFlat).bg_color))
	if n is RichTextLabel and (n as RichTextLabel).bbcode_enabled:          # farbige Wörter (Untertitel, Auftragszeile)
		var rich := n as RichTextLabel
		var parts := rich.text.split("[color=#")
		for i in range(1, parts.size()):
			var was := Color.html(parts[i].left(6))
			if swap.has(_key(was)):
				parts[i] = (swap[_key(was)] as Color).to_html(false) + parts[i].substr(6)
		if parts.size() > 1:
			rich.text = "[color=#".join(parts)
	if n is CanvasItem:
		for name: String in OWN:
			var v: Variant = n.get(name)
			if v is Color:
				n.set(name, _swapped(v, swap))
		(n as CanvasItem).queue_redraw()
	if n.has_method("look_changed"):
		n.call("look_changed")
	for child in n.get_children(true):
		repaint(child, swap)


static func _swapped(c: Color, swap: Dictionary) -> Color:
	return Color(swap[_key(c)] as Color, c.a) if swap.has(_key(c)) else c
