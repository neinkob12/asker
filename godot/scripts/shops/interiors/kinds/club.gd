class_name RoomClub
extends RefCounted
## Club (Auftrag 67, docs/laeden-innen.md): dunkler Raum mit farbigem Licht, Tanzfläche aus Leuchtfeldern unter der Discokugel, DJ-Pult zwischen Boxentürmen, Bar mit
## leuchtendem Regal, Sitznischen am Rand. Der Name entscheidet: Bühne (Podest, Vorhanglicht), Tanzhaus (Parkett, Kugeln, warm), Musikbar (klein, Sofas),
## Club (Neon). Warenfächer auf der Theke: 0 Kölsch, 1 Mate, 2 Wasser.

@warning_ignore_start("integer_division")

const LOOKS := [        # Boden, Wand, Akzentwand, Theke, Verkleidung, Polster, Licht 1, Licht 2, Licht 3
	["schwarz", "#2c2638", "#4a2458", "#2a2236", "lack", "#6a2f7a", "#ff4fa8", "#5a6cff", "#b45aff"], ["terrazzo_dunkel", "#22343a", "#1c4c50", "#1c3034", "latten", "#1f6a6c", "#3fe0d0", "#ff8a4a", "#4a9cff"],
	["schiefer", "#3a2422", "#6a2420", "#2c1c1a", "stahl", "#8a2a24", "#ff4a3a", "#ff9a3a", "#ff4f8a"], ["zement", "#2e3338", "#22303c", "#2a2e32", "stahl", "#3a4a5a", "#6ab0ff", "#c8e0ff", "#5a7aff"],
	["schwarz", "#26332a", "#1f4a34", "#1e2a22", "lack", "#2f6a48", "#5aff9a", "#c8ff5a", "#3fc0ff"], ["parkett", "#4a3024", "#6a3a20", "#3a2418", "holz", "#8a4a24", "#ffb04a", "#ff6a3a", "#ffd88a"]]


