class_name RoomRestaurant
extends RefCounted
## Restaurant und der gemeinsame Baukasten der Gastronomie (Auftrag 67, docs/laeden-innen.md). Oben stehen Böden, Wände und Tischgruppen, die alle Ess-
## und Trinkläden benutzen (`shell`, `island`, `at_wall`, `booth`, `stools`, `lay`), darunter das Restaurant selbst in acht Stilen.

@warning_ignore_start("integer_division")

const FLOOR_Y := 0.03      # so hoch zeichnet die Raumhülle den Boden: Was flach darauf liegt (Teppich, Tanzfläche), muss darüber
const FLOORS := {                      # Bodenart, zwei Töne, Fuge, Maß, dazu Versatz, Schachbrett, Rauheit
	"diele": [2, "#a8774c", "#8a5e3a", "#2c1b11", Vector2(1.8, 0.13), 0.0, 0.0, 0.46], "diele_quer": [2, "#96694a", "#7c5338", "#2a1a10", Vector2(0.14, 1.6), 0.0, 0.0, 0.44],
	"eiche": [2, "#c0a07a", "#ad8c66", "#5a4430", Vector2(0.18, 1.8), 0.0, 0.0, 0.42], "nuss": [2, "#6b4a33", "#573a27", "#1e120b", Vector2(1.6, 0.12), 0.0, 0.0, 0.42],
	"parkett": [2, "#9c6b42", "#7d5232", "#2b190e", Vector2(0.42, 0.07), 0.0, 0.0, 0.38], "schach": [1, "#d8d2c2", "#3b3733", "#6b655b", Vector2(0.3, 0.3), 0.0, 1.0, 0.3],
	"schach_rot": [1, "#d9cdb4", "#8c4234", "#6b5a4a", Vector2(0.3, 0.3), 0.0, 1.0, 0.34], "schach_gruen": [1, "#d5d2bd", "#4d6a58", "#66695c", Vector2(0.25, 0.25), 0.0, 1.0, 0.32],
	"terrakotta": [1, "#a5623f", "#bb7b52", "#4d3324", Vector2(0.3, 0.3), 0.0, 0.0, 0.44], "klinker": [1, "#8a4b36", "#733d2d", "#41281f", Vector2(0.24, 0.115), 0.5, 0.0, 0.5],
	"terrazzo": [3, "#c9c0b0", "#a99d8a", "#8d8272", Vector2(1.2, 1.2), 0.0, 0.0, 0.3], "terrazzo_dunkel": [3, "#6e6a66", "#57534f", "#3b3835", Vector2(1.2, 1.2), 0.0, 0.0, 0.3],
	"stein": [1, "#8f897c", "#7d776b", "#4c4840", Vector2(0.6, 0.6), 0.0, 0.0, 0.42], "schiefer": [1, "#4e5052", "#434547", "#262728", Vector2(0.6, 0.3), 0.5, 0.0, 0.4],
	"fliese": [1, "#b8b3a5", "#a7a294", "#66625a", Vector2(0.3, 0.3), 0.0, 0.0, 0.3], "sechs": [1, "#d3cdbd", "#7f8f8c", "#6f6c64", Vector2(0.15, 0.15), 0.5, 0.0, 0.3],
	"zement": [3, "#99958c", "#8b877e", "#7a766e", Vector2(2.4, 2.4), 0.0, 0.0, 0.5], "schwarz": [1, "#2c2a2b", "#242223", "#151415", Vector2(0.4, 0.4), 0.0, 0.0, 0.25]}
const DISH := {                        # was vor dem Gast steht, was in der Mitte, was daneben
	"cafe": [["cafe_tasse", "tasse_latte", "tasse_leer", "kuchenstueck", "kuchenstueck_c", "cafe_tasse"], ["zuckerstreuer", "serviettenhalter", "zuckerstreuer"], []],
	"imbiss": [["currywurst", "pommes_schale", "becher", "pommes_schale", "flasche_limo_a"], ["sossen", "serviettenhalter", "servietten"], []],
	"pizza": [["pizza_margherita", "pizza_salami", "gedeck_b", "teller_salat", "pizza_salami"], ["menage", "windlicht", "menage"], ["wasserglas", "weinglas_rot"]],
	"gedeck": [["gedeck", "gedeck", "gedeck_b"], ["windlicht", "menage", "brotkorb", "reserviert", "speisekarte"], ["weinglas_leer", "weinglas_rot", "weinglas_weiss"]],
	"pasta": [["teller_nudeln", "gedeck", "teller_salat", "gedeck_b"], ["menage", "windlicht", "brotkorb"], ["weinglas_rot", "wasserglas"]],
	"brauhaus": [["teller_braten", "teller_schnitzel", "gedeck_b", "teller_schnitzel"], ["menage", "deckel_stapel", "speisekarte"], ["koelsch", "koelsch_leer"]],
	"asia": [["teller_suppe", "teller_sushi", "nudelschale", "teller_nudeln"], ["sojaflasche", "staebchen", "sojaflasche"], ["wasserglas"]],
	"kneipe": [["koelsch", "koelsch_leer", "koelsch"], ["kerze", "erdnuesse", "deckel_stapel", "kerze"], []],
	"doener": [["doener_fertig", "becher_ayran", "pommes_schale", "doener_fertig"], ["servietten", "serviettenhalter"], ["becher_ayran"]],
	"eis": [["eisbecher", "eisbecher_b", "tasse_latte", "eisbecher"], ["speisekarte", "serviettenhalter"], ["wasserglas"]],
	"bar": [["drink_a", "drink_b", "drink_c"], ["windlicht"], []],
	"wein": [["weinglas_rot", "weinglas_weiss", "weinglas_leer"], ["windlicht", "brotkorb"], []],
	"tee": [["tasse", "cafe_tasse", "tasse"], ["teekanne", "zuckerstreuer"], []]}


