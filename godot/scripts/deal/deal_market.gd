class_name DealMarket
extends RefCounted
## Der Markt der Ecken (Auftrag 56): Preis und Nachfrage je Ecke, die sich bewegen. Fest aus Samen und Tag kommt die Tageslaune und die
## Sorte, die dort heute gefragt ist; dazu, was der Spieler tut: Wer an einer Ecke viel verkauft, drückt den Preis (`sold`) und zieht die
## Streife an (`heat`). Gerüchte heben eine Ecke für ein paar Stunden. Kein Knoten, keine Anzeige.

var sold := {}               # Ecke -> Gramm, die sie noch verdaut
var heat := {}               # Ecke -> 0 bis 100
var rumor := {}              # {corner, sort, until (Spielstunde)} oder leer
var next_rumor := 0.0
var rng := RandomNumberGenerator.new()


func reset() -> void:
	sold = {}
	heat = {}
	rumor = {}
	rng.seed = GameState.world_seed + 77
	next_rumor = GameState.abs_hour() + 5.0


## Zeit vergeht (`hours` Spielstunden). Gibt ein neues Gerücht zurück, wenn eines aufkommt (sonst leer).
func tick(hours: float) -> Dictionary:
	for c in sold.keys():
		sold[c] = maxf(float(sold[c]) - DealBalance.MARKET_RECOVER * hours, 0.0)
	for c in heat.keys():
		heat[c] = maxf(float(heat[c]) - DealBalance.HEAT_COOL * hours, 0.0)
	var now := GameState.abs_hour()
	if not rumor.is_empty() and now >= float(rumor["until"]):
		rumor = {}
	if now >= next_rumor:
		next_rumor = now + rng.randf_range(float(DealBalance.RUMOR_EVERY[0]), float(DealBalance.RUMOR_EVERY[1]))
		return start_rumor()
	return {}


func start_rumor() -> Dictionary:
	var ids := Corners.ids()
	var known := Suppliers.known_sorts()
	var c := String(ids[rng.randi() % ids.size()])
	var s := String(known[rng.randi() % known.size()]) if not known.is_empty() else Sorts.BASE
	rumor = {"corner": c, "sort": s, "until": GameState.abs_hour() + DealBalance.RUMOR_HOURS}
	return rumor


func on_sale(corner: String, grams: int) -> void:
	if corner == "":
		return
	sold[corner] = float(sold.get(corner, 0.0)) + grams
	heat[corner] = clampf(float(heat.get(corner, 0.0)) + DealBalance.HEAT_PER_SALE + DealBalance.HEAT_PER_GRAM * grams, 0.0, 100.0)


func heat_of(corner: String) -> float:
	return float(heat.get(corner, 0.0))


func _day_roll(corner: String, what: String, day: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("ecke:%d:%s:%s:%d" % [GameState.world_seed, corner, what, day])
	return r.randf()


## Laune des Tages (−1 bis 1), gleitet über Mitternacht in den nächsten Tag.
func swing(corner: String) -> float:
	var a := _day_roll(corner, "laune", GameState.day) * 2.0 - 1.0
	var b := _day_roll(corner, "laune", GameState.day + 1) * 2.0 - 1.0
	return lerpf(a, b, smoothstep(18.0, 24.0, GameState.hour))


## Preisniveau der Ecke gegenüber dem Straßenpreis (1 = normal).
func index(corner: String) -> float:
	if corner == "":
		return 0.96
	var f := float(Corners.def(corner)["price"]) * (1.0 + swing(corner) * DealBalance.MARKET_SWING)
	f *= 1.0 - minf(float(sold.get(corner, 0.0)) * DealBalance.MARKET_SATURATION, DealBalance.MARKET_SATURATION_MAX)
	return f


## Die Sorte, nach der dort heute alle fragen, und ihr Aufschlag.
func hot_sort(corner: String) -> String:
	if corner == "":
		return ""
	var known := Suppliers.known_sorts()
	if known.is_empty():
		return ""
	return String(known[int(_day_roll(corner, "gefragt", GameState.day) * known.size()) % known.size()])


func boost(corner: String, sort: String) -> float:
	var f := 1.0
	if corner != "" and sort == hot_sort(corner):
		f += 0.1
	if not rumor.is_empty() and String(rumor["corner"]) == corner and String(rumor["sort"]) == sort:
		f += DealBalance.RUMOR_BONUS
	return f


## Fairer Preis je Gramm für normales Gras an der Ecke, jetzt.
func fair(corner: String, h := -1.0) -> float:
	return GameState.street_price(h) * index(corner)


## Preis je Gramm einer Sorte an der Ecke (für Karte und Kontakte).
func price(corner: String, sort: String) -> float:
	return fair(corner) * Sorts.factor(sort) * boost(corner, sort)


func rumor_text() -> String:
	if rumor.is_empty():
		return ""
	return "%s suchen gerade alle %s." % [_cap(String(Corners.def(String(rumor["corner"]))["at"])), rumor["sort"]]


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func save() -> Dictionary:
	return {"sold": sold.duplicate(), "heat": heat.duplicate(), "rumor": rumor.duplicate(), "next": next_rumor, "rng": str(rng.state)}


func load_state(d: Dictionary) -> void:
	reset()
	for k in (d.get("sold", {}) as Dictionary):
		sold[String(k)] = float(d["sold"][k])
	for k in (d.get("heat", {}) as Dictionary):
		heat[String(k)] = float(d["heat"][k])
	rumor = (d.get("rumor", {}) as Dictionary).duplicate()
	next_rumor = float(d.get("next", next_rumor))
	if d.has("rng"):
		rng.state = int(String(d["rng"]))