static func style_of(title: String) -> String:
	var t := title.to_lower()
	return "buehne" if t.contains("bühne") else ("tanz" if t.contains("tanz") else ("musik" if t.contains("musik") else "club"))


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, 0.5, Vector3(8.0, 10.0, 3.2))
	var v := L.style
	var kind := style_of(title)
	var k: Array = LOOKS[5 if kind == "tanz" and v % 2 == 0 else (v + v / 6) % LOOKS.size()]
	var front := Color(k[3])
	var cloth := Color(k[5])
	var hues: Array = [Color(k[6]), Color(k[7]), Color(k[8])]
	RoomRestaurant.shell(L, {"floor": k[0], "wall": k[1], "accent": k[2], "base": "holz" if k[4] == "holz" or v % 3 == 1 else "", "base_c": "#" + front.lightened(0.05).to_html(false), "base_h": 1.2, "ceil": "#1c1a1e", "fat": 0.3, "trim": "#121114"})
	var c := L.counter({"len": Vector2(2.4, 4.6), "back": 0.4, "face": k[4], "front": front, "top": ["dunkel", "stahl", "nuss"][v % 3], "leg": v % 3 == 0 and minf(L.w, L.d) > 6.0, "aisle": 0.92, "where": {"hinten": 1.2, "seite": 3.4, "schraeg": 1.0, "quer": 1.0}})
	if c != null:
		c.items([RoomRestaurant.goods("kranz", 0, 0.1), RoomRestaurant.goods("flasche_mate", 1, 0.2), RoomRestaurant.goods("flasche_wasser", 2, 0.2)])
		c.items([{"key": "zapfsaeule", "z": 0.05}, {"key": "drink_a", "z": 0.2}, {"key": "barwerkzeug", "z": -0.1}, {"key": "drink_c", "z": 0.18}, {"key": "windlicht", "z": 0.2, "opt": {"tint": hues[1]}}, {"key": "servietten", "z": 0.2}], 5)
		RoomKneipe.back_bar(L, c, "barregal" if kind != "tanz" else "barregal_holz", (hues[0] as Color).lightened(0.25))
		RoomRestaurant.stools(L, c, "barhocker_polster" if v % 3 != 1 else "barhocker", 5, cloth)
		RoomKit.lamp(root, c.spot_root(0.0, -0.33 - c.stand * 0.5, 1.6), (hues[0] as Color).lerp(Color(1, 0.8, 0.6), 0.4), 1.0, 3.6)
		c.lamps("lampe_birne", 2, Color(1.0, 0.75, 0.5), 0.8, 3.8)
	L.sign(title, front.darkened(0.35).lerp(accent, 0.1), (hues[0] as Color).lightened(0.55), "blech", 2.4)
	# DJ an der Wand, die am weitesten von der Tür liegt: Podest, Pult, Boxen; der Platz dahinter bleibt frei
	for wide: float in [4.3, 3.1, 1.9]:
		if RoomRestaurant.has(L, "dj"):
			break
		L.missing.erase("dj")
		L.walls_with([_booth(L, wide, hues, kind)], {"share": 0.0})
	var floor_c := _dance(L)                                   # Mitte und Größe der Tanzfläche: dort steht nichts
	var low := {"table": ["tisch_rund", "tisch_schmal", "tisch_marmor"][v % 3], "chair": "stuhl_polster", "seat": cloth, "top": front.lightened(0.2), "dish": "bar"}
	if low["table"] != "tisch_schmal":
		low.erase("top")
	var high := {"table": "stehtisch" if v % 2 == 0 else "fass_tisch", "chair": "barhocker_polster", "seat": cloth, "dish": "bar", "high": true}
	var bare := {"table": "stehtisch" if v % 2 == 0 else "fass_tisch", "chair": "", "dish": "bar", "high": true}
	L.walls_with(RoomRestaurant.only([RoomRestaurant.booth(["nischenbank", "nischenbank_kurz"][v % 2], cloth, low, {"must": true, "max": 5, "w": 2.6}),
		L.mod(1.62, 1.35, func(R: RoomLayout, _l: float) -> void:
			R.m.put("sofa", Vector3(0, 0, 0.42), 0.0, {"solid": true, "tint": RoomRestaurant.plush(cloth)})
			R.m.put("couchtisch", Vector3(0, 0, 1.08), 0.0, {"solid": true})
			RoomRestaurant.lay(R, Vector3(0, ShopModels.size_of("couchtisch").end.y, 1.08), Vector2(0.7, 0.42), [Vector2(-0.2, -0.3), Vector2(0.2, -0.3)], "bar"), {"max": 3 if kind == "musik" else 1, "w": 2.0 if kind == "musik" else 1.0, "h": 1.0, "front": 0.4, "name": "sofa"}),
		RoomRestaurant.wallbar(front.lightened(0.15), "barhocker_polster", cloth, "bar", {"w": 1.6}), RoomRestaurant.at_wall(high, {"max": 2, "w": 1.2}), L.piece("garderobe", {"at": 1.72, "max": 3, "w": 1.4, "run": Vector2i(1, 2), "near": L.door}),
		L.mod(0.2, 0.06, func(R: RoomLayout, _l: float) -> void: R.m.put("leuchtstab", Vector3(0, 0.75, 0.003), 0.0, {"tint": hues[R.rng.randi() % 3]}), {"y": 0.7, "h": 2.3, "max": 8, "w": 2.2, "run": Vector2i(1, 3), "front": 0.0, "name": "leuchtstab"}),
		L.piece("boxenturm", {"max": 1, "w": 0.7, "front": 0.2}), L.piece("spielautomat", {"max": 1, "w": 0.2}), L.piece("pflanze_bogenhanf", {"max": 1, "w": 0.3, "front": 0.0})]), {"gap": 0.14, "share": 0.92})
	RoomRestaurant.fill_floor(L, [RoomRestaurant.island(high, 2), RoomRestaurant.island(bare, 0, {"w": 1.4})], clampi(int(L.area() / 12.0), 2, 6))
	RoomRestaurant.pictures(L, [["neon_blitz", "gtafel_club"], ["neon_herz", "wandbild_nacht"], ["gtafel_club", "neon_glas"], ["wandbild_formen", "neon_blitz"]][v % 4], 5, false)
	L.hang([L.piece("plakat_%02d" % ((v * 5 + 2) % 12), {"at": 1.7, "max": 1}), L.piece("plakat_%02d" % ((v * 5 + 6) % 12), {"at": 1.7, "max": 1})], 2)
	_light(L, floor_c, hues, kind)
	return L.finish()


## DJ-Platz: Pult vorn, dahinter ein Meter für den DJ auf dem Podest, Boxentürme daneben, wenn es breit genug ist.
static func _booth(L: RoomLayout, wide: float, hues: Array, kind: String) -> Dictionary:
	return L.mod(wide, 1.62, func(R: RoomLayout, _l: float) -> void:
		var n := 1 if wide < 2.9 else (2 if wide < 4.0 else 3)
		var lift := 0.0
		if kind == "buehne" or n > 2:
			for i in n:
				R.m.put("podest", Vector3((i - (n - 1) * 0.5) * 1.4, 0, 0.56), 0.0, {"solid": true})
			lift = 0.0
		R.m.put("dj_pult", Vector3(0, 0, 1.24), 0.0, {"solid": true})
		for s: float in ([-1.0, 1.0] if wide > 3.0 else []):
			R.m.put("boxenturm", Vector3(s * (wide * 0.5 - 0.33), 0.137 if kind == "buehne" or n > 2 else 0.0, 0.03), 0.0, {"solid": true})
			R.m.put("leuchtstab", Vector3(s * 0.92, 0.95, 0.003), 0.0, {"tint": hues[1]})
		for i in 3:
			R.m.put("leuchtstab", Vector3((i - 1) * 0.42, 0.95 + lift, 0.003), 0.0, {"tint": hues[i]})
		R.m.put("strahler_vier", Vector3(0, R.h, 0.75), 0.0)
		RoomKit.lamp(R.root, R.m.at() * Vector3(0, 2.3, 1.0), hues[1], 1.3, 4.6), {"must": true, "max": 1, "h": 2.6, "front": 0.9, "name": "dj", "far": L.door})