## Boden, Wände, Decke aus Namen und Farben. `look`: floor (Name aus FLOORS), wall, accent, ceil, base (""|holz|fliese|metro|mosaik), base_c, base_h, trim, fat.
static func shell(L: RoomLayout, look: Dictionary) -> void:
	var f: Array = FLOORS[look["floor"]]
	var wall := Color(look["wall"])
	var side := {"art": 0, "farbe1": wall, "farbe2": wall.darkened(0.15), "fett": float(look.get("fat", 0.3))}
	var base := String(look.get("base", ""))
	var tone := Color(look.get("base_c", "#7a5236"))
	match base:
		"holz":
			side.merge({"sockel_art": 2, "sockel1": tone, "sockel2": tone.lightened(0.07), "sockel_fuge": tone.darkened(0.55), "sockel_mass": Vector2(1.1, 0.11), "sockel_rau": 0.4})
		"fliese":
			side.merge({"sockel_art": 1, "sockel1": tone, "sockel2": tone.darkened(0.08), "sockel_fuge": tone.darkened(0.3), "sockel_mass": Vector2(0.15, 0.15), "sockel_reihe": 0.0, "sockel_rau": 0.18})
		"metro":
			side.merge({"sockel_art": 1, "sockel1": tone, "sockel2": tone.darkened(0.07), "sockel_fuge": tone.darkened(0.35), "sockel_mass": Vector2(0.2, 0.1), "sockel_reihe": 0.5, "sockel_rau": 0.16})
		"mosaik":
			side.merge({"sockel_art": 1, "sockel1": tone, "sockel2": tone.darkened(0.22), "sockel_fuge": tone.darkened(0.45), "sockel_mass": Vector2(0.06, 0.06), "sockel_reihe": 0.0, "sockel_rau": 0.18})
	if base != "":
		side["sockel_h"] = float(look.get("base_h", 1.1))
	var out := {
		"floor": {"art": f[0], "farbe1": Color(f[1]), "farbe2": Color(f[2]), "fuge": Color(f[3]), "mass": f[4], "reihe": f[5], "schach": f[6], "rau": f[7]}, "wall": side,
		"ceil": {"art": 0, "farbe1": Color(look.get("ceil", "#d9ccb2")), "farbe2": Color(look.get("ceil", "#d9ccb2")).darkened(0.08)},
		"trim": Color(look.get("trim", String("#" + (tone if base != "" else wall).darkened(0.45).to_html(false))))}
	if look.has("accent"):
		var a := side.duplicate()
		a["farbe1"] = Color(look["accent"])
		a["farbe2"] = Color(look["accent"]).darkened(0.12)
		out["accent"] = a
	L.shell(out)


## Deckt einen Tisch: `at` Mitte der Platte, `size` Platte, `guests` Lage der Gäste zur Tischmitte (x, z), `kind` aus DISH.
static func lay(R: RoomLayout, at: Vector3, size: Vector2, guests: Array, kind: String) -> void:
	var q: Array = DISH[kind]
	var shift := R.rng.randi() % 7
	var beer: Array = ["koelsch", "koelsch_leer"]
	for i in guests.size():
		var g: Vector2 = guests[i]
		if R.rng.randf() < 0.14:
			continue
		var key: String = (q[0] as Array)[(i + shift) % (q[0] as Array).size()]
		var foot := ShopModels.size_of(key).size
		var r := maxf(foot.x, foot.z) * 0.5 + 0.025
		var p := Vector2(clampf(g.x, -size.x * 0.5 + r, size.x * 0.5 - r), clampf(g.y, -size.y * 0.5 + r, size.y * 0.5 - r))
		var yaw := atan2(g.x - p.x, g.y - p.y) if g.distance_to(p) > 0.05 else 0.0
		if beer.has(key):
			RoomKneipe._beer(R.m, at + Vector3(p.x, 0, p.y), R.rng, key == "koelsch")
		else:
			R.m.put(key, at + Vector3(p.x, 0, p.y), yaw + R.rng.randf_range(-0.12, 0.12), {"shadow": foot.x > 0.12})
		if not (q[2] as Array).is_empty() and foot.x > 0.12:
			var dir := Vector2(sin(yaw), cos(yaw))
			var c := p + Vector2(-dir.y, dir.x) * (r + 0.02) - dir * 0.10
			if absf(c.x) < size.x * 0.5 - 0.05 and absf(c.y) < size.y * 0.5 - 0.05:
				var glass: String = (q[2] as Array)[(i + shift) % (q[2] as Array).size()]
				if beer.has(glass):
					RoomKneipe._beer(R.m, at + Vector3(c.x, 0, c.y), R.rng, glass == "koelsch")
				else:
					R.m.put(glass, at + Vector3(c.x, 0, c.y), R.rng.randf() * TAU, {"shadow": false})
	# Mitte: neben die Teller, wo Platz ist
	var mid: Array = q[1]
	var m0: String = mid[shift % mid.size()]
	var off := Vector3.ZERO
	if size.x > 1.0:
		R.m.put(mid[(shift + 1) % mid.size()], at + Vector3(-size.x * 0.5 + 0.13, 0, 0.0) if guests.size() < 3 else at + Vector3(0.09, 0, 0.02), 0.2, {"shadow": false})
		off = Vector3(-0.11, 0, -0.02) if guests.size() > 2 else Vector3.ZERO
	elif guests.size() == 2 and size.x < 0.75:
		off = Vector3(0, 0, -size.y * 0.5 + 0.13) if absf((guests[0] as Vector2).x) > absf((guests[0] as Vector2).y) else Vector3(-size.x * 0.5 + 0.13, 0, 0)
	R.m.put(m0, at + off, R.rng.randf_range(-0.4, 0.4), {"shadow": false})


