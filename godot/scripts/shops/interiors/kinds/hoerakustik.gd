class_name RoomHoerakustik
extends RefCounted
## Hörakustik (Auftrag 67, nach Grundriss): Messkabine, Beratungstisch mit Ohrmodell, Hörgeräte in der Vitrine, Schautafel, Sitzecke. Keine Warenfächer.

const LOOKS := [["#cfdcdc", "#2c6a74", "#a88763", "parkett", "latten", "#e0d8c8", "holz", Color(0.7, 1.2, 1.25), "lampe_kugel"], ["#ded4c4", "#8c4f35", "#a09a90", "linoleum", "lack", "#8c4f35", "marmor", Color(1.5, 0.95, 0.7), "lampe_feld"], ["#d5d8c6", "#55713f", "#7e6248", "dielen", "holz", "#55713f", "nuss", Color(1.0, 1.3, 0.7), "lampe_korb"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.18, 0.28), Vector3(5.0, 5.6, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var tint: Color = k[7]
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead})
	var c := L.counter({"len": Vector2(1.4, 2.2), "back": 0.3, "face": k[4], "front": Color(k[5]), "top": k[6]})
	L.sign(title, lead.darkened(0.3).lerp(accent, 0.05), Color(0.97, 0.96, 0.92), "blech", 2.4)
	if c != null:
		c.items([{"key": "hoergeraete"}, {"key": "ohrmodell"}])
		c.back([RetailProps.boards(L, ["medreihe_1", "etuireihe", "medreihe_4"], 1.05, 0.4, {"max": 2}), L.piece("ohrtafel", {"at": 1.7, "max": 1})])
	RetailProps.one_of(L, [L.piece("hoerkabine", {"front": 0.6, "look": 0.55, "far": L.door, "h": 2.2, "name": "kabine"})])
	var mini := L.mod(1.8, 0.78, func(R: RoomLayout, _l: float) -> void:      # kleiner Tisch längs an der Wand, wenn für den großen kein Platz ist
		R.m.put("tisch_klein", Vector3(0, 0, 0.39), 0.0, {"solid": true})
		R.m.put("laptop_0", Vector3(0.12, 0.75, 0.46), PI * 0.5)
		R.m.put("ohrmodell", Vector3(-0.05, 0.75, 0.18), 0.5)
		R.m.put("buerostuhl", Vector3(0.62, 0, 0.4), -PI * 0.5, {"solid": true, "tint": lead.darkened(0.2)})
		R.m.put("stuhl_polster", Vector3(-0.62, 0, 0.4), PI * 0.5, {"solid": true, "tint": tint})
		R.seat(Vector3(-0.6, 0, 0.42), PI * 0.5)
		R.m.put("ohrtafel", Vector3(0, 1.6, 0.004)), {"h": 1.95, "front": 0.45, "name": "beratung"})
	var extra := {"cloth": lead.darkened(0.2), "extra": func(R: RoomLayout, y: float) -> void: R.m.put("ohrmodell", Vector3(-0.56, y, 0.16), 0.4)}
	RetailProps.one_of(L, [RetailProps.desk(L, v, true, "stuhl_polster", tint, extra), RetailProps.desk(L, v, false, "stuhl_polster", tint, extra), mini])
	RetailProps.one_of(L, [RetailProps.waiting(L, 2, "stuhl_polster", tint, true), RetailProps.waiting(L, 1, "stuhl_polster", tint, false)])
	L.walls_with([L.piece("kommode_1", {"max": 1, "front": 0.6, "look": 0.55, "h": 2.1, "w": 3.0, "more": func(R: RoomLayout, _l: float) -> void:
		R.m.put("hoergeraete", Vector3(-0.22, 0.835, 0.26))
		R.m.put("pflanze_klein", Vector3(0.36, 0.835, 0.24))
		R.m.put("gemaelde_%d" % (v % 8), Vector3(0, 1.75, 0.004))}), L.piece("regal_hell_halb", {"rack": [["etuireihe"], ["medreihe_2"], ["etuireihe"], ["pflanze_klein"]], "look": 0.6, "max": 1, "h": 1.5}), L.piece("prospektstaender", {"max": 1, "front": 0.5}), L.piece("aktenschrank", {"max": 1, "front": 0.4}), L.piece("wasserspender", {"max": 1, "front": 0.4}),
		L.piece("pflanze_gummibaum", {"max": 1, "front": 0.0}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0}), L.piece("vitrine_alt", {"max": 1, "w": 0.6})], {"gap": 0.16, "share": 0.94})
	L.islands([RetailProps.table(L, "tisch_rund", ["hoergeraete"], {})], {"n": 1, "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		R.m.put("ohrmodell", Vector3(-0.3, 0.46, -0.19), 0.2)
		R.m.put("hoergeraete", Vector3(0.22, 0.46, -0.2)), {"h": 0.9})])
	L.hang([L.piece("ohrtafel", {"at": 1.7, "max": 0 if c != null else 1}), L.piece("gemaelde_%d" % ((v + 2) % 8), {"at": 1.7, "max": 1}), L.piece("bild_%d" % ((v + 1) % 8), {"at": 1.7, "max": 1}), L.piece("wandbild_%s" % ["wellen", "berge", "formen"][v % 3], {"at": 1.7, "max": 1}), L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 1})], 6, 0.2)
	L.lamps({"key": k[8], "n": 3, "more": 2, "each": 6.0, "color": Color(1.0, 0.95, 0.88), "energy": 1.05, "reach": 5.6})
	return L.finish()
