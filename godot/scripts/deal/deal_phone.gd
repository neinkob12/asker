class_name DealPhone
extends CanvasLayer
## Das Handy (Auftrag 56, Taste P): Nachrichten, Kontakte, Lieferanten, Aufträge, Karte. Das Spiel läuft weiter, man kann dabei gehen
## (WASD) und sich mit gehaltener rechter Maustaste umsehen. Bedienung mit der Maus oder mit Pfeiltasten, Enter, Rücktaste, Esc.
## Nur Anzeige: gelesen wird aus `sys.orders`, `sys.market`, `sys.jobs`, `Suppliers`; geändert über deren Methoden.

const APPS := [["messages", "Chats", "talk"], ["contacts", "Leute", "person"], ["suppliers", "Ware", "leaf"], ["jobs", "Jobs", "mission"], ["map", "Karte", "waypoint"]]
const TONES := {"messages": Color("ff8f3d"), "contacts": Color("b48cff"), "suppliers": Color("bdeb6b"), "jobs": Color("ffd34d"), "map": Color("ff5a92")}
const TITLES := {"messages": "Nachrichten", "contacts": "Kontakte", "suppliers": "Lieferanten", "jobs": "Aufträge", "map": "Karte"}
const WIDTH := 420.0
const INNER := 382.0

var sys: Node
var app := "messages"
var page := ""                   # Unterseite: Gespräch ("c:5"), Lieferant ("hein"), Kontakt ("5")
var mode := ""                   # im Gespräch: "" | counter | sort
var panel: PhoneDevice
var _title: Label
var _back: Button
var _body: VBoxContainer
var _scroll: ScrollContainer
var _foot: VBoxContainer
var _tabs: Dictionary = {}
var _dirty := false
var _counter_total := 0.0
var _slide := 0.0
var _open := false
var _tick := 0.0
var _shop: ShopPanel
var _notice := ""
var _to_end := false


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	Controls.add_key("phone", KEY_P, "P   Handy (Nachrichten, Lieferanten, Aufträge, Karte)")
	panel = PhoneDevice.new()                      # Auftrag 56, Strang hud: ein Gerät mit Rahmen statt eines Kastens
	add_child(panel)
	var v := DealUi.vbox(8)
	panel.add_child(v)
	var top := DealUi.hbox(6)
	top.custom_minimum_size.y = 46
	_back = _btn("‹", back, 32, 42)
	_back.custom_minimum_size.x = 40
	_back.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	top.add_child(_back)
	_title = UiStyle.text("", 34, UiStyle.WHITE, UiStyle.F.TITLE)
	top.add_child(DealUi.wide(_title))
	v.add_child(top)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 4
	bar.add_theme_stylebox_override("scroll", StyleBoxEmpty.new())
	bar.add_theme_stylebox_override("grabber", DealUi.fill(Color(1, 1, 1, 0.35), Color(0, 0, 0, 0), 0, 2.0))
	bar.modulate.a = 0.8
	_body = DealUi.vbox(7)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	v.add_child(_scroll)
	_foot = DealUi.vbox(7)
	v.add_child(_foot)
	v.add_child(DealUi.rule())
	var tabs := DealUi.hbox(2)
	for a in APPS:
		var b := PhoneDevice.AppButton.new(String(a[2]), String(a[1]), TONES[a[0]])
		b.pressed.connect(func() -> void:
			Sfx.play("click", -4.0)
			show_app(String(a[0])))
		_tabs[a[0]] = b
		tabs.add_child(b)
	v.add_child(tabs)
	visible = false
	sys.orders.changed.connect(func() -> void: _dirty = true)
	GameState.new_game_started.connect(close)


# --- Auf und zu ---

func is_open() -> bool:
	return _open


func can_open() -> bool:
	return not _open and not GameState.down and not sys.game.busy_scene and not sys.game.menus.is_open()


func open(which := "") -> bool:
	if not can_open():
		return false
	_open = true
	visible = true
	if TITLES.has(which):
		app = which
		page = ""
	elif sys.orders.unread() > 0:
		app = "messages"
		page = ""
	mode = ""
	_notice = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if sys.game.player_mode() == "":
		sys.game.player.hands.start_phone()
	Sfx.play("click", -5.0)
	render()
	Events.send("phone_opened", {"width": WIDTH + 24.0})      # das HUD macht rechts Platz
	return true


