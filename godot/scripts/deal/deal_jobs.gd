class_name DealJobs
extends RefCounted
## Kleine Aufträge aus dem Baukasten (Auftrag 56): Angebote im Handy, daraus wird eine Mission für das Gerüst `scripts/game`
## (`mission_def`). Hier steht nur, was angeboten wird und was es bringt; Ablauf, Ziel, Marker und Zeit macht das Gerüst.
##
## Angebot: {id, kind, title, text, by (Lieferant oder ""), from, to (Orts-Kennungen aus `Corners.PLACES`), time, pay, until, cid, sum, supplier}
##   deliver Lieferung · pickup zwei Abholungen und ein Ziel · meet neuen Kontakt treffen · debt Schulden · smuggle an der Kontrolle vorbei

const ITEMS := ["Karton", "Rucksack", "Koffer", "Päckchen", "Sporttasche"]

var offers: Array = []
var serial := 0
var active: Dictionary = {}          # das angenommene Angebot (läuft als Mission)
var completed := 0
var rng := RandomNumberGenerator.new()


func reset() -> void:
	offers = []
	serial = 0
	active = {}
	completed = 0
	rng.seed = GameState.world_seed + 909


static func dist(a: String, b: String) -> float:
	var pa: Dictionary = Corners.PLACES[a]
	var pb: Dictionary = Corners.PLACES[b]
	return Vector2(float(pa["x"]) - float(pb["x"]), float(pa["z"]) - float(pb["z"])).length()


static func place_name(id: String) -> String:
	return String(Corners.PLACES[id]["name"])


func _pair(near: Vector3, dmin: float, dmax: float) -> Array:
	var ids: Array = Corners.PLACES.keys()
	var best: Array = []
	for i in 24:
		var a := String(ids[rng.randi() % ids.size()])
		var b := String(ids[rng.randi() % ids.size()])
		if a == b:
			continue
		var pa: Dictionary = Corners.PLACES[a]
		var start := Vector2(float(pa["x"]) - near.x, float(pa["z"]) - near.z).length()
		var d := dist(a, b)
		if d >= dmin and d <= dmax and start < 420.0:
			return [a, b]
		best = [a, b]
	return best


func _pay(meters: float, factor := 1.0) -> float:
	var p := (DealBalance.JOB_BASE + DealBalance.JOB_PER_100M * meters / 100.0) * factor * (1.0 + GameState.reputation * DealBalance.JOB_REP)
	return snappedf(p * rng.randf_range(0.9, 1.15), 5.0)


static func _time(meters: float) -> float:
	return snappedf(meters * 1.3 / DealBalance.JOB_RUN_SPEED + DealBalance.JOB_SPARE, 5.0)


## Füllt das Brett auf `JOBS_ON_BOARD`. `near`: wo der Spieler ist. `debts`: offene Schulden eigener Kunden (gehen vor).
func refresh(near: Vector3, debts: Array) -> void:
	var now := GameState.abs_hour()
	offers = offers.filter(func(o: Dictionary) -> bool: return float(o["until"]) > now)
	for d in debts:
		if String(d["status"]) == "job" and not _has_debt(int(d["cid"])):
			offers.push_front(_debt(int(d["cid"]), float(d["sum"]), true))
	var guard := 0
	while offers.size() < DealBalance.JOBS_ON_BOARD and guard < 20 and _has_free_kind():
		guard += 1
		var o := _make(near)
		var double := false
		for x in offers:
			if String(x["kind"]) == String(o["kind"]):
				double = true
		if not double:
			offers.append(o)


func _has_debt(cid: int) -> bool:
	for o in offers:
		if String(o["kind"]) == "debt" and int(o["cid"]) == cid:
			return true
	return not active.is_empty() and String(active["kind"]) == "debt" and int(active["cid"]) == cid


## Was es beim jetzigen Ruf gibt (öfter genannt = öfter gewürfelt).
func _kinds() -> Array:
	var kinds: Array = ["deliver", "deliver", "pickup"]
	if GameState.reputation >= 5.0:
		kinds.append_array(["debt", "smuggle"])
	if GameState.reputation >= 15.0:
		kinds.append("smuggle")
	if not _meetable().is_empty():
		kinds.append_array(["meet", "meet"])
	return kinds


