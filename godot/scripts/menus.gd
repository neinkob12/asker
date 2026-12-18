class_name Menus
extends CanvasLayer
## Alle Fenster, die das Spiel anhalten: Pausenmenü (Esc), Handel mit Kunden (E), Hein (E), Rückfrage „Neues Spiel“ (F9).
## Jedes Fenster hält den Spielbaum an, gibt die Maus frei und gibt sie beim Schließen wieder zurück.
## Esc schließt jedes Fenster; nichts blockiert das Spiel dauerhaft.

signal closed(kind: String)
signal trade_finished(session: TradeSession, ped: Node3D)
signal new_game_requested
signal quit_requested

const KEYS_TEXT := "W A S D   Gehen, Umsehen mit der Maus\nUmschalt   Rennen        Leertaste   Springen\nE   Ansprechen, Einsteigen, Aussteigen (das Nächste im Blick)\nE   Fahrrad oder E-Roller: Auf- und Absteigen (W treten, S bremsen, A D lenken)\nLinke Maustaste   Schlagen        Rechte Maustaste   Deckung\nJ   Joint rauchen (wenn du am Boden liegst)\nEnter   Aufgeben (wenn du am Boden liegst)\nEsc   Pause        F9   Neues Spiel\nN   Tageszeit weiter        T   Uhr anhalten\nH   Tastenhilfe        F3   Bilder pro Sekunde        F5   Notfall-Reset"

const PAUSE_WIDTH := 480.0       # Breite des Pausenmenüs: zwei Knöpfe nebeneinander

var player: Player
var kind := ""                  # "", pause, trade, shop, confirm, keys
var root: Control
var dim: ColorRect
var session: TradeSession
var ped: Node3D
var _price_slider: HSlider
var _price_label: Label
var _sum_label: Label
var _line_label: Label
var _buttons_box: Container
var _sell_button: Button
var _counter_button: Button
var _packs := 1
var _packs_label: Label
var _shop_msg: Label
var _shop_info: Label
var _open_frames := 0
## Zusätzliche Schalter im Pausenmenü, von Systemen angemeldet (`add_pause_toggle`): {label, get, set}
var pause_toggles: Array = []
var pause_pages: Array = []            # eigene Seiten im Pausenmenü (add_pause_page)
var build_stamp := ""                  # Stand des Spiels (Kurzname des Commits), unten im Pausenmenü


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	build_stamp = read_build_stamp()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.35)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	root.visible = false


func is_open() -> bool:
	return kind != ""


func _clear() -> void:
	for c in root.get_children():
		if c != dim:
			c.queue_free()


func _show(new_kind: String) -> void:
	kind = new_kind
	root.visible = true
	_open_frames = 0
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player:
		player.input_enabled = false
		player.blocking = false


## Schließt das aktuelle Fenster, gibt die Maus wieder an das Spiel und startet den Baum.
func close() -> void:
	if kind == "":
		return
	var old := kind
	kind = ""
	_clear()
	root.visible = false
	_unpause_soon()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if player:
		player.input_enabled = true
	closed.emit(old)


## Hebt die Pause erst im nächsten Bildschritt auf, nie mitten im Physikschritt: Wird der Baum dort fortgesetzt (etwa aus einem
## `await physics_frame`), meldet die Engine bei jedem wachen Starrkörper `Condition "p_elem->_root" is true` (self_list.h),
## weil er beim Wiedereintritt in den Raum doppelt in die Liste der aktiven Körper käme.
func _unpause_soon() -> void:
	if not get_tree().process_frame.is_connected(_apply_unpause):
		get_tree().process_frame.connect(_apply_unpause, CONNECT_ONE_SHOT)


func _apply_unpause() -> void:
	get_tree().paused = kind != ""