func close() -> void:
	if not _open:
		return
	_open = false
	sys.game.player.hands.stop_phone()
	if not sys.game.menus.is_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Events.send("phone_closed")


func back() -> void:
	if mode != "":
		mode = ""
	elif page != "":
		page = ""
	else:
		close()
		return
	render()


func show_app(id: String, sub := "") -> void:
	app = id
	page = sub
	mode = ""
	_notice = ""
	_scroll.scroll_vertical = 0
	render()


func _process(delta: float) -> void:
	if _open and (sys.game.menus.is_open() or GameState.down or sys.game.busy_scene):
		close()
	_slide = move_toward(_slide, 1.0 if _open else 0.0, delta * 6.0)
	visible = _slide > 0.001
	if not visible:
		return
	var vp := get_viewport().get_visible_rect().size
	var h := minf(vp.y - 24.0, 800.0)
	panel.size = Vector2(WIDTH, h)
	var ease_ := 1.0 - pow(1.0 - _slide, 3.0)
	panel.position = Vector2(vp.x - (WIDTH + 24.0) * ease_ + 10.0 * (1.0 - ease_), vp.y - h - 12.0 + (1.0 - ease_) * 60.0)
	# Auftrag 56: Das Handy kommt leicht gekippt aus der Hand und richtet sich auf
	panel.pivot_offset = Vector2(WIDTH * 0.8, h)
	panel.rotation = 0.16 * (1.0 - ease_)
	panel.scale = Vector2.ONE * lerpf(0.9, 1.0, ease_)
	panel.clock = GameState.clock_text()
	panel.battery = sys.battery if sys.has_charger else -1.0
	_tick -= delta
	if _tick <= 0.0:
		_tick = 2.0
		if app in ["map", "jobs"] or (app == "messages" and mode == ""):
			_dirty = true
	# nicht unter dem Mauszeiger umbauen, solange gezogen oder geklickt wird
	if _dirty and _open and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		render()


func _input(event: InputEvent) -> void:
	if sys == null or not sys.game.game_ready:
		return
	if event.is_action_pressed("phone"):
		if _open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	if not _open:
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var pl: Player = sys.game.player
		var m := event as InputEventMouseMotion
		if pl.active:
			pl.rotate_y(-m.screen_relative.x * Player.MOUSE_SENS)
			pl.pitch = clampf(pl.pitch - m.screen_relative.y * Player.MOUSE_SENS, deg_to_rad(-88), deg_to_rad(88))
			pl.head.rotation.x = pl.pitch
		return
	if not (event is InputEventKey) or not event.is_pressed():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_ESCAPE:
			close()
		KEY_BACKSPACE:
			back()
		KEY_SPACE:
			pass                      # springen darf man, aber die Leertaste drückt keinen Knopf (Player fragt sie selbst ab)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			show_app(String(APPS[(event as InputEventKey).physical_keycode - KEY_1][0]))
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			var f := get_viewport().gui_get_focus_owner()
			if f == null or not panel.is_ancestor_of(f):
				_focus_first()
			else:
				return
		_:
			return
	get_viewport().set_input_as_handled()


func _focus_first() -> void:
	for box: Node in [_foot, _body]:
		for b in box.find_children("*", "Button", true, false):
			if not (b as Button).disabled and (b as Button).is_visible_in_tree():
				(b as Button).grab_focus()
				return
	(_tabs[app] as Button).grab_focus()


# --- Bausteine ---

func _btn(text: String, cb: Callable, size := 15, height := 34.0) -> Button:
	return _focusable(DealUi.click(text, cb, size, height))


func _focusable(b: Button) -> Button:
	b.focus_mode = Control.FOCUS_ALL
	var f := DealUi.fill(Color(0, 0, 0, 0))
	f.draw_center = false
	f.border_color = UiStyle.WHITE
	f.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", f)
	return b