## Gibt es eine Art, die noch nicht am Brett hängt? Jede hängt höchstens einmal da.
func _has_free_kind() -> bool:
	var shown: Array = offers.map(func(o: Dictionary) -> String: return String(o["kind"]))
	return _kinds().any(func(k: String) -> bool: return not shown.has(k))


func _make(near: Vector3) -> Dictionary:
	var kinds := _kinds()
	match String(kinds[rng.randi() % kinds.size()]):
		"pickup":
			return _pickup(near)
		"debt":
			return _debt(rng.randi() % Balance.CUSTOMER_IDENTITIES, 0.0, false)
		"smuggle":
			return _smuggle(near)
		"meet":
			return _meet()
	return _deliver(near)


func _base(kind: String, title: String, text: String) -> Dictionary:
	serial += 1
	return {"id": "deal_job_%d" % serial, "kind": kind, "title": title, "text": text, "by": _boss(), "from": "", "to": "", "via": "", "time": 0.0,
		"pay": 0.0, "until": GameState.abs_hour() + DealBalance.JOB_REFRESH * rng.randf_range(0.7, 1.3), "cid": -1, "sum": 0.0, "own": false,
		"supplier": "", "item": String(ITEMS[rng.randi() % ITEMS.size()])}


func _boss() -> String:
	var met := Suppliers.met_ids()
	return String(met[rng.randi() % met.size()]) if not met.is_empty() else "hein"


func _deliver(near: Vector3) -> Dictionary:
	var p := _pair(near, 180.0, 750.0)
	var d := dist(p[0], p[1])
	var o := _base("deliver", "Eilsendung", "")
	o["from"] = p[0]
	o["to"] = p[1]
	o["time"] = _time(d)
	o["pay"] = _pay(d)
	o["text"] = "Hol das Ding bei %s ab und bring es zu %s. Frag nicht, was drin ist. Es eilt." % [place_name(p[0]), place_name(p[1])]
	return o


func _pickup(near: Vector3) -> Dictionary:
	var p := _pair(near, 150.0, 600.0)
	var via := String(p[0])
	for k in Corners.PLACES:
		if not p.has(k) and dist(p[1], String(k)) > 120.0 and dist(p[1], String(k)) < 520.0:
			via = String(k)
			if rng.randf() < 0.4:
				break
	var d := dist(p[0], p[1]) + dist(via, p[1])
	var o := _base("pickup", "Sammeltour", "")
	o["from"] = p[0]
	o["via"] = via
	o["to"] = p[1]
	o["time"] = _time(d * 0.6)
	o["pay"] = _pay(d, 1.15)
	o["text"] = "Zwei Sachen sind stehen geblieben: eine bei %s, eine bei %s. Beides soll zu %s." % [place_name(p[0]), place_name(via), place_name(p[1])]
	return o


func _smuggle(near: Vector3) -> Dictionary:
	var p := _pair(near, 260.0, 800.0)
	var d := dist(p[0], p[1])
	var o := _base("smuggle", "An der Kontrolle vorbei", "")
	o["from"] = p[0]
	o["to"] = p[1]
	o["pay"] = _pay(d, 1.7)
	o["text"] = "Eine Tasche muss von %s zu %s. Auf dem geraden Weg steht eine Streife, und die Tasche riecht. Geh drum herum, bleib unauffällig." % [place_name(p[0]), place_name(p[1])]
	return o


func _meetable() -> Array:
	var out: Array = []
	for id in Suppliers.DEFS:
		if not Suppliers.is_met(String(id)) and GameState.reputation >= float(Suppliers.def(String(id))["rep_hint"]) - 2.0:
			out.append(id)
	return out


func _meet() -> Dictionary:
	var list := _meetable()
	var id := String(list[0])
	var o := _base("meet", "Jemanden kennenlernen", "")
	o["supplier"] = id
	o["pay"] = 20.0
	o["until"] = GameState.abs_hour() + 30.0
	o["text"] = "Ich kenne jemanden, der dich beliefern könnte: %s, %s. Geh hin und sag, dass ich dich schicke. Zeit: %s." % [Suppliers.def(id)["name"], Suppliers.def(id)["place"], Suppliers.hours_text(id)]
	return o


