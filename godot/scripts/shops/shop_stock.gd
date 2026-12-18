class_name ShopStock
extends RefCounted
## Bestand der Läden (Auftrag 55): Jede Ware hat `stock` (Höchstzahl) in shop_kinds.json. Der Bestand je Laden steht im Spielstand
## (`ShopSystem`, Abschnitt `shops`): {laden: {"stamp": Spielstunden, "day": Tag, "n": {ware: Anzahl}}}.
## Er füllt sich über Spielstunden nach (alle `STOCK_RESTOCK_HOURS` eine Einheit) und ist über Nacht um eine fest gewürfelte Zahl
## kleiner (Tagesgeschäft). Gewürfelt wird fest aus Laden, Ware und Tag, nie mit dem globalen Zufall.


static func max_of(ware: Dictionary) -> int:
	return int(ware.get("stock", 6))


static func unlimited(ware: Dictionary) -> bool:
	return max_of(ware) >= ShopBalance.STOCK_UNLIMITED


static func _sold_overnight(shop_id: String, ware_id: String, day: int, max_n: int) -> int:
	var h := hash("%s|%s|%d" % [shop_id, ware_id, day])
	return mini(posmod(h, ShopBalance.STOCK_DAILY_SOLD_MAX + 1), maxi(max_n - 1, 0))


## Bringt den Bestand eines Ladens auf den Stand von `now_hours` (Spielstunden seit Start) und `day`.
static func refresh(state: Dictionary, shop_id: String, wares: Array, now_hours: float, day: int) -> void:
	if not state.has(shop_id):
		var fresh := {}
		for w in wares:
			var m := max_of(w)
			fresh[String(w["id"])] = m if unlimited(w) else m - _sold_overnight(shop_id, String(w["id"]), day, m)
		state[shop_id] = {"stamp": now_hours, "day": day, "n": fresh}
		return
	var st: Dictionary = state[shop_id]
	var n: Dictionary = st["n"]
	# neue Tage: über Nacht wurde verkauft
	var last_day := int(st.get("day", day))
	if day > last_day:
		for w in wares:
			var id := String(w["id"])
			if unlimited(w):
				continue
			n[id] = maxi(int(n.get(id, max_of(w))) - _sold_overnight(shop_id, id, day, max_of(w)), 0)
		st["day"] = day
	# nachfüllen
	var steps := int(floor((now_hours - float(st.get("stamp", now_hours))) / ShopBalance.STOCK_RESTOCK_HOURS))
	if steps > 0:
		for w in wares:
			var id := String(w["id"])
			if unlimited(w):
				n[id] = max_of(w)
			else:
				n[id] = mini(int(n.get(id, 0)) + steps, max_of(w))
		st["stamp"] = float(st.get("stamp", now_hours)) + float(steps) * ShopBalance.STOCK_RESTOCK_HOURS
	elif now_hours < float(st.get("stamp", now_hours)):
		st["stamp"] = now_hours          # Uhr zurückgestellt (Testmenü)


## Alle Fächer eines Ladens voll (Testmenü).
static func fill(state: Dictionary, shop_id: String, wares: Array, now_hours: float, day: int) -> void:
	var n := {}
	for w in wares:
		n[String(w["id"])] = max_of(w)
	state[shop_id] = {"stamp": now_hours, "day": day, "n": n}


static func count(state: Dictionary, shop_id: String, ware: Dictionary) -> int:
	if unlimited(ware):
		return max_of(ware)
	var st: Dictionary = state.get(shop_id, {})
	return int((st.get("n", {}) as Dictionary).get(String(ware["id"]), max_of(ware)))


static func change(state: Dictionary, shop_id: String, ware: Dictionary, delta: int) -> void:
	if unlimited(ware) or not state.has(shop_id):
		return
	var n: Dictionary = (state[shop_id] as Dictionary)["n"]
	var id := String(ware["id"])
	n[id] = clampi(int(n.get(id, max_of(ware))) + delta, 0, max_of(ware))


## Macht aus gelesenen Spielstand-Daten einen brauchbaren Bestand: Läden ohne Zahlenfeld, fremde Typen und negative Zahlen fallen weg
## (ein alter oder von Hand geänderter Stand darf das Einkaufen nicht brechen).
static func sanitize(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for id in (raw as Dictionary):
		var st: Variant = (raw as Dictionary)[id]
		if typeof(st) != TYPE_DICTIONARY or typeof((st as Dictionary).get("n", null)) != TYPE_DICTIONARY:
			continue
		var n := {}
		for ware_id in ((st as Dictionary)["n"] as Dictionary):
			var v: Variant = ((st as Dictionary)["n"] as Dictionary)[ware_id]
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				n[String(ware_id)] = maxi(int(v), 0)
		out[String(id)] = {"stamp": float((st as Dictionary).get("stamp", 0.0)), "day": int((st as Dictionary).get("day", 0)), "n": n}
	return out
