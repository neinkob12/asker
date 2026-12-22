class_name DealOrders
extends RefCounted
## Das Handy ohne Oberfläche (Auftrag 56): Nachrichten je Kontakt, Bestellungen mit Zeitfenster und Verhandlung, Schulden,
## Bestellungen bei Lieferanten mit Ablage. Kein Knoten: `DealSystem` ruft `tick`, das Handy zeigt an, der Bot spielt damit.
##
## Bestellung: {id, cid, sort, grams, price (je g, sein letzter Preis), corner, meet (Nummer der Stelle), from, until, expires,
##   status, session, reply, moved, away}   status: ask (wartet auf dich) · wait (er tippt) · agreed · done · missed · gone
## Lieferung: {id, supplier, goods, at, keep, drop, status (way | there), watched, short}
## Schulden: {cid, sum, due, status (open | job)}

signal changed
signal notify(title: String, text: String, thread: String)    # neue Nachricht

var market: DealMarket
var threads := {}            # Kennung ("c:5", "s:hein", "n:info") -> {msgs: [{me, text, t}], unread}
var orders: Array = []
var deliveries: Array = []
var debts: Array = []
var book := {}               # Kunde -> {n, sum, grams, sort}: bisherige Geschäfte (für die Kontakte)
var next_order := -1.0       # Spielstunde der nächsten Anfrage; −1 = noch nicht losgelegt
var serial := 0
var rng := RandomNumberGenerator.new()


func reset() -> void:
	threads = {}
	orders = []
	deliveries = []
	debts = []
	book = {}
	next_order = -1.0
	serial = 0
	rng.seed = GameState.world_seed + 501


# --- Nachrichten ---

static func thread_name(key: String) -> String:
	if key.begins_with("c:"):
		return Clients.name_of(int(key.substr(2)))
	if key.begins_with("s:") and Suppliers.DEFS.has(key.substr(2)):
		return String(Suppliers.def(key.substr(2))["name"])
	return "Hinweise"


## Großbuchstabe am Satzanfang (Orte wie „an der Haltestelle“ stehen mal vorn, mal mitten im Satz).
static func sentences(t: String) -> String:
	var out := t.left(1).to_upper() + t.substr(1)
	for mark: String in [". ", "? ", "! "]:
		var at := out.find(mark)
		while at >= 0 and at + 2 < out.length():
			out = out.left(at + 2) + out.substr(at + 2, 1).to_upper() + out.substr(at + 3)
			at = out.find(mark, at + 2)
	return out


func say(key: String, text: String, me := false, quiet := false) -> void:
	if text == "":
		return
	if not threads.has(key):
		threads[key] = {"msgs": [], "unread": 0, "t": 0.0}
	var th: Dictionary = threads[key]
	(th["msgs"] as Array).append({"me": me, "text": sentences(text), "t": GameState.abs_hour()})
	while (th["msgs"] as Array).size() > DealBalance.ORDER_KEEP:
		(th["msgs"] as Array).pop_front()
	th["t"] = GameState.abs_hour()
	if not me:
		th["unread"] = int(th["unread"]) + 1
		if not quiet:
			notify.emit(thread_name(key), text, key)
	changed.emit()


func unread() -> int:
	var n := 0
	for k in threads:
		n += int(threads[k]["unread"])
	return n


func mark_read(key: String) -> void:
	if threads.has(key) and int(threads[key]["unread"]) > 0:
		threads[key]["unread"] = 0
		changed.emit()


## Gespräche, das neueste zuerst.
func thread_keys() -> Array:
	var keys := threads.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(threads[a]["t"]) > float(threads[b]["t"]))
	return keys


