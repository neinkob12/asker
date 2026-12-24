class_name Shot
extends RefCounted
## Schuss als Strahl und Verteilung des Treffers (Auftrag 54). Der Strahl läuft über die Ebenen 1 (Welt), 4 (Fahrzeuge),
## 8 (Passanten), 16 (Ragdoll-Knochen) und 32 (Gegenstände). Treffer gehen an:
##   Passanten und Verkäufer (auch liegende Körper, tote)  `Pedestrian.take_shot`, dazu Blutspritzer und -fleck
##   fahrbare Autos (`Vehicle`)                      `apply_damage`, Funken
##   Autos des Verkehrs, Bahn, parkende Autos        nur Funken
##   leichte Gegenstände (Gruppe physprops)          `PhysProps.kick` plus Stoß, Staub
##   Welt                                            Einschussloch und Staub
## Dazu (Auftrag 55): Schrot (mehrere Strahlen, `scale` nach Entfernung) und Nahkampf (`melee_target`: Kegel vor der Kamera).

const MASK := 1 | 4 | 8 | 32
const BIKE_FRAME := 0.8                  # so hoch (m) reicht das Rad selbst; darüber ist es nur noch der Mensch
const THROUGH_METAL := 0.6               # so viel vom Schaden kommt nach einem Türblech noch an (Auftrag 67)
const LYING_REACH := 0.65                # so viel weiter (m) reicht ein Schlag nach unten: man geht in die Knie oder tritt


## Strahl von `from` in Richtung `dir` über die Länge `length`. Leer, wenn nichts getroffen wird. Leute trifft er dort, wo sie gezeichnet
## sind (Auftrag 65, `BodyHit`): Das Ergebnis trägt dann zusätzlich `zone`, `part`, `side` und `bone`. Ihre Kapseln und die Kästen der
## Räder über dem Rahmen lassen Schüsse durch. Wer in dem Fahrzeug sitzt, das der Strahl trifft, wird durch Scheibe und Tür getroffen
## (Auftrag 67): Das Ergebnis trägt dann `entry` (der Treffer auf der Außenhaut), durch Blech bleibt nur ein Teil des Schadens (`THROUGH_METAL`).
static func cast(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float, exclude: Array = []) -> Dictionary:
	var to := from + dir.normalized() * length
	var skip: Array[RID] = []
	for e in exclude:
		skip.append(e)
	var hit := {}
	var bike := {}
	for i in 24:
		var q := PhysicsRayQueryParameters3D.create(from, to, MASK)
		q.collide_with_areas = false
		q.exclude = skip
		hit = space.intersect_ray(q)
		if hit.is_empty():
			break
		var col := hit["collider"] as Node
		if col.has_method("has_rider") and col.has_rider():
			if bike.is_empty():
				bike = hit
		elif not col is Pedestrian and not _within(col, from):
			break
		skip.append(hit["rid"])
		hit = {}
	# An Bord: Der eigene Wagenkasten hält die Kugel nicht mitten im Wagen auf (die Kästen der Teile stoßen am Gelenk aneinander)
	var wall: Node = null if hit.is_empty() else hit["collider"] as Node
	var body := BodyHit.cast(Engine.get_main_loop() as SceneTree, from, to if hit.is_empty() else hit["position"], exclude, 0.0, wall, to)
	if not body.is_empty() and not hit.is_empty() and float(body["t"]) > from.distance_to(hit["position"]):
		body["entry"] = hit                    # durch Scheibe oder Blech: dort bekommt der Wagen sein Loch
	if not bike.is_empty():
		var bt := from.distance_to(bike["position"])
		if not body.is_empty() and (body["collider"] == bike["collider"] or float(body["t"]) < bt):
			return body
		if (bike["position"] as Vector3).y - (bike["collider"] as Node3D).global_position.y < BIKE_FRAME:
			return bike
	return hit if body.is_empty() else body


## Beginnt der Schuss in dem Bahn- oder Buswagen, zu dem `col` gehört?
static func _within(col: Node, from: Vector3) -> bool:
	var cabin := cabin_of(col)
	return cabin != null and cabin.is_shell(col) and cabin.contains(from)


