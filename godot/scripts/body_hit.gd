class_name BodyHit
extends RefCounted
## Trefferflächen, die zum gezeichneten Körper passen (Auftrag 65). Je Körperteil eine knappe Hülle (26 Ebenen) aus den Netzpunkten der
## Teile, die diese Person wirklich trägt; sie hängt am Knochen und macht jede Haltung mit: stehen, rennen, sitzen, ducken, klettern, liegen,
## fallen. Gerechnet wird nur, wenn geschossen, gestochen oder geworfen wird: keine Körper in der Physik, in Ruhe kostet es nichts.
## Die Hüllen je Teil stehen fertig in `hit_hulls.bin` (gebaut von `tools/build_hit_hulls.gd`, nach jeder Änderung an `parts.bin`).
## Prüfung gegen das echte Netz: `tools/check_body_hits.gd`.

const FILE := "res://assets/characters/people/hit_hulls.bin"
const RAGDOLL := 2                      # `Pedestrian.State.RAGDOLL`
const REACH := 1.35                     # so weit reicht ein Mensch höchstens von der Hüfte aus (m, mal Körpergröße)

## [Knochen, Körperteil, Seite, Trefferzone]
const GROUPS := [
	["DEF-hips", "belly", "", "torso"], ["DEF-spine.001", "belly", "", "torso"], ["DEF-spine.002", "chest", "", "torso"],
	["DEF-neck", "head", "", "head"], ["DEF-head", "head", "", "head"],
	["DEF-upper_arm.L", "arm", "L", "torso"], ["DEF-forearm.L", "arm", "L", "torso"], ["DEF-hand.L", "arm", "L", "torso"],
	["DEF-upper_arm.R", "arm", "R", "torso"], ["DEF-forearm.R", "arm", "R", "torso"], ["DEF-hand.R", "arm", "R", "torso"],
	["DEF-thigh.L", "leg", "L", "legs"], ["DEF-shin.L", "leg", "L", "legs"], ["DEF-foot.L", "leg", "L", "legs"],
	["DEF-thigh.R", "leg", "R", "legs"], ["DEF-shin.R", "leg", "R", "legs"], ["DEF-foot.R", "leg", "R", "legs"],
]
const AXES := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 1, 0), Vector3(1, -1, 0), Vector3(1, 0, 1), Vector3(1, 0, -1),
	Vector3(0, 1, 1), Vector3(0, 1, -1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, 1), Vector3(-1, 1, 1)]

## Jede Gruppe ist längs in Scheiben geteilt (Knochenraum: Achse, dann die Grenzen), damit die Hülle dem Bein oder Ärmel folgt.
const CUTS := [
	[1, 0.05], [1, 0.05], [1, 0.15, 0.29], [1], [1, 0.08, 0.19],
	[1, 0.08, 0.18], [1, 0.1, 0.2], [1, 0.07, 0.13], [1, 0.08, 0.18], [1, 0.1, 0.2], [1, 0.07, 0.13],
	[1, 0.16, 0.28], [1, 0.14, 0.28], [1, 0.03, 0.13], [1, 0.16, 0.28], [1, 0.14, 0.28], [1, 0.03, 0.13],
]
const SLICES := 3

static var _data: Dictionary = {}          # Teilname -> {Gruppe * SLICES + Scheibe: PackedFloat32Array(26)}
static var _loaded := false
static var _cache: Dictionary = {}         # Schlüssel der Person -> Array je Gruppe: {planes, mid, r} oder null
static var _idx := PackedInt32Array()


static func _load() -> void:
	_loaded = true
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f != null:
		_data = f.get_var()


## Zu welcher Gruppe ein Knochen gehört (Finger zur Hand, Zehen zum Fuß, Schultern zur Brust), −1 = keine.
static func group_of(bone: String) -> int:
	if bone.begins_with("DEF-spine.003") or bone.begins_with("DEF-shoulder"):
		return 2
	for i in GROUPS.size():
		if bone == GROUPS[i][0]:
			return i
	var left := bone.ends_with(".L")
	if bone.begins_with("DEF-toe"):
		return 13 if left else 16
	if bone.begins_with("DEF-") and (left or bone.ends_with(".R")):
		return 7 if left else 10                    # Finger
	return -1


