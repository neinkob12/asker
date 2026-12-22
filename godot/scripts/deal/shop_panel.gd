class_name ShopPanel
extends VBoxContainer
## Einkauf bei einem Lieferanten (Auftrag 56): Liste der Sorten mit Preis des Tages, Bestand und Menge, Mengenrabatt, Feilschen, Kommission.
## Regeln und Bestand stehen in `Suppliers`. Mit `phone` wird bestellt statt gekauft: Die Ware kommt in eine Ablage (`order_fn`).

signal done

const W := 520.0

var id := "hein"
var cart: Dictionary = {}             # Sorte -> Gramm
var phone := false
var order_fn := Callable()            # (supplier, cart, credit, drop) -> {ok, reason, …}
var stashes: Dictionary = {}          # eigene Lager (Handy): Lieferung direkt dorthin statt in eine Ablage
var drop := ""
var width := W
var msg: Label
var face: HudPortrait
var line: Label
var haggle_slider: HSlider
var _rows: Dictionary = {}
var _total: Label
var _tier: Label
var _buy: Button
var _credit: Button
var _haggle: Button
var _debt: Button


func _init(supplier: String, by_phone := false, panel_width := W) -> void:
	id = supplier
	phone = by_phone
	width = panel_width
	add_theme_constant_override("separation", 7 if phone else 9)
	custom_minimum_size.x = width


func _ready() -> void:
	var d := Suppliers.def(id)
	if not phone:
		var head := DealUi.hbox(16)
		var tight := get_viewport().get_visible_rect().size.y < 800.0       # niedriges Fenster: kleineres Porträt, mehr Platz für die Liste
		face = HudPortrait.new(HudPortrait.supplier(id), 84.0 if tight else 124.0, true)
		face.mood = clampi(2 + int(Suppliers.trust(id) / 3.0), 2, 4)
		head.add_child(face)
		var names := DealUi.vbox(0)
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		names.add_child(UiStyle.text(String(d["name"]), 34 if tight else 44, UiStyle.WHITE, UiStyle.F.TITLE))
		names.add_child(UiStyle.text(String(d["role"]), 17, UiStyle.ORANGE, UiStyle.F.BOLD))
		head.add_child(names)
		head.add_child(DealUi.spacer())
		var t := DealUi.vbox(2)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.add_child(DealUi.right(Glass.label("Vertrauen", 14, Glass.DIM)))
		t.add_child(DealUi.stars(Suppliers.trust(id) / 2.0, 17.0))
		head.add_child(t)
		add_child(head)
		line = DealUi.text("„%s“" % Suppliers.hello(id), 19, width, UiStyle.WHITE, 1)
		add_child(line)
	var list := DealUi.vbox(0)
	for o in Suppliers.offers(id):
		_add_row(list, o)
	# In niedrigen Fenstern rollt nur die Liste, die Knöpfe bleiben im Bild
	var room := get_viewport().get_visible_rect().size.y - (365.0 if get_viewport().get_visible_rect().size.y < 800.0 else 405.0)
	if phone or list.get_combined_minimum_size().y <= room:
		add_child(list)
	else:
		var roll := ScrollContainer.new()
		roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		roll.custom_minimum_size.y = maxf(room, 120.0)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roll.add_child(list)
		add_child(roll)
	var foot := DealUi.hbox(10)
	_tier = DealUi.text("", 15, width * 0.55, Glass.DIM)
	_tier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tier.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_tier)
	_total = DealUi.right(UiStyle.text("", 32 if not phone else 26, UiStyle.DIRTY, UiStyle.F.NUM))
	foot.add_child(_total)
	add_child(foot)
	if not phone:
		var h := DealUi.hbox(10)
		h.add_child(Glass.label("Feilschen", 15, Glass.DIM))
		haggle_slider = DealUi.slider(1, 25, 1, Glass.MONEY_CLEAN)
		haggle_slider.value = 5
		h.add_child(haggle_slider)
		_haggle = DealUi.click("", haggle, 15, 32)
		_haggle.custom_minimum_size.x = 190
		h.add_child(_haggle)
		add_child(h)
		haggle_slider.value_changed.connect(func(_v: float) -> void: refresh())
	if phone and not stashes.is_empty():
		var to := DealUi.hbox(6)
		var opts: Array = [["", "Ablage"]]
		for sid in stashes:
			opts.append(["stash:%s" % sid, String(stashes[sid]["name"])])
		for e in opts:
			var b := DealUi.click(String(e[1]), func() -> void: pass, 14, 30)
			b.pressed.connect(func() -> void:
				drop = String(e[0])
				for c in to.get_children():
					DealUi.mark(c as Button, c == b, Glass.ACCENT))
			DealUi.mark(b, String(e[0]) == drop, Glass.ACCENT)
			to.add_child(DealUi.wide(b))
		add_child(to)
	msg = DealUi.text("", 15, width, Glass.DANGER)
	msg.visible = false
	add_child(msg)
	var row := DealUi.hbox()
	_buy = DealUi.primary(DealUi.click("", buy, 17, 38))
	row.add_child(DealUi.wide(_buy))
	_credit = DealUi.click("Auf Kommission", buy.bind(true), 15, 38)
	row.add_child(DealUi.wide(_credit))
	_debt = DealUi.click("", pay, 15, 38)
	row.add_child(DealUi.wide(_debt))
	if not phone:
		row.add_child(DealUi.wide(DealUi.click("Tschüss", func() -> void: done.emit(), 17, 38)))
	add_child(row)
	refresh()


