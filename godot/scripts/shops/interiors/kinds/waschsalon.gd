class_name RoomWaschsalon
extends RefCounted
## Waschsalon (Auftrag 64, nach Grundriss seit Auftrag 67): lange Reihen Waschmaschinen an den Wänden, Trockner zu zweit übereinander, Falttisch, Körbe,
## Wartebank, Automaten für Waschmittel, Kaffee und Riegel. Warenfächer: 0 Kaffee (Automat), 1 Schokoriegel, 2 Wasser.

const LAUNDRY := [Color(0.72, 0.24, 0.2), Color(0.24, 0.38, 0.62), Color(0.84, 0.66, 0.26), Color(0.3, 0.52, 0.4), Color(0.86, 0.84, 0.8), Color(0.55, 0.34, 0.52)]
const LOOKS := [["#a3b9c2", "#2f5f78", "#c4c8c6", "schach", "#6b8b99", "lack", "#3d6b84"], ["#c9b78f", "#b5562f", "#b9a98f", "fliesen", "#a8977b", "latten", "#8a4a2c"], ["#b4c4ac", "#4a6b3a", "#a9aca5", "terrazzo", "#92958e", "kachel", "#7f9a72"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.42, 0.55), Vector3(6.0, 8.0, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"ground2": Color(k[4]), "accent": lead, "sockel": "kachel", "sockel_c": Color("#dde2df"), "sockel_h": 1.25, "decke": "platten"})
	var c := L.counter({"len": Vector2(1.3, 1.9), "back": 0.3, "face": k[5], "front": Color(k[6]), "top": "stein", "where": {"hinten": 1.0, "seite": 1.4, "schraeg": 1.2, "quer": 1.6}})
	L.sign(title, lead.darkened(0.2).lerp(accent, 0.1), Color(0.95, 0.94, 0.88), "blech", 2.4)
	if c != null:
		c.items([{"key": "wechsler", "z": -0.04}, {"key": "waschpulver", "yaw": 0.15}, {"key": "weichspueler"}])
		c.back([RetailProps.boards(L, ["reihe_putz_0", "reihe_putz_1"], 1.35, 0.42, {"max": 1}), L.piece("tafel_wasch", {"at": 1.75, "max": 1})])

	# Maschinen: Nummern laufen über alle Reihen weiter, eine ist kaputt
	var count := [0]
	var broken := 2 + rng.randi() % 3
	var row := func(n: int) -> Dictionary:
		return L.mod(n * 0.72, 0.8, func(R: RoomLayout, l: float) -> void:
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.72
				var no := int(count[0])
				count[0] = no + 1
				R.m.put("waschmaschine", Vector3(x, 0, 0.04), 0.0, {"solid": true})
				R.m.put("schild_nr_%d" % (no % 10), Vector3(x + 0.26, 0.79, 0.742))
				if no == broken:
					R.m.put("schild_defekt", Vector3(x, 0.62, 0.785), 0.0, {"scale": 0.62, "roll": 0.07, "tilt": -0.08})
				elif R.rng.randf() < 0.65:
					R.m.put("trommelwaesche_%d" % (R.rng.randi() % 2), Vector3(x, 0, 0.04), 0.0, {"tint": LAUNDRY[R.rng.randi() % LAUNDRY.size()], "shadow": false})
				match R.rng.randi() % 6:
					0: R.m.put("waschpulver", Vector3(x + 0.18, 1.06, 0.3), 0.4)
					1: R.m.put("weichspueler", Vector3(x - 0.2, 1.06, 0.24), -0.3)
					2: R.m.put("waeschestapel_%d" % (R.rng.randi() % 4), Vector3(x + 0.05, 1.06, 0.36), 0.1)
			for i in int(l / 1.0):
				R.m.put("wasserleitung", Vector3((i - (int(l / 1.0) - 1) * 0.5) * 1.0, 1.42, 0.004), 0.0, {"shadow": false})
			for i in range(0, n, 2):
				R.spot(0.8, 0.5, "browse", (i - (n - 1) * 0.5) * 0.72), {"h": 1.55, "front": 0.8, "max": 1, "name": "maschinen"})
	var dryers := func(n: int) -> Dictionary:
		return L.mod(n * 0.7, 0.84, func(R: RoomLayout, _l: float) -> void:
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.7
				for q in 2:
					R.m.put("trockner", Vector3(x, q * 0.915, 0.12), 0.0, {"solid": true, "shadow": q == 0})
					if R.rng.randf() < 0.5:
						R.m.put("trommelwaesche_%d" % (R.rng.randi() % 2), Vector3(x, q * 0.915 - 0.085, 0.05), 0.0, {"tint": LAUNDRY[R.rng.randi() % LAUNDRY.size()], "shadow": false})
				R.m.put("abluftrohr", Vector3(x, 1.83, 0.28), 0.0, {"scale": Vector3(1, (R.h - 1.83) / 1.1, 1)}), {"h": 2.7, "front": 0.75, "max": 1, "name": "trockner"})
	RetailProps.one_of(L, [row.call(6), row.call(5), row.call(4)])
	RetailProps.one_of(L, [row.call(4), row.call(3)])
	RetailProps.one_of(L, [dryers.call(4), dryers.call(3), dryers.call(2)])
	var fold := L.mod(1.76, 0.84, func(R: RoomLayout, _l: float) -> void:
		R.m.put("falttisch", Vector3(0, 0, 0.42), 0.0, {"solid": true})
		for i in 3:
			R.m.put("waeschestapel_%d" % ((i + v) % 4), Vector3(-0.62 + i * 0.36, 0.88, 0.32 + 0.12 * (i % 2)), R.rng.randf_range(-0.15, 0.15))
		R.m.put("waeschehaufen", Vector3(0.56, 0.88, 0.44), 0.4)
		R.m.put("waeschekorb_voll", Vector3(-0.35, 0.22, 0.42), 0.0, {"tint": lead.lerp(Color.WHITE, 0.3)})
		R.spot(0.84, 0.5), {"h": 1.35, "max": 1, "name": "falttisch"})
	if L.islands([fold], {"n": 1, "aisle": 0.8}) == 0:
		RetailProps.one_of(L, [fold])
	# Automat mit Kaffee, Riegeln und Wasser
	RetailProps.one_of(L, [L.mod(1.5, 0.76, func(R: RoomLayout, _l: float) -> void:
		R.m.put("snackautomat", Vector3(0.3, 0, 0.004), 0.0, {"solid": true})
		R.m.put("tisch_klein", Vector3(-0.42, 0, 0.36), 0.0, {"solid": true})
		R.m.put("kaffeeautomat", Vector3(-0.5, 0.75, 0.32))
		RetailProps.flush(R.m, "becherturm", Vector3(-0.2, 0.75, 0.2))
		R.station(0, 0.6, 0.72, 0.6, 1.05, -0.45)
		R.station(1, 0.75, 0.76, 0.7, 1.35, 0.3)
		R.station(2, 0.75, 0.76, 0.6, 0.65, 0.3)
		R.spot(0.76, 0.55, "browse", 0.3), {"h": 1.9, "front": 0.75, "name": "automaten"}), L.mod(0.88, 0.76, func(R: RoomLayout, _l: float) -> void:
		R.m.put("snackautomat", Vector3(0, 0, 0.004), 0.0, {"solid": true})
		for i in 3:
			R.station(i, 0.75, 0.76, 0.4, 1.6 - 0.42 * i)
		R.spot(0.76, 0.55), {"h": 1.9, "front": 0.7, "name": "automaten"})])
	RetailProps.one_of(L, [L.piece("wartebank", {"tint": lead.lerp(Color.WHITE, 0.25), "front": 0.5, "name": "wartebank", "more": func(R: RoomLayout, _l: float) -> void:
		for s: float in [-0.5, 0.5]:
			R.seat(Vector3(s, 0, 0.32), 0.0)}), RetailProps.waiting(L, 2, "stuhl_schale", lead.lerp(Color.WHITE, 0.4), false), RetailProps.waiting(L, 1, "stuhl_schale", lead.lerp(Color.WHITE, 0.4), false)])
	RetailProps.one_of(L, [L.piece("waschmittelautomat", {"front": 0.7, "look": 0.6})], {"quiet": true})
	L.walls_with([row.call(3), row.call(2), dryers.call(2), L.piece("waeschewagen", {"max": 1, "front": 0.3}), L.piece("waeschekorb_voll", {"tint": Color(0.74, 0.36, 0.28), "max": 1, "front": 0.2}), L.piece("heizkoerper", {"max": 1, "front": 0.0, "w": 0.6}),
		L.piece("muelleimer", {"max": 1, "front": 0.0}), L.piece("wischeimer", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("pflanze_bogenhanf", {"max": 2, "front": 0.0})], {"gap": 0.1, "share": 0.95})
	L.window([L.mod(Vector2(0.6, 1.5), 0.36, func(R: RoomLayout, l: float) -> void:
		if l > 1.25:
			R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
			R.m.put("waeschestapel_1", Vector3(0.3, 0.46, -0.19), 0.1)
		else:
			R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("tafel_wasch", {"at": 1.95, "max": 1, "w": 2.0}), L.piece("preistafel_waesche", {"at": 1.8, "max": 1}), L.piece("pinnwand", {"at": 1.75, "max": 1}), L.piece("plakat_11", {"at": 1.8, "max": 1}), L.piece("uhr_2", {"at": 2.3, "max": 1}),
		L.piece("zettel_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("zettel_%d" % ((v + 3) % 8), {"at": 1.8, "max": 1}), L.piece("feuerloescher", {"at": 1.4, "max": 1}), L.piece("kamera", {"at": 2.6, "max": 1})], 8, 0.2)
	L.lamps({"key": "lampe_roehre", "n": 4, "more": 2, "each": 7.0, "color": Rooms.COOL, "energy": 1.3, "reach": 6.5, "yaw": PI * 0.5 * (v % 2)})
	return L.finish()