## Zeile als großer Knopf: links Porträt, Symbol oder Farbtupfer, Titel, rechts klein etwas, darunter eine graue Zeile. Keine Kästen:
## Eine feine Linie trennt die Zeilen, beim Zeigen wird sie hell.
func _row(title: String, side: String, sub: String, cb: Callable, dot := Color(0, 0, 0, 0), badge := 0, look := {}, icon := "") -> Button:
	var b := _btn("", cb, 15, 62 if sub != "" else 44)
	b.add_theme_stylebox_override("normal", DealUi.fill(Color(0, 0, 0, 0), DealUi.LINE))
	b.add_theme_stylebox_override("hover", DealUi.fill(Color(1, 1, 1, 0.1), DealUi.LINE))
	b.add_theme_stylebox_override("pressed", DealUi.fill(Color(1, 1, 1, 0.18), DealUi.LINE))
	var h := DealUi.hbox(11)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 4
	h.offset_right = -6
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not look.is_empty():
		var face := HudPortrait.new(look, 48.0)
		face.round_shape = true
		h.add_child(face)
	elif icon != "":
		h.add_child(_symbol(icon, 48.0))
	elif dot.a > 0.0:
		var d := ColorRect.new()
		d.color = dot
		d.custom_minimum_size = Vector2(4, 40)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(d)
	var v := DealUi.vbox(-1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var l := UiStyle.text(title, 19, UiStyle.WHITE, UiStyle.F.BOLD)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(l)
	if sub != "":
		var s := UiStyle.text(sub.replace("\n", " "), 16, UiStyle.WHITE if badge > 0 else UiStyle.DIM)
		s.clip_text = true
		s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(s)
	h.add_child(DealUi.wide(v))
	if side != "":
		var sl := UiStyle.text(side, 16, UiStyle.ORANGE if badge > 0 else UiStyle.DIM, UiStyle.F.BOLD)
		h.add_child(sl)
	if badge > 0:
		h.add_child(Badge.new(badge))
	b.add_child(h)
	return b


## Rundes Feld mit einem Symbol, wo es kein Porträt gibt (Hinweise, Ablagen).
func _symbol(icon: String, size_: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size_, size_)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		c.draw_circle(c.size * 0.5, size_ * 0.5, Color("4a3358"), true, -1.0, true)
		HudIcons.draw(c, icon, c.size * 0.5, size_ * 0.6, UiStyle.WHITE, 0.0))
	return c


class Badge extends Control:
	var n := 0

	func _init(count: int) -> void:
		n = count
		custom_minimum_size = Vector2(22, 22)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(size * 0.5, 11, UiStyle.ORANGE, true, -1.0, true)
		draw_string(UiStyle.font(UiStyle.F.NUM), Vector2(size.x * 0.5 - UiStyle.text_width(str(n), 16, UiStyle.F.NUM) * 0.5, size.y * 0.5 + 5.6), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiStyle.INK)


## Aussehen zu einem Gespräch ("c:5" Kunde, "s:hein" Lieferant), {} für Hinweise.
static func look_of(thread: String) -> Dictionary:
	if thread.begins_with("c:"):
		return HudPortrait.customer(int(thread.substr(2)))
	if thread.begins_with("s:") and Suppliers.DEFS.has(thread.substr(2)):
		return HudPortrait.supplier(thread.substr(2))
	return {}


func _card() -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sheet())
	var v := DealUi.vbox(5)
	p.add_child(v)
	_body.add_child(p)
	return v


static func _sheet() -> StyleBoxFlat:
	var s := DealUi.fill(Color(1, 1, 1, 0.07), Color(0, 0, 0, 0), 0, 13.0)
	s.set_corner_radius_all(12)
	s.content_margin_top = 9
	s.content_margin_bottom = 10
	return s


func _text(t: String, size := 14, color: Color = Glass.DIM, width := INNER - 30.0) -> Label:
	return DealUi.text(t, size, width, color)


func _heading(t: String) -> void:
	_body.add_child(UiStyle.text(t, 17, UiStyle.ORANGE, UiStyle.F.BOLD))


# --- Seiten ---