static func trust_text(sid: String) -> String:
	var t := Suppliers.trust(sid)
	return "●".repeat(int(t / 2.0)) + ("◐" if t % 2 == 1 else "") + "○".repeat(5 - int(ceilf(t / 2.0)))


func _add_row(list: VBoxContainer, o: Dictionary) -> void:
	var sort := String(o["sort"])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", DealUi.fill(Color(0, 0, 0, 0), DealUi.LINE, 1, 2.0))
	var h := DealUi.hbox(8)
	h.add_child(DealUi.dot(Sorts.color(sort), 17))
	var names := DealUi.vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(UiStyle.text(sort, 19, UiStyle.WHITE, UiStyle.F.BOLD))
	var info := Glass.label("", 14, Glass.DIM)
	names.add_child(info)
	h.add_child(names)
	if int(o["locked"]) > 0:
		info.text = "%s  ab Vertrauen %d" % [Sorts.stars(sort), Suppliers.trust(id) + int(o["locked"])]
		p.modulate.a = 0.5
		p.add_child(h)
		list.add_child(p)
		return
	var price := DealUi.right(UiStyle.text("", 20, UiStyle.WHITE, UiStyle.F.NUM))
	price.custom_minimum_size.x = 76
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(price)
	var step := int(Suppliers.def(id)["step"])
	var minus := DealUi.click("−", add.bind(sort, -step), 17, 32)
	var plus := DealUi.click("+", add.bind(sort, step), 17, 32)
	for b: Button in [minus, plus]:
		b.custom_minimum_size.x = 36
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var g := UiStyle.text("", 21, UiStyle.GOODS, UiStyle.F.NUM)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.custom_minimum_size.x = 56
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(minus)
	h.add_child(g)
	h.add_child(plus)
	p.add_child(h)
	list.add_child(p)
	_rows[sort] = {"grams": g, "price": price, "info": info, "minus": minus, "plus": plus}


func add(sort: String, d: int) -> void:
	# Umschalt gedrückt: große Schritte
	set_grams(sort, int(cart.get(sort, 0)) + d * (5 if Input.is_key_pressed(KEY_SHIFT) else 1))


func set_grams(sort: String, g: int) -> void:
	var o := Suppliers.offer_of(id, sort)
	cart[sort] = clampi(g, 0, int(o.get("left", 0)))
	msg.text = ""
	msg.visible = false
	refresh()


func fee() -> float:
	return DealBalance.DROP_FEE if phone else 0.0


