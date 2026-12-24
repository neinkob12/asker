class_name RoomSonnenstudio
extends RefCounted
## Sonnenstudio (Auftrag 67, nach Grundriss): Sonnenbänke hinter Paravents, Sonnendusche, Theke mit Sonnencreme, Sofa zum Warten. Keine Warenfächer.


static func build(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var L := RoomLayout.new(root, rng, rng.randf_range(0.22, 0.32), Vector3(5.8, 6.4, 3.1))
	var v := L.style
	var cream := ["cremereihe_0", "cremereihe_1", "cremereihe_2"]
	RetailProps.look(L, Color("#e6cfa4"), Color("#8f949a"), "fliesen", {"accent": Color("#c4501f"), "ground2": Color("#7f848a")})
	var c := L.counter({"len": Vector2(1.6, 2.4), "back": 0.3, "face": "lack", "front": Color("#d98a2a"), "top": "marmor", "where": {"hinten": 0.6, "seite": 2.4, "schraeg": 1.6, "quer": 1.4}})
	L.sign(title, Color("#8a2f12").lerp(accent, 0.05), Color(1.0, 0.9, 0.55), "blech", 2.4)
	if c != null:
		c.items([{"key": "cremereihe_0", "opt": {"scale": 0.6}, "w": 0.55}, {"key": "tischlampe"}])
		c.back([RetailProps.boards(L, cream, 1.05, 0.38, {"max": 1}), L.piece("preistafel_sonne", {"at": 1.7, "max": 1})])
	var bed := func(i: int) -> Dictionary:      # Sonnenbank mit Paravent am Ende
		return L.mod(2.75, 1.4, func(R: RoomLayout, _l: float) -> void:
			RetailProps.flush(R.m, "sonnenbank", Vector3(-0.22, 0, 0.05), {"solid": true})
			R.m.put("paravent_%d" % (i % 2), Vector3(1.22, 0, 0.72), PI / 2.0, {"solid": true, "scale": Vector3(0.88, 1, 1)})
			R.m.put("reiseplakat_%d" % ((v + i * 2) % 8), Vector3(-0.2, 1.95, 0.004))
			R.spot(1.1, 0.55, "browse", -0.2), {"h": 2.4, "front": 0.45, "far": L.door, "max": 1, "name": "sonnenbank %d" % i})
	var plain := func(i: int) -> Dictionary:
		return L.piece("sonnenbank", {"front": 0.6, "look": 0.55, "far": L.door, "name": "sonnenbank %d" % i})
	RetailProps.one_of(L, [bed.call(0), plain.call(0)])
	RetailProps.one_of(L, [bed.call(1), plain.call(1)], {"quiet": true})
	RetailProps.one_of(L, [L.piece("sonnendusche", {"front": 0.7, "look": 0.6, "name": "sonnendusche"})])
	RetailProps.one_of(L, [RetailProps.lounge(L, "sofa_0"), RetailProps.waiting(L, 2, "stuhl_schale", Color(1.6, 1.0, 0.5), true)])
	L.walls_with([L.piece("regal_weiss", {"rack": [cream, ["hausreihe_tuecher"], cream, cream, cream], "look": 0.6, "max": 2}), L.piece("spiegel_gross", {"max": 1}), L.piece("umkleide", {"max": 1, "h": 2.6, "tint": Color(1.0, 0.7, 0.4)}), L.piece("pflanze_palme", {"max": 3, "front": 0.0, "w": 1.6, "scale": 0.9}), L.piece("wasserspender", {"max": 1, "front": 0.4}), L.piece("prospektstaender", {"max": 1, "front": 0.4, "w": 0.7}), L.piece("muelleimer", {"max": 1, "front": 0.0, "w": 0.6})], {"gap": 0.2, "share": 0.93})
	L.islands([RetailProps.table(L, "vorfuehrtisch", [cream, cream], {"w": 1.0})], {"n": 1, "aisle": 0.75})
	L.window([L.mod(Vector2(0.6, 1.3), 0.36, func(R: RoomLayout, _l: float) -> void: R.m.put("pflanze_bogenhanf", Vector3(0, 0, -0.18), 0.0, {"solid": true}), {"h": 0.75})])
	L.hang([L.piece("preistafel_sonne", {"at": 1.7, "max": 0 if c != null else 1}), L.piece("reiseplakat_3", {"at": 1.7, "max": 1}), L.piece("reiseplakat_5", {"at": 1.7, "max": 1}), L.piece("gemaelde_3", {"at": 1.7, "max": 1}), L.piece("wandspiegel", {"at": 1.6, "max": 2}), L.piece("uhr_0", {"at": 2.25, "max": 1}), L.piece("zeiten_2", {"at": 1.6, "max": 1})], 7, 0.2)
	L.lamps({"key": "lampe_kugel", "n": 4, "more": 2, "each": 7.0, "color": Color(1.0, 0.84, 0.62), "energy": 1.15, "reach": 6.0})
	return L.finish()
