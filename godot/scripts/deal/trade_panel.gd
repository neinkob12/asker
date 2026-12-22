class_name TradePanel
extends VBoxContainer
## Verhandeln von Angesicht zu Angesicht (Auftrag 56): Preis und Menge mit Reglern, Sorte wählen, Taktiken, Gesicht und Satz des Kunden.
## Die Regeln stehen in `TradeSession`, hier ist nur Anzeige. `Menus` setzt das Fenster ein und hört auf `done` (Fenster zu) .
## Tasten: ←→ Preis, ↑↓ Menge, Enter anbieten, Leertaste sein Angebot annehmen, 1 bis 4 Taktiken, Esc geht weg.

signal layout_changed                # weniger oder mehr Inhalt: das Fenster passt seine Höhe an
signal done

const W := 440.0

var s: TradeSession
var price_slider: HSlider
var grams_slider: HSlider
var line_label: Label
var _face: HudPortrait
var _sorts: HBoxContainer
var _price_label: Label
var _grams_label: Label
var _sum: Label
var _body: VBoxContainer
var _offer_button: Button
var _counter_button: Button
var _tactics: Dictionary = {}


func _init(session: TradeSession) -> void:
	s = session
	add_theme_constant_override("separation", 9)
	custom_minimum_size.x = W


func _ready() -> void:
	var type := Clients.type_of(int(s.customer["id"]))
	var head := DealUi.hbox(16)
	_face = HudPortrait.new(HudPortrait.customer(int(s.customer["id"])), 136.0, true)
	_face.mood = s.face()
	head.add_child(_face)
	var names := DealUi.vbox(0)
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_child(UiStyle.text(String(s.customer["name"]), 44, UiStyle.WHITE, UiStyle.F.TITLE))
	names.add_child(UiStyle.text(String(type["name"]), 18, UiStyle.ORANGE, UiStyle.F.BOLD))
	var trust := int(s.customer["trust"])
	if trust >= 2:
		var gap := Control.new()
		gap.custom_minimum_size.y = 5
		names.add_child(gap)
		names.add_child(DealUi.stars(mini(floori(trust / 2.0), 5)))
	elif trust < 0:
		names.add_child(UiStyle.text("Traut dir nicht", 17, UiStyle.DANGER, UiStyle.F.BOLD))
	head.add_child(names)
	add_child(head)
	line_label = DealUi.text("„%s“" % s.line, 21, W, UiStyle.WHITE, 2)
	line_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(line_label)
	add_child(DealUi.rule())
	_body = DealUi.vbox(8)
	add_child(_body)
	if GameState.grams_of(s.sort) <= 0:
		_body.add_child(DealUi.click("Tut mir leid", func() -> void: done.emit(), 18, 38))
	elif not s.order.is_empty():
		_build_handover()
	else:
		_build_haggle()


# --- Verhandeln ---

func _build_haggle() -> void:
	DealUi.clear(_body)
	var carried := Sorts.carried(GameState.stock)
	_sorts = null
	if carried.size() > 1:
		_sorts = DealUi.hbox(6)
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(W, 40)
		scroll.add_child(_sorts)
		for id in carried:
			var b := DealUi.click(String(id), _pick_sort.bind(String(id)), 14, 32)
			b.set_meta("sort", id)
			_sorts.add_child(b)
		_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	grid.add_child(UiStyle.text("Menge", 18, UiStyle.DIM, UiStyle.F.BOLD))
	grams_slider = DealUi.slider(1, 2, 1, Glass.GOODS)
	grid.add_child(grams_slider)
	_grams_label = DealUi.right(UiStyle.text("", 27, UiStyle.GOODS, UiStyle.F.NUM))
	_grams_label.custom_minimum_size.x = 104
	grid.add_child(_grams_label)
	grid.add_child(UiStyle.text("Preis", 18, UiStyle.DIM, UiStyle.F.BOLD))
	price_slider = DealUi.slider(1, 24, 0.5, Glass.MONEY_DIRTY)
	grid.add_child(price_slider)
	_price_label = DealUi.right(UiStyle.text("", 27, UiStyle.DIRTY, UiStyle.F.NUM))
	grid.add_child(_price_label)
	_body.add_child(grid)
	_sum = Glass.label("", 15, Glass.DIM)
	_body.add_child(_sum)
	var row := DealUi.hbox()
	_offer_button = DealUi.primary(DealUi.click("", offer, 20, 46))
	_counter_button = DealUi.click("", accept_counter, 20, 46)
	row.add_child(DealUi.wide(_offer_button))
	row.add_child(DealUi.wide(_counter_button))
	_body.add_child(row)
	var t := GridContainer.new()
	t.columns = 2
	t.add_theme_constant_override("h_separation", 8)
	t.add_theme_constant_override("v_separation", 2)
	_tactics = {}
	for e in [["sample", "Probe geben (1 g)", sample], ["firm", "Hart bleiben", firm], ["check", "Scheine prüfen", check_notes], ["walk", "Weggehen", walk]]:
		var b := DealUi.keyed(str(_tactics.size() + 1), String(e[1]), e[2], 16, 36)
		_tactics[e[0]] = b
		t.add_child(DealUi.wide(b))
	_body.add_child(t)
	price_slider.value_changed.connect(func(_v: float) -> void: _refresh())
	grams_slider.value_changed.connect(func(_v: float) -> void: _refresh())
	_reset_sliders()