## Ein Tisch mit Stühlen in Möbelkoordinaten: `mid` Tischmitte am Boden, `guests` Stühle (x, z zur Mitte), der Stuhl schaut zur Mitte.
static func table(R: RoomLayout, mid: Vector3, set_: Dictionary, guests: Array) -> void:
	var key: String = set_["table"]
	var box := ShopModels.size_of(key).size
	var turn := float(set_.get("turn", 0.0))
	R.m.put(key, mid, turn, {"solid": true}.merged({"tint": set_["top"]} if set_.has("top") else {}))
	var size := Vector2(box.z, box.x) if absf(sin(turn)) > 0.7 else Vector2(box.x, box.z)
	var y := float(set_.get("y", box.y))
	if set_.has("cloth"):
		var cl: String = String(set_["cloth"]) + ("_lang" if box.x > 1.0 else ("_klein" if set_["cloth"] == "decke" else ""))
		R.m.put(cl, mid + Vector3(0, y, 0), turn, {"shadow": false}.merged({"tint": set_["cloth_c"]} if set_.has("cloth_c") else {}))
		y += 0.004
	for i in guests.size():
		var g: Vector2 = guests[i]
		var near := Vector2(clampf(g.x, -size.x * 0.5 + 0.2, size.x * 0.5 - 0.2), clampf(g.y, -size.y * 0.5 + 0.2, size.y * 0.5 - 0.2)) if size.x > 1.0 or size.y > 1.0 else Vector2.ZERO
		var yaw := atan2(near.x - g.x, near.y - g.y)
		var o := {"solid": true}
		if set_.has("seat"):
			o["tint"] = plush(set_["seat"])
		if String(set_.get("chair", "")) != "":
			var p := mid + Vector3(g.x, 0, g.y)
			R.m.put(set_["chair"], p, yaw + R.rng.randf_range(-0.14, 0.14), o)
			if not set_.get("high", false) and i < int(set_.get("sit", 9)):          # innen an der Wand setzt sich niemand hin
				R.seat(p, yaw)
	lay(R, mid + Vector3(0, y, 0), size, guests, String(set_.get("dish", "cafe")))


## Stuhlplätze um einen Tisch: abwechselnd auf den langen Seiten.
static func _around(size: Vector2, n: int) -> Array:
	var out := size.y * 0.5 + 0.17
	if size.x > 1.0:
		var dx := size.x * 0.25
		return [Vector2(-dx, -out), Vector2(dx, out), Vector2(dx, -out), Vector2(-dx, out)].slice(0, maxi(n, 2)) if n > 1 else [Vector2(0, out)]
	return [Vector2(-size.x * 0.5 - 0.17, 0), Vector2(size.x * 0.5 + 0.17, 0), Vector2(0, out), Vector2(0, -out)].slice(0, n)


## Tischgruppe mitten im Raum für `L.islands`. `set_`: table, chair, seat (Farbe), top (Farbe der Platte), cloth, cloth_c, dish.
static func island(set_: Dictionary, n := 2, opt := {}) -> Dictionary:
	var box := ShopModels.size_of(set_["table"]).size
	var guests := _around(Vector2(box.x, box.z), n)
	var wide := box.x + 0.04
	var deep := box.z + 0.04
	for g: Vector2 in guests:
		wide = maxf(wide, absf(g.x) * 2.0 + 0.5)
		deep = maxf(deep, absf(g.y) * 2.0 + 0.5)
	return RoomLayout.module(wide, deep, func(R: RoomLayout, _l: float) -> void:
		table(R, Vector3(0, 0, deep * 0.5), set_, guests), {"h": 1.1, "name": "tischgruppe", "aisle": 0.62, "ends": 0.6}.merged(opt, true))


## Tisch an der Wand: der kleine mit zwei Stühlen daneben, der lange ragt in den Raum.
static func at_wall(set_: Dictionary, opt := {}) -> Dictionary:
	var box := ShopModels.size_of(set_["table"]).size
	var s := set_.duplicate()
	var deep := box.z + 0.03
	var wide := box.x
	var guests: Array = []
	if box.x > 1.0:
		s["turn"] = PI * 0.5
		s["sit"] = 2
		deep = box.x + 0.03
		wide = box.z
		for z: float in [box.x * 0.27, -box.x * 0.2]:
			guests.append_array([Vector2(-wide * 0.5 - 0.17, z), Vector2(wide * 0.5 + 0.17, z)])
	else:
		guests = [Vector2(-wide * 0.5 - 0.17, 0.0), Vector2(wide * 0.5 + 0.17, 0.0)]
	return RoomLayout.module(wide + 0.86, deep, func(R: RoomLayout, _l: float) -> void:
		table(R, Vector3(0, 0, deep * 0.5 + 0.01), s, guests), {"h": 1.1, "front": 0.5, "name": "wandtisch"}.merged(opt, true))


