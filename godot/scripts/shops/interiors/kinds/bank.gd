class_name RoomBank
extends RefCounted
## Bankfiliale (Auftrag 64, nach Grundriss seit Auftrag 67): Schalter mit Scheiben, dahinter Tresortür oder Schließfächer, Beratungstische hinter Raumteilern,
## Geldautomat, Stehpult, Wartebank. Keine Kasse und keine Warenfächer. `atm` in der Beschreibung: Lage und Blickrichtung des Geldautomaten (Raub von Automaten).

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, zweite Farbe, Theke, Front, Platte
	["#cbd0d5", "#2a4d74", "#b9b7b0", "fliesen", "#a7a59e", "holz", "#6b4a33", "marmor"], ["#d8cfbd", "#6b322c", "#7d5f43", "parkett", "#6a4f36", "latten", "#6b322c", "marmor"],
	["#c2d0cb", "#1f5a50", "#a8a69e", "terrazzo", "#97958d", "lack", "#1f5a50", "stein"], ["#d9d8d4", "#c07a24", "#6e7278", "linoleum", "#60646a", "lack", "#2f3338", "holz"],
	["#c8c4d2", "#46386b", "#b5b0a8", "schach", "#6b667a", "holz", "#46386b", "nuss"], ["#d3d5c6", "#4d5e34", "#94714c", "dielen", "#80603e", "stahl", "#7d8a68", "dunkel"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.2, 0.35), Vector3(5.6, 6.4, 3.4))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var tone := Color(k[1])
	var soft := tone.lerp(Color.WHITE, 0.4)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"ground2": Color(k[4]), "accent": tone, "sockel": "holz" if v % 3 == 1 else "", "sockel_c": tone.lerp(Color("#4a3322"), 0.6), "decke": "platten"})
	L.extra["no_till"] = true
	var c := L.counter({"len": Vector2(1.9, 3.6), "back": 0.3, "till": "", "face": k[5], "front": Color(k[6]), "top": k[7], "where": {"hinten": 4.0, "seite": 1.2, "schraeg": 1.0, "quer": 1.0}})
	L.sign(title, tone.darkened(0.2).lerp(accent, 0.08), Color(0.96, 0.94, 0.88), "blech", 2.8)
	if c != null:
		var half := c.length * 0.5
		var x0 := clampf(c.clerk_x, -half + 0.64, half - 0.64)
		c.clerk_x = x0
		var screens: Array = [x0]
		for s: float in [-1.24, 1.24]:
			if absf(x0 + s) <= half - 0.62 and screens.size() < 2:
				screens.append(x0 + s)
		L.draw_at(c.xf, func(R: RoomLayout, _l: float) -> void:
			for i in screens.size():
				var x := float(screens[i])
				R.m.put("schalterscheibe", Vector3(x, L.TOP, 0.18))
				R.m.put("geldzaehler", Vector3(x + 0.4, L.TOP, -0.12), PI)
				var p := c.xf * Vector3(x, 0, 0.45)
				if not L.veils(Vector2(p.x, p.z)):                 # nicht vor dem Namen der Bank
					R.m.put("haenge_kasse" if i == 0 else "haenge_beratung", Vector3(x, L.h, 0.45)), 1.0)
		if L.h > 2.75:
			c.back([L.mod(2.02, 0.28, func(R: RoomLayout, _l: float) -> void: R.m.put("tresortuer", Vector3(0.05, 1.1, 0.004), 0.0, {"solid": true}), {"must": true, "max": 1, "mid": true, "h": 2.1, "name": "tresor"} if c.length > 2.3 else {"max": 0, "h": 2.1}),
				L.piece("schliessfaecher", {"max": 3})])
		else:
			c.back([L.piece("schliessfaecher", {"max": 4})])

	# Geldautomat: gut zu sehen, nah an der Tür
	RetailProps.one_of(L, [L.mod(0.9, 0.42, func(R: RoomLayout, _l: float) -> void:
		R.m.put("geldautomat", Vector3(0, 0, 0.004), 0.0, {"tint": tone.lerp(Color.WHITE, 0.3), "solid": true})
		R.m.put("schild_diskret", Vector3(0, 2.2, 0.004))
		var at := R.m.at()
		R.extra["atm"] = {"pos": at * Vector3(0, 1.4, 0.4), "yaw": wrapf(at.basis.get_euler().y, -PI, PI)}
		R.spot(0.41, 0.6), {"h": 2.3, "front": 0.95, "near": L.door, "name": "geldautomat"})])
	var chair: String = ["stuhl_schale", "stuhl_polster", "stuhl_holz"][v % 3]
	var advice := func(i: int, side: bool) -> Dictionary:
		return RetailProps.desk(L, v + i, side, chair, soft, {"far": L.door, "cloth": tone.darkened(0.2), "extra": func(R: RoomLayout, y: float) -> void:
			R.m.put("pflanze_klein", Vector3(-0.58, y, 0.2), 0.0, {"scale": 0.8})})
	RetailProps.one_of(L, [advice.call(0, v % 2 == 0), advice.call(0, v % 2 == 1)])
	var bench := L.piece("wartebank", {"tint": soft, "max": 1, "front": 0.5, "more": func(R: RoomLayout, _l: float) -> void:
		for s: float in [-0.5, 0.5]:
			R.seat(Vector3(s, 0, 0.32), 0.0), "name": "wartebank"})
	var sofa := RetailProps.lounge(L, "sofa_%d" % (v % 2))
	RetailProps.one_of(L, [sofa, bench] if v % 3 == 2 else [bench, RetailProps.waiting(L, 2, chair, soft, false)])
	if L.area() > 30.0:
		RetailProps.one_of(L, [advice.call(1, true), advice.call(1, false)], {"quiet": true})
	L.walls_with([L.piece("stehpult", {"max": 2, "w": 2.0, "front": 0.7, "look": 0.55}), L.piece("prospektstaender", {"max": 2, "w": 1.6, "front": 0.5}), L.piece("aktenschrank", {"max": 2, "w": 1.6, "front": 0.4, "run": Vector2i(1, 2)}),
		L.piece("pflanze_palme", {"max": 1, "front": 0.0, "w": 1.0, "scale": 0.85}), L.piece("pflanze_gummibaum", {"max": 2, "front": 0.0, "w": 0.8}), L.piece("muelleimer", {"max": 1, "front": 0.0, "w": 0.5}),
		L.piece("wasserspender", {"max": 1, "front": 0.4, "w": 0.8}), L.piece("schliessfaecher", {"max": 2, "w": 1.0, "run": Vector2i(1, 2), "front": 0.6})], {"gap": 0.25, "share": 0.93})
	L.islands([L.piece("ticketsaeule", {"max": 1, "w": 2.0, "aisle": 0.8}), L.mod(1.7, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("absperrung", Vector3(0, 0, 0.18), 0.0, {"tint": soft, "scale": Vector3(0.9, 1, 1), "solid": true}), {"h": 1.0, "max": 1, "name": "absperrung"}), advice.call(2, false).merged({"front": 0.0}, true)], {"n": clampi(int(L.area() / 14.0), 1, 3), "aisle": 0.85})
	L.window([L.mod(Vector2(0.7, 2.4), 0.36, func(R: RoomLayout, l: float) -> void:
		for s: float in ([-0.5, 0.5] if l > 1.5 else [0.0]):
			R.m.put("pflanze_bogenhanf", Vector3(s * (l - 0.3), 0, -0.18), s, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("kamera", {"at": minf(L.h - 0.35, 2.6), "max": 2, "w": 2.0}), L.piece("uhr_3", {"at": 2.3, "max": 1}), L.piece("plakat_01", {"at": 1.75, "max": 1}), L.piece("plakat_02", {"at": 1.75, "max": 1}),
		L.piece("wandbild_%s" % ["wellen", "formen", "fluss", "berge", "nacht", "formen"][v % 6], {"at": 1.75, "max": 1, "w": 2.0}), L.piece("bild_%d" % (v % 8), {"at": 1.75, "max": 1})], 7, 0.25)
	L.lamps({"key": "lampe_feld" if v % 2 == 0 else ("lampe_kugel" if v % 4 == 1 else "lampe_schiene"), "n": 3, "more": 2, "each": 7.0, "color": Color(1.0, 0.97, 0.92), "energy": 1.05, "reach": 6.0})
	return L.finish()