func _reset_sliders() -> void:
	grams_slider.max_value = maxi(mini(GameState.grams_of(s.sort), s.max_grams() + 2), 1)
	grams_slider.editable = grams_slider.max_value > 1
	grams_slider.set_value_no_signal(s.amount)
	var r := s.price_range()
	price_slider.min_value = r.x
	price_slider.max_value = r.y
	price_slider.set_value_no_signal(s.want())
	_refresh()


func grams() -> int:
	return int(grams_slider.value) if grams_slider != null else s.amount


func _refresh() -> void:
	var p := price_slider.value
	var g := grams()
	_grams_label.text = "%d g" % g
	_price_label.text = "%s €/g" % TradeSession.eur(p)
	_sum.text = "Straße hier etwa %s €/g      Du hast %d g %s" % [TradeSession.eur(s.fair_of(s.sort)), GameState.grams_of(s.sort), s.sort]
	_offer_button.text = "Anbieten: %s" % Glass.euro(p * g)
	_offer_button.disabled = s.finished
	_counter_button.visible = s.counter_price > 0.0 and not s.finished
	_counter_button.text = "Nehmen: %s" % Glass.euro(s.counter_price * s.amount)
	(_tactics["sample"] as Button).disabled = not s.can_sample()
	(_tactics["firm"] as Button).disabled = not s.can_be_firm()
	(_tactics["check"] as Button).disabled = s.inspected or s.finished
	if _sorts != null:
		for b in _sorts.get_children():
			var id := String(b.get_meta("sort"))
			DealUi.mark(b as Button, id == s.sort, Sorts.color(id))
	_face.mood = s.face()


func _say() -> void:
	line_label.text = "„%s“" % s.line
	_face.say(s.line)


func _pick_sort(id: String) -> void:
	if s.finished:
		return
	s.set_sort(id)
	_say()
	_reset_sliders()


func offer() -> void:
	_after(s.offer(price_slider.value, grams()))


func accept_counter() -> void:
	_after(s.accept_counter())


func sample() -> void:
	_after(s.sample(), true)


func firm() -> void:
	_after(s.firm())


func check_notes() -> void:
	s.check_notes()
	_say()
	_refresh()


func walk() -> void:
	var res := s.walk()
	if String(res["kind"]) == "leave":
		done.emit()
	else:
		_after(res)


func _after(res: Dictionary, quiet := false) -> void:
	_say()
	match String(res["kind"]):
		"deal":
			_closed(res)
		"counter":
			Sfx.play("click" if quiet else "deny", -6.0)
			if not quiet and s.amount != grams():
				grams_slider.set_value_no_signal(s.amount)
			grams_slider.max_value = maxi(mini(GameState.grams_of(s.sort), s.max_grams() + 2), 1)
			_refresh()
		"short":
			_build_short()
		"ripoff":
			Sfx.play("alert", -4.0)
			_only("Er rennt mit %d g weg! Hinterher!" % s.sold_grams, "Los")
		"fake":
			Sfx.play("deny")
			_only("Falschgeld. Gut, dass du nachgesehen hast. Deine Ware behältst du.", "Verschwinde")
		_:
			Sfx.play("deny")
			_only("", "Okay")
	_face.mood = s.face()