func refresh() -> void:
	var b := Suppliers.bill(id, cart, fee())
	for o in Suppliers.offers(id):
		var sort := String(o["sort"])
		if not _rows.has(sort):
			continue
		var r: Dictionary = _rows[sort]
		(r["price"] as Label).text = "%s €/g" % TradeSession.eur(snappedf(float(o["price"]), 0.05))
		(r["price"] as Label).add_theme_color_override("font_color", [Glass.MONEY_CLEAN, Glass.TEXT, Color(1.0, 0.62, 0.4)][int(o["trend"]) + 1])
		(r["info"] as Label).text = "%s  %d g" % [Sorts.stars(sort), int(o["left"])] if phone else "%s   noch %d g   Straße %s €" % [Sorts.stars(sort), int(o["left"]), TradeSession.eur(snappedf(GameState.street_price() * Sorts.factor(sort), 0.5))]
		var n := int(cart.get(sort, 0))
		(r["grams"] as Label).text = "%d g" % n
		(r["minus"] as Button).disabled = n <= 0
		(r["plus"] as Button).disabled = n >= int(o["left"])
	var g := int(b["grams"])
	_total.text = Glass.euro(float(b["total"]))
	var parts: Array = ["%d g" % g]
	if float(b["discount"]) > 0.001:
		parts.append("%d %% Rabatt" % int(roundf(float(b["discount"]) * 100.0)))
	var nxt := Suppliers.next_tier(g)
	if g < int(Suppliers.def(id)["min"]):
		parts.append("ab %d g" % int(Suppliers.def(id)["min"]))
	elif nxt > 0:
		parts.append("ab %d g billiger" % nxt)
	if phone:
		parts.append("Ablage +%d %%" % int(DealBalance.DROP_FEE * 100.0))
	_tier.text = ",  ".join(parts)
	var why := Suppliers.problem(id, cart, false, fee())
	_buy.text = "Bestellen" if phone else "Kaufen"
	_buy.disabled = why != ""
	var st := Suppliers.state(id)
	var debt := float(st["debt"])
	_credit.visible = Suppliers.credit_limit(id) > 0.0 and debt <= 0.0
	_credit.disabled = Suppliers.problem(id, cart, true, fee()) != ""
	_debt.visible = debt > 0.0
	_debt.text = "%s zahlen" % Glass.euro(debt)
	_debt.disabled = GameState.dirty < debt
	if _haggle != null:
		_haggle.text = "%d %% Nachlass?" % int(haggle_slider.value)
		_haggle.disabled = not Suppliers.can_haggle(id)


func haggle() -> void:
	var res := Suppliers.haggle(id, haggle_slider.value / 100.0)
	line.text = "„%s“" % res["line"]
	face.say(String(res["line"]))
	face.mood = clampi(face.mood + (1 if bool(res["ok"]) else -1), 1, 4)
	Sfx.play("click" if bool(res["ok"]) else "deny", -5.0)
	refresh()


func pay() -> void:
	if Suppliers.pay_debt(id):
		Sfx.play("buy")
		_note("Bezahlt. Ihr seid quitt.", true)
	refresh()


func buy(credit := false) -> void:
	var grams := int(Suppliers.bill(id, cart, fee())["grams"])
	var res: Dictionary = order_fn.call(id, cart, credit, drop) if phone and order_fn.is_valid() else Suppliers.buy(id, cart, true, credit)
	if bool(res["ok"]):
		Sfx.play("buy")
		cart = {}
		if phone:
			_note("Bestellt: %d g. Du bekommst eine Nachricht, wo es liegt." % grams, true)
		elif int(res["short"]) > 0:
			_note("Eingesteckt. Die Tüte fühlt sich leicht an: %d g fehlen." % int(res["short"]), false)
		else:
			_note("%d g eingesteckt." % grams, true)
	else:
		Sfx.play("deny")
		_note(String(res["reason"]), false)
	refresh()


func _note(t: String, good: bool) -> void:
	msg.text = t
	msg.visible = true
	msg.add_theme_color_override("font_color", Glass.MONEY_CLEAN if good else Glass.DANGER)
