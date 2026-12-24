class_name CarSpot
extends RefCounted
## Platz für ein Auto, das aus Daten entsteht (Spielstand, Hof der Wohnung). Wird die Karte umgebaut, liegt ein gespeicherter Platz womöglich
## mitten in einer Mauer: Die Physik drückte das Auto dann nach unten durch den Boden, und es war weg. `settle` merkt das vor dem ersten
## Schritt und stellt es auf den nächsten freien Platz.

const SOLID := 1 | 128                    # Häuser, Mauern, Festes am Straßenrand
const ALL := 1 | 4 | 16 | 128             # für den neuen Platz auch andere Autos und lose Dinge
const TOUCH := 0.15                       # so tief (m) darf es an jeder Seite anstehen, ohne dass es als eingeklemmt gilt
const ROOM := 0.15                        # so viel Luft (m) hat ein neuer Platz ringsum
const FLOOR_GAP := 0.3                    # Unterkante des Prüfkörpers über den Rädern: Bordstein und Boden zählen nicht
const FLOOR_STEP := 0.7                   # so viel höher oder tiefer darf der neue Boden liegen
const NUDGE_TOUCH := 0.02                 # `nudge`: so tief (m) darf ein übernommenes Auto in etwas Festem stehen
const NUDGE_STEP := 0.1
const NUDGE_STEPS := 16                    # höchstens 1,6 m: aus einem Fahrradbügel heraus
const RINGS := 20
const RING_STEP := 1.5
const NAV_NEAR := 2.5                     # ein neuer Platz liegt an Straße oder Gehweg, nicht in einem zugebauten Hinterhof


## Stellt `v` um, wenn es feststeckt; `prefer` sind Lagen, die zuerst versucht werden (Hof). true: umgestellt.
static func settle(v: Vehicle, prefer: Array[Transform3D] = []) -> bool:
	if not v.is_inside_tree():
		return false
	_load_solids(v, v.global_position)
	if _open(v, v.global_transform, -TOUCH, SOLID):
		return false
	for xf in prefer:
		if _try(v, xf):
			return true
	var from := v.global_transform
	for ring in range(1, RINGS + 1):
		var r := ring * RING_STEP
		_load_solids(v, from.origin, r)
		var n := maxi(8, int(TAU * r / 2.0))
		for i in n:
			var p := from.origin + Vector3(r, 0.0, 0.0).rotated(Vector3.UP, TAU * i / n)
			for turn: float in [0.0, PI * 0.5]:
				if _try(v, Transform3D(Basis(Vector3.UP, from.basis.get_euler().y + turn), p), true):
					return true
	push_warning("Kein freier Platz für ein geladenes Auto bei %s" % from.origin)
	return false


## Ein Wagen aus dem Verkehr steht manchmal in einem Pfosten oder Fahrradbügel am Bordstein (der Verkehr hat keine Physik). Wird er
## zum fahrbaren Auto, höbe ihn die Physik obendrauf und er hinge fest. Hier rückt er so weit zur Seite, bis er frei steht.
static func nudge(v: Vehicle, vel: Vector3, ignore: Array[RID] = []) -> bool:
	var from := v.global_transform
	if not v.is_inside_tree() or _open(v, from, -NUDGE_TOUCH, SOLID):
		return false
	# Zuerst zur Fahrbahn (links): Nach hinten stünde er zwischen zwei Bügeln und käme nicht heraus. Am liebsten auch frei von Nachbarn
	for dirs: Array in [[-1.0], [-1.0, 1.0, 0.0]]:
		for mask: int in [ALL, SOLID]:
			for k in range(1, NUDGE_STEPS + 1):
				for side: float in dirs:
					var ways: Array = [0.0] if side != 0.0 else [1.0, -1.0]
					for along: float in ways:
						var xf := Transform3D(from.basis, from.origin + (from.basis.x * side + from.basis.z * along) * k * NUDGE_STEP)
						if _open(v, xf, 0.0, mask, ignore):
							return v.place(xf, vel, ignore)
	return false


static func _try(v: Vehicle, xf: Transform3D, by_road := false) -> bool:
	_load_solids(v, xf.origin)
	var q := PhysicsRayQueryParameters3D.create(xf.origin + Vector3.UP * FLOOR_STEP, xf.origin + Vector3.DOWN * FLOOR_STEP, 1, [v.get_rid()])
	var hit := v.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.95:
		return false
	xf.origin = hit["position"]
	if _on_car(v, xf) or not _open(v, xf, ROOM, ALL):
		return false
	if by_road:                                # zuletzt: Fern vom Netz ist die Frage teuer
		var near := NavPoints.closest_any(v.get_world_3d().navigation_map, xf.origin)
		if Vector2(near.x - xf.origin.x, near.z - xf.origin.z).length() > NAV_NEAR:
			return false
	return v.place(xf)


## Steht dort schon ein anderes fahrbares Auto? Gefragt werden die Autos selbst: Was im selben Bild aufgestellt oder umgestellt wurde, kennt die
## Physik dort noch nicht.
static func _on_car(v: Vehicle, xf: Transform3D) -> bool:
	var half := Vector2(v.size.x, v.size.z) * 0.5 + Vector2(ROOM, ROOM)
	var mine := Rect2(-half, half * 2.0)
	for o in v.get_tree().get_nodes_in_group("vehicles"):
		var c := o as Vehicle
		if c == null or c == v or c.is_queued_for_deletion() or c.global_position.distance_to(xf.origin) > 14.0:
			continue
		var rel := xf.affine_inverse() * c.global_transform
		var box := Rect2(Vector2(rel.origin.x, rel.origin.z), Vector2.ZERO)
		for k in 4:
			var q := rel * Vector3(c.size.x * (0.5 if k & 1 else -0.5), 0.0, c.size.z * (0.5 if k & 2 else -0.5))
			box = box.expand(Vector2(q.x, q.z))
		if box.intersects(mine):
			return true
	return false


## Ist in der Lage `xf` Platz für das Auto? `more` macht den Prüfkörper an jeder Seite größer (oder kleiner).
static func _open(v: Vehicle, xf: Transform3D, more: float, mask: int, ignore: Array[RID] = []) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(v.size.x + more * 2.0, maxf(v.size.y - FLOOR_GAP - 0.1, 0.4), v.size.z + more * 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + xf.basis.y * (FLOOR_GAP + box.size.y * 0.5))
	q.collision_mask = mask
	q.exclude = [v.get_rid()] + ignore
	return v.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Fern vom Spieler sind die Häuser noch nicht fest (`StreamCells`): Ohne sie sähe jede Mauer wie freier Platz aus.
static func _load_solids(v: Vehicle, at: Vector3, reach := 6.0) -> void:
	for s in v.get_tree().get_nodes_in_group("stream_cells"):
		s.call("ensure_solid", at, reach)