## Der Passant, zu dem ein getroffener Körper gehört (Körper selbst oder ein Ragdoll-Knochen), sonst null.
static func ped_of(node: Node) -> Pedestrian:
	var n := node
	for i in 8:
		if n == null:
			return null
		if n is Pedestrian:
			return n as Pedestrian
		n = n.get_parent()
	return null


## Verteilt einen Treffer. Gibt {kind, pos, normal, ped, zone, killed, damage} zurück; `kind` ist "none", "ped", "vehicle",
## "prop" oder "world". `gore` darf null sein (dann ohne Blut, Löcher und Funken). `scale` skaliert den Schaden (Schrot auf
## Entfernung, Maschinenpistole in der Ferne).
static func apply(hit: Dictionary, dir: Vector3, def: Dictionary, shooter_pos: Vector3, gore: Gore, scale := 1.0) -> Dictionary:
	var out := {"kind": "none", "pos": Vector3.ZERO, "normal": Vector3.UP, "ped": null, "zone": "", "killed": false, "damage": 0.0, "surface": "stone"}
	if hit.is_empty():
		return out
	var col := hit["collider"] as Node
	var pos: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	out["pos"] = pos
	out["normal"] = normal
	var ped := ped_of(col)
	if ped != null:
		var alive_before := not ped.dead
		ped.blade_hit = bool(def.get("blade", false))
		var r := ped.take_shot(dir, float(def.get("damage", 10.0)) * scale, shooter_pos, pos, def.get("zones", {}))
		out["kind"] = "ped"
		out["ped"] = ped
		out["zone"] = r["zone"]
		out["damage"] = r["damage"]
		out["killed"] = bool(r["killed"]) and alive_before
		if gore != null and (float(r["damage"]) > 0.0 or bool(r.get("lying", false))):
			bleed_on_hit(gore, ped, pos, dir, normal, float(r["damage"]), bool(out["killed"]))
		return out
	# Fahrer auf Rad oder Roller im Verkehr (Strang `riders`): der Körper meldet Zone, Schaden und Tod selbst (leer, wenn niemand
	# darauf sitzt oder das System fehlt)
	var cover := pierce(hit["entry"], dir, gore, scale) if hit.has("entry") else 1.0
	if col.has_method("take_shot"):
		col.set_meta("shot_zone", String(hit.get("zone", "")))
		var rr: Dictionary = col.call("take_shot", dir, float(def.get("damage", 10.0)) * scale * cover, shooter_pos, pos, def.get("zones", {}))
		if bool(rr.get("rider_hit", false)):
			var rider := rr.get("ped") as Node3D
			out["kind"] = "ped"
			out["ped"] = rider
			out["zone"] = rr["zone"]
			out["damage"] = rr["damage"]
			out["killed"] = bool(rr["killed"])
			if col.has_method("bleed"):                # sitzt in einem Fahrzeug: Das Blut bleibt im Wagen
				if gore != null and (float(rr["damage"]) > 0.0 or col.dead()):
					col.bleed(gore, pos, dir, normal, float(rr["damage"]), bool(rr["killed"]), rr.get("site", {}))
				return out
			if gore != null and float(rr["damage"]) > 0.0 and rider != null:
				gore.spurt(pos, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
				gore.stain_at(pos + dir.normalized() * 0.7, 0.45 + minf(float(rr["damage"]) / 90.0, 0.4))
				if out["killed"]:
					var rid := rider.get_instance_id()
					rider.get_tree().create_timer(1.3).timeout.connect(func() -> void:
						var body := instance_from_id(rid) as Node3D            # über die Kennung: freigegeben = null, kein Fehler
						if body != null and is_instance_valid(gore) and gore.is_inside_tree():
							gore.stain_at(body.global_position, CrimeBalance.BODY_BLOOD_SIZE))
			return out
	var w := apply_world(hit, dir, def, gore, scale, true)
	out["kind"] = w["kind"]
	out["surface"] = w["surface"]
	return out


## Eine Kugel geht durch die Außenhaut eines Fahrzeugs: Loch oder Sprung in der Scheibe (`glass_hit`), sonst Funken am Blech. Gibt zurück,
## welcher Teil des Schadens dahinter noch ankommt.
static func pierce(entry: Dictionary, dir: Vector3, gore: Gore, scale := 1.0) -> float:
	var what := ShotSurface.of(entry)
	if _glass(entry["collider"] as Node, entry["position"], dir):
		what = "glass"
	_show(what, entry, dir, gore, scale, false)
	return 1.0 if what == "glass" else THROUGH_METAL


## Trifft die Kugel an `pos` eine Scheibe des Fahrzeugs `skin`? Es zeigt dann selbst Loch und Risse.
static func _glass(skin: Node, pos: Vector3, dir: Vector3) -> bool:
	if skin == null or not is_instance_valid(skin):
		return false
	if skin.has_method("glass_hit"):
		return bool(skin.call("glass_hit", pos, dir))
	var cabin := cabin_of(skin)
	return cabin != null and bool(cabin.glass_hit(pos, dir))


## Der begehbare Wagen (`transit_vehicle.gd`), zu dessen Kasten `node` gehört, sonst null.
static func cabin_of(node: Node) -> Node3D:
	if node == null or not is_instance_valid(node):
		return null
	var c: Variant = node.get_meta("interactable") if node.has_meta("interactable") else node.get("transit")
	return c as Node3D if c is Node3D and (c as Node).has_method("is_shell") else null


## Der begehbare Wagen, in dem `p` liegt, sonst null.
static func cabin_at(tree: SceneTree, p: Vector3) -> Node3D:
	for v: Node3D in tree.get_nodes_in_group("transit_vehicles"):
		if v.contains(p):
			return v
	return null


## Schuss aus einem Wagen heraus: Wo die Kugel die Innenwand trifft, bleibt ein Loch in Scheibe oder Blech (sie fliegt weiter).
static func leave_cabin(tree: SceneTree, from: Vector3, dir: Vector3, hit: Dictionary, gore: Gore) -> void:
	var cabin := cabin_at(tree, from)
	if cabin == null:
		return
	var wall: Dictionary = cabin.inside_hit(from, from + dir.normalized() * 40.0)
	if wall.is_empty() or not hit.is_empty() and from.distance_to(hit["position"]) < from.distance_to(wall["position"]):
		return
	_show("glass" if cabin.glass_hit(wall["position"], dir) else "metal", wall, dir, gore, 1.0, false)


## Blutspritzer und -fleck eines Treffers auf einen Passanten (bei einem Toten zusätzlich der Fleck unter dem Körper).
static func bleed_on_hit(gore: Gore, ped: Pedestrian, pos: Vector3, dir: Vector3, normal: Vector3, damage: float, killed: bool) -> void:
	gore.spurt(pos, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
	gore.stain_at(pos + dir.normalized() * 0.7, 0.45 + minf(damage / 90.0, 0.4))
	if killed:
		var pid := ped.get_instance_id()
		ped.get_tree().create_timer(1.3).timeout.connect(func() -> void:
			var body := instance_from_id(pid) as Node3D                      # über die Kennung: freigegeben = null, kein Fehler
			if body != null and is_instance_valid(gore) and gore.is_inside_tree():
				gore.stain_at(body.global_position, CrimeBalance.BODY_BLOOD_SIZE))


## Treffer auf alles außer Passanten: Autos, Gegenstände, Welt. `holes` = Einschussloch in der Welt (Schlag und Stich lassen
## nur Staub). Gibt {kind: "vehicle"|"prop"|"world", surface: Material nach `ShotSurface`} zurück.
static func apply_world(hit: Dictionary, dir: Vector3, def: Dictionary, gore: Gore, scale := 1.0, holes := true) -> Dictionary:
	var col := hit["collider"] as Node
	var pos: Vector3 = hit["position"]
	# Auftrag 56: das System `carfire` rechnet den Motorschaden für alle Autos (auch geparkte und im Verkehr) und setzt `claimed`
	var shot := {"node": col, "pos": pos, "dir": dir, "weapon": String(def.get("short", "")), "scale": scale, "holes": holes, "claimed": false}
	if col is Vehicle or col.is_in_group("traffic_vehicles") or col.has_meta("parked_car") or col.is_in_group("burn_wrecks") \
			or col.is_in_group("twowheelers") or col.is_in_group("fallen_bikes") or (col is CollisionObject3D and (col as CollisionObject3D).collision_layer & 128 != 0):      # Zweiräder, auch am Straßenrand (Auftrag 67)
		Events.send("vehicle_shot", shot)
	var out := {"kind": "vehicle", "surface": ShotSurface.of(hit)}
	if holes and _glass(col, pos, dir):
		out["surface"] = "glass"
	if bool(shot["claimed"]) or col.is_in_group("traffic_vehicles") or col.is_in_group("trams") or cabin_of(col) != null or col.has_meta("parked_car"):
		_show(out["surface"], hit, dir, gore, scale, false)
	elif col is Vehicle:
		(col as Vehicle).apply_damage(float(def.get("vehicle_damage", 8.0)) * scale, (col as Vehicle).to_local(pos))
		_show(out["surface"], hit, dir, gore, scale, false)
	elif col is RigidBody3D and col.is_in_group("physprops"):
		var rb := col as RigidBody3D
		PhysProps.kick(rb, pos, dir)
		rb.apply_impulse(dir.normalized() * float(def.get("prop_impulse", 3.0)) * scale, pos - rb.global_position)
		_show(out["surface"], hit, dir, gore, scale, false)
		out["kind"] = "prop"
	else:
		if String(out["surface"]) == "glass":            # Auftrag 67 (`details`): die Scheibe bricht, das Loch zeichnet sie dann selbst
			var glass := {"pos": pos, "dir": dir, "source": ("pellet" if def.has("pellets") else "shot") if holes else ("stab" if String(def.get("short", "")) == "Messer" else "melee"), "claimed": false}
			Events.send("glass_hit", glass)
			holes = holes and not bool(glass["claimed"])
		_show(out["surface"], hit, dir, gore, scale, holes)
		out["kind"] = "world"
	return out


## Einschlag zeigen: je Material Staub, Splitter, Funken und Loch (`GunFx`); ohne das System wie früher über `Gore`.
static func _show(kind: String, hit: Dictionary, dir: Vector3, gore: Gore, scale: float, hole: bool) -> void:
	if gore == null:
		return
	var pos: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if GunFx.current != null:
		GunFx.current.impact(kind, pos, normal, dir.normalized(), clampf(scale, 0.5, 1.4), hole)
	elif kind == "metal":
		gore.sparks(pos, normal)
	else:
		if hole:
			gore.hole(pos, normal)
		gore.dust(pos, normal)


## Der Liegende, auf den `dir` zeigt (Tritt, Hieb, Stich nach unten): {ped, pos, dist, zone, bone …} oder leer (Auftrag 65).
static func lying_target(tree: SceneTree, from: Vector3, dir: Vector3, reach: float, max_dist := INF) -> Dictionary:
	var best := {}
	var best_t := minf(reach + LYING_REACH, max_dist)
	for n in tree.get_nodes_in_group(BodyHit.BODIES):
		var p := n as Pedestrian
		if p == null or not is_downed(p) or p.state == Pedestrian.State.STAGGER or p.is_protected() or p.global_position.distance_to(from) > 4.5:
			continue
		var r := BodyHit.of_ped(p, from, from + dir.normalized() * best_t, 0.12)
		if not r.is_empty() and float(r["t"]) < best_t:
			best_t = r["t"]
			best = r
			best["ped"] = p
			best["pos"] = r["position"]
			best["dist"] = r["t"]
	return best


## Wer in einem Fahrzeug sitzt und in Reichweite eines Schlags ist (Auftrag 67): das Ergebnis von `BodyHit.cast` oder leer. Erst genau unter dem
## Fadenkreuz, dann etwas daneben; Wände und Blech dazwischen zählen.
static func seated_target(tree: SceneTree, space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float, exclude: Array = []) -> Dictionary:
	var hit := cast(space, from, dir, reach, exclude)
	if not hit.is_empty() and (hit["collider"] as Node).is_in_group(BodyHit.SEATED) and not hit.has("entry"):
		return hit
	var end := from + dir.normalized() * reach
	if not hit.is_empty():
		end = hit["position"]
	var near := BodyHit.cast(tree, from, end, exclude, 0.16)
	return near if not near.is_empty() and (near["collider"] as Node).is_in_group(BodyHit.SEATED) else {}


## Zustände, in denen ein Passant schon am Boden ist (`lying_target` trifft ihn trotzdem).
static func is_downed(ped: Pedestrian) -> bool:
	return ped.dead or ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.GETUP, Pedestrian.State.DEAD]


## Ziel eines Nahkampfschlags: der Passant, der im Kegel `arc_deg` vor `dir` innerhalb von `reach` steht (der am besten
## getroffene), sonst das, was der Strahl trifft (Auto, Gegenstand, Wand). Wände zwischen Kamera und Ziel zählen.
## Gibt {kind: "ped"|"env"|"none", ped, pos (Trefferpunkt am Körper), dist, hit (Strahl-Ergebnis bei "env")} zurück.
static func melee_target(tree: SceneTree, space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float, arc_deg: float, exclude: Array = []) -> Dictionary:
	var out := {"kind": "none", "ped": null, "pos": from + dir * reach, "dist": reach, "hit": {}}
	var ray := cast(space, from, dir, reach, exclude)
	if ray.has("entry"):
		ray = ray["entry"]                              # die Klinge endet an Tür und Scheibe; durch ein offenes Fenster lässt der Wagen (`take_punch`)
	var env_dist := INF
	if not ray.is_empty():
		var rp := ped_of(ray["collider"] as Node)
		if rp == null:
			env_dist = from.distance_to(ray["position"])
			out["kind"] = "env"
			out["hit"] = ray
			out["pos"] = ray["position"]
			out["dist"] = env_dist
	var exact := {}
	if not ray.is_empty() and ray.has("zone") and ray["collider"] is Pedestrian and not is_downed(ray["collider"]):
		exact = ray                                     # der Hieb zeigt genau auf einen Körper
	var best: Pedestrian = null
	var best_score := INF
	var best_pos := Vector3.ZERO
	var seen := {}
	for n in tree.get_nodes_in_group(BodyHit.BODIES):
		var p := n as Pedestrian
		if p == null or seen.has(p.get_instance_id()):
			continue
		seen[p.get_instance_id()] = true
		if is_downed(p) or p.is_protected() or not p.is_visible_in_tree():
			continue
		var s: float = p.model.scale.y if p.model != null else 1.0
		var chest := p.global_position + Vector3(0, ArmsBalance.MELEE_TARGET_HEIGHT * s, 0)
		var v := chest - from
		var d := v.length()
		if d - ArmsBalance.MELEE_BODY_RADIUS > reach:
			continue
		var ang := rad_to_deg(dir.angle_to(v))
		var arc := arc_deg + (1.0 - clampf(d / 1.1, 0.0, 1.0)) * 45.0       # ganz nah zählt auch seitlich
		if ang > arc:
			continue
		if d > env_dist + 0.3:                                              # hinter einer Wand oder einem Auto
			continue
		var lq := PhysicsRayQueryParameters3D.create(from, p.global_position + Vector3(0, ArmsBalance.MELEE_LOS_HEIGHT * s, 0), 1 | 4)
		lq.exclude = exclude
		if not space.intersect_ray(lq).is_empty():
			continue
		var score := ang + d * 3.0
		if score < best_score:
			best_score = score
			best = p
			var flat := Vector2(v.x, v.z).length()
			var y := clampf(from.y + dir.y * flat / maxf(Vector2(dir.x, dir.z).length(), 0.2), p.global_position.y + 0.12, p.global_position.y + 1.72 * s)
			best_pos = Vector3(p.global_position.x, y, p.global_position.z)
	if best == null:
		var low := lying_target(tree, from, dir, reach, env_dist + 0.25)
		if not low.is_empty():
			out["kind"] = "ped"
			out["ped"] = low["ped"]
			out["pos"] = low["pos"]
			out["dist"] = low["dist"]
		return out
	else:
		out["kind"] = "ped"
		out["ped"] = best
		if not exact.is_empty() and exact["collider"] == best:
			best_pos = exact["position"]
		out["pos"] = best_pos
		out["dist"] = from.distance_to(best_pos)
	return out
