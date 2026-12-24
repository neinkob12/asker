class_name RoomSchuhe
extends RefCounted
## Schuhladen (Auftrag 67, nach Grundriss): Schuhwände mit beleuchteten Böden, Kartonwände hinter der Theke, Anprobebank mit Fußspiegel, Socken und Beutel.
## Warenfächer: 0 Hausschuhe, 1 Wollsocken, 2 Schuhcreme, 3 Sportbeutel.

const SHOES := ["schuhreihe_0", "schuhreihe_1", "schuhreihe_2"]
const LOOKS := [["#dcd2c2", "#7a4a2c", "#8f6a48", "parkett", "holz", "#5c3c26", "nuss", "lampe_kugel", "regal_holz"], ["#cfd6da", "#c2502c", "#8a8d8f", "linoleum", "lack", "#2c3238", "holz", "lampe_schiene", "regal_hell"], ["#d2dccf", "#2e6350", "#b0a898", "terrazzo", "latten", "#d9d2c2", "marmor", "lampe_korb", "regal_weiss"],
	["#e2cfcb", "#8d3148", "#6e5140", "dielen", "kachel", "#c48a92", "holz", "lampe_schirm", "regal_holz"], ["#d9d3e0", "#43407a", "#b5b1aa", "fliesen", "lack", "#43407a", "stein", "lampe_feld", "regal_weiss"], ["#e0d9ae", "#a8851f", "#77797a", "schach", "holz", "#7a6a3a", "holz", "lampe_schirm", "regal_hell"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.24, 0.36), Vector3(5.0, 5.8, 3.1))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var seat := Color(0.6 + lead.r * 2.2, 0.6 + lead.g * 2.2, 0.6 + lead.b * 2.2)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.3) if k[3] == "schach" else Color(k[2]).darkened(0.14)})
	var c := L.counter({"len": Vector2(1.5, 2.3), "back": 0.34, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, lead.darkened(0.3).lerp(accent, 0.08), Color(0.97, 0.93, 0.84), "holz" if v % 2 == 0 else "blech", 2.4)
	if c != null:
		c.items([{"key": "schachteln"}, {"key": "oelreihe", "opt": {"scale": Vector3(0.5, 1, 1)}, "w": 0.45}, {"key": "pflanze_klein"}])
		c.back([L.mod(0.96, 0.32, func(R: RoomLayout, _l: float) -> void:      # Schuhkartons bis über Kopfhöhe
			for q in 6:
				RetailProps.flush(R.m, "schuhkartonwand", Vector3(0, q * 0.36, 0.01), {"solid": q == 0}), {"h": 2.18, "max": 4, "name": "kartons"})])

	var wall := func(i: int, opt := {}) -> Dictionary:
		var row: Array = [["schuhauslage_0", "schuhauslage_1"], SHOES]
		return L.piece(k[8], {"rack": [["schuhkartons"] if v % 2 == 0 else SHOES, SHOES, SHOES, row[i % 2], row[(i + 1) % 2]], "look": 0.62, "h": 2.25, "max": 1, "w": 3.0, "name": "schuhe %d" % i}.merged(opt, true))
	var sock := func(opt := {}) -> Dictionary:
		return L.mod(1.02, 0.14, func(R: RoomLayout, _l: float) -> void:
			R.m.put("sockenwand", Vector3(0, 0.45, 0.004), 0.0, {"solid": true})
			R.station(1, 1.0, 0.14, 1.5, 1.2)
			R.spot(0.14, 0.62), {"h": 2.0, "front": 0.7, "max": 1, "w": 1.6, "name": "socken"}.merged(opt, true))
	var bench := L.mod(1.9, 0.62, func(R: RoomLayout, _l: float) -> void:      # Anprobe: Bank an der Wand, Fußspiegel daneben
		RetailProps.flush(R.m, "anprobebank", Vector3(-0.25, 0, 0.03), {"solid": true, "tint": seat})
		RetailProps.flush(R.m, "fussspiegel", Vector3(0.68, 0, 0.12), {"solid": true})
		R.seat(Vector3(-0.25, 0, 0.35), 0.0)
		R.m.put("gemaelde_%d" % (v % 8), Vector3(-0.2, 1.7, 0.004)), {"h": 2.1, "front": 0.6, "max": 1, "name": "anprobe"})
	var bench2 := L.piece("anprobebank", {"front": 0.55, "tint": seat, "name": "anprobe", "more": func(R: RoomLayout, _l: float) -> void: R.seat(Vector3(0, 0, 0.32), 0.0)})
	RetailProps.one_of(L, [wall.call(0, {"ware": 0, "name": "hausschuhe"})])
	RetailProps.one_of(L, [bench, bench2])
	RetailProps.one_of(L, [sock.call()])
	RetailProps.one_of(L, [RetailProps.boards(L, ["oelreihe", "schachteln", "oelreihe"], 0.8, 0.4, {"ware": 2, "look": 0.6, "front": 0.65, "max": 1, "name": "pflege", "under": func(R: RoomLayout) -> void:
		R.m.put("schuhkartons", Vector3(0, 0, 0.17), 0.0, {"solid": true})})])
	RetailProps.one_of(L, [L.mod(1.02, 0.36, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0), {"solid": true, "scale": Vector3(0.82, 1, 1)})
		RetailProps.flush(R.m, "taschenreihe_%d" % (v % 2), Vector3(0, 0.46, 0.03))
		R.m.put("wandbord", Vector3(0, 1.3, 0.004))
		RetailProps.flush(R.m, "taschenreihe_%d" % ((v + 1) % 2), Vector3(0, 1.3, 0.03))
		R.station(3, 0.95, 0.36, 1.2, 1.0)
		R.spot(0.36, 0.6), {"h": 1.8, "front": 0.65, "max": 1, "name": "beutel"})])
	L.walls_with([wall.call(1, {"max": 3, "run": Vector2i(1, 2)}), wall.call(2, {"max": 3, "run": Vector2i(1, 2)}), L.piece("spiegel_gross", {"max": 1, "w": 1.6}), sock.call({"max": 2, "w": 0.6}), L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0, "w": 0.5, "scale": 0.9}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.4}),
		L.piece("grabbelkorb", {"max": 1, "front": 0.4, "w": 0.6})], {"gap": 0.1, "share": 0.96})
	L.islands([RetailProps.table(L, "thementisch", [["schuhauslage_0"], ["schuhauslage_1"]], {"ware": 0, "w": 2.0}), L.mod(1.36, 0.5, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "anprobebank", Vector3(0, 0, 0.01), {"solid": true, "tint": seat})
		R.seat(Vector3(0.3, 0, 0.4), 0.0), {"h": 0.8, "max": 1, "w": 0.35, "name": "bank"})], {"n": clampi(int(L.area() / 11.0), 1, 3), "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, "schuhauslage_%d" % (v % 2), Vector3(0, 0.46, -0.33)), {"h": 0.75}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([RetailProps.boards(L, [["schuhauslage_0"], ["schuhauslage_1"]], 1.25, 0.38, {"max": 2, "w": 3.0}), L.piece("gemaelde_%d" % ((v + 3) % 8), {"at": 1.7, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1}), L.piece("wandspiegel", {"at": 1.5, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 6, 0.2)
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 6.0, "color": Color(1.0, 0.94, 0.86), "energy": 1.05, "reach": 5.8, "opt": {"tint": lead.lerp(Color.WHITE, 0.2)} if k[7] == "lampe_schirm" else {}})
	return L.finish()
