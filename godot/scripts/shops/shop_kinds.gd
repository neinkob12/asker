class_name ShopKinds
extends RefCounted
## Arten der Läden und die Läden selbst als Daten. Eine Quelle für Python und GDScript: data/shop_kinds.json (Arten, Waren,
## Öffnungszeiten, Schildfarben) und data/shops.json (Läden, von tools/build_shops.py). Alle Namen sind erfunden.
## Neue Art: Eintrag in shop_kinds.json (und `interior` auf einen Raum in interiors/rooms.gd, wenn man sie betreten soll).

const KINDS_PATH := "res://data/shop_kinds.json"
const SHOPS_PATH := "res://data/shops.json"
const WEEKDAYS := ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]

static var _kinds: Dictionary = {}
static var _shops: Array = []
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var d = JSON.parse_string(FileAccess.get_file_as_string(KINDS_PATH))
	if typeof(d) == TYPE_DICTIONARY:
		for k in (d as Dictionary).get("kinds", []):
			_kinds[String(k["id"])] = k
	var s = JSON.parse_string(FileAccess.get_file_as_string(SHOPS_PATH))
	if typeof(s) == TYPE_DICTIONARY:
		_shops = (s as Dictionary).get("shops", [])


## Alle Läden aus shops.json (Dictionaries: id, kind, name, door [x, y], facing [nx, ny], enterable …).
static func shops() -> Array:
	_load()
	return _shops


static func kinds() -> Dictionary:
	_load()
	return _kinds


static func kind(id: String) -> Dictionary:
	_load()
	return _kinds.get(id, {})


## Die Art eines Ladens mit seinen eigenen Öffnungszeiten (Feld `hours` in shops.json), wenn er welche hat.
static func def_of(shop: Dictionary) -> Dictionary:
	var k := kind(String(shop["kind"]))
	if k.is_empty() or not shop.has("hours"):
		return k
	var own := k.duplicate()
	own["hours"] = shop["hours"]
	return own


## Der Innenraum eines Ladens: ein eigener aus shops.json ("interior", etwa die Bäckerei mit Café) vor dem der Art.
static func interior(shop: Dictionary, k: Dictionary) -> String:
	return String(shop.get("interior", k.get("interior", "")))


## Die Öffnungszeit eines Wochentags (0 Montag … 6 Sonntag) als [auf, zu] in Stunden (zu über 24 = nach Mitternacht) oder [].
static func window(k: Dictionary, weekday: int) -> Array:
	var h: Dictionary = k.get("hours", {})
	var day := posmod(weekday, 7)
	var key := "mon_fri" if day < 5 else ("sat" if day == 5 else "sun")
	var w = h.get(key)
	return w if typeof(w) == TYPE_ARRAY else []


static func is_open(k: Dictionary, weekday: int, hour: float) -> bool:
	var w := window(k, weekday)
	if w.size() == 2 and hour >= float(w[0]) and hour < float(w[1]):
		return true
	# Der Abend von gestern reicht über Mitternacht (zu > 24).
	var y := window(k, weekday - 1)
	return y.size() == 2 and float(y[1]) > 24.0 and hour < float(y[1]) - 24.0


## Wann öffnet der Laden wieder? {"days": 0..7, "hour": Stunde}. days 0 = noch heute.
static func next_open(k: Dictionary, weekday: int, hour: float) -> Dictionary:
	for d in 8:
		var w := window(k, weekday + d)
		if w.size() == 2 and (d > 0 or float(w[0]) > hour):
			return {"days": d, "hour": float(w[0])}
	return {"days": 0, "hour": 0.0}


static func hour_text(h: float) -> String:
	var hh := int(h) % 24
	var mm := int(round((h - floor(h)) * 60.0))
	return "%d Uhr" % hh if mm == 0 else "%d:%02d Uhr" % [hh, mm]


static func closed_text(k: Dictionary, weekday: int, hour: float) -> String:
	var n := next_open(k, weekday, hour)
	var when := hour_text(float(n["hour"]))
	match int(n["days"]):
		0:
			return "Geschlossen, öffnet um %s" % when
		1:
			return "Geschlossen, öffnet morgen um %s" % when
		_:
			return "Geschlossen, öffnet %s um %s" % [WEEKDAYS[posmod(weekday + int(n["days"]), 7)], when]