## Abschluss: gleich schließen, wie bisher. Nur eine Besonderheit (Falschgeld) sieht man erst hinterher.
func _closed(_res: Dictionary) -> void:
	Sfx.play("cash")
	done.emit()


func _only(note: String, button: String) -> void:
	DealUi.clear(_body)
	layout_changed.emit()
	if note != "":
		_body.add_child(DealUi.text(note, 18, W, Glass.MONEY_DIRTY))
	_body.add_child(DealUi.click(button, func() -> void: done.emit(), 18, 38))


## Er hat zu wenig Geld dabei.
func _build_short() -> void:
	DealUi.clear(_body)
	layout_changed.emit()
	Sfx.play("deny", -6.0)
	var part := clampi(int(s.short_cash / s.sold_price), 1, s.amount)
	_body.add_child(DealUi.click("Nur %d g für %s" % [part, Glass.euro(minf(s.short_cash, part * s.sold_price))], func() -> void: _after(s.short_partial()), 17, 38))
	_body.add_child(DealUi.click("Alles geben, %s anschreiben" % Glass.euro(s.sold_price * s.amount - s.short_cash), func() -> void: _after(s.short_credit()), 17, 38))
	_body.add_child(DealUi.click("Dann eben nicht", func() -> void:
		s.short_refuse()
		done.emit(), 17, 38))


# --- Übergabe einer Bestellung ---

func _build_handover() -> void:
	DealUi.clear(_body)
	var g := mini(int(s.order["grams"]), GameState.grams_of(s.sort))
	var row := DealUi.hbox(10)
	row.add_child(DealUi.dot(Sorts.color(s.sort), 20))
	row.add_child(UiStyle.text("%d g %s" % [g, s.sort], 24, UiStyle.WHITE, UiStyle.F.BOLD))
	row.add_child(DealUi.spacer())
	row.add_child(UiStyle.text(Glass.euro(float(s.order["price"]) * g), 30, UiStyle.DIRTY, UiStyle.F.NUM))
	_body.add_child(row)
	if g < int(s.order["grams"]):
		_body.add_child(DealUi.text("Bestellt waren %d g. Das findet er nicht gut." % int(s.order["grams"]), 16, W, Glass.DANGER))
	elif bool(s.order.get("punctual", false)):
		_body.add_child(Glass.label("Pünktlich: dafür gibt es Trinkgeld.", 16, Glass.MONEY_CLEAN))
	_offer_button = DealUi.primary(DealUi.click("Übergeben", hand_over, 20, 46))
	_body.add_child(_offer_button)
	_body.add_child(DealUi.click("Noch warten", func() -> void: done.emit(), 16, 34))


func hand_over() -> void:
	_after(s.hand_over(DealBalance.ORDER_TIP if bool(s.order.get("punctual", false)) else 0.0))


# --- Tasten ---

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or not is_visible_in_tree():
		return
	var key := (event as InputEventKey).physical_keycode
	var used := true
	var echo := (event as InputEventKey).echo
	if price_slider != null and is_instance_valid(price_slider) and not s.finished:
		match key:
			KEY_LEFT, KEY_A:
				price_slider.value -= price_slider.step
			KEY_RIGHT, KEY_D:
				price_slider.value += price_slider.step
			KEY_UP, KEY_W:
				grams_slider.value += 1
			KEY_DOWN, KEY_S:
				grams_slider.value -= 1
			KEY_ENTER, KEY_KP_ENTER:
				if not echo:
					offer()
			KEY_SPACE:
				if not echo and s.counter_price > 0.0:
					accept_counter()
			KEY_1, KEY_2, KEY_3, KEY_4:
				var b: Button = _tactics[["sample", "firm", "check", "walk"][key - KEY_1]]
				if not echo and not b.disabled:
					b.pressed.emit()
			_:
				used = false
	elif key in [KEY_ENTER, KEY_KP_ENTER] and not echo:
		for c in _body.get_children():
			if c is Button:
				(c as Button).pressed.emit()
				break
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()