func _centered(content: Control, width: float, anchor := "center") -> PanelContainer:
	var p := Glass.panel(Glass.BG_STRONG, 16, 22)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.custom_minimum_size = Vector2(width, 0)
	p.add_child(content)
	root.add_child(p)
	match anchor:
		"right":
			p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
			p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			p.grow_vertical = Control.GROW_DIRECTION_BOTH
			p.offset_left -= 60
			p.offset_right -= 60
		_:
			p.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
			p.grow_horizontal = Control.GROW_DIRECTION_BOTH
			p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_refit(p, anchor)
	return p


## Texte mit Zeilenumbruch kennen ihre Höhe erst, wenn ihre Breite feststeht: Beim ersten Layout melden sie eine viel zu große
## Höhe, das Fenster ragt dann oben und unten aus dem Bild. Nach zwei Bildern steht die Breite, dann wird das Fenster auf
## seine wahre Größe gesetzt und neu ausgerichtet.
func _refit(p: PanelContainer, anchor: String) -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_instance_valid(p) or not p.is_inside_tree():
			return
		p.reset_size()
		if anchor == "right":
			p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
			p.offset_left -= 60
			p.offset_right -= 60
		else:
			p.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _btn(text: String, cb: Callable, size := 18) -> Button:
	var b := Glass.button(text, size)
	b.pressed.connect(func() -> void:
		Sfx.play("click", -4.0)
		cb.call())
	return b


# --- Für Systeme (Auftrag 54) ---

## Ein eigenes Fenster eines Systems: hält das Spiel an und gibt die Maus frei wie die eingebauten Fenster, Esc schließt es
## (Signal `closed(kind)`). `content` kommt in eine Glasfläche; Bausteine: `Glass.label`, `Glass.button`, `button()`.
## Gibt false zurück, wenn schon ein Fenster offen ist.
func open_custom(new_kind: String, content: Control, width := 430.0, anchor := "center") -> bool:
	if kind != "" or new_kind == "":
		return false
	_clear()
	_show(new_kind)
	_centered(content, width, anchor)
	return true


## Knopf im Stil der Menüs (mit Klick-Ton).
func button(text: String, cb: Callable, size := 18) -> Button:
	return _btn(text, cb, size)


## Ein Schalter an/aus im Pausenmenü, etwa "Blut". `getter` liefert bool, `setter` bekommt den neuen Wert.
## Mit `stages` (Liste von Namen, etwa ["aus", "wenig", "viel"]) liefert `getter` die Nummer der Stufe, ein Klick schaltet zur
## nächsten weiter und `setter` bekommt die neue Nummer (Auftrag 55: Blut).
func add_pause_toggle(label: String, getter: Callable, setter: Callable, stages: Array = []) -> void:
	pause_toggles.append({"label": label, "get": getter, "set": setter, "stages": stages})


func _toggle_text(entry: Dictionary) -> String:
	var cur: Variant = (entry["get"] as Callable).call()
	var stages: Array = entry.get("stages", [])
	if not stages.is_empty():
		return "%s: %s" % [entry["label"], stages[clampi(int(cur), 0, stages.size() - 1)]]
	return "%s: %s" % [entry["label"], "an" if cur else "aus"]


## Eine eigene Seite im Pausenmenü, etwa "Klangprobe": ein Knopf mit `label`; ein Klick zeigt die Überschrift, den Inhalt
## aus `builder` (liefert ein Control) und darunter "Zurück". Das Spiel bleibt angehalten: Was dort etwas abspielen oder
## bewegen soll, braucht `process_mode = Node.PROCESS_MODE_ALWAYS`.
func add_pause_page(label: String, builder: Callable, width := 560.0) -> void:
	pause_pages.append({"label": label, "build": builder, "width": width})


func _open_pause_page(entry: Dictionary) -> void:
	_clear()
	kind = "page"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(Glass.label(String(entry["label"]), 28))
	var content: Variant = (entry["build"] as Callable).call()
	if content is Control:
		v.add_child(content as Control)
	v.add_child(_btn("Zurück", open_pause_again))
	_centered(v, float(entry["width"]))


# --- Pausenmenü ---