## "21:30", "morgen 01:15".
static func time_text(abs_h: float) -> String:
	var d := int(floorf(abs_h / 24.0))
	var h := abs_h - d * 24.0
	var m := int(roundf(fmod(h, 1.0) * 60.0 / 5.0)) * 5
	var hh := int(h)
	if m >= 60:
		m = 0
		hh += 1
		if hh >= 24:
			hh = 0
			d += 1
	var s := "%02d:%02d" % [hh, m]
	return s if d <= GameState.day else ("morgen %s" % s if d == GameState.day + 1 else "in %d Tagen %s" % [d - GameState.day, s])


# --- Bestellungen lesen ---

func order(id: int) -> Dictionary:
	for o in orders:
		if int(o["id"]) == id:
			return o
	return {}


func order_of(cid: int) -> Dictionary:
	for o in orders:
		if int(o["cid"]) == cid and String(o["status"]) in ["ask", "wait", "agreed"]:
			return o
	return {}


func open_orders() -> Array:
	return orders.filter(func(o: Dictionary) -> bool: return String(o["status"]) in ["ask", "wait", "agreed"])


func agreed() -> Array:
	return orders.filter(func(o: Dictionary) -> bool: return String(o["status"]) == "agreed")


static func meet_of(o: Dictionary) -> Array:
	var meets: Array = Corners.def(String(o["corner"]))["meets"]
	return meets[posmod(int(o["meet"]), meets.size())]


static func total(o: Dictionary) -> float:
	return roundf(float(o["price"]) * int(o["grams"]))


## "heute 21:10 bis 23:00"
static func window_text(o: Dictionary) -> String:
	return "%s bis %s" % [time_text(float(o["from"])), time_text(float(o["until"])).trim_prefix("morgen ")]


func _vars(o: Dictionary, extra := {}) -> Dictionary:
	var v := {"g": int(o["grams"]), "sorte": o["sort"], "ort": meet_of(o)[0], "zeit": "ab %s" % time_text(float(o["from"])),
		"bis": time_text(float(o["until"])), "total": Glass.euro(total(o))}
	v.merge(extra, true)
	return v


func _line(o: Dictionary, occasion: String, extra := {}) -> String:
	return Clients.line(occasion, int(o["cid"]), int(o["id"]) * 5 + int(o.get("n", 0)), _vars(o, extra))


# --- Neue Anfragen ---

func max_open() -> int:
	return DealBalance.ORDER_OPEN_BASE + int(GameState.reputation / DealBalance.ORDER_OPEN_PER_REP)


func _pick_client() -> int:
	var phase := GameState.phase()
	var weights: Array = []
	var sum := 0.0
	for cid in Balance.CUSTOMER_IDENTITIES:
		var w := 0.0
		var t := GameState.trust_of(cid)
		if order_of(cid).is_empty() and t >= 0:
			# Bekannte schreiben zuerst; Fremde nur auf Empfehlung, je mehr Ruf, desto öfter
			w = (0.6 + 0.5 * t) if t > 0 else 0.02 + GameState.reputation * 0.012
			w *= float((Clients.type_of(cid)["phase"] as Dictionary)[phase])
		weights.append(w)
		sum += w
	if sum <= 0.0:
		return -1
	var r := rng.randf() * sum
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0 and weights[i] > 0.0:
			return i
	return -1