func render() -> void:
	_dirty = false
	var keep := _scroll.scroll_vertical
	var focus := get_viewport().gui_get_focus_owner()
	var focus_at := -1
	var focus_foot := false
	if focus != null and panel.is_ancestor_of(focus):
		focus_foot = _foot.is_ancestor_of(focus)
		focus_at = (_foot if focus_foot else _body).find_children("*", "Button", true, false).find(focus)
	_shop = null if app != "suppliers" or page == "" else _shop
	var old_shop := _shop
	if old_shop != null and is_instance_valid(old_shop) and old_shop.id == page:
		old_shop.refresh()                   # Einkauf nicht neu bauen, sonst ist der Korb weg
		return
	_shop = null
	DealUi.clear(_body)
	DealUi.clear(_foot)
	_title.text = String(TITLES[app])
	_back.visible = page != ""
	for k in _tabs:
		var n: int = sys.orders.unread() if k == "messages" else 0
		(_tabs[k] as PhoneDevice.AppButton).badge = n
		(_tabs[k] as PhoneDevice.AppButton).active = k == app
	if sys.has_charger and sys.battery <= 0.0 and app in ["suppliers", "jobs"]:
		_body.add_child(_text("Akku leer. Nur Chats, Leute und Karte gehen noch. Lade das Handy zu Hause auf.", 16, Color(1.0, 0.68, 0.42)))
		return
	match app:
		"messages":
			if page == "":
				_messages()
			else:
				_thread(page)
		"contacts":
			if page == "":
				_contacts()
			else:
				_contact(int(page))
		"suppliers":
			if page == "":
				_suppliers()
			else:
				_supplier(page)
		"jobs":
			_jobs()
		"map":
			_map()
	if _to_end:
		_to_end = false
		_scroll_end()
	else:
		_scroll.set_deferred("scroll_vertical", keep)
	if focus_at >= 0:
		var list := (_foot if focus_foot else _body).find_children("*", "Button", true, false)
		if focus_at < list.size():
			(list[focus_at] as Button).grab_focus()


func _scroll_end() -> void:
	for i in 3:
		await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = 1 << 20


# Nachrichten

func _messages() -> void:
	var keys: Array = sys.orders.thread_keys()
	if keys.is_empty():
		_body.add_child(_text("Noch keine Nachrichten. Verkauf jemandem etwas, dann spricht sich deine Nummer herum.", 16))
		return
	for k in keys:
		var th: Dictionary = sys.orders.threads[k]
		var msgs: Array = th["msgs"]
		var last: Dictionary = msgs[msgs.size() - 1]
		var key := String(k)
		var side := DealOrders.time_text(float(last["t"])) if int(float(last["t"]) / 24.0) == GameState.day else "früher"
		if key.begins_with("c:"):
			var o: Dictionary = sys.orders.order_of(int(key.substr(2)))
			if not o.is_empty():
				side = {"ask": "wartet", "wait": "tippt …", "agreed": "abgemacht"}[String(o["status"])]
		_body.add_child(_row(DealOrders.thread_name(key), side, ("Du: " if bool(last["me"]) else "") + String(last["text"]),
			_open_thread.bind(key), Color(0, 0, 0, 0), int(th["unread"]), look_of(key), "info"))


func _open_thread(key: String) -> void:
	page = key
	mode = ""
	_to_end = true
	render()


func _thread(key: String) -> void:
	_title.text = DealOrders.thread_name(key)
	if not sys.orders.threads.has(key):
		page = ""
		render()
		return
	if int(sys.orders.threads[key]["unread"]) > 0:
		_to_end = true
		sys.orders.mark_read(key)
		_dirty = false
	for m in (sys.orders.threads[key]["msgs"] as Array).slice(-14):
		_bubble(String(m["text"]), bool(m["me"]))
	if key.begins_with("s:"):
		_foot.add_child(_btn("Zum Angebot", show_app.bind("suppliers", key.substr(2)), 16, 38))
		return
	if not key.begins_with("c:"):
		return
	var o: Dictionary = sys.orders.order_of(int(key.substr(2)))
	if o.is_empty():
		return
	if String(o["status"]) == "wait":
		_foot.add_child(Glass.label("tippt …", 17, Glass.DIM))
		return
	_order_card(o)
	if String(o["status"]) == "agreed":
		_foot.add_child(_btn("Absagen (kostet Vertrauen)", sys.orders.cancel.bind(int(o["id"])), 14, 32))
		return
	match mode:
		"counter":
			_reply_counter(o)
		"sort":
			_reply_sort(o)
		_:
			_reply_main(o)


func _bubble(t: String, me: bool) -> void:
	var p := PanelContainer.new()
	var st := DealUi.fill(Color("6a3fc4") if me else Color("332a40"), Color(0, 0, 0, 0), 0, 14.0)
	st.set_corner_radius_all(16)
	st.corner_radius_bottom_right = 4 if me else 16
	st.corner_radius_bottom_left = 16 if me else 4
	st.content_margin_top = 7
	st.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", st)
	var l := UiStyle.text(t, 18)
	if UiStyle.text_width(t, 18) > 268.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 268.0
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END if me else Control.SIZE_SHRINK_BEGIN
	_body.add_child(p)


