class_name OrderStrip
extends VBoxContainer
## Die abgemachten Bestellungen als freie Zeilen über der Karte (Auftrag 56): Sorte, Name, Menge, Restzeit, Entfernung. Neue Nachrichten
## gehen als Ereignis an das HUD (`Hud.message`). Seit dem Strang hud ohne Kästen.

var sys: Node
var _rows := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 1)


## Neue Nachricht kurz zeigen (nicht, wenn das Handy offen ist: dann sieht man sie dort). `thread` wie in `DealOrders`: "c:5", "s:hein", "n:info".
func ping(title: String, text: String, thread := "") -> void:
	if sys.phone != null and sys.phone.is_open():
		return
	var hud: Variant = sys.game.get("hud")
	if hud == null:
		return
	(hud as Hud).message(title, text, DealPhone.look_of(thread))


func refresh() -> void:
	var now := GameState.abs_hour()
	var list: Array = sys.orders.agreed()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["until"]) < float(b["until"]))
	var here: Vector3 = sys.where()
	var rows: Array = []
	for o in list.slice(0, 3):
		var waiting := now >= float(o["from"])
		var secs := (float(o["until"] if waiting else o["from"]) - now) / Balance.HOURS_PER_SECOND
		rows.append([String(o["sort"]), Clients.name_of(int(o["cid"])), "%d g" % int(o["grams"]),
			"%s %d:%02d" % ["noch" if waiting else "in", int(secs / 60.0), int(secs) % 60], "%d m" % (int(sys.flat(sys.order_pos(o), here) / 10.0) * 10),
			waiting and secs < 60.0])
	var key := str(rows)
	if key == _rows:
		return
	_rows = key
	DealUi.clear(self)
	for r in rows:
		var h := DealUi.hbox(7)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(DealUi.dot(Sorts.color(r[0]), 15))
		h.add_child(UiStyle.text(r[1], 18, UiStyle.WHITE, UiStyle.F.BOLD))
		h.add_child(DealUi.wide(UiStyle.text(r[2], 18, UiStyle.GOODS, UiStyle.F.NUM)))
		h.add_child(UiStyle.text(r[3], 18, UiStyle.DANGER if r[5] else UiStyle.WHITE, UiStyle.F.NUM))
		var far := DealUi.right(UiStyle.text(r[4], 16, UiStyle.DIM, UiStyle.F.NUM_MEDIUM))
		far.custom_minimum_size.x = 46
		h.add_child(far)
		add_child(h)