## Legt eine neue Anfrage an und schickt die Nachricht. `cid` −1 = würfeln. Leer, wenn niemand etwas will.
func new_order(cid := -1) -> Dictionary:
	if cid < 0:
		cid = _pick_client()
	if cid < 0:
		return {}
	serial += 1
	var type := Clients.type_of(cid)
	var corners: Array = type["corners"]
	var corner := String(corners[rng.randi() % corners.size()])
	# am Anfang nicht gleich ans andere Ende der Stadt
	if GameState.reputation < 6.0 and Corners.away(corner) > 330.0:
		corner = "chlodwig" if rng.randf() < 0.6 else "merowinger"
	var sort := Clients.wish(cid, rng, Suppliers.known_sorts())
	var away := minf(Corners.away(corner) / 100.0 * DealBalance.ORDER_AWAY_BONUS, DealBalance.ORDER_AWAY_MAX)
	var c := TradeSession.make_customer(cid, 1000 + serial, market.fair(corner) * (1.0 + away), sort)
	var amounts: Array = type["amount"]
	var g := rng.randf_range(float(amounts[0]), float(amounts[1])) * rng.randf_range(float(DealBalance.ORDER_AMOUNT[0]), float(DealBalance.ORDER_AMOUNT[1]))
	g *= 1.0 + GameState.reputation * DealBalance.ORDER_PER_REP
	if String(c["type"]) == "haendler":
		g *= 1.8 + GameState.reputation * 0.02
	c["amount"] = maxi(int(roundf(g)), 1)
	c["twist"] = ""
	TradeSession.apply_boost(c, {sort: market.boost(corner, sort)})
	var s := TradeSession.new(c, market.fair(corner) * (1.0 + away), true)
	var now := GameState.abs_hour()
	var from := now + rng.randf_range(float(DealBalance.ORDER_LEAD[0]), float(DealBalance.ORDER_LEAD[1])) + away
	var o := {
		"id": serial, "cid": cid, "sort": sort, "grams": int(c["amount"]), "price": s.want(), "corner": corner,
		"meet": rng.randi() % (Corners.def(corner)["meets"] as Array).size(),
		"from": from, "until": from + rng.randf_range(float(DealBalance.ORDER_WINDOW[0]), float(DealBalance.ORDER_WINDOW[1])),
		"expires": now + DealBalance.ORDER_ANSWER, "status": "ask", "session": s.to_dict(), "reply": {}, "moved": false, "n": 0,
	}
	orders.append(o)
	while orders.size() > 30:
		orders.pop_front()
	say("c:%d" % cid, _line(o, "sms_order"))
	return o


# --- Antworten des Spielers ---

func _is_ask(o: Dictionary) -> bool:
	return not o.is_empty() and String(o["status"]) == "ask"


func accept(id: int) -> bool:
	var o := order(id)
	if not _is_ask(o):
		return false
	say("c:%d" % int(o["cid"]), "Geht klar. %s, %s." % [meet_of(o)[0], time_text(float(o["from"]))], true)
	o["status"] = "agreed"
	_reply(o, _line(o, "sms_ok"), "agreed")
	return true


## Gegenangebot: anderer Gesamtpreis. Er überlegt kurz und antwortet.
func counter(id: int, new_total: float) -> bool:
	var o := order(id)
	if not _is_ask(o):
		return false
	var g := int(o["grams"])
	say("c:%d" % int(o["cid"]), "%s für die %d g." % [Glass.euro(new_total), g], true)
	var s := TradeSession.restore(o["session"])
	var res := s.offer(new_total / float(g), g)
	o["session"] = s.to_dict()
	o["n"] = int(o["n"]) + 1
	match String(res["kind"]):
		"deal":
			o["price"] = new_total / float(g)
			o["status"] = "wait"
			_reply(o, _line(o, "sms_ok"), "agreed")
		"counter":
			o["price"] = s.counter_price
			_reply(o, _line(o, "sms_counter"), "ask")
		_:
			_reply(o, _line(o, "sms_no"), "gone")
	return true


## Eine andere Sorte vorschlagen (gleiche Menge, sein Preis dafür).
func suggest(id: int, sort: String) -> bool:
	var o := order(id)
	if not _is_ask(o) or sort == String(o["sort"]):
		return false
	say("c:%d" % int(o["cid"]), "Hab gerade %s da. Auch gut?" % sort, true)
	o["n"] = int(o["n"]) + 1
	var s := TradeSession.restore(o["session"])
	if s.set_sort(sort):
		s.amount = int(o["grams"])
		o["sort"] = sort
		o["price"] = s.want()
		o["session"] = s.to_dict()
		_reply(o, _line(o, "sms_sort_ok"), "ask")
	else:
		o["session"] = s.to_dict()
		_reply(o, _line(o, "sms_sort_no", {"sorte": sort}), "ask")
	return true