func _order_card(o: Dictionary) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sheet())
	var v := DealUi.vbox(3)
	p.add_child(v)
	var h := DealUi.hbox(8)
	h.add_child(DealUi.dot(Sorts.color(String(o["sort"])), 20))
	h.add_child(DealUi.wide(Glass.label("%d g %s" % [int(o["grams"]), o["sort"]], 18)))
	h.add_child(Glass.label(Glass.euro(DealOrders.total(o)), 18, Glass.MONEY_DIRTY))
	v.add_child(h)
	var d: float = sys.flat(sys.order_pos(o), sys.where())
	v.add_child(_text("%s\n%s, %d m von hier" % [DealOrders.meet_of(o)[0], DealOrders.window_text(o), int(d / 10.0) * 10], 14))
	var have := GameState.grams_of(String(o["sort"]))
	if have < int(o["grams"]):
		v.add_child(_text("Du hast %d g davon dabei." % have, 14, Color(1.0, 0.68, 0.42)))
	_foot.add_child(p)


func _reply_main(o: Dictionary) -> void:
	var id := int(o["id"])
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	g.add_child(DealUi.wide(DealUi.primary(_btn("Annehmen", _do.bind(sys.orders.accept.bind(id)), 16, 38))))
	g.add_child(DealUi.wide(_btn("Gegenangebot", _set_mode.bind("counter"), 15, 38)))
	g.add_child(DealUi.wide(_btn("Andere Sorte", _set_mode.bind("sort"), 15, 34)))
	var later := _btn("Später", _do.bind(sys.orders.later.bind(id)), 15, 34)
	later.disabled = bool(o["moved"])
	g.add_child(DealUi.wide(later))
	_foot.add_child(g)
	_foot.add_child(_btn("Ablehnen", _do.bind(sys.orders.decline.bind(id)), 14, 30))


func _set_mode(m: String) -> void:
	mode = m
	_counter_total = 0.0
	render()


func _do(action: Callable) -> void:
	action.call()
	mode = ""
	_to_end = true
	render()


func _reply_counter(o: Dictionary) -> void:
	var now := DealOrders.total(o)
	if _counter_total <= 0.0:
		_counter_total = roundf(now * 1.1)
	var h := DealUi.hbox(10)
	var s := DealUi.slider(roundf(now * 0.8), ceilf(now * 1.7), 1, Glass.MONEY_DIRTY)
	s.value = _counter_total
	var l := DealUi.right(Glass.label(Glass.euro(s.value), 20, Glass.MONEY_DIRTY))
	l.custom_minimum_size.x = 86
	h.add_child(s)
	h.add_child(l)
	_foot.add_child(h)
	var per := Glass.label("", 14, Glass.DIM)
	var update := func(v: float) -> void:
		_counter_total = v
		l.text = Glass.euro(v)
		per.text = "%s € je Gramm" % TradeSession.eur(snappedf(v / float(o["grams"]), 0.1))
	s.value_changed.connect(update)
	update.call(s.value)
	_foot.add_child(per)
	var row := DealUi.hbox(6)
	for d: int in [-5, 5]:
		row.add_child(_btn("%+d €" % d, func() -> void: s.value += d, 14, 36))
	row.add_child(DealUi.wide(DealUi.primary(_btn("Senden", func() -> void:
		var v := s.value
		_do(sys.orders.counter.bind(int(o["id"]), v)), 16, 36))))
	row.add_child(_btn("Zurück", _set_mode.bind(""), 14, 36))
	_foot.add_child(row)


func _reply_sort(o: Dictionary) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	for s in Suppliers.known_sorts():
		if s == o["sort"]:
			continue
		var b := _btn("%s  %d g" % [s, GameState.grams_of(String(s))], _do.bind(sys.orders.suggest.bind(int(o["id"]), String(s))), 14, 34)
		DealUi.mark(b, false, Sorts.color(String(s)))
		g.add_child(DealUi.wide(b))
	_foot.add_child(g)
	_foot.add_child(_btn("Zurück", _set_mode.bind(""), 14, 30))