## Bank an der Wand mit Tischen davor und Stühlen gegenüber. `bench`: nischenbank | nischenbank_kurz | bank_eckig. `chairs` = false: nur Bank und Tisch.
static func booth(bench: String, tint: Color, set_: Dictionary, opt := {}, chairs := true) -> Dictionary:
	var b := ShopModels.size_of(bench).size
	var box := ShopModels.size_of(set_["table"]).size
	var z0 := b.z - 0.06 + box.z * 0.5
	var deep := z0 + box.z * 0.5 + (0.42 if chairs else 0.02)
	var one := set_.duplicate()
	var guests: Array = [Vector2(0, box.z * 0.5 + 0.17)] if chairs else []
	return RoomLayout.module(maxf(b.x, box.x + 0.06), deep, func(R: RoomLayout, _l: float) -> void:
		R.m.put(bench, Vector3(0, 0, 0.004 - ShopModels.size_of(bench).position.z), 0.0, {"solid": true, "tint": plush(tint)})
		table(R, Vector3(R.rng.randf_range(-0.05, 0.05), 0, z0), one, guests), {"h": 1.15, "front": 0.5, "name": "bank", "run": Vector2i(1, 3)}.merged(opt, true))


## Tischgruppen in den Raum stellen: erst mit bequemen Gängen, dann enger, bis die Mitte nicht mehr leer ist.
static func fill_floor(L: RoomLayout, list: Array, n: int, wall := 0.6) -> int:
	var done := 0
	for gap: float in [0.66, 0.54, 0.46]:
		if done < n:
			done += L.islands(list.map(func(q: Dictionary) -> Dictionary: return q.merged({"aisle": gap, "ends": gap}, true)), {"n": n - done, "wall": minf(wall, gap)})
	return done


## Nur Einträge mit Gewicht: 0 heißt „gibt es hier nicht“ (der Baukasten nähme sie sonst als Letztes doch).
static func only(list: Array) -> Array:
	return list.filter(func(q: Dictionary) -> bool: return float(q.get("w", 1.0)) > 0.0)


static func has(L: RoomLayout, name: String) -> bool:
	return L.bodies.any(func(q: Array) -> bool: return String(q[3]) == name)


## Polsterfarbe: Die Bezüge haben selbst einen dunklen Ton, deshalb heller angegeben, als sie aussehen sollen.
static func plush(c: Color) -> Color:
	return Color(c.r * 2.1 + 0.12, c.g * 2.1 + 0.12, c.b * 2.1 + 0.12)


## Barhocker vor der Theke, wo weder die Kasse noch der Weg ist. Gibt zurück, wie viele stehen.
static func stools(L: RoomLayout, c: RoomLayout.Counter, key: String, most: int, tint := Color(0, 0, 0, 0), step := 0.62) -> int:
	if c == null:
		return 0
	var n := 0
	var lanes: Array = L.keep.filter(func(k: Array) -> bool: return is_equal_approx(float(k[2]), 1.95))
	var from := c.length * 0.5 - 0.34
	var x := -from
	while x <= from + 0.001 and n < most:
		var ok := absf(x - c.till_x) > 0.72
		for q: Array in c.cases:
			ok = ok and absf(x - float(q[0])) > float(q[1]) * 0.5 + 0.2
		var body := RoomLayout.strip(c.xf, x - 0.21, x + 0.21, 0.36, 0.80)
		var wide := RoomLayout.strip(c.xf, x - 0.24, x + 0.24, 0.36, 0.86)
		for k: Array in lanes + [L.keep[0]]:
			ok = ok and Geometry2D.intersect_polygons(wide, k[0]).is_empty()
		for k: Array in L.bodies:
			ok = ok and (String(k[3]) == "theke" or float(k[1]) > 1.0 or Geometry2D.intersect_polygons(wide, k[0]).is_empty())
		for p in body:
			ok = ok and Geometry2D.is_point_in_polygon(p, L.poly)
		if ok:
			L.bodies.append([body, 0.0, 0.9, "barhocker"])
			var o := {"solid": true}
			if tint.a > 0.0:
				o["tint"] = plush(tint)
			L.draw_at(c.xf * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0.59)), func(R: RoomLayout, _l: float) -> void:
				R.m.put(key, Vector3.ZERO, PI + R.rng.randf_range(-0.5, 0.5), o), 0.42, L.bodies.size() - 1)
			n += 1
			x += step
		else:
			x += 0.12
	return n


## Brett an der Wand mit Hockern davor, zum Essen im Stehen oder Sitzen.
static func wallbar(wood: Color, chair: String, tint: Color, dish: String, opt := {}) -> Dictionary:
	return RoomLayout.module(Vector2(1.2, 2.5), 0.78, func(R: RoomLayout, l: float) -> void:
		_bar_board(R, l, 0.0, wood, chair, tint, dish), {"h": 1.3, "front": 0.4, "max": 1, "w": 2.0, "name": "wandbrett"}.merged(opt, true))


## Dasselbe im Schaufenster (für `L.window`): Man sitzt mit dem Rücken zum Raum.
static func windowbar(wood: Color, chair: String, tint: Color, dish: String) -> Dictionary:
	return RoomLayout.module(Vector2(0.9, 2.6), 0.8, func(R: RoomLayout, l: float) -> void:
		R.m.push(Vector3.ZERO, PI)
		R.b.push(Vector3.ZERO, PI)
		_bar_board(R, l, 0.03, wood, chair, tint, dish)
		R.b.pop()
		R.m.pop(), {"h": 1.05, "name": "fensterbrett"})