## Tanzfläche: die freieste Stelle im Raum, so groß wie möglich. Sie bleibt frei von Möbeln. Gibt Mitte (x, y = z) und Radius (z) zurück.
static func _dance(L: RoomLayout) -> Vector3:
	var best := -INF
	var at := Vector2.ZERO
	var dj := Vector2.ZERO
	for q: Array in L.bodies:
		if String(q[3]) == "dj":
			for p: Vector2 in q[0]:
				dj += p / float((q[0] as PackedVector2Array).size())
	var size := 0.0
	var x := -L.w * 0.5 + 0.8
	while x < L.w * 0.5 - 0.7:
		var z := -L.d * 0.5 + 0.8
		while z < L.d * 0.5 - 1.2:
			var p := Vector2(x, z)
			if Geometry2D.is_point_in_polygon(p, L.poly):
				var free := L.clearance(p)
				var r := free - p.distance_to(dj) * 0.09          # gern vor dem DJ
				if r > best:
					best = r
					size = free
					at = p
			z += 0.25
		x += 0.25
	best = clampf(size - 0.25, 0.75, 1.75)
	L.keep.append([PackedVector2Array([at + Vector2(-best, -best), at + Vector2(best, -best), at + Vector2(best, best), at + Vector2(-best, best)]), 0.0, 1.9])
	return Vector3(at.x, at.y, best)


## Leuchtfelder im Boden, Discokugel, Scheinwerfer an der Decke und drei farbige Lichter, dazu ein warmes, damit man sich noch sieht.
static func _light(L: RoomLayout, f: Vector3, hues: Array, kind: String) -> void:
	var mat := Geometry2D.offset_polygon(L.keep[0][0], 0.1)[0]
	var n := maxi(3, int(f.z * 2.0 / 0.5))
	for ix in n:
		for iz in n:
			var p := Vector2(f.x, f.y) + Vector2(ix - (n - 1) * 0.5, iz - (n - 1) * 0.5) * 0.5
			if not Geometry2D.is_point_in_polygon(p, L.poly) or L._wall_gap(p) < 0.27 or Geometry2D.is_point_in_polygon(p, mat) or L.bodies.any(func(q: Array) -> bool: return float(q[1]) < 0.3 and Geometry2D.is_point_in_polygon(p, q[0])):
				continue
			var hue: Color = hues[(ix * 2 + iz * 3 + L.style) % 3]
			var on := (ix + iz) % 2 == 0
			if kind == "tanz":                                      # Parkett statt Leuchtfeldern
				L.b.box(Vector3(0.492, 0.012, 0.492), Vector3(p.x, RoomRestaurant.FLOOR_Y + 0.004, p.y), Color("#a8743f") if on else Color("#7a4e2a"), 0.0, false)
			else:
				L.b.box(Vector3(0.48, 0.014, 0.48), Vector3(p.x, RoomRestaurant.FLOOR_Y + 0.005, p.y), hue if on else hue.darkened(0.75), 0.42 if on else 0.08, false)
	L.m.put("discokugel", Vector3(f.x, L.h, f.y), 0.0, {"spin": 0.25})
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var p := Vector2(f.x, f.y) + Vector2(cos(a), sin(a)) * (f.z + 0.25)
		if Geometry2D.is_point_in_polygon(p, L.poly) and L._wall_gap(p) > 0.2:
			L.m.put("strahler_kopf", Vector3(p.x, L.h, p.y), a, {"tint": hues[i % 3]})
		var g := Vector2(f.x, f.y) + Vector2(cos(a + 0.6), sin(a + 0.6)) * f.z * 0.6
		L.spots.append({"pos": Vector3(g.x, 0, g.y), "yaw": atan2(f.x - g.x, f.y - g.y), "act": "browse"})
	RoomKit.lamp(L.root, Vector3(f.x, 2.2, f.y), hues[0], 1.8, 6.0)
	L.lamps({"key": "strahler_kopf" if kind == "club" else "lampe_kugel", "n": 3, "more": 1, "each": 12.0, "color": (hues[2] as Color).lerp(Color(1.0, 0.8, 0.62), 0.55 if kind != "tanz" else 0.85), "energy": 1.25, "reach": 6.5, "opt": {"tint": hues[2]} if kind == "club" else {}})