func open_pause() -> void:
	if kind != "":
		return
	_clear()
	_show("pause")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var t := Glass.label("Pause", 30)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := Glass.label("%s, %s" % [GameState.weekday_text(), GameState.clock_text()], 14, Glass.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(_btn("Weiter", close))
	# Schalter und Seiten stehen zu zweit nebeneinander: Mit jedem System kam ein Knopf dazu, untereinander ragte das Menü in
	# kleinen Fenstern (etwa im Spiel-Reiter des Editors) oben und unten aus dem Bild.
	var switches: Array = [_btn("Tasten", open_keys)]
	var tips := _btn("Hinweise: %s" % ("an" if GameState.tips_enabled else "aus"), func() -> void: pass)
	tips.pressed.connect(func() -> void:
		GameState.tips_enabled = not GameState.tips_enabled
		tips.text = "Hinweise: %s" % ("an" if GameState.tips_enabled else "aus"))
	switches.append(tips)
	var snd := _btn("Ton: %s" % ("an" if Sfx.enabled else "aus"), func() -> void: pass)
	snd.pressed.connect(func() -> void:
		Sfx.enabled = not Sfx.enabled
		snd.text = "Ton: %s" % ("an" if Sfx.enabled else "aus"))
	switches.append(snd)
	var amb := _btn("Straßenkulisse: %s" % ("an" if Sfx.ambience_enabled else "aus"), func() -> void: pass)
	amb.pressed.connect(func() -> void:
		Sfx.ambience_enabled = not Sfx.ambience_enabled
		amb.text = "Straßenkulisse: %s" % ("an" if Sfx.ambience_enabled else "aus"))
	switches.append(amb)
	for tg in pause_toggles:
		var entry: Dictionary = tg
		var tb := _btn(_toggle_text(entry), func() -> void: pass)
		tb.pressed.connect(func() -> void:
			var stages: Array = entry.get("stages", [])
			if stages.is_empty():
				(entry["set"] as Callable).call(not (entry["get"] as Callable).call())
			else:
				(entry["set"] as Callable).call((int((entry["get"] as Callable).call()) + 1) % stages.size())
			tb.text = _toggle_text(entry))
		switches.append(tb)
	_pause_rows(v, switches)
	var pages: Array = []
	for pg in pause_pages:
		var page: Dictionary = pg
		pages.append(_btn(String(page["label"]), func() -> void: _open_pause_page(page)))
	_pause_rows(v, pages)
	_pause_rows(v, [_btn("Neues Spiel", open_confirm_new), _btn("Beenden", func() -> void: quit_requested.emit())])
	if build_stamp != "":
		var stamp := Glass.label("Stand %s" % build_stamp, 12, Glass.DIM)
		stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(stamp)
	_centered(v, PAUSE_WIDTH)


## Legt Knöpfe zu zweit nebeneinander in `box`, beide gleich breit; bleibt einer übrig, bekommt er die ganze Zeile.
func _pause_rows(box: VBoxContainer, buttons: Array) -> void:
	var row: HBoxContainer = null
	for b in buttons:
		if row == null or row.get_child_count() >= 2:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			box.add_child(row)
		var c := b as Control
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(c)


## Kurzname des Standes, mit dem das Spiel gestartet wurde (die ersten sieben Zeichen des Git-Commits). So sieht man im
## Pausenmenü, ob wirklich die neueste Fassung läuft. Gelesen aus dem Git-Ordner neben dem Projekt; fehlt der (fertiger
## Export, anderer Aufbau), bleibt der Text leer.
static func read_build_stamp() -> String:
	var git := ProjectSettings.globalize_path("res://").path_join("../.git").simplify_path()
	var head := _read_text(git.path_join("HEAD"))
	if head == "":
		return ""
	if not head.begins_with("ref: "):
		return head.substr(0, 7)
	var ref := head.substr(5).strip_edges()
	var commit := _read_text(git.path_join(ref))
	if commit == "":
		for line in _read_text(git.path_join("packed-refs")).split("\n"):
			if line.strip_edges().ends_with(" " + ref):
				commit = line.strip_edges().split(" ")[0]
	return commit.substr(0, 7)


static func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path).strip_edges()


