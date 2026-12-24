class_name RoomReisebuero
extends RefCounted
## Reisebüro (Auftrag 67, nach Grundriss): Beratungstische mit zwei Kundenstühlen, Katalogwand, Weltkarte, Plakate mit Reisezielen, Koffer, Sofa zum Blättern.
## Kleine Theke für Fahrkarten. Keine Warenfächer.

const LOOKS := [        # Wand, Akzentwand, Boden, Bodenart, Theke, Front, Platte, Lampe, Bezug
	["#cfdde2", "#1f6f8f", "#b0885e", "parkett", "lack", "#1f6f8f", "holz", "lampe_kugel", "#e0a040"], ["#e2d6bd", "#c2702c", "#a9a499", "terrazzo", "latten", "#8a5a34", "holz", "lampe_korb", "#4f8c88"], ["#cad8c4", "#3f7350", "#7d6045", "dielen", "holz", "#3f7350", "nuss", "lampe_schirm", "#d2a24a"],
	["#d6d3dc", "#3d4a80", "#a3a3a8", "linoleum", "lack", "#e0dfe4", "stein", "lampe_feld", "#c0563e"], ["#e4cdbf", "#a8432f", "#c0b7a8", "fliesen", "kachel", "#d28a6a", "holz", "lampe_kugel", "#3f6f78"], ["#d9d9cf", "#2d2f33", "#8e8a82", "schach", "stahl", "#5a6064", "dunkel", "lampe_schiene", "#d8b23c"],
	["#bfd9d4", "#157a74", "#96754f", "parkett", "latten", "#d9d4c6", "marmor", "lampe_schirm", "#d96f4c"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.2, 0.34), Vector3(5.2, 5.6, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	var soft := Color(k[8])
	var chair: String = ["stuhl_schale", "stuhl_polster", "stuhl_holz", "stuhl_schale"][v % 4]
	if chair == "stuhl_polster":
		soft = Color(soft.r * 2.2, soft.g * 2.2, soft.b * 2.2)
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead, "ground2": Color(k[2]).lightened(0.3) if k[3] == "schach" else Color(k[2]).darkened(0.12), "decke": "platten" if v % 3 == 0 else ""})
	var c := L.counter({"len": Vector2(1.2, 1.9), "back": 0.3, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 1.0, "seite": 2.2, "schraeg": 1.8, "quer": 1.2}})
	L.sign(title, lead.darkened(0.25).lerp(accent, 0.1), Color(0.97, 0.95, 0.88), "blech" if v % 2 == 0 else "holz", 2.4)
	if c != null:
		c.items([{"key": "flugzeugmodell", "yaw": 0.6}, {"key": "rezeptionsglocke"}])
		c.back([RetailProps.boards(L, ["ordnerreihe_%d" % (v % 2), "ordnerreihe_%d" % ((v + 1) % 2)], 1.15, 0.45, {"max": 1}), L.piece("reiseplakat_%d" % (v % 8), {"at": 1.6, "max": 1}), L.piece("reiseplakat_%d" % ((v + 6) % 8), {"at": 1.6, "max": 1})])
		c.lamps("lampe_kugel", 1, Rooms.WARM, 0.8, 3.6)
	var pics := func(i: int) -> Dictionary:
		return {"far": L.door, "cloth": lead.darkened(0.1), "name": "beratung %d" % i, "extra": func(R: RoomLayout, y: float) -> void:
			R.m.put("flugzeugmodell" if i == 0 else "pflanze_klein", Vector3(-0.56, y, 0.18), 0.5, {"scale": 0.7})}
	var suits := L.mod(1.25, 0.46, func(R: RoomLayout, _l: float) -> void:
		for q in 3:
			R.m.put("koffer_%d" % ((q + v) % 3), Vector3(-0.42 + q * 0.42, 0, 0.25), 0.15 * (q - 1), {"solid": true})
		R.m.put("reiseplakat_%d" % ((v + 5) % 8), Vector3(0, 1.65, 0.004)), {"h": 2.12, "front": 0.3, "max": 1, "w": 1.4, "name": "koffer"})
	var globe := L.piece("katalogwand", {"look": 0.6, "front": 0.7, "h": 2.05, "max": 1, "w": 2.2, "run": Vector2i(1, 2), "name": "kataloge"})
	var small := L.mod(1.8, 0.78, func(R: RoomLayout, _l: float) -> void:      # kleiner Tisch längs an der Wand, wenn für den großen kein Platz ist
		R.m.put("tisch_klein", Vector3(0, 0, 0.39), 0.0, {"solid": true})
		R.m.put("laptop_0", Vector3(0.12, 0.75, 0.42), PI * 0.5)
		R.m.put("flugzeugmodell", Vector3(-0.05, 0.75, 0.2), 0.5, {"scale": 0.6})
		R.m.put("buerostuhl", Vector3(0.62, 0, 0.4), -PI * 0.5, {"solid": true, "tint": lead.darkened(0.1)})
		R.m.put(chair, Vector3(-0.62, 0, 0.4), PI * 0.5, {"solid": true, "tint": soft})
		R.seat(Vector3(-0.6, 0, 0.42), PI * 0.5)
		R.m.put("reiseplakat_%d" % ((v + 7) % 8), Vector3(0, 1.65, 0.004)), {"h": 2.12, "front": 0.45, "name": "beratung"})
	RetailProps.one_of(L, [RetailProps.desk(L, v, v % 2 == 0, chair, soft, pics.call(0)), RetailProps.desk(L, v, v % 2 == 1, chair, soft, pics.call(0)), small])
	RetailProps.one_of(L, [globe, L.piece("prospektstaender", {"front": 0.5})])
	if L.area() > 24.0:
		RetailProps.one_of(L, [RetailProps.desk(L, v + 1, v % 2 == 0, chair, soft, pics.call(1)), RetailProps.desk(L, v + 1, v % 2 == 1, chair, soft, pics.call(1))], {"quiet": true})
	RetailProps.one_of(L, [RetailProps.lounge(L, "sofa_%d" % (v % 2)), RetailProps.waiting(L, 2, chair, soft, true), RetailProps.waiting(L, 1, chair, soft, false)])
	RetailProps.one_of(L, [suits], {"quiet": true})
	L.walls_with([globe.merged({"max": 3}, true), suits, L.piece("prospektstaender", {"max": 2, "front": 0.5, "w": 1.4}), L.piece("aktenschrank", {"max": 2, "front": 0.4, "w": 1.0}), L.piece("pflanze_palme", {"max": 2, "front": 0.0, "w": 1.0, "scale": 0.85}), L.piece("wasserspender", {"max": 1, "front": 0.4, "w": 0.7}),
		L.piece("kommode_%d" % (v % 2), {"max": 1, "front": 0.4, "w": 1.2, "h": 1.5, "more": func(R: RoomLayout, _l: float) -> void:
			R.m.put("koffer_2", Vector3(-0.15, 0.835, 0.24), 0.1)
			R.m.put("pflanze_klein", Vector3(0.35, 0.835, 0.24))})], {"gap": 0.18, "share": 0.93})
	L.islands([RetailProps.desk(L, v + 2, false, chair, soft, {"front": 0.0, "cloth": lead.darkened(0.1)}), L.mod(1.1, 0.5, func(R: RoomLayout, _l: float) -> void:
		for q in 2:
			R.m.put("koffer_%d" % ((q + v) % 2), Vector3(-0.28 + q * 0.5, 0, 0.25), 0.3 - 0.5 * q, {"solid": true}), {"h": 1.1, "max": 1, "w": 0.8})], {"n": clampi(int(L.area() / 14.0), 1, 2), "aisle": 0.75})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		R.m.put("koffer_2", Vector3(-0.25, 0.46, -0.19), 0.1)
		R.m.put("flugzeugmodell", Vector3(0.32, 0.46, -0.19), 0.5, {"scale": 0.9}), {"h": 0.95}), L.mod(0.6, 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("weltkarte", {"at": 1.75, "max": 1, "w": 6.0}), L.piece("reiseplakat_%d" % ((v + 1) % 8), {"at": 1.65, "max": 1, "w": 2.0}), L.piece("reiseplakat_%d" % ((v + 2) % 8), {"at": 1.65, "max": 1, "w": 2.0}), L.piece("reiseplakat_%d" % ((v + 3) % 8), {"at": 1.65, "max": 1, "w": 2.0}), L.piece("reiseplakat_%d" % ((v + 4) % 8), {"at": 1.65, "max": 1, "w": 2.0}),
		L.piece("uhr_%d" % (v % 4), {"at": 2.25, "max": 1}), L.piece("uhr_%d" % ((v + 1) % 4), {"at": 2.25, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1})], 8, 0.2)
	if L.h > 2.75:
		L.b.box(Vector3(0.006, 0.3, 0.006), Vector3(L.door.x * 0.4, L.h - 0.15, 0.2), Color(0.75, 0.74, 0.7))      # Faden
		L.m.put("flugzeugmodell", Vector3(L.door.x * 0.4, L.h - 0.45, 0.2), 0.8, {"scale": 1.5})
	L.lamps({"key": k[7], "n": 3, "more": 2, "each": 6.5, "color": Color(1.0, 0.95, 0.88), "energy": 1.05, "reach": 5.8, "opt": {"tint": soft} if k[7] == "lampe_schirm" else {}})
	return L.finish()