## Später treffen (zwei Stunden). Geht einmal, und nicht mit jedem.
func later(id: int) -> bool:
	var o := order(id)
	if not _is_ask(o) or bool(o["moved"]):
		return false
	say("c:%d" % int(o["cid"]), "Geht es auch später?", true)
	o["moved"] = true
	o["n"] = int(o["n"]) + 1
	if rng.randf() < 0.85 / maxf(float(Clients.type_of(int(o["cid"]))["late"]), 0.5) * 0.8:
		o["from"] = float(o["from"]) + 2.0
		o["until"] = float(o["until"]) + 2.0
		_reply(o, _line(o, "sms_later_ok"), "ask")
	else:
		_reply(o, _line(o, "sms_later_no"), "ask")
	return true


func decline(id: int) -> bool:
	var o := order(id)
	if not _is_ask(o):
		return false
	say("c:%d" % int(o["cid"]), "Diesmal nicht, sorry.", true)
	_reply(o, _line(o, "sms_declined"), "gone")
	return true


## Absagen, obwohl es abgemacht war: kostet Vertrauen.
func cancel(id: int) -> void:
	var o := order(id)
	if o.is_empty() or String(o["status"]) != "agreed":
		return
	say("c:%d" % int(o["cid"]), "Ich schaff es doch nicht.", true)
	o["status"] = "gone"
	GameState.add_trust(int(o["cid"]), -1)
	changed.emit()


func _reply(o: Dictionary, text: String, status: String) -> void:
	if status != "agreed":
		o["status"] = "wait"
	o["reply"] = {"in": rng.randf_range(float(DealBalance.ORDER_REPLY[0]), float(DealBalance.ORDER_REPLY[1])), "text": text, "status": status}
	changed.emit()


## Die Übergabe ist gelaufen.
func delivered(id: int) -> void:
	var o := order(id)
	if not o.is_empty():
		o["status"] = "done"
		GameState.add_reputation(DealBalance.REP_ORDER)
		changed.emit()


## Kam der Spieler früh im Fenster?
static func is_punctual(o: Dictionary) -> bool:
	return GameState.abs_hour() <= lerpf(float(o["from"]), float(o["until"]), DealBalance.ORDER_PUNCTUAL_SHARE)


# --- Lieferanten: Bestellung mit Ablage ---

## Bestellt den Korb bei einem Lieferanten; die Ware liegt nach ein, zwei Stunden in einer Ablage. `drop` "" = würfeln.
func order_goods(supplier: String, cart: Dictionary, credit := false, drop := "") -> Dictionary:
	if Suppliers.trust(supplier) < int(Suppliers.def(supplier)["phone"]):
		return {"ok": false, "reason": "%s nimmt von dir noch keine Bestellung am Handy an." % Suppliers.def(supplier)["name"]}
	var res := Suppliers.buy(supplier, cart, false, credit, DealBalance.DROP_FEE)
	if not bool(res["ok"]):
		return res
	serial += 1
	var keys: Array = Corners.DROPS.keys()
	for d in deliveries:
		keys.erase(String(d["drop"]))
	if drop == "":
		drop = String(keys[rng.randi() % keys.size()]) if not keys.is_empty() else "drop_metzer"
	var at := GameState.abs_hour() + rng.randf_range(float(DealBalance.DROP_HOURS[0]), float(DealBalance.DROP_HOURS[1]))
	var dl := {"id": serial, "supplier": supplier, "goods": res["goods"], "at": at, "keep": at + DealBalance.DROP_KEEP, "drop": drop,
		"status": "way", "watched": rng.randf() < float(Suppliers.def(supplier)["risk"]), "short": int(res["short"])}
	deliveries.append(dl)
	say("s:%s" % supplier, "%d g. %s." % [_grams(cart), "Auf Kommission" if credit else "Bezahlt"], true)
	say("s:%s" % supplier, "Kommt. Ich melde mich, wenn es liegt. So gegen %s." % time_text(at), false, true)
	res["delivery"] = dl
	return res