# Kontakte

func _known_clients() -> Array:
	var out: Array = []
	for i in Balance.CUSTOMER_IDENTITIES:
		if GameState.regulars.has(str(i)) or sys.orders.threads.has("c:%d" % i):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return GameState.trust_of(a) > GameState.trust_of(b))
	return out


func _contacts() -> void:
	var c := _card()
	var h := DealUi.hbox(8)
	h.add_child(DealUi.wide(Glass.label("Dein Ruf im Veedel", 16)))
	h.add_child(Glass.label("%d von 100" % int(GameState.reputation), 16, Glass.ACCENT))
	c.add_child(h)
	var bar := Glass.bar(INNER - 30.0, 7, Glass.ACCENT)
	bar.value = GameState.reputation
	c.add_child(bar)
	c.add_child(_text("Mehr Ruf bringt größere Bestellungen, mehr Anfragen und Lieferanten, die mit dir reden.", 14))
	var list := _known_clients()
	if list.is_empty():
		_body.add_child(_text("Noch niemand. Kunden landen hier, sobald du mit ihnen gehandelt hast.", 16))
	for i in list:
		var t := GameState.trust_of(int(i))
		_body.add_child(_row(Clients.name_of(int(i)), trust_word(t), String(Clients.type_of(int(i))["name"]), show_app.bind("contacts", str(i)), Color(0, 0, 0, 0), 0, HudPortrait.customer(int(i))))


static func trust_word(t: int) -> String:
	if t < 0:
		return "misstrauisch"
	return ["neu", "kennt dich", "kennt dich", "Stammkunde", "Stammkunde", "Stammkunde", "vertraut dir"][mini(t, 6)]


func _contact(cid: int) -> void:
	_title.text = Clients.name_of(cid)
	var type := Clients.type_of(cid)
	var t := GameState.trust_of(cid)
	var head := DealUi.hbox(14)
	var face := HudPortrait.new(HudPortrait.customer(cid), 112.0)
	face.mood = 1 if t < 0 else (2 if t < 2 else 3)
	head.add_child(face)
	var about := DealUi.vbox(2)
	about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	about.add_child(UiStyle.text(String(type["name"]), 21, UiStyle.ORANGE, UiStyle.F.BOLD))
	about.add_child(_text(String(type["about"]), 16, UiStyle.WHITE, INNER - 140.0))
	head.add_child(about)
	_body.add_child(head)
	var c := _card()
	var bar := Glass.bar(INNER - 30.0, 7, Glass.MONEY_DIRTY if t >= 0 else Glass.DANGER)
	bar.value = absf(t) * 10.0
	c.add_child(Glass.label("Vertrauen: %s" % trust_word(t), 15))
	c.add_child(bar)
	_heading("Mag am liebsten")
	if t < 1:
		_body.add_child(_text("Das weißt du nach dem ersten fairen Geschäft.", 15))
	else:
		var names: Array = Sorts.ids()
		names.sort_custom(func(a: String, b: String) -> bool: return Clients.like(cid, a) > Clients.like(cid, b))
		var row := DealUi.hbox(12)
		for s in names.slice(0, 2 if t < 4 else 3):
			row.add_child(DealUi.dot(Sorts.color(String(s)), 17))
			row.add_child(Glass.label(String(s), 15))
		_body.add_child(row)
		if t >= 4:
			_body.add_child(_text("Nimmt nicht gern: %s" % names[names.size() - 1], 15))
	_heading("Verlauf")
	var past: Dictionary = sys.orders.book.get(str(cid), {})
	if past.is_empty():
		_body.add_child(_text("Noch kein Geschäft.", 15))
	else:
		_body.add_child(_text("%d Geschäfte, zusammen %s. Zuletzt %d g %s." % [int(past["n"]), Glass.euro(float(past["sum"])), int(past["grams"]), past["sort"]], 15))
	var d: Dictionary = sys.orders.debt_of(cid)
	if not d.is_empty():
		_body.add_child(_text("Schuldet dir %s." % Glass.euro(float(d["sum"])), 15, Color(1.0, 0.68, 0.42)))
	if sys.orders.threads.has("c:%d" % cid):
		_foot.add_child(_btn("Nachrichten", func() -> void:
			app = "messages"
			_open_thread("c:%d" % cid), 16, 38))


# Lieferanten

