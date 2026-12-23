class_name SavePanel
extends VBoxContainer
## Ladeseite (Auftrag 56): eigene Spielstände mit Bild, Tag, Ort und Geld, darunter die Testspielstände. Kein Kasten: Zeilen auf dem Schatten
## des Menüs, getrennt durch eine feine Linie. Überschreiben und Löschen fragen in der Zeile nach. Nie automatisch gelöscht oder überschrieben.

const WIDTH := 900.0
const THUMB := Vector2(136, 77)

var sys: Node
var note: Label
var list: VBoxContainer


func _init(s: Node) -> void:
	sys = s
	add_theme_constant_override("separation", 6)


func _ready() -> void:
	note = UiStyle.text("", 18, UiStyle.DIRTY)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(WIDTH - 40.0, 0)
	note.visible = false
	add_child(note)
	var roll := ScrollContainer.new()
	roll.name = "Liste"
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.custom_minimum_size = Vector2(WIDTH - 28.0, clampf(get_viewport_rect().size.y - 210.0, 220.0, 720.0))
	add_child(roll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	roll.add_child(list)
	rebuild()


func say(text: String, good := false) -> void:
	note.text = text
	note.add_theme_color_override("font_color", UiStyle.CLEAN if good else UiStyle.DIRTY)
	note.visible = text != ""


func rebuild() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var own: String = GameState.save_path
	_heading("EIGENE SPIELSTÄNDE", "")
	if GameState.has_save():
		_row(own, "Automatisch", {"load": true})
	if FileAccess.file_exists(SaveStore.previous_path(own)):
		_row(SaveStore.previous_path(own), "Vorheriger Stand", {"load": true, "delete": true})
	if FileAccess.file_exists(SaveStore.test_path()):
		_row(SaveStore.test_path(), "Letzter Testlauf", {"load": true, "delete": true})
	var free_shown := false
	for n in range(1, SaveStore.SLOTS + 1):
		var path := SaveStore.slot_path(n)
		if FileAccess.file_exists(path):
			_row(path, "Platz %d" % n, {"load": true, "save": 0 if sys.in_menu else n, "delete": true})
		elif not sys.in_menu and not free_shown:              # nur der nächste freie, damit die Testspielstände nicht nach unten rutschen
			free_shown = true
			_free_row(n)
	if list.get_child_count() == 1:
		list.add_child(UiStyle.text("Noch keiner da.", 17, UiStyle.DIM))
	_heading("TESTSPIELSTÄNDE", "Zum Ausprobieren. Dein eigener Stand bleibt, wie er ist.")
	for e: Dictionary in SaveStore.shipped():
		_row(e["path"], e["title"], {"load": true, "text": e["text"]})


## „Donnerstag, 19:40 Uhr, Severinstraße“.
static func line_of(h: Dictionary) -> String:
	var hour := float(h["hour"])
	var parts := ["Tag %d" % (int(h["day"]) + 1), "%s %02d:%02d Uhr" % [GameState.WEEKDAYS[posmod(int(h["weekday"]), 7)], int(hour), int(fposmod(hour, 1.0) * 60.0)]]
	if String(h["place"]) != "":
		parts.append(String(h["place"]))
	return ", ".join(parts)


static func date_of(h: Dictionary) -> String:
	var bias := int(Time.get_time_zone_from_system()["bias"]) * 60
	var d := Time.get_datetime_dict_from_unix_time(int(h["saved_at"]) + bias)
	return "%02d.%02d.%d, %02d:%02d Uhr" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


func _heading(text: String, sub: String) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	if list.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		v.add_child(gap)
	v.add_child(UiStyle.text(text, 20, UiStyle.SECOND, UiStyle.F.NUM_MEDIUM))
	if sub != "":
		v.add_child(UiStyle.text(sub, 16, UiStyle.DIM))
	list.add_child(v)


func _base_row() -> HBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 9)
	pad.add_theme_constant_override("margin_bottom", 9)
	pad.add_child(row)
	box.add_child(pad)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.12)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	list.add_child(box)
	return row