func open_keys() -> void:
	_clear()
	if kind == "":
		_show("keys")
	kind = "keys"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(Glass.label("Tasten", 28))
	var keys_text := KEYS_TEXT
	for line in Controls.help_lines:
		keys_text += "\n" + line
	v.add_child(Glass.label(keys_text, 17))
	v.add_child(_btn("Zurück", open_pause_again))
	_centered(v, 560)


func open_pause_again() -> void:
	kind = ""
	open_pause()


func open_confirm_new() -> void:
	_clear()
	if kind == "":
		_show("confirm")
	kind = "confirm"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(Glass.label("Neues Spiel anfangen?", 26))
	v.add_child(Glass.label("Dein Fortschritt (Geld, Ware, Stammkunden) wird gelöscht.", 16, Glass.DIM))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var yes := _btn("Ja, neu anfangen", func() -> void:
		close()
		new_game_requested.emit())
	var no := _btn("Nein", close)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(yes)
	h.add_child(no)
	v.add_child(h)
	_centered(v, 440)


# --- Handel ---

func open_trade(new_session: TradeSession, who: Node3D) -> void:
	if kind != "":
		return
	session = new_session
	ped = who
	_clear()
	_show("trade")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var head := HBoxContainer.new()
	var nm := Glass.label(str(session.customer["name"]), 26)
	head.add_child(nm)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var trust: int = int(session.customer["trust"])
	if trust >= 2:
		head.add_child(Glass.label("Stammkunde " + "★".repeat(mini(floori(trust / 2.0), 5)), 15, Glass.MONEY_DIRTY))
	v.add_child(head)
	_line_label = Glass.label(session.line, 18)
	_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line_label.custom_minimum_size = Vector2(380, 70)
	v.add_child(_line_label)
	var have := GameState.grams_of(Balance.PRODUCT)
	if have <= 0:
		var b := _btn("Tut mir leid", func() -> void: _finish_trade())
		v.add_child(b)
		_centered(v, 430, "right")
		return
	v.add_child(Glass.label("DEIN PREIS JE GRAMM", 12, Glass.DIM))
	_price_label = Glass.label("", 30, Glass.MONEY_DIRTY)
	v.add_child(_price_label)
	_price_slider = HSlider.new()
	_price_slider.min_value = Balance.PRICE_MIN
	_price_slider.max_value = Balance.PRICE_MAX
	_price_slider.step = 1.0
	_price_slider.focus_mode = Control.FOCUS_NONE
	_price_slider.custom_minimum_size = Vector2(380, 26)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Glass.ACCENT
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	_price_slider.add_theme_stylebox_override("slider", track)
	_price_slider.add_theme_stylebox_override("grabber_area", fill)
	_price_slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	v.add_child(_price_slider)
	var presets := session.preset_prices()
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	for key in ["cheap", "fair", "expensive"]:
		var label := {"cheap": "Billig", "fair": "Fair", "expensive": "Teuer"}[key] as String
		var price: float = presets[key]
		var b := _btn("%s  %d €" % [label, int(price)], func() -> void: _price_slider.value = price, 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(b)
	v.add_child(hb)
	_sum_label = Glass.label("", 16, Glass.DIM)
	v.add_child(_sum_label)
	_buttons_box = HBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 8)
	_sell_button = _btn("Verkaufen", _on_offer)
	_sell_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons_box.add_child(_sell_button)
	_counter_button = _btn("Passt", _on_accept_counter)
	_counter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter_button.visible = false
	_buttons_box.add_child(_counter_button)
	var cancel := _btn("Weggehen", func() -> void: _finish_trade())
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons_box.add_child(cancel)
	v.add_child(_buttons_box)
	_price_slider.value_changed.connect(func(_x: float) -> void: _refresh_trade())
	_price_slider.value = clampf(session.want(), Balance.PRICE_MIN, Balance.PRICE_MAX)
	_refresh_trade()
	_centered(v, 430, "right")


