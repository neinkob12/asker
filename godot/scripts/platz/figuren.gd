extends Node
## Vorzeige-Platz, Teil „figuren“ (Auftrag 68, docs/platz/figuren.md): realistische Leute an oder aus. Umgezogen werden alle lebenden
## Figuren mit Alltagskleidung; neue ziehen sich beim Betreten der Welt selbst um (`LeuteModell.sync`).

var sys: Node
var _loaded := false
var _t := 0.0

const TWINS_EVERY := 0.7          # s: so oft wird nach Doppelgängern gesehen
const TWINS_NEAR := 16.0          # so nah beieinander darf niemand zweimal herumlaufen, m
const TWINS_FAR := 55.0           # ab hier fällt ein Umzug auch im Blickfeld nicht auf, m


## Keine Zwillinge in einer Gruppe: Stehen zwei Passanten mit demselben Gesicht nah beieinander, zieht einer um, solange ihn niemand sieht.
func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not LeuteModell.active:
		return
	_t = TWINS_EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var all: Array[Node3D] = []
	for m: Node in get_tree().get_nodes_in_group(LeuteModell.GROUP):
		if LeuteModell.dressed(m) and (m as Node3D).is_visible_in_tree() and (m as Node3D).global_position.distance_to(cam.global_position) < 140.0:
			all.append(m)
	for m: Node3D in all:
		var at := m.global_position
		if at.distance_to(cam.global_position) < TWINS_FAR and cam.is_position_in_frustum(at + Vector3.UP):
			continue
		var near := {}
		for o: Node3D in all:
			if o != m and o.global_position.distance_to(at) < TWINS_NEAR:
				near[o.get_meta("leute", "")] = true
		if near.has(m.get_meta("leute", "")) and LeuteModell.change(m, near):
			return                    # höchstens einer je Durchgang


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