func _suppliers() -> void:
	for d in sys.orders.deliveries:
		var c := _card()
		var there := String(d["status"]) == "there"
		c.add_child(Glass.label("%s: %s" % [Suppliers.def(String(d["supplier"]))["name"], "liegt bereit" if there else "unterwegs, gegen %s" % DealOrders.time_text(float(d["at"]))], 17, Glass.MONEY_CLEAN if there else Glass.TEXT))
		var parts: Array = []
		for s in (d["goods"] as Dictionary):
			parts.append("%d g %s" % [int(d["goods"][s]), s])
		c.add_child(_text(", ".join(parts) + ("\nLiegt %s." % DealOrders.drop_name(d) if there else ""), 14))
	for id in Suppliers.DEFS:
		var sid := String(id)
		var def := Suppliers.def(sid)
		if Suppliers.is_met(sid):
			var debt := float(Suppliers.state(sid)["debt"])
			var side := "%s offen" % Glass.euro(debt) if debt > 0.0 else ShopPanel.trust_text(sid)
			_body.add_child(_row(String(def["name"]), side, "%s, %s" % [def["role"], Suppliers.hours_text(sid)], show_app.bind("suppliers", sid), Color(0, 0, 0, 0), 0, HudPortrait.supplier(sid)))
		elif int(Suppliers.state(sid)["hint"]) > 0:
			var c := _card()
			c.add_child(Glass.label("Gerücht: %s" % def["name"], 16, Glass.ACCENT))
			c.add_child(_text("%s, %s.%s" % [def["role"], Suppliers.hours_text(sid), "" if Suppliers.will_talk(sid) else " Redet erst mit dir, wenn dein Ruf besser ist (%d)." % int(def["rep_hint"])], 14))
	_body.add_child(_text("Kunden, die dir vertrauen, erzählen von neuen Leuten. Manchmal steht auch einfach jemand da.", 14))


func _supplier(id: String) -> void:
	var def := Suppliers.def(id)
	_title.text = String(def["name"])
	var head := DealUi.hbox(14)
	head.add_child(HudPortrait.new(HudPortrait.supplier(id), 78.0))
	head.add_child(_text(String(def["about"]), 16, UiStyle.WHITE, INNER - 100.0))
	_body.add_child(head)
	var need := int(def["phone"]) - Suppliers.trust(id)
	if need > 0:
		var c := _card()
		c.add_child(_text("Bestellungen am Handy gibt es ab Vertrauen %d (du hast %d). Bis dahin: hingehen, %s, %s." % [int(def["phone"]), Suppliers.trust(id), def["place"], Suppliers.hours_text(id)], 15, Glass.TEXT))
	else:
		_shop = ShopPanel.new(id, true, INNER)
		_shop.order_fn = sys.orders.order_goods
		_shop.stashes = sys.stashes
		_body.add_child(_shop)
	_foot.add_child(_btn("Auf der Karte zeigen", sys.set_waypoint.bind(sys.sup_pos[id], String(def["name"])), 14, 32))


# Aufträge

func _jobs() -> void:
	var a: Dictionary = sys.jobs.active
	if not a.is_empty():
		_heading("Läuft gerade")
		var c := _card()
		c.add_child(Glass.label(String(a["title"]), 18, Glass.MONEY_DIRTY))
		c.add_child(_text(String(a["text"]), 15, Glass.TEXT))
		c.add_child(_btn("Abbrechen", func() -> void:
			sys.abort_job()
			render(), 14, 30))
	if _notice != "":
		_body.add_child(_text(_notice, 15, Color(1.0, 0.68, 0.42)))
	_heading("Angebote")
	if sys.jobs.offers.is_empty():
		_body.add_child(_text("Gerade nichts. Schau später noch mal rein.", 15))
	for o in sys.jobs.offers:
		var c := _card()
		var h := DealUi.hbox(8)
		h.add_child(DealUi.wide(Glass.label(String(o["title"]), 17)))
		var pay := float(o["pay"]) if String(o["kind"]) != "debt" else (float(o["sum"]) * (1.0 if bool(o["own"]) else 0.4))
		h.add_child(Glass.label(Glass.euro(pay), 18, Glass.MONEY_DIRTY))
		c.add_child(h)
		c.add_child(_text(String(o["text"]), 14))
		var extra := ""
		if float(o["time"]) > 0.0:
			extra = "Zeit nach dem Abholen: %s" % StepTypes.clock(float(o["time"]))
		if extra != "":
			c.add_child(Glass.label(extra, 14, Glass.ACCENT))
		c.add_child(_btn("Annehmen", _take_job.bind(String(o["id"])), 15, 32))


