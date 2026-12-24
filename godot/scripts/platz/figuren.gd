extends Node
## Vorzeige-Platz, Teil „figuren“ (Auftrag 68, docs/platz/figuren.md): realistische Leute an oder aus. Umgezogen werden alle lebenden
## Figuren mit Alltagskleidung; neue ziehen sich beim Betreten der Welt selbst um (`LeuteModell.sync`).

var sys: Node
var _loaded := false


func setup(s: Node) -> void:
	sys = s


func apply(on: bool) -> void:
	if on and not _loaded:
		_load_all()
	LeuteModell.active = on
	for m in get_tree().get_nodes_in_group(LeuteModell.GROUP):
		LeuteModell.sync(m)


## Holt alle Netze und Bilder einmal (im Ladebild bzw. im Pausenmenü), damit unterwegs nichts nachlädt.
func _load_all() -> void:
	_loaded = true
	PoolWait.quiet()          # sonst wartet der Hauptfaden auf einen Laden, der gerade Netze anlegt, und der auf ihn: das Bild blieb stehen
	for id: String in LeuteDaten.PEOPLE:
		LeuteModell.shadow_mesh(id)
		for lv in 3:
			var m := LeuteModell.mesh(id, lv)
			var kinds := []
			for i in m.get_surface_count():
				kinds.append(m.surface_get_name(i))
			LeuteModell.materials(id, kinds)


func check() -> Array[String]:
	var bad: Array[String] = []
	var n := 0
	for m in get_tree().get_nodes_in_group(LeuteModell.GROUP):
		var id := LeuteModell.id_of(m.get_meta("look", {}))
		if (id != "") != LeuteModell.dressed(m):
			bad.append("Figur nicht passend angezogen: %s" % m.get_path())
		n += 1 if id != "" else 0
	if n == 0:
		bad.append("keine einzige realistische Figur in der Welt")
	for id: String in LeuteDaten.PEOPLE:
		if LeuteModell.hulls(id).size() < 40:
			bad.append("Trefferhüllen fehlen: %s (tools/build_hit_hulls.gd -- --leute)" % id)
	# aus und wieder an: dieselben Netze wie vorher
	for m in get_tree().get_nodes_in_group(LeuteModell.GROUP):
		if LeuteModell.dressed(m):
			var mi := PersonModel.lod_nodes(m)[0] as MeshInstance3D
			var old: Array = mi.get_meta(LeuteModell.OLD)
			var now := mi.mesh
			for lv in 3:                          # Stufen schließen ohne Lücke an
				var a := PersonModel.lod_nodes(m)[lv] as MeshInstance3D
				if a.visibility_range_begin_margin != 0.0 or (lv < 2 and a.visibility_range_end != (PersonModel.lod_nodes(m)[lv + 1] as MeshInstance3D).visibility_range_begin):
					bad.append("Lücke zwischen den Stufen einer Figur")
			LeuteModell.undress(m)
			if mi.mesh != old[0] or mi.skin != old[1] or mi.material_override != old[2] or mi.has_meta(LeuteModell.OLD):
				bad.append("Ausziehen stellt die alte Figur nicht wieder her")
			LeuteModell.sync(m)
			if mi.mesh != now:
				bad.append("Anziehen gibt nicht wieder dasselbe Netz")
			break
	return bad
