class_name HomePc
extends VBoxContainer
## Der Computer in der Wohnung (Auftrag 56, Strang `wohnung`): links die Seiten, rechts eine schlanke Liste. Liest nur, Musik und
## Speichern gehen über das System `home`. Handel und Missionen dürfen fehlen, dann fehlen ihre Zeilen.

signal done

const PAGES := ["Übersicht", "Kontakte", "Aufträge", "Musik"]

var sys: Node
var page := 0
var _tabs: Array[Button] = []
var _list: VBoxContainer


func _init(system: Node) -> void:
	sys = system
	add_theme_constant_override("separation", 10)
	custom_minimum_size.x = 610


func _ready() -> void:
	var head := DealUi.hbox(10)
	head.add_child(DealUi.wide(Glass.label("Computer", 26)))
	head.add_child(DealUi.right(Glass.label("%s, %s" % [GameState.weekday_text(), GameState.clock_text()], 14, Glass.DIM)))
	add_child(head)
	var row := DealUi.hbox(18)
	var left := DealUi.vbox(4)
	left.custom_minimum_size.x = 140
	for i in PAGES.size():
		var b := DealUi.click(PAGES[i], func() -> void: show_page(i), 16, 34)
		_tabs.append(b)
		left.add_child(b)
	row.add_child(left)
	_list = DealUi.vbox(7)
	_list.custom_minimum_size = Vector2(430, 250)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_list)
	add_child(row)
	var foot := DealUi.hbox(8)
	foot.add_child(DealUi.wide(DealUi.click("Speichern", func() -> void:
		done.emit()
		sys.game.hud.toast("Gespeichert." if sys.save_here() else "Speichern ging nicht.", "info"), 16, 36)))
	foot.add_child(DealUi.wide(DealUi.click("Ausschalten", func() -> void: done.emit(), 16, 36)))
	add_child(foot)
	show_page(page)


func show_page(n: int) -> void:
	page = n
	for i in _tabs.size():
		DealUi.mark(_tabs[i], i == n, Glass.ACCENT)
	DealUi.clear(_list)
	match n:
		0: _overview()
		1: _contacts()
		2: _orders()
		3: _music()


func line(left: String, right: String, color := Glass.TEXT) -> void:
	var h := DealUi.hbox(10)
	h.add_child(DealUi.wide(Glass.label(left, 15, Glass.DIM)))
	h.add_child(DealUi.right(Glass.label(right, 16, color)))
	_list.add_child(h)


func note(text: String) -> void:
	_list.add_child(DealUi.text(text, 14, 420.0, Glass.DIM, 3))


func _overview() -> void:
	line("Schwarzgeld", Glass.euro(GameState.dirty), Glass.MONEY_DIRTY)
	line("Sauberes Geld", Glass.euro(GameState.clean), Glass.MONEY_CLEAN)
	line("Ruf im Veedel", "%d von 100" % int(GameState.reputation))
	line("Verkäufe", "%d, zusammen %s" % [GameState.sales_count, Glass.euro(GameState.sales_total)])
	var deal: Node = sys.game.systems.get("deal")
	var stash: Dictionary = deal.stash_items(HomeBalance.STASH_ID) if deal != null else {}
	for s: String in Sorts.ALL:
		var bag := GameState.grams_of(s)
		var here := int(stash.get(s, 0))
		if bag + here > 0:
			line(s, "%d g dabei, %d g hier" % [bag, here], Glass.GOODS)
	line("Autos im Hof", str(sys.yard_vehicles().size()))
	line("Du trägst", String(sys.outfit_def(sys.outfit)[1]))


func _contacts() -> void:
	var any := false
	for id: String in Suppliers.met_ids():
		any = true
		line(String(Suppliers.def(id)["name"]), Suppliers.hours_text(id))
	var g: Node = sys.game.systems.get("game")
	if g != null and g.get("contacts") != null:
		for id: String in g.contacts.ids():
			any = true
			line(g.contacts.display_name(id), g.contacts.relation_word(g.contacts.relation(id)))
	if not any:
		note("Noch niemand. Fang bei Hein am Büdchen an.")


func _orders() -> void:
	var any := false
	var g: Node = sys.game.systems.get("game")
	if g != null and g.has_method("active_mission"):
		var m: Dictionary = g.active_mission()
		if not m.is_empty():
			any = true
			line(String(m.get("title", "Auftrag")), "Schritt %d von %d" % [int(m.get("step", 0)) + 1, int(m.get("steps", 1))], Glass.ACCENT)
	var deal: Node = sys.game.systems.get("deal")
	if deal != null:
		for o: Dictionary in deal.orders.open_orders():
			any = true
			line("%d g %s" % [int(o["grams"]), o["sort"]], "%s, bis %s" % [Glass.euro(DealOrders.total(o)), DealOrders.time_text(float(o["until"]))], Glass.GOODS)
	if not any:
		note("Gerade nichts offen.")


func _music() -> void:
	var list: Array = sys.stations()
	for i in list.size():
		var b := DealUi.click(String(list[i][0]), func() -> void:
			sys.set_music(i)
			show_page(3), 16, 34)
		DealUi.mark(b, sys.station == i, Glass.ACCENT)
		_list.add_child(b)
	var off := DealUi.click("Musik aus", func() -> void:
		sys.set_music(-1)
		show_page(3), 16, 34)
	DealUi.mark(off, sys.station < 0, Glass.ACCENT)
	_list.add_child(off)