func _take_job(id: String) -> void:
	_notice = sys.accept_job(id)
	render()


# Karte

func _map() -> void:
	var m := PhoneMap.new()
	m.sys = sys
	m.custom_minimum_size = Vector2(INNER, INNER * MapMath.AREA.size.y / MapMath.AREA.size.x)
	_body.add_child(m)
	if not sys.market.rumor.is_empty():
		_body.add_child(_text("Gerücht: %s" % sys.market.rumor_text(), 15, Glass.MONEY_DIRTY, INNER))
	var here := Corners.at(sys.where())
	for id in Corners.DEFS:
		var cid := String(id)
		var idx: float = sys.market.index(cid) - 1.0
		var hot: String = sys.market.hot_sort(cid)
		var heat: float = sys.market.heat_of(cid)
		var sub := "gefragt: %s, %d m" % [hot, int(sys.flat(sys.where(), Corners.pos(cid)) / 10.0) * 10]
		if heat >= DealBalance.HEAT_PATROL:
			sub = "Streife unterwegs! " + sub
		_body.add_child(_row(String(Corners.def(cid)["name"]) + (" (hier)" if cid == here else ""), "%+d %%" % int(roundf(idx * 100.0)), sub,
			sys.set_waypoint.bind(sys._ground(Corners.pos(cid)), String(Corners.def(cid)["name"])), _index_color(idx)))
	_body.add_child(_text("Antippen setzt ein Ziel auf Minikarte und Karte (M).", 14))


static func _index_color(idx: float) -> Color:
	return Color(0.95, 0.5, 0.36).lerp(Glass.MONEY_CLEAN, clampf((idx + 0.15) / 0.35, 0.0, 1.0))


## Kleine Karte: Ecken in der Farbe ihres Preises, Lieferanten, Bestellungen, Ablagen, der Spieler.
class PhoneMap extends Control:
	var sys: Node
	var view := MapView.new()                          # dieselbe gezeichnete Karte wie unten links

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		add_child(view)
		resized.connect(_frame)

	func _frame() -> void:
		view.size = Vector2i(size * 2.0)
		view.set_view(MapMath.AREA.get_center(), view.size.x / MapMath.AREA.size.x, 0.0, Vector2(view.size) * 0.5)

	func _process(_d: float) -> void:
		queue_redraw()

	func _at(p: Vector3) -> Vector2:
		return (Vector2(p.x, p.z) - MapMath.AREA.position) * (size.x / MapMath.AREA.size.x)

	func _draw() -> void:
		draw_texture_rect(view.get_texture(), Rect2(Vector2.ZERO, size), false)
		for id in Corners.DEFS:
			var c := DealPhone._index_color(sys.market.index(String(id)) - 1.0)
			draw_circle(_at(Corners.pos(String(id))), 15.0, Color(c, 0.4), true, -1.0, true)
			if sys.market.heat_of(String(id)) >= DealBalance.HEAT_PATROL:
				draw_arc(_at(Corners.pos(String(id))), 18.0, 0, TAU, 24, Glass.DANGER, 1.6, true)
		for key in sys._marks:
			var parts := String(key).split(":")
			match parts[0]:
				"sup":
					MapDraw.marker(self, "supplier", _at(sys.sup_pos[parts[1]]), 6.5)
				"order":
					var o: Dictionary = sys.orders.order(int(parts[1]))
					if not o.is_empty():
						MapDraw.marker(self, "customer", _at(sys.order_pos(o)), 8.0)
				"drop":
					for d in sys.orders.deliveries:
						if int(d["id"]) == int(parts[1]):
							MapDraw.marker(self, "drop", _at(sys.drop_pos.get(String(d["drop"]), Vector3.ZERO)), 8.0)
				"way":
					MapDraw.marker(self, "waypoint", _at(sys.waypoint), 8.0)
		var gs: Variant = sys.game.systems.get("game")
		MapDraw.player(self, _at(sys.where()), -gs.player_yaw() if gs != null else 0.0, 7.0)