## Hüllen einer Person aus ihren Teilen, je Aussehen nur einmal gerechnet: eine Liste über Gruppe * SLICES + Scheibe.
static func hulls(look: Dictionary) -> Array:
	if not _loaded:
		_load()
	var own := LeuteModell.id_of(look) if LeuteModell.active else ""          # Auftrag 68: realistische Leute haben eigene Hüllen
	var key := own if own != "" else PersonLook.key(look)
	if _cache.has(key):
		return _cache[key]
	var ext: Array = []
	ext.resize(GROUPS.size() * SLICES)
	if own != "":
		var mine: Dictionary = LeuteModell.hulls(own)
		for g: int in mine:
			ext[g] = mine[g]
	for n in (PersonModel.part_names(look, 0) if own == "" else []):
		for part: String in [String(n)] + Array(PersonModel._index.get(n, {}).get("with", [])):
			var d: Dictionary = _data.get(part, {})
			for g: int in d:
				if ext[g] == null:
					ext[g] = (d[g] as PackedFloat32Array).duplicate()
					continue
				var a: PackedFloat32Array = ext[g]
				var b: PackedFloat32Array = d[g]
				for k in 26:
					a[k] = maxf(a[k], b[k])
				ext[g] = a
	var out: Array = []
	for g in ext.size():
		if ext[g] == null:
			out.append(null)
			continue
		var e: PackedFloat32Array = ext[g]
		var planes: Array[Plane] = []
		for k in 13:
			var ax: Vector3 = (AXES[k] as Vector3).normalized()
			planes.append(Plane(ax, e[k * 2]))
			planes.append(Plane(-ax, e[k * 2 + 1]))
		var hi := Vector3(e[0], e[2], e[4])
		var lo := -Vector3(e[1], e[3], e[5])
		out.append({"planes": planes, "mid": (hi + lo) * 0.5, "r": hi.distance_to(lo) * 0.5})
	if _cache.size() > 400:
		_cache.clear()
	_cache[key] = out
	return out


## Lage der Gruppenknochen im Raum des Skeletts, so wie die Figur gerade gezeichnet wird (mit allen Aufsätzen: Blick, Hände, Klettern).
static func pose(skeleton: Skeleton3D, sim: PhysicalBoneSimulator3D = null) -> Array[Transform3D]:
	if _idx.is_empty():
		for g in GROUPS:
			_idx.append(skeleton.find_bone(g[0]))
	var out: Array[Transform3D] = []
	out.resize(_idx.size())
	if sim != null and sim.is_simulating_physics():
		var inv := skeleton.global_transform.affine_inverse()
		for i in _idx.size():
			out[i] = inv * Ragdoll.bone_world(sim, skeleton, GROUPS[i][0])
		return out
	drawn(skeleton, func() -> void:
		for i in _idx.size():
			out[i] = skeleton.get_bone_global_pose(_idx[i]))
	return out


## Ruft `take` auf, während das Skelett seine gezeichnete Haltung hat (nach allen Aufsätzen). Außerhalb davon liefert Godot die Haltung davor.
static func drawn(skeleton: Skeleton3D, take: Callable) -> void:
	var got := [false]
	var cb := func() -> void:
		if not got[0]:
			got[0] = true
			take.call()
	skeleton.skeleton_updated.connect(cb)
	var mode := skeleton.modifier_callback_mode_process
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	skeleton.advance(0.0)
	skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	skeleton.modifier_callback_mode_process = mode
	skeleton.skeleton_updated.disconnect(cb)
	if not got[0]:
		take.call()


## Strahl gegen eine Figur. {t (m), position, normal, group, part, side, bone, zone} oder leer.
static func ray(skeleton: Skeleton3D, look: Dictionary, from: Vector3, to: Vector3, sim: PhysicalBoneSimulator3D = null, grow := 0.0) -> Dictionary:
	var h := hulls(look)
	if h.is_empty():
		return {}
	return ray_posed(h, pose(skeleton, sim), skeleton.global_transform, from, to, grow)