func _thumb(path: String) -> Control:
	var tex := SaveStore.image(path) if path != "" else null
	if tex == null:
		var c := ColorRect.new()
		c.color = Color(1, 1, 1, 0.06)
		c.custom_minimum_size = THUMB
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return c
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.custom_minimum_size = THUMB
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _row(path: String, title: String, can: Dictionary) -> void:
	var h := SaveStore.head(path)
	var row := _base_row()
	row.add_child(_thumb(path))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", 1)
	row.add_child(mid)
	mid.add_child(UiStyle.text(title, 21, UiStyle.WHITE, UiStyle.F.BOLD))
	if not h["ok"]:
		mid.add_child(_wrapped(String(h["error"]), 16, UiStyle.DIRTY))
	else:
		if can.has("text"):
			mid.add_child(_wrapped(String(can["text"]), 17, UiStyle.DIM))
		mid.add_child(UiStyle.text(line_of(h), 16, UiStyle.DIM))
		var money := HBoxContainer.new()
		money.add_theme_constant_override("separation", 14)
		money.add_child(UiStyle.text(Glass.euro(h["dirty"]), 18, UiStyle.DIRTY, UiStyle.F.NUM))
		if float(h["clean"]) >= 1.0:
			money.add_child(UiStyle.text(Glass.euro(h["clean"]), 18, UiStyle.CLEAN, UiStyle.F.NUM))
		money.add_child(UiStyle.text("%d g" % int(h["grams"]), 18, UiStyle.GOODS, UiStyle.F.NUM))
		if not can.has("text"):
			money.add_child(UiStyle.text(("Test, " if String(h["test"]) != "" else "") + "gespeichert " + date_of(h), 15, UiStyle.DIM))
		mid.add_child(money)
	var keys := HBoxContainer.new()
	keys.name = "Knoepfe"
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_theme_constant_override("separation", 8)
	row.add_child(keys)
	_fill_keys(keys, path, title, can, bool(h["ok"]))


func _wrapped(text: String, points: int, color: Color) -> Label:
	var l := UiStyle.text(text, points, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	return l


func _fill_keys(keys: HBoxContainer, path: String, title: String, can: Dictionary, good: bool) -> void:
	for c in keys.get_children():
		keys.remove_child(c)
		c.queue_free()
	var m: Menus = sys.game.menus
	if good and can.get("load", false):
		keys.add_child(m.button("Laden", func() -> void:
			var caption := PackedStringArray([title.to_upper(), String(can["text"])]) if can.has("text") else PackedStringArray()
			say(sys.load_path(path, caption)), 16))
	if int(can.get("save", 0)) > 0:
		keys.add_child(m.button("Speichern", func() -> void:
			_ask(keys, "Überschreiben?", func() -> void: _save(int(can["save"])), func() -> void: _fill_keys(keys, path, title, can, good)), 16))
	if can.get("delete", false):
		keys.add_child(m.button("Löschen", func() -> void:
			_ask(keys, "Endgültig löschen?", func() -> void:
				SaveStore.delete(path)
				say("%s ist gelöscht." % title, true)
				rebuild(), func() -> void: _fill_keys(keys, path, title, can, good)), 16))


## Rückfrage an Ort und Stelle: Die Knöpfe der Zeile werden zu „Ja“ und „Nein“.
func _ask(keys: HBoxContainer, question: String, yes: Callable, no: Callable) -> void:
	for c in keys.get_children():
		keys.remove_child(c)
		c.queue_free()
	var l := UiStyle.text(question, 17, UiStyle.DIRTY, UiStyle.F.BOLD)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_child(l)
	keys.add_child(sys.game.menus.button("Ja", yes, 16))
	keys.add_child(sys.game.menus.button("Nein", no, 16))


func _free_row(n: int) -> void:
	var row := _base_row()
	var l := UiStyle.text("Platz %d ist frei" % n, 18, UiStyle.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	row.add_child(sys.game.menus.button("Speichern", func() -> void: _save(n), 16))


func _save(n: int) -> void:
	var err: String = sys.save_slot(n)
	say(err if err != "" else "Gespeichert auf Platz %d." % n, err == "")
	rebuild()