static func _grams(goods: Dictionary) -> int:
	var n := 0
	for s in goods:
		n += int(goods[s])
	return n


static func drop_name(d: Dictionary) -> String:
	var key := String(d["drop"])
	return String(Corners.DROPS[key]["name"]) if Corners.DROPS.has(key) else String(d.get("drop_name", "in deinem Lager"))


## Ware aus einer Ablage nehmen. Gibt {grams, text} zurück.
func collect(id: int) -> Dictionary:
	for d in deliveries:
		if int(d["id"]) == id and String(d["status"]) == "there":
			var g := 0
			for s in (d["goods"] as Dictionary):
				GameState.add_grams(String(s), int(d["goods"][s]))
				g += int(d["goods"][s])
			deliveries.erase(d)
			changed.emit()
			return {"grams": g, "goods": d["goods"], "short": int(d["short"]), "watched": bool(d["watched"])}
	return {}


# --- Schulden ---

func add_debt(cid: int, sum: float) -> void:
	debts.append({"cid": cid, "sum": roundf(sum), "due": GameState.abs_hour() + DealBalance.DEBT_AFTER, "status": "open"})
	changed.emit()


func note_sale(cid: int, grams: int, sort: String, total_: float) -> void:
	var b: Dictionary = book.get(str(cid), {"n": 0, "sum": 0.0})
	book[str(cid)] = {"n": int(b["n"]) + 1, "sum": float(b["sum"]) + total_, "grams": grams, "sort": sort}


func debt_of(cid: int) -> Dictionary:
	for d in debts:
		if int(d["cid"]) == cid:
			return d
	return {}


func clear_debt(cid: int) -> void:
	debts = debts.filter(func(d: Dictionary) -> bool: return int(d["cid"]) != cid)
	changed.emit()


# --- Takt ---

## `dt` echte Sekunden (für Antworten). Die Spielzeit liest er aus `GameState`.
func tick(dt: float) -> void:
	var now := GameState.abs_hour()
	for o in orders:
		var st := String(o["status"])
		var r: Dictionary = o["reply"]
		if not r.is_empty():
			r["in"] = float(r["in"]) - dt
			if float(r["in"]) <= 0.0:
				o["reply"] = {}
				if st != "done":
					o["status"] = String(r["status"])
				if String(r["status"]) == "ask":
					o["expires"] = maxf(float(o["expires"]), now + 0.7)
				say("c:%d" % int(o["cid"]), String(r["text"]))
			continue
		if st == "ask" and now >= float(o["expires"]):
			o["status"] = "gone"
			say("c:%d" % int(o["cid"]), _line(o, "sms_gone"), false, true)
		elif st == "agreed":
			if now >= float(o["until"]):
				o["status"] = "missed"
				GameState.add_trust(int(o["cid"]), -2)
				GameState.add_reputation(DealBalance.REP_MISSED)
				say("c:%d" % int(o["cid"]), _line(o, "sms_missed"))
			elif now >= float(o["from"]) and not bool(o.get("pinged", false)):
				o["pinged"] = true
				say("c:%d" % int(o["cid"]), _line(o, "sms_waiting"))
	_tick_new(now)
	_tick_deliveries(now)
	_tick_debts(now)


func _tick_new(now: float) -> void:
	if next_order < 0.0:
		if GameState.sales_count > 0:
			next_order = now + DealBalance.ORDER_FIRST_SECONDS * Balance.HOURS_PER_SECOND
		return
	if now < next_order:
		return
	var gap := rng.randf_range(float(DealBalance.ORDER_EVERY[0]), float(DealBalance.ORDER_EVERY[1]))
	next_order = now + gap * (1.0 - DealBalance.ORDER_REP_FASTER * GameState.reputation / 100.0)
	if open_orders().size() < max_open():
		new_order()