## Fensterbrett mit Kleinigkeiten (für `L.window`).
static func sill(wood: Color, things: Array) -> Dictionary:
	return RoomLayout.module(Vector2(0.6, 2.6), 0.36, func(R: RoomLayout, l: float) -> void:
		var top := clampf(float(R.plan["sill"]) + 0.02, 0.3, 0.7)
		R.b.box(Vector3(l, 0.035, 0.32), Vector3(0, top - 0.018, -0.17), wood)
		for s: float in [-1.0, 1.0]:
			R.b.box(Vector3(0.04, top - 0.035, 0.28), Vector3(s * (l * 0.5 - 0.08), (top - 0.035) * 0.5, -0.17), wood.darkened(0.25))
		var n := maxi(int(l / 0.38), 2)
		for i in n:
			var x := (float(i) - float(n - 1) * 0.5) * (l - 0.28) / maxf(float(n) - 1.0, 1.0)
			R.m.put(things[(i + R.style) % things.size()], Vector3(x, top, -0.17), PI + R.rng.randf_range(-0.5, 0.5)), {"h": 1.05, "name": "fensterbrett"})


static func _bar_board(R: RoomLayout, l: float, z: float, wood: Color, chair: String, tint: Color, dish: String) -> void:
	var y := 1.0
	R.b.box(Vector3(l, 0.04, 0.36), Vector3(0, y - 0.02, z + 0.18), wood)
	for s: float in [-1.0, 1.0]:
		R.b.box(Vector3(0.045, y - 0.04, 0.3), Vector3(s * (l * 0.5 - 0.06), (y - 0.04) * 0.5, z + 0.17), wood.darkened(0.3))
	R.b.solid(Vector3(l, y, 0.36), Vector3(0, y * 0.5, z + 0.18))
	var n := maxi(int(l / 0.6), 1)
	var guests: Array = []
	for i in n:
		var x := (float(i) - float(n - 1) * 0.5) * 0.58
		guests.append(Vector2(x, 0.3))
		var o := {"solid": true}
		if tint.a > 0.0:
			o["tint"] = plush(tint)
		R.m.put(chair, Vector3(x, 0, z + 0.55), PI + R.rng.randf_range(-0.6, 0.6), o)
	lay(R, Vector3(0, y, z + 0.18), Vector2(l - 0.1, 0.34), guests, dish)


## Ware auf der Theke als Eintrag für `Counter.items`: das Modell und davor ein Warenfach.
static func goods(key: String, ware: int, z := 0.14, opt := {}) -> Dictionary:
	var size := ShopModels.size_of(key).size
	return {"key": key, "w": maxf(size.x, 0.34), "z": 0.0, "draw": func(R: RoomLayout, _l: float) -> void:
		R.m.put(key, Vector3(0, 0, z), R.rng.randf_range(-0.06, 0.06), opt)
		var at := R.m.at()
		RoomProps2.station(R.stations, at * Vector3(0, -ShopModels.TOP, 0), at.basis.get_euler().y, 0.42, maxf(size.x, 0.42), 0.35, ware, 1.06)}


## Kühlschrank mit Getränken als Warenfach.
static func fridge(L: RoomLayout, ware: int, opt := {}) -> Dictionary:
	return L.piece("kuehlschrank_getraenke" if L.style % 2 == 0 else "kuehlschrank_getraenke_b", {"ware": ware, "look": 0.7, "sh": 1.4, "front": 0.75, "must": true, "max": 1, "name": "kuehlschrank"}.merged(opt, true))


## Bilder und Kleinigkeiten für die Wände, je Laden andere.
static func pictures(L: RoomLayout, big: Array, n := 6, small := true) -> void:
	var v := L.style
	var list: Array = []
	for key: String in big:
		var tall := ShopModels.size_of(key).size.y
		list.append(L.piece(key, {"at": 1.75 if tall < 1.0 else 1.6, "max": 1, "w": 3.0}))
	if small:
		for i in 3:
			list.append(L.piece("bild_%d" % ((v * 3 + i * 3) % 8), {"at": 1.72, "max": 1}))
		list.append(L.piece("uhr_%d" % (v % 4), {"at": 2.2, "max": 1, "w": 1.4}))
		list.append(L.piece("plakat_%02d" % ((v * 5 + 2) % 12), {"at": 1.72, "max": 1, "w": 0.7}))
	L.hang(list, n)


# ---------------------------------------------------------------- das Restaurant selbst