## Trifft ein Schuss, der bei `at` in den Arm geht, dahinter noch Rumpf oder Kopf?
static func torso_behind(skeleton: Skeleton3D, look: Dictionary, at: Vector3, dir: Vector3, sim: PhysicalBoneSimulator3D = null) -> bool:
	if dir.length() < 0.01:
		return false
	var h := hulls(look).duplicate()
	for g in range(5 * SLICES, h.size()):              # Arme und Beine zählen hier nicht
		h[g] = null
	return not h.is_empty() and not ray_posed(h, pose(skeleton, sim), skeleton.global_transform, at, at + dir.normalized() * 0.6).is_empty()


static func ray_posed(h: Array, p: Array[Transform3D], sk: Transform3D, from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	var best := {}
	var best_t := INF
	for g in h.size():
		if h[g] == null:
			continue
		var xf: Transform3D = sk * p[floori(float(g) / SLICES)]
		var inv := xf.affine_inverse()
		var a := inv * from
		var b := inv * to
		var mid: Vector3 = h[g]["mid"]
		if Geometry3D.get_closest_point_to_segment(mid, a, b).distance_to(mid) > float(h[g]["r"]) + grow:
			continue
		var planes: Array[Plane] = h[g]["planes"]
		if grow > 0.0:
			planes = planes.duplicate()
			for k in planes.size():
				planes[k].d += grow
		var r := Geometry3D.segment_intersects_convex(a, b, planes)
		if r.is_empty():
			var inside := true                       # Lauf steckt schon im Körper (aufgesetzt)
			for pl in planes:
				if pl.is_point_over(a):
					inside = false
					break
			if not inside:
				continue
			r = PackedVector3Array([a, (a - b).normalized()])
		var at := xf * r[0]
		var t := from.distance_to(at)
		if t < best_t:
			best_t = t
			best = {"t": t, "position": at, "normal": (xf.basis * r[1]).normalized(), "group": floori(float(g) / SLICES)}
	if not best.is_empty():
		_name(best)
	return best


static func _name(d: Dictionary) -> void:
	var g: Array = GROUPS[d["group"]]
	d["bone"] = g[0]
	d["part"] = g[1]
	d["side"] = g[2]
	d["zone"] = g[3]


## Das Körperteil, das `at` am nächsten ist: {group, part, side, bone, zone, dist (negativ = innen), lpos, lnormal} (Punkt auf der Haut, im Knochen).
static func nearest(skeleton: Skeleton3D, look: Dictionary, at: Vector3, sim: PhysicalBoneSimulator3D = null) -> Dictionary:
	var h := hulls(look)
	if h.is_empty():
		return {}
	var p := pose(skeleton, sim)
	var sk := skeleton.global_transform
	var best := {}
	var best_d := INF
	for g in h.size():
		if h[g] == null:
			continue
		var l := (sk * p[floori(float(g) / SLICES)]).affine_inverse() * at
		var far := -INF
		var n := Vector3.UP
		for pl: Plane in h[g]["planes"]:
			var d := pl.distance_to(l)
			if d > far:
				far = d
				n = pl.normal
		var skin := l - n * far
		if far > 0.0:                               # draußen: auf die Hülle holen (immer wieder auf die am meisten verletzte Ebene)
			for k in 8:
				var worst := 0.0
				var wn := n
				for pl: Plane in h[g]["planes"]:
					var d := pl.distance_to(skin)
					if d > worst:
						worst = d
						wn = pl.normal
				if worst < 0.002:
					break
				skin -= wn * worst
			far = l.distance_to(skin)
		if far < best_d:
			best_d = far
			best = {"group": floori(float(g) / SLICES), "dist": far, "lpos": skin, "lnormal": n}
	if not best.is_empty():
		_name(best)
	return best


# ====================================================================================================== Leute in der Welt

static func look_of(model: Node) -> Dictionary:
	return model.get_meta("look", {}) if model != null else {}


## `ped` ohne Typ: Prüfskripte ohne Autoloads laden diese Klasse sonst nicht.
static func of_ped(ped: Node3D, from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	if ped.skeleton == null or not ped.visible:
		return {}
	return ray(ped.skeleton, look_of(ped.model), from, to, ped.ragdoll if int(ped.state) == RAGDOLL else null, grow)


## Alle Figuren, die man treffen kann (Auftrag 67). Hier meldet sich jede selbst an, nicht der Ort, an dem sie gerade ist:
##   `bodies`          jeder `Pedestrian`, ob Passant, Verkäufer, Ladenkunde, Beamter oder Kontakt (auch wer nicht zum Straßenleben gehört)
##   `seated_people`   wer in einem Fahrzeug sitzt oder steht und keinen eigenen Körper hat: `SeatedPerson` (Bahn, Bus), `CarOccupant` (Autos).
##                     Sie bringen `body_ray(from, to, grow)`, `host_is(node)` und `take_shot(…)` mit.
## Dazu die Fahrer auf Zweirädern im Verkehr (`has_rider`). Neue Figuren: eine der beiden Gruppen, sonst wird `check_everyone_hit` rot.
const BODIES := &"bodies"
const SEATED := &"seated_people"


## Der vorderste Mensch auf dem Strahl oder leer. `skip`: Kennungen (RID) von Körpern, die nicht zählen, etwa der Schütze. Dazu `collider`:
## die Figur selbst oder das Zweirad. `through`/`far`: Ein Blech, das der Strahl bei `to` erreicht hat; wer darin sitzt, wird bis `far` gesucht.
static func cast(tree: SceneTree, from: Vector3, to: Vector3, skip: Array = [], grow := 0.0, through: Node = null, far := Vector3.INF) -> Dictionary:
	var best := {}
	var best_t := INF
	for n in tree.get_nodes_in_group(BODIES):
		var ped := n as Node3D
		if ped == null or ped.get("skeleton") == null or skip.has((ped as CollisionObject3D).get_rid()):
			continue
		var mid := ped.global_position + Vector3(0, 0.8, 0)
		if int(ped.state) == RAGDOLL:
			mid = ped._hips_world()
		if Geometry3D.get_closest_point_to_segment(mid, from, to).distance_to(mid) > REACH * 1.15 or not ped.is_visible_in_tree():
			continue
		var r := of_ped(ped, from, to, grow)
		if not r.is_empty() and float(r["t"]) < best_t:
			best_t = r["t"]
			best = r
			best["collider"] = ped
	for n in tree.get_nodes_in_group(SEATED):
		var inside: bool = through != null and far != Vector3.INF and n.host_is(through)
		var end := far if inside else to
		var mid3: Vector3 = (n as Node3D).global_position + Vector3(0, 0.8, 0)
		if Geometry3D.get_closest_point_to_segment(mid3, from, end).distance_to(mid3) > REACH * 1.15:
			continue
		var r3: Dictionary = n.body_ray(from, end, grow)
		if not r3.is_empty() and float(r3["t"]) < best_t:
			best_t = r3["t"]
			best = r3
			best["collider"] = n
	for n in tree.get_nodes_in_group(&"traffic_vehicles"):
		if not n.has_method("has_rider") or not n.has_rider():
			continue
		var mid2 := (n as Node3D).global_position + Vector3(0, 0.9, 0)
		if Geometry3D.get_closest_point_to_segment(mid2, from, to).distance_to(mid2) > REACH:
			continue
		var fig: Node3D = n.two_wheeler().rider
		var sk := fig.find_child("Skeleton3D", true, false) as Skeleton3D if fig != null else null
		if sk == null:
			continue
		var r2 := ray(sk, look_of(fig), from, to, null, grow)
		if not r2.is_empty() and float(r2["t"]) < best_t:
			best_t = r2["t"]
			best = r2
			best["collider"] = n
	return best
