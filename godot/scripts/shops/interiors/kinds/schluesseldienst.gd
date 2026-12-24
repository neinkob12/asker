class_name RoomSchluesseldienst
extends RefCounted
## Schlüsseldienst und Schuhreparatur (Auftrag 67, nach Grundriss): Wand voller Schlüssel, Fräsmaschine auf der Werkbank, Schuhmaschine, Schlösser,
## Gravuren. Keine Warenfächer.

const LOOKS := [["#c8c4b4", "#8a3b22", "#77756f", "linoleum", "stahl", "#5a6268", "holz"], ["#b9c6cc", "#2f4f6b", "#8a6a4a", "dielen", "holz", "#5c4028", "holz"], ["#d6cda8", "#4c5c30", "#9a958a", "terrazzo", "lack", "#4c5c30", "dunkel"]]


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.42, 0.52), Vector3(4.6, 5.0, 3.0))
	var v := L.style
	var k: Array = LOOKS[v % LOOKS.size()]
	var lead := Color(k[1])
	RetailProps.look(L, Color(k[0]), Color(k[2]), k[3], {"accent": lead})
	var c := L.counter({"len": Vector2(1.3, 2.4), "back": 0.12, "face": k[4], "front": Color(k[5]), "top": k[6], "where": {"hinten": 2.4, "seite": 1.6, "schraeg": 1.0, "quer": 1.6}})
	L.sign(title, lead.darkened(0.35).lerp(accent, 0.05), Color(0.98, 0.86, 0.5), "blech", 2.2)
	var keys := func(opt := {}) -> Dictionary:
		return L.mod(1.32, 0.08, func(R: RoomLayout, _l: float) -> void: R.m.put("schluesselwand", Vector3(0, 1.1, 0.004), 0.0, {"tint": lead.lerp(Color.WHITE, 0.5)}), {"y": 1.05, "h": 2.25, "front": 0.0, "max": 2, "w": 4.0, "name": "schluessel"}.merged(opt, true))
	if c != null:
		c.items([{"key": "fraesmaschine", "z": -0.05}, {"key": "schachteln"}])
		c.back([keys.call({"must": true}), L.piece("preistafel_schluessel", {"at": 1.7, "max": 1})])
		c.lamps("lampe_schirm", 1, Rooms.WARM, 0.85, 3.6, {"tint": lead})
	var bench := func(long: bool) -> Dictionary:
		return L.mod(1.86 if long else 1.3, 0.68, func(R: RoomLayout, _l: float) -> void:
			var s := 1.0 if long else 0.7
			RetailProps.flush(R.m, "werkbank", Vector3(0, 0, 0.01), {"solid": true, "scale": Vector3(s, 1, 0.95)})
			R.m.put("lochwand", Vector3(0, 1.6, 0.004), 0.0, {"scale": Vector3(s, 1, 1)})
			R.m.put("fraesmaschine", Vector3(-0.35 * s, 0.9, 0.34))
			R.m.put("schraubstock", Vector3(0.45 * s, 0.9, 0.48))
			R.m.put("gravuren", Vector3(0.2, 0.9, 0.12), 0.0, {"scale": 0.6}), {"h": 2.1, "front": 0.55, "max": 1, "name": "werkbank"})
	RetailProps.one_of(L, [L.piece("schuhmaschine", {"front": 0.55, "name": "schuhmaschine"})], {"quiet": true})
	RetailProps.one_of(L, [bench.call(true), bench.call(false)])
	RetailProps.one_of(L, [L.mod(1.32, 0.3, func(R: RoomLayout, _l: float) -> void:
		RetailProps.flush(R.m, "bank_holz", Vector3(0, 0, 0), {"solid": true})
		RetailProps.flush(R.m, "schuhkartons", Vector3(0, 0.46, 0.0), {"scale": Vector3(0.9, 0.8, 0.85)})
		R.m.put("schlosswand", Vector3(0, 1.3, 0.004))
		R.m.put("schlosswand", Vector3(0, 1.7, 0.004))
		R.spot(0.35, 0.55), {"h": 2.1, "front": 0.6, "name": "schloesser"})], {"quiet": true})
	L.walls_with([L.piece("regal_metall", {"rack": [["hausreihe_kartons"], ["oelreihe"], ["gravuren"], ["hausreihe_werkzeug"]], "look": 0.55, "front": 0.6, "max": 2}), L.piece("regal_holz_halb", {"rack": [["schuhreihe_0"], ["schuhreihe_1"], ["schuhreihe_2"], ["oelreihe"]], "look": 0.55, "front": 0.6, "max": 1}), L.piece("muelleimer", {"max": 1, "front": 0.0, "w": 0.6}), L.piece("stuhl_holz", {"max": 1, "front": 0.4, "w": 0.7}), L.piece("pflanze_bogenhanf", {"max": 1, "front": 0.0, "w": 0.5})], {"gap": 0.1, "share": 0.95})
	L.window([L.mod(1.24, 0.36, func(R: RoomLayout, _l: float) -> void:
		R.m.put("bank_holz", Vector3(0, 0, -0.19), 0.0, {"solid": true})
		RetailProps.flush(R.m, "gravuren", Vector3(0, 0.46, -0.28)), {"h": 0.75})])
	L.hang([keys.call({"max": 1}), L.piece("preistafel_schluessel", {"at": 1.65, "max": 0 if c != null else 1}), L.piece("schlosswand", {"at": 1.8, "max": 1}), L.piece("uhr_2", {"at": 2.25, "max": 1}), L.piece("kalender", {"at": 1.6, "max": 1}), L.piece("zeiten_%d" % (v % 4), {"at": 1.6, "max": 1}), L.piece("bild_%d" % (v % 8), {"at": 1.7, "max": 1})], 6, 0.2)
	L.lamps({"key": "lampe_roehre", "n": 2, "more": 1, "each": 7.0, "color": Color(1.0, 0.95, 0.85), "energy": 1.25, "reach": 5.4})
	return L.finish()