const STYLES := {      # je Stil: Farbwelten [Boden, Wand, Akzentwand, Sockel, Sockelfarbe, Theke, Verkleidung, Platte, Polster, Decke]
	"brauhaus": [["diele", "#cdb384", "", "holz", "#5e3b24", "#6b4228", "holz", "nuss", "#7a5232", "#a08c68"], ["klinker", "#c9b48c", "#5c6b46", "holz", "#4a3322", "#5a3a24", "holz", "holz", "#5c6b46", "#b8a47e"],
		["stein", "#d4c19a", "", "holz", "#6f4a2c", "#7a5230", "latten", "holz", "#8a3f30", "#c2b08a"], ["parkett", "#b89a70", "#7a3a2c", "holz", "#4e2f20", "#5a3524", "holz", "nuss", "#8a3a2e", "#9a8460"], ["diele_quer", "#d6c8a6", "#456070", "holz", "#456070", "#456070", "holz", "nuss", "#4f7084", "#c9ba98"]],
	"italien": [["terrakotta", "#e2c48e", "#a8492f", "", "", "#8a4a2e", "holz", "marmor", "#8f3a2a", "#e0d2b0"], ["schach_gruen", "#ddcfa8", "#5a6f48", "holz", "#5a6f48", "#5a6f48", "holz", "marmor", "#6a8054", "#e4dabf"],
		["klinker", "#d8a878", "", "", "", "#7a4a2c", "latten", "holz", "#a0522d", "#d9c49c"], ["fliese", "#e8dcc0", "#3f6f86", "mosaik", "#4a7f96", "#3f6f86", "kachel", "marmor", "#3f7f9a", "#ebe2cc"]],
	"modern": [["zement", "#8d9490", "#2f3c40", "", "", "#33383a", "latten", "dunkel", "#c07a3a", "#4a4c4c"], ["eiche", "#c9c1b0", "#4f5f52", "", "", "#4f5f52", "latten", "stein", "#7f9a7c", "#d8d0c0"],
		["terrazzo_dunkel", "#6f5a62", "#4a2f3c", "", "", "#4a2f3c", "lack", "dunkel", "#8a4460", "#3f383c"], ["schiefer", "#d2cabb", "#b5673a", "", "", "#8a5636", "latten", "stein", "#b5673a", "#cfc7b6"], ["terrazzo", "#b7c2bd", "#24505a", "", "", "#24505a", "lack", "marmor", "#2f7f8c", "#dfe0d8"]],
	"bistro": [["schach", "#d9cba6", "#7a2f2c", "holz", "#5a2c26", "#6b2f28", "holz", "marmor", "#a03a34", "#e0d4b4"], ["sechs", "#b9c4b2", "", "metro", "#e0dac8", "#3f6654", "holz", "marmor", "#3f7f66", "#e2dcca"],
		["parkett", "#cbb089", "#34465c", "holz", "#34465c", "#34465c", "holz", "marmor", "#3f5f8c", "#d9cba8"], ["schach_rot", "#dcc7a0", "", "holz", "#7a4a30", "#8a5a34", "holz", "stahl", "#8f4a2c", "#d4c49e"]],
	"garten": [["eiche", "#d5dac6", "#5f7f5a", "", "", "#6f8a62", "latten", "holz", "#7fa074", "#e4e2d2"], ["terrazzo", "#e2d2b8", "#c2885a", "", "", "#a8744a", "latten", "holz", "#c98a5a", "#ece2ce"], ["stein", "#bcc7b4", "", "holz", "#5a6b52", "#5a6b52", "holz", "holz", "#8a9a5c", "#d8dac8"], ["diele", "#d8cba8", "#40604f", "", "", "#40604f", "latten", "nuss", "#5f8f74", "#dfd5b8"]],
	"asien": [["schiefer", "#b98a68", "#2c3338", "holz", "#2f2622", "#3a2c24", "latten", "dunkel", "#a8462f", "#3a322c"]], "mexiko": [["terrakotta", "#e0a94e", "#2f8a8c", "", "", "#c2562f", "kachel", "holz", "#2f8a8c", "#dcc48c"], ["klinker", "#d98a5a", "#3f6f4a", "mosaik", "#d8a83a", "#3f6f4a", "kachel", "holz", "#c8483a", "#e0c48c"]],
	"levante": [["schach_gruen", "#d9b98a", "#7a2f44", "mosaik", "#2f7a78", "#6b3a24", "latten", "marmor", "#8f3350", "#c9ab7a"]]}


static func style_of(title: String, v: int) -> String:
	var t := title.to_lower()
	for q: Array in [["brauhaus", ["gasthaus", "stube", "wirtschaft"]], ["asien", ["korea"]], ["mexiko", ["taqueria", "cantina"]], ["levante", ["levante"]]]:
		for w: String in q[1]:
			if t.contains(w):
				return q[0]
	return ["italien", "modern", "bistro", "garten", "modern", "bistro", "italien"][v % 7]