func _debt(cid: int, sum: float, own: bool) -> Dictionary:
	var o := _base("debt", "Schulden eintreiben" if not own else "%s schuldet dir was" % Clients.name_of(cid), "")
	var keys: Array = Corners.PLACES.keys()
	o["cid"] = cid
	o["own"] = own
	o["sum"] = sum if own else snappedf(60.0 + GameState.reputation * 3.0 + rng.randf() * 80.0, 5.0)
	o["to"] = String(keys[rng.randi() % keys.size()])
	o["pay"] = 0.0 if own else snappedf(float(o["sum"]) * 0.4, 5.0)
	if own:
		o["text"] = "%s steht bei %s und hat deine %s noch immer nicht gebracht. Redet mal miteinander. Freundlich geht auch." % [Clients.name_of(cid), place_name(o["to"]), Glass.euro(sum)]
		o["until"] = GameState.abs_hour() + 40.0
	else:
		o["text"] = "%s schuldet mir %s und geht mir aus dem Weg. Steht oft bei %s. Ein Gespräch wäre gut, wie, ist deine Sache. 40 Prozent sind für dich." % [Clients.name_of(cid), Glass.euro(float(o["sum"])), place_name(o["to"])]
	return o


func offer(id: String) -> Dictionary:
	for o in offers:
		if String(o["id"]) == id:
			return o
	return {}


## Die Mission für das Gerüst. Orte müssen dort angemeldet sein (`DealSystem` macht das beim Start).
static func mission_def(o: Dictionary) -> Dictionary:
	var steps: Array = []
	var item := String(o["item"])
	match String(o["kind"]):
		"deliver":
			steps = [{"type": "deliver", "pickup": o["from"], "drop": o["to"], "time": o["time"], "item": item,
				"pickup_text": "Hol: %s bei %s" % [item, place_name(o["from"])], "text": "Lieferung zu %s" % place_name(o["to"])}]
		"pickup":
			steps = [
				{"type": "goto", "at": o["from"], "text": "Hol die erste Sache bei %s" % place_name(o["from"])},
				{"type": "deliver", "pickup": o["via"], "drop": o["to"], "time": o["time"], "item": item,
					"pickup_text": "Hol die zweite Sache bei %s" % place_name(o["via"]), "text": "Beides zu %s" % place_name(o["to"])},
			]
		"smuggle":
			steps = [{"type": "sneak", "pickup": o["from"], "drop": o["to"], "item": "Tasche"}]
		"meet":
			steps = [{"type": "event", "event": "supplier_met", "where": {"supplier": o["supplier"]}, "at": "sup_%s" % o["supplier"],
				"text": "Sprich mit %s, %s (%s)" % [Suppliers.def(o["supplier"])["name"], Suppliers.def(o["supplier"])["place"], Suppliers.hours_text(o["supplier"])]}]
		"debt":
			steps = [{"type": "event", "event": "debt_settled", "where": {"cid": int(o["cid"])}, "at": o["to"],
				"text": "Red mit %s bei %s über das Geld" % [Clients.name_of(int(o["cid"])), place_name(o["to"])]}]
	return {"id": o["id"], "title": o["title"], "offer_text": o["text"], "steps": steps, "repeatable": true,
		"reward": {"dirty": float(o["pay"])} if String(o["kind"]) != "debt" else {}}


func save() -> Dictionary:
	return {"offers": offers.duplicate(true), "serial": serial, "active": active.duplicate(true), "completed": completed, "rng": str(rng.state)}


func load_state(d: Dictionary) -> void:
	reset()
	for raw in d.get("offers", []):
		offers.append(_clean(raw))
	serial = int(d.get("serial", 0))
	completed = int(d.get("completed", 0))
	active = _clean(d.get("active", {}))
	if d.has("rng"):
		rng.state = int(String(d["rng"]))


func _clean(raw: Dictionary) -> Dictionary:
	var o := raw.duplicate(true)
	if o.has("cid"):
		o["cid"] = int(o["cid"])
	return o
