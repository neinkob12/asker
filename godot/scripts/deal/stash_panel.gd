class_name StashPanel
extends VBoxContainer
## Lager-Fenster (Auftrag 56): Ware zwischen Tasche und Lager bewegen. Regeln stehen im System `deal` (stash_put, stash_take).

signal done

const STEP := 10

var sys: Node
var id := ""
var _head: Label
var _list: VBoxContainer


func _init(system: Node, stash_id: String) -> void:
	sys = system
	id = stash_id
	add_theme_constant_override("separation", 8)
	custom_minimum_size.x = 480


func _ready() -> void:
	add_child(Glass.label(String(sys.stashes[id]["name"]), 26))
	_head = Glass.label("", 16, Glass.DIM)
	add_child(_head)
	_list = DealUi.vbox(0)
	add_child(_list)
	var row := DealUi.hbox()
	row.add_child(DealUi.wide(DealUi.click("Alles einlagern", func() -> void: _all(true), 16, 36)))
	row.add_child(DealUi.wide(DealUi.click("Alles mitnehmen", func() -> void: _all(false), 16, 36)))
	row.add_child(DealUi.wide(DealUi.click("Fertig", func() -> void: done.emit(), 16, 36)))
	add_child(row)
	refresh()


func _all(put: bool) -> void:
	for s in Sorts.ALL:
		if put:
			sys.stash_put(id, String(s), 1 << 30)
		else:
			sys.stash_take(id, String(s), 1 << 30)
	refresh()


func refresh() -> void:
	DealUi.clear(_list)
	var items: Dictionary = sys.stash_items(id)
	var cap := int(sys.stashes[id]["capacity"])
	_head.text = "%d von %d g belegt" % [cap - sys.stash_free(id), cap]
	var any := false
	for s in Sorts.ALL:
		var inside := int(items.get(s, 0))
		var bag := GameState.grams_of(String(s))
		if inside + bag <= 0:
			continue
		any = true
		var h := DealUi.hbox(8)
		h.custom_minimum_size.y = 40
		h.add_child(DealUi.dot(Sorts.color(String(s)), 17))
		var n := UiStyle.text(String(s), 19, UiStyle.WHITE, UiStyle.F.BOLD)
		h.add_child(DealUi.wide(n))
		h.add_child(Glass.label("Tasche %d g" % bag, 15, Glass.DIM))
		var a := DealUi.click("→", func() -> void:
			sys.stash_put(id, String(s), STEP)
			refresh(), 16, 30)
		a.disabled = bag <= 0 or sys.stash_free(id) <= 0
		h.add_child(a)
		var b := DealUi.click("←", func() -> void:
			sys.stash_take(id, String(s), STEP)
			refresh(), 16, 30)
		b.disabled = inside <= 0
		h.add_child(b)
		var g := DealUi.right(Glass.label("Lager %d g" % inside, 15, Glass.GOODS))
		g.custom_minimum_size.x = 92
		h.add_child(g)
		_list.add_child(h)
		_list.add_child(DealUi.rule())
	if not any:
		_list.add_child(Glass.label("Hier liegt nichts, und du hast nichts dabei.", 15, Glass.DIM))