## Restaurant in acht Stilen (Gasthaus, italienisch, modern, Bistro, Garten, koreanisch, mexikanisch, levantinisch). Warenfächer auf der Theke:
## 0 Tagesgericht, 1 Suppe, 2 Limonade.
static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.35, 0.55), Vector3(6.5, 9.0, 3.0))
	var v := L.style
	var kind := style_of(title, v)
	var looks: Array = STYLES[kind]
	var k: Array = looks[(v / 2 + v / 7) % looks.size()]
	var front := Color(k[5])
	var cloth := Color(k[8])
	var wood: Color = [Color("#7a5236"), Color("#5a3a26"), Color("#a07a50")][v % 3]
	var look := {"floor": k[0], "wall": k[1], "base": k[3], "base_c": k[4] if k[4] != "" else "#7a5236", "base_h": [1.1, 1.35, 0.95][v % 3], "ceil": k[9], "fat": 0.25}
	if k[2] != "":
		look["accent"] = k[2]
	shell(L, look)
	var small_room := L.area() < 34.0
	var c := L.counter({"len": Vector2(1.7, 2.8 if small_room else 3.4), "back": 0.7 if L.w > 3.5 else 0.36, "face": k[6], "front": front, "top": k[7], "aisle": 0.95 if L.w > 3.5 else 0.8, "leg": v % 4 == 2, "till": "kasse_alt" if kind == "brauhaus" and v % 2 == 0 else "kasse",
		"where": {"hinten": 2.6, "seite": 2.4, "schraeg": 0.8, "quer": 0.8}})
	if c != null:
		RoomImbiss.line(L, c, {"brauhaus": ["herd", "brett", "spuele"], "italien": ["steinofen" if v % 2 == 0 and L.w > 3.6 else "herd", "kartons" if v % 2 == 0 else "brett", "spuele"], "asien": ["wok", "dampf", "spuele"], "mexiko": ["platte", "herd", "spuele"], "levante": ["rost", "messer", "spuele"]}.get(kind, ["herd", "spuele", "brett"]))
		c.items([goods({"brauhaus": "teller_braten", "italien": "teller_nudeln", "asien": "teller_sushi", "mexiko": "teller_salat"}.get(kind, "teller_schnitzel" if v % 2 == 0 else "teller_salat"), 0, 0.12), goods("teller_suppe", 1, 0.12), goods("flasche_limo_a" if v % 2 == 0 else "flasche_limo_b", 2, 0.2)])
		c.items([{"key": "zapfsaeule" if kind != "brauhaus" else "zapfanlage", "z": 0.05} if c.length > 2.4 else {"key": "servietten", "z": 0.2}, {"key": "reserviert", "z": 0.22}, {"key": "strauss_vase", "z": 0.05}, {"key": "speisekarte", "z": 0.2}, {"key": "teller_stapel", "z": -0.1}], 3)
		c.lamps({"brauhaus": "lampe_schirm", "italien": "lampe_korb", "modern": "lampe_schirm", "bistro": "lampe_kugel", "asien": "lampe_laterne"}.get(kind, "lampe_birne"), 2, Color(1.0, 0.8, 0.55), 1.1, 4.6, {"tint": front} if kind in ["brauhaus", "modern"] else {})
	L.sign(title, front.darkened(0.4).lerp(accent, 0.12), Color(0.98, 0.92, 0.78), "holz" if v % 3 != 1 else "blech", 2.2)
	if c != null:
		c.back([L.piece({"brauhaus": "gtafel_brauhaus", "italien": "gtafel_tageskarte"}.get(kind, "gtafel_tageskarte"), {"at": 1.4, "max": 1, "w": 2.0}), L.mod(1.2, 0.25, func(R: RoomLayout, _l: float) -> void:
			for y: float in [1.3, 1.7]:
				R.m.put("wandbord_dunkel" if v % 2 == 0 else "wandbord", Vector3(0, y, 0.003))
				R.m.put("teller_stapel", Vector3(-0.35, y, 0.12), 0.2, {"scale": 0.8})
				for i in 3:
					R.m.put(["flasche_wein_rot", "weinglas_leer", "flasche_wein_weiss"][i], Vector3(-0.05 + i * 0.12, y, 0.12), i * 0.7)
				R.m.put("menage", Vector3(0.42, y, 0.12), 0.3), {"y": 1.1, "h": 2.05, "max": 2, "name": "bord"})])
	# Tische: Formen, Tücher und Stühle wechseln unabhängig vom Stil
	var chair: String = {"brauhaus": ["stuhl_holz", "stuhl_holz", "stuhl_kaffeehaus"], "italien": ["stuhl_holz", "stuhl_kaffeehaus", "stuhl_polster"], "modern": ["stuhl_polster", "stuhl_schale", "stuhl_polster"], "bistro": ["stuhl_kaffeehaus", "stuhl_kaffeehaus", "stuhl_bistro"],
		"garten": ["stuhl_bistro", "stuhl_holz", "stuhl_schale"], "asien": ["hocker"], "mexiko": ["stuhl_holz", "stuhl_bistro"], "levante": ["stuhl_polster"]}[kind][(v / 3) % (1 if kind in ["asien", "levante"] else (2 if kind == "mexiko" else 3))]
	var dish: String = {"brauhaus": "brauhaus", "italien": "pasta" if v % 2 == 1 else "pizza", "asien": "asia"}.get(kind, "gedeck")
	var small := {"table": {"brauhaus": "tisch_wirt", "bistro": "tisch_marmor", "italien": "tisch_schmal", "garten": ["tisch_rund", "tisch_schmal"][v % 2]}.get(kind, "tisch_schmal"), "chair": chair, "dish": dish}
	var big := {"table": "tisch_lang" if v % 2 == 0 else "tisch_holz", "chair": chair, "dish": dish}
	if chair in ["stuhl_polster", "stuhl_schale"]:
		small["seat"] = cloth
		big["seat"] = cloth
	if small["table"] == "tisch_schmal":
		small["top"] = [Color("#8a5a34"), Color("#4a3226"), Color("#c39a68"), Color("#d8d2c4")][(v / 2) % 4]
	if kind == "italien" or (kind == "brauhaus" and v % 3 == 0) or (kind == "bistro" and v % 4 == 1):
		var check := kind == "italien" and v % 3 != 2
		big["cloth"] = "decke_karo" if check else "decke"
		if small["table"] in ["tisch_schmal", "tisch_wirt"]:
			small["table"] = "tisch_schmal"
			small["top"] = wood
			small["cloth"] = big["cloth"]
		if not check:
			for q: Dictionary in [small, big]:
				q["cloth_c"] = Color("#f2ead8") if v % 2 == 0 else cloth.lightened(0.55)
		big["table"] = "tisch_lang"
	var bench: String = {"brauhaus": "bank_eckig", "bistro": "nischenbank", "modern": "nischenbank"}.get(kind, ["nischenbank_kurz", "nischenbank", "bank_eckig"][v % 3])
	var list: Array = [booth(bench, cloth, small, {"must": true, "max": 5, "w": 3.0 if v % 2 == 0 else 1.8}), at_wall(small, {"max": 4, "w": 2.0}), at_wall(big, {"max": 2, "w": 2.0 if v % 2 == 1 else 0.8, "must": L.area() > 48.0, "name": "wandtisch_gross"})]
	match kind:
		"brauhaus":
			list.append_array([L.piece("kachelofen", {"must": v % 3 != 1 and not small_room, "max": 1, "w": 0.5, "front": 0.5, "tint": plush([Color("#4f7a5a"), Color("#8a4a34"), Color("#5a7486"), Color("#b09a6a")][(v / 2) % 4])}), L.piece("fass", {"max": 1, "w": 1.0, "front": 0.2})])
		"italien":
			list.append_array([L.piece("weinregal_rauten" if v % 2 == 0 else "weinregal", {"must": true, "max": 1, "front": 0.3}), L.piece("feinkostregal", {"max": 1, "w": 0.8, "front": 0.3})])
		"modern":
			list.append_array([L.piece("raumteiler", {"max": 1, "w": 0.7, "front": 0.0}), L.piece("weinregal", {"max": 1, "w": 1.2, "front": 0.3, "must": v % 4 == 1}), L.piece("pflanze_bogenhanf", {"max": 2, "w": 1.0, "front": 0.0})])
		"bistro":
			list.append_array([L.piece("spiegel_gross", {"max": 2, "w": 1.0, "front": 0.0}), L.piece("zeitungsstaender", {"max": 1, "w": 0.7})])
		"garten":
			list.append_array([L.piece("pflanze_palme", {"max": 2, "w": 1.6, "front": 0.0, "scale": 0.9, "must": true}), L.piece("pflanze_gross", {"max": 1, "w": 1.0, "front": 0.0, "scale": 0.8}), L.piece("pflanze_bogenhanf", {"max": 3, "w": 1.4, "front": 0.0})])
		"asien":
			list.append_array([L.piece("aquarium", {"must": true, "max": 1, "front": 0.4}), L.piece("raumteiler", {"max": 2, "w": 1.6, "front": 0.0})])
		_:
			list.append_array([L.piece("pflanze_kaktus" if kind == "mexiko" and ShopModels.size_of("pflanze_kaktus").size.y > 0.6 else "pflanze_palme", {"max": 2, "w": 1.2, "front": 0.0, "scale": 0.9}), L.piece("raumteiler", {"max": 1, "w": 1.0 if kind == "levante" else 0.0, "front": 0.0})])
	list.append_array([L.piece("garderobe", {"at": 1.72, "max": 1, "w": 0.9}), L.piece("pflanze_gummibaum", {"max": 2, "w": 0.6, "front": 0.0}), L.piece("schirmstaender", {"max": 1, "w": 0.3, "front": 0.0}),
		L.mod(1.02, 0.5, func(R: RoomLayout, _l: float) -> void:                                        # Anrichte mit Tellern und Gläsern
			R.m.put("cafe_buffet", Vector3(0, 0, 0.005), 0.0, {"tint": front.lightened(0.05), "solid": true})
			R.m.put("teller_stapel", Vector3(-0.3, 0.91, 0.24))
			R.m.put("wasserkaraffe", Vector3(-0.02, 0.91, 0.24))
			for i in 4:
				R.m.put("wasserglas", Vector3(0.16 + 0.09 * (i % 2), 0.91, 0.18 + 0.1 * (i / 2)))
			R.m.put("strauss_vase", Vector3(0.38, 0.91, 0.24), 1.0), {"max": 1, "w": 1.2, "h": 1.4, "front": 0.3, "name": "anrichte"})])
	L.walls_with(only(list), {"gap": 0.12, "share": 0.95})
	fill_floor(L, [island(big, 4, {"w": 2.4 if v % 3 != 1 else 0.9}), island(small, 2, {"w": 1.6}), island(small, 4 if v % 2 == 0 else 3, {"w": 1.0})], clampi(int(L.area() / 6.0), 3, 9))
	L.window([sill(wood, {"italien": ["flasche_wein_rot", "pflanze_klein", "glas_gurken", "flasche_wein_weiss", "tomate"], "brauhaus": ["pflanze_klein", "kerze", "pokal", "kranz"], "mexiko": ["pflanze_kaktus", "glas_gurken", "zitrone", "pflanze_kaktus"],
		"asien": ["teekanne", "pflanze_klein", "winkekatze"], "garten": ["pflanze_klein", "pflanze_kaktus", "strauss_vase", "pflanze_klein"]}.get(kind, ["flasche_wein_weiss", "windlicht", "strauss_vase", "pflanze_klein"]))])
	pictures(L, {"brauhaus": [["wandbild_hopfen"], ["wandbild_fluss", "kreide_kneipe"], ["wandbild_berge"]][v % 3], "italien": ["wandbild_zitronen", "wandbild_fluss"], "modern": [["wandbild_formen", "wandbild_nacht"], ["wandbild_wellen"]][v % 2], "bistro": [["wandspiegel", "gtafel_tageskarte"], ["wandspiegel", "wandbild_formen"]][v % 2],
		"garten": ["wandbild_berge", "wandbild_zitronen"], "asien": ["wandbild_wellen", "wandbild_bambus"], "mexiko": ["wandbild_zitronen", "wandbild_formen"]}.get(kind, ["wandbild_nacht"]), 8)
	var lamp: String = {"brauhaus": ["lampe_schirm", "lampe_billard", "lampe_birne"][v % 3], "italien": ["lampe_korb", "lampe_schirm"][v % 2], "modern": ["lampe_schirm", "lampe_kugel", "lampe_birne"][(v / 2) % 3], "bistro": "lampe_kugel", "garten": ["lampe_korb", "lampe_birne"][v % 2], "asien": "lampe_laterne", "mexiko": "lampe_korb"}.get(kind, "lampe_laterne")
	L.lamps({"key": lamp, "n": 4, "more": 3, "each": 7.0, "color": Color(1.0, 0.79, 0.52), "energy": 1.35, "reach": 5.4,
		"opt": {"shadow": false}.merged({"tint": front} if lamp == "lampe_schirm" else ({"tint": Color("#d9772c")} if lamp == "lampe_laterne" else {}))})
	return L.finish()