func _refresh_trade() -> void:
	if session == null or _price_slider == null:
		return
	var p := _price_slider.value
	_price_label.text = "%d € / g" % int(p)
	_sum_label.text = "%d g × %d € = %s     Ware danach: %d g" % [session.amount, int(p), Glass.euro(p * session.amount), maxi(GameState.grams_of(Balance.PRODUCT) - session.amount, 0)]


func _on_offer() -> void:
	var res := session.offer(_price_slider.value)
	_after_offer(res)


func _on_accept_counter() -> void:
	_after_offer(session.accept_counter())


func _after_offer(res: Dictionary) -> void:
	_line_label.text = str(res["line"])
	match res["kind"]:
		"deal":
			Sfx.play("cash")
			_finish_trade()
		"counter":
			_counter_button.visible = true
			_counter_button.text = "Passt  %d €" % int(res["price"])
			Sfx.play("deny", -6.0)
		_:
			Sfx.play("deny")
			_sell_button.disabled = true
			_counter_button.visible = false
			(_buttons_box.get_child(_buttons_box.get_child_count() - 1) as Button).text = "Okay"


func _finish_trade() -> void:
	var s := session
	var p := ped
	session = null
	ped = null
	close()
	trade_finished.emit(s, p)


# --- Hein ---

func open_shop(who: Node3D) -> void:
	if kind != "":
		return
	ped = who
	_packs = 1
	_clear()
	_show("shop")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(Glass.label("Hein", 28))
	var l := Glass.label("„Na, was brauchst du? Gras, frisch rein. Nur Schwarzgeld, du weißt ja.“", 17)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 56)
	v.add_child(l)
	_shop_info = Glass.label("", 15, Glass.DIM)
	v.add_child(_shop_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var minus := _btn("−", func() -> void: _set_packs(_packs - 1))
	var plus := _btn("+", func() -> void: _set_packs(_packs + 1))
	_packs_label = Glass.label("", 22, Glass.GOODS)
	_packs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_packs_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(minus)
	row.add_child(_packs_label)
	row.add_child(plus)
	v.add_child(row)
	_shop_msg = Glass.label("", 15, Glass.DANGER)
	v.add_child(_shop_msg)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var buy := _btn("Kaufen", _on_buy)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var leave := _btn("Tschüss", close)
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(buy)
	hb.add_child(leave)
	v.add_child(hb)
	_set_packs(1)
	_centered(v, 430, "right")


func _set_packs(n: int) -> void:
	_packs = clampi(n, 1, Balance.DEALER_PACK_MAX)
	_packs_label.text = "%d × %d g  =  %s" % [_packs, Balance.DEALER_PACK, Glass.euro(Shop.pack_price() * _packs)]
	_shop_info.text = "%d € je Gramm (auf der Straße gehen ca. %d €)     Schwarz: %s     Ware: %d g" % [int(Balance.DEALER_PRICE), int(GameState.street_price()), Glass.euro(GameState.dirty), GameState.total_grams()]


func _on_buy() -> void:
	var res := Shop.buy(_packs)
	if res["ok"]:
		Sfx.play("buy")
		_shop_msg.text = ""
		_shop_msg.add_theme_color_override("font_color", Glass.MONEY_CLEAN)
		_shop_msg.text = "Gekauft."
		_set_packs(_packs)
	else:
		Sfx.play("deny")
		_shop_msg.add_theme_color_override("font_color", Glass.DANGER)
		_shop_msg.text = str(res["reason"])


# --- Eingabe ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if kind == "":
			if not GameState.down or true:
				open_pause()
		elif kind == "keys" or kind == "page":
			open_pause_again()
		elif kind == "trade":
			_finish_trade()
		else:
			close()
	elif event.is_action_pressed("new_game") and kind == "":
		get_viewport().set_input_as_handled()
		open_confirm_new()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and kind == "" and is_inside_tree():
		open_pause()