func _tick_deliveries(now: float) -> void:
	for d in deliveries.duplicate():
		if String(d["status"]) == "way" and now >= float(d["at"]):
			d["status"] = "there"
			say("s:%s" % d["supplier"], "Liegt %s. Hol es bald, da wohnen Leute." % drop_name(d))
			changed.emit()
		elif String(d["status"]) == "there" and now >= float(d["keep"]) and not bool(d.get("checked", false)):
			d["checked"] = true
			if rng.randf() < DealBalance.DROP_STOLEN:
				deliveries.erase(d)
				say("s:%s" % d["supplier"], "Du hast es nicht geholt, jetzt ist es weg. Nicht mein Problem.")


func _tick_debts(now: float) -> void:
	for d in debts.duplicate():
		if String(d["status"]) != "open" or now < float(d["due"]):
			continue
		var cid := int(d["cid"])
		if rng.randf() < DealBalance.DEBT_SELF_PAY:
			debts.erase(d)
			GameState.add_dirty(float(d["sum"]))
			say("c:%d" % cid, Clients.line("sms_debt_paid", cid, int(now), {"total": Glass.euro(float(d["sum"]))}))
		else:
			d["status"] = "job"
			say("c:%d" % cid, Clients.line("sms_debt_late", cid, int(now), {"total": Glass.euro(float(d["sum"]))}))
	# Kommission: wer zu spät zahlt, zahlt mehr, und das Vertrauen schwindet
	for id in GameState.suppliers:
		var s: Dictionary = GameState.suppliers[id]
		if float(s.get("debt", 0.0)) > 0.0 and now >= float(s["due"]):
			s["due"] = now + 24.0
			s["debt"] = roundf(float(s["debt"]) * 1.15)
			s["trust"] = maxi(int(s["trust"]) - 1, 0)
			GameState.add_reputation(-1.5)
			say("s:%s" % id, "Du schuldest mir Geld. Jetzt sind es %s." % Glass.euro(float(s["debt"])))


# --- Tipps ---

## Nach einem fairen Geschäft verrät mancher einen Lieferanten. Gibt die Kennung zurück oder "".
func maybe_hint(cid: int, chance := DealBalance.TIP_CHANCE) -> String:
	var list := Suppliers.unheard()
	if list.is_empty() or GameState.trust_of(cid) < 1 or rng.randf() > chance:
		return ""
	var id := String(list[0])
	give_hint(id, "c:%d" % cid)
	return id


func give_hint(id: String, thread := "n:info") -> void:
	Suppliers.state(id)["hint"] = 1
	var pool: Array = Suppliers.HINTS.get(id, [""])
	var tip := String(pool[rng.randi() % pool.size()])
	if thread.begins_with("c:"):
		say(thread, Clients.line("sms_tip", int(thread.substr(2)), serial, {"tipp": tip}))
	else:
		say(thread, tip)
	Events.send("supplier_hint", {"supplier": id})


# --- Spielstand ---

func save() -> Dictionary:
	return {"threads": threads.duplicate(true), "orders": orders.duplicate(true), "deliveries": deliveries.duplicate(true),
		"debts": debts.duplicate(true), "book": book.duplicate(true), "next": next_order, "serial": serial, "rng": str(rng.state)}


func load_state(d: Dictionary) -> void:
	reset()
	threads = (d.get("threads", {}) as Dictionary).duplicate(true)
	for raw in d.get("orders", []):
		var o: Dictionary = (raw as Dictionary).duplicate(true)
		for k in ["id", "cid", "grams", "meet", "n"]:
			o[k] = int(o.get(k, 0))
		orders.append(o)
	deliveries = (d.get("deliveries", []) as Array).duplicate(true)
	debts = (d.get("debts", []) as Array).duplicate(true)
	book = (d.get("book", {}) as Dictionary).duplicate(true)
	next_order = float(d.get("next", -1.0))
	serial = int(d.get("serial", 0))
	if d.has("rng"):
		rng.state = int(String(d["rng"]))
	changed.emit()
