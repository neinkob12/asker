extends Node
## Zweiräder brennen (Auftrag 67, docs/details-autos.md): Schüsse in den Tank, ein Feuer daneben oder eine Explosion zünden Rad, E-Roller, Moped und
## Motorrad an. Das Feuer ist ein gewöhnliches `Blaze` (Gruppe `fires`, gelöscht über `fire_douse`, Schaden an Leuten über `FireHarm`); hier stehen nur
## Zünden, Abbrennen, Schmelzen und Verpuffen. Die Werte je Art sind Daten in `bike_fire_data.gd`. Das brennende Ding ist immer ein `FallenBike`,
## das `RunOver` als Wrack verwaltet (niemand steigt mehr auf, es verschwindet wie andere Wracks).

const D := preload("res://scripts/details/bike_fire_data.gd")
const CarfireBalance := preload("res://scripts/carfire/carfire_balance.gd")

var sys: Node
var burning: Array = []                  # {bike, kind, fire, t, life, fuse, melted, skins, by, job}
var stats := {"lit": 0, "tank": 0, "spread": 0, "boom": 0, "doused": 0, "jumped": 0}
var _tank := {}                          # Kennung -> Schaden am Tank
var _heat := {}                          # Kennung oder Fundnummer -> Sekunden im Feuer
var _tick := 0.0
var _melted := {}                        # Netz -> geschmolzenes Netz (ein Modell schmilzt immer gleich)


func setup(s: Node) -> void:
	sys = s
	Events.on("vehicle_shot", _on_shot)
	Events.on("vehicle_exploded", _on_blast)
	Events.on("vehicle_blast", _on_blast)


func _exit_tree() -> void:
	Events.off("vehicle_shot", _on_shot)
	Events.off("vehicle_exploded", _on_blast)
	Events.off("vehicle_blast", _on_blast)
	for e: Dictionary in burning:
		_finish_job(e)


func clear() -> void:
	for e: Dictionary in burning:
		_finish_job(e)
	burning.clear()
	_tank.clear()
	_heat.clear()


func _system(key: String) -> Node:
	return (sys.game.systems as Dictionary).get(key)


# ------------------------------------------------------------------------------------------------------ Wer brennt an?

## Zweirad hinter einem Körper oder an einer Stelle: {node, kind} oder {node, kind, cell, m} für eins vom Straßenrand (noch ein Bild).
func _find(node: Node3D, pos: Vector3) -> Dictionary:
	if node is TwoWheeler or node is FallenBike:
		return {"node": node, "kind": node.get("kind"), "xf": node.global_transform}
	if node.is_in_group("traffic_vehicles"):
		var veh: Variant = node.get("veh")
		if veh != null and D.KINDS.has(String(veh.kind)):
			return {"node": node, "kind": String(veh.kind), "xf": node.global_transform}
		return {}
	var list := _roadside(pos, 1.3)
	return list[0] if not list.is_empty() else {}


## Abgestellte Zweiräder am Straßenrand im Umkreis, das nächste zuerst.
func _roadside(pos: Vector3, reach: float) -> Array:
	var ob := _system("obstacles")
	var out: Array = []
	if ob == null or ob.get("chunks") == null:
		return out
	for c: Vector2i in ob._cells_near(pos, reach):
		for m: Dictionary in ob.chunks.cells[c]["standing"]:
			if m["gone"] or not FindsChunks.TWO.has(m["key"]):
				continue
			var at: Vector3 = (m["xf"] as Transform3D).origin
			var d := Vector2(at.x - pos.x, at.z - pos.z).length()
			if d < reach and absf(at.y - pos.y) < 2.5:
				out.append({"node": null, "kind": FindsChunks.TWO[m["key"]][0], "cell": c, "m": m, "d": d, "xf": ObstaclesSystem._pose(m["xf"])[0]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	return out


func _on_shot(d: Dictionary) -> void:
	if not bool(d.get("holes", true)):
		return
	var t := _find(d["node"], d["pos"])
	if t.is_empty() or not D.KINDS.has(t["kind"]) or not D.KINDS[t["kind"]].has("tank"):
		return
	var spec: Dictionary = D.KINDS[t["kind"]]
	var local: Vector3 = (t["xf"] as Transform3D).affine_inverse() * (d["pos"] as Vector3)
	if local.distance_to(spec["tank"][0]) > float(spec["tank"][1]):
		return
	stats["tank"] += 1
	var id: Variant = t["m"]["id"] if t.has("m") else (t["node"] as Node).get_instance_id()
	_tank[id] = float(_tank.get(id, 0.0)) + float(CarfireBalance.WEAPON.get(String(d.get("weapon", "")), CarfireBalance.WEAPON_DEFAULT)) * float(d.get("scale", 1.0))
	if float(_tank[id]) >= float(spec["health"]):
		_tank.erase(id)
		_light(t, "player", true)


func _on_blast(d: Dictionary) -> void:
	var src := d.get("vehicle") as Node3D
	if src == null or not d.has("box") or src.global_position.distance_to(sys.player_pos()) > 120.0:
		return
	for t: Dictionary in _near(src.global_position, 6.0):
		if t["node"] != src and Blast.gap(src, d["box"], (t["xf"] as Transform3D).origin) < D.BLAST_CATCH * float(d.get("blast", 1.0)):
			_light(t, "", false)


## Alles, was brennen kann, im Umkreis.
func _near(pos: Vector3, reach: float) -> Array:
	var out := _roadside(pos, reach)
	for group: String in ["twowheelers", "fallen_bikes", "traffic_vehicles"]:
		for n in get_tree().get_nodes_in_group(group):
			var b := n as Node3D
			if b == null or b.is_queued_for_deletion() or b.global_position.distance_to(pos) > reach or b.has_meta("burnt"):
				continue
			if group == "traffic_vehicles" and not (b.has_method("has_rider") and b.call("has_rider")):
				continue
			var t := _find(b, b.global_position)
			if not t.is_empty() and D.KINDS.has(t["kind"]):
				out.append(t)
	return out


## Zündet das Zweirad `node` an (Verkehr, abgestellt, liegend oder unter dem Spieler). Gibt den brennenden Körper zurück oder null.
func ignite(node: Node3D, by := "", tank := false) -> FallenBike:
	var t := _find(node, node.global_position)
	return _light(t, by, tank) if not t.is_empty() else null


func _light(t: Dictionary, by: String, tank: bool) -> FallenBike:
	if burning.size() >= D.MAX_BURNING:
		return null
	var f := _host(t, tank)
	if f == null or f.has_meta("burnt") or f.two == null:
		return null
	var kind := f.kind
	var spec: Dictionary = D.KINDS[kind]
	f.set_meta("burnt", true)
	f.set_meta("keep_live", true)
	var spots: Array = []
	for s: Array in spec["spots"]:
		var half: Vector3 = s[1]
		spots.append({"pos": s[0], "extent": half, "size": float(s[2]) * float(spec["size"]), "after": s[3], "zone": AABB((s[0] as Vector3) - half - Vector3(0.12, 0.35, 0.12), half * 2.0 + Vector3(0.24, 0.6, 0.24))})
	var fire := Blaze.start(f, spots, Vector3(0, 0.95, 0.1), float(spec["size"]))
	fire.burn_time = float(spec["burn"])
	var e := {"bike": f, "kind": kind, "fire": fire, "t": 0.0, "life": float(spec["burn"]), "fuse": float(spec.get("fuse", INF)), "melted": false, "skins": [], "by": by, "job": -1, "out": {}, "warned": false}
	if tank:
		e["fuse"] = float(e["fuse"]) * 0.6                    # der Sprit läuft schon aus
	fire.fuse = func() -> float: return float(e["fuse"])
	for mi: MeshInstance3D in f.two.model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or f.two.rider != null and f.two.rider.is_ancestor_of(mi):
			continue
		var skin := CarFx.burn_skin(mi.global_transform.affine_inverse() * (f.two.model.global_transform * (spec["source"] as Vector3)))
		mi.material_overlay = skin
		e["skins"].append({"mi": mi, "skin": skin})
	_start_job(e)
	burning.append(e)
	stats["lit"] += 1
	if by == "player":
		Events.send("crime", {"kind": "arson", "pos": f.global_position, "severity": D.CRIME_SEVERITY})
	return f


## Aus dem, was da steht, fährt oder liegt, wird ein Körper, der brennen kann. Wer darauf saß, springt ab.
func _host(t: Dictionary, tank: bool) -> FallenBike:
	var ob := _system("obstacles")
	var f: FallenBike = null
	var upright := false
	var node: Node3D = t["node"]
	if ob == null and not node is FallenBike:
		return null
	if t.has("m"):
		var had: int = ob.loose.size()
		ob._loosen_find(t["cell"], t["m"])
		if ob.loose.size() > had:
			f = ob.loose[-1]["bike"]
			upright = (t["m"]["xf"] as Transform3D).basis.y.normalized().y > 0.7
	elif node is FallenBike:
		f = node
		if f.wrecked:
			return f
	elif node is TwoWheeler:
		var two := node as TwoWheeler
		if two.mounted:
			var riding: Node = sys.game.riding
			if riding.mounted != two:
				return null
			riding.force_dismount()
			stats["jumped"] += 1
			sys.game.hud.toast("Es brennt! Weg vom Tank." if D.KINDS[two.kind].has("tank") else "Dein Untersatz brennt!", "bad")
		upright = two.fallen <= 0.0
		ob._loosen_own(two)
		f = two.get_parent() as FallenBike
	else:
		var riders := _system("riders")
		if riders == null:
			return null
		var side: Vector3 = node.global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0)
		var r: Dictionary = riders.knock_off(node, {"impulse": side * 2.4, "cause": "fire", "damage": 4.0, "from": node.global_position})
		if not bool(r["ok"]):
			return null
		f = r["bike"]
		stats["jumped"] += 1
		if tank and randf() < D.RIDER_CATCH and _system("carfire") != null:
			_system("carfire").harm.set_alight(r["ped"], node.global_position)
	if f == null:
		return null
	ob.run_over._retire(f)
	if upright:                                       # es steht noch auf dem Ständer, bis der Reifen darunter wegschmilzt
		f.tips = false
		f.parked = true
	return f


# ------------------------------------------------------------------------------------------------------ Verlauf

func tick(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = D.SPREAD_TICK
		_spread()
	for i in range(burning.size() - 1, -1, -1):
		var e: Dictionary = burning[i]
		if not is_instance_valid(e["bike"]) or not is_instance_valid(e["fire"]):
			_finish_job(e)
			burning.remove_at(i)
		elif not _burn(e, delta):
			burning.remove_at(i)


## Ein Bild Brand. Gibt false zurück, wenn es vorbei ist (ausgebrannt oder gelöscht).
func _burn(e: Dictionary, delta: float) -> bool:
	var f: FallenBike = e["bike"]
	var fire: Blaze = e["fire"]
	if fire.state == "out":
		if float(e["t"]) < float(e["life"]) * 0.9:
			stats["doused"] += 1
		_heat_off(e)
		_finish_job(e)
		f.remove_meta("keep_live")
		return false
	if fire.state == "burning":
		e["t"] = float(e["t"]) + delta * clampf(fire.power * 1.4, 0.2, 1.0)
	var share := float(e["t"]) / float(e["life"])
	var eaten := clampf(share / D.EAT, 0.0, 1.0) * 2.4
	for s: Dictionary in e["skins"]:
		if s["skin"] != null:
			(s["skin"] as ShaderMaterial).set_shader_parameter("reach", eaten)
			(s["skin"] as ShaderMaterial).set_shader_parameter("hot", fire.power)
	if not is_inf(float(e["fuse"])) and fire.fuse_runs():
		e["fuse"] = float(e["fuse"]) - delta
		if float(e["fuse"]) < 2.2 and not e["warned"]:
			e["warned"] = true
			fire.flare(1.45)
			_scare(f)
		if float(e["fuse"]) <= 0.0:
			_puff(e)
	if not e["melted"] and share > D.MELT_AT and (int(e["job"]) < 0 or WorkerThreadPool.is_task_completed(int(e["job"]))):
		_melt(e)
	return true


func _scare(f: FallenBike) -> void:
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped != null and ped.is_inside_tree() and not ped.dead and not ped.has_meta("burning") and not ped.is_protected() and ped.role != "officer" and not ped.has_meta("crew") \
				and ped.global_position.distance_to(f.global_position) < D.FEAR_REACH:
			ped.panic(f.global_position)


## Der Tank verpufft: kleiner Feuerball, das Gerippe hüpft und kippt.
func _puff(e: Dictionary) -> void:
	var f: FallenBike = e["bike"]
	var spec: Dictionary = D.KINDS[e["kind"]]
	e["fuse"] = INF
	stats["boom"] += 1
	var pos: Vector3 = f.global_transform * (spec["tank"][0] as Vector3)
	CarFx.boom(sys.game, pos, float(spec["boom"]))
	var box := AABB(Vector3(-0.3, 0, -0.95), Vector3(0.6, 1.0, 1.9))
	_melt(e)
	f.wake()
	f.apply_central_impulse(Vector3(randf_range(-0.4, 0.4), 2.6, randf_range(-0.4, 0.4)) * f.mass)
	f.apply_torque_impulse(f.global_transform.basis.z * f.mass * randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0))
	Blast.run(f, pos, box, float(spec["blast"]))
	Events.send("vehicle_blast", {"vehicle": f, "pos": pos, "blast": float(spec["blast"]), "box": box})
	(e["fire"] as Blaze).after_blast(minf(float(e["life"]) * 0.55, (e["fire"] as Blaze).burn_time))


## Feuer greift auf Zweiräder daneben über.
func _spread() -> void:
	if burning.size() >= D.MAX_BURNING:
		return
	var seen := {}
	for fire: Blaze in get_tree().get_nodes_in_group("fires"):
		if fire.state != "burning" or fire.power < 0.4 or fire.aim_point().distance_to(sys.player_pos()) > D.SPREAD_FAR:
			continue
		for t: Dictionary in _near(fire.aim_point(), fire.radius + 2.2):
			if t["node"] == fire.owner_node or t["node"] != null and (t["node"] as Node).has_meta("burnt"):
				continue
			var xf: Transform3D = t["xf"]
			var gap := minf(fire.gap(xf.origin), minf(fire.gap(xf * Vector3(0, 0, 0.6)), fire.gap(xf * Vector3(0, 0, -0.6))))
			if gap > D.SPREAD_GAP:
				continue
			var id: Variant = t["m"]["id"] if t.has("m") else (t["node"] as Node).get_instance_id()
			seen[id] = float(_heat.get(id, 0.0)) + D.SPREAD_TICK * lerpf(1.0, 0.4, clampf(gap / D.SPREAD_GAP, 0.0, 1.0))
			if float(seen[id]) >= float(D.KINDS[t["kind"]]["catch"]):
				seen.erase(id)
				if _light(t, "", false) != null:
					stats["spread"] += 1
				_heat = seen
				return                                   # höchstens eins je Runde
	_heat = seen


# ------------------------------------------------------------------------------------------------------ Schmelzen

## Rechnet im Hintergrund vor, wie die Teile geschmolzen aussehen: Reifen verbrannt, Kunststoff und Sattel herabgesackt.
func _start_job(e: Dictionary) -> void:
	var todo: Array = []
	for s: Dictionary in e["skins"]:
		var mesh: Mesh = (s["mi"] as MeshInstance3D).mesh
		if _melted.has(mesh) or todo.any(func(x: Array) -> bool: return x[0] == mesh):
			continue
		var parts: Array = []
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			parts.append([m.resource_name if m != null else "", mesh.surface_get_arrays(i)])
		todo.append([mesh, parts])
	if todo.is_empty():
		return
	var out: Dictionary = e["out"]
	var droop := float(D.KINDS[e["kind"]]["droop"])
	e["job"] = WorkerThreadPool.add_task(func() -> void:
		for x: Array in todo:
			out[x[0]] = _melt_arrays(x[1], droop), false, "Zweirad schmelzen")


func _finish_job(e: Dictionary) -> void:
	if int(e["job"]) < 0:
		return
	PoolWait.done(int(e["job"]))
	e["job"] = -1
	for mesh: Mesh in e["out"]:
		var m := ArrayMesh.new()
		for arrays: Array in e["out"][mesh]:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if m.get_surface_count() == 0:
			m = null
		_melted[mesh] = m
	(e["out"] as Dictionary).clear()


const GONE := ["rubber", "light_front", "light_rear"]
const SOFT := ["plastic", "gloss", "paint"]
static func _melt_arrays(parts: Array, droop: float) -> Array:
	var out: Array = []
	for part: Array in parts:
		if GONE.has(part[0]):
			continue
		var a: Array = (part[1] as Array).duplicate()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if SOFT.has(part[0]) and not v.is_empty():
			var box := AABB(v[0], Vector3.ZERO)
			for p in v:
				box = box.expand(p)
			var hang := droop * (1.0 if part[0] == "plastic" else 0.45)
			for i in v.size():
				var p := v[i]
				# Zapfen und Mulden: Es läuft nach unten, unten am weitesten, und wird dabei dünner
				var w := sin(p.x * 31.0 + p.z * 19.0) * 0.5 + sin(p.z * 43.0 - p.x * 12.0) * 0.5
				var low := 1.0 - (p.y - box.position.y) / maxf(box.size.y, 0.05)
				p.y -= hang * (0.25 + 0.75 * low) * (0.6 + 0.7 * maxf(w, -0.4))
				p.x *= lerpf(1.0, 0.82, 1.0 - low)
				v[i] = p
			a[Mesh.ARRAY_VERTEX] = v
		out.append(a)
	return out


func _melt(e: Dictionary) -> void:
	if e["melted"]:
		return
	e["melted"] = true
	_finish_job(e)
	var f: FallenBike = e["bike"]
	for s: Dictionary in e["skins"]:
		var mi: MeshInstance3D = s["mi"] if is_instance_valid(s["mi"]) else null
		if mi == null:
			continue
		if _melted.has(mi.mesh):
			mi.mesh = _melted[mi.mesh]
		for i in mi.get_surface_override_material_count():
			mi.set_surface_override_material(i, null)
		mi.material_overlay = null
		mi.material_override = _char()
		s["skin"] = null
	if f.parked:                                      # der Reifen ist weg: jetzt fällt es um
		f.wake()
		f.tips = true


static var _char_mat: StandardMaterial3D
## Ausgeglühtes Blech mit Asche: heller als am Autowrack, sonst ist ein so kleines Gerippe im Schatten nur ein schwarzer Fleck.
static func _char() -> StandardMaterial3D:
	if _char_mat == null:
		_char_mat = CarFx.char_material().duplicate()
		_char_mat.albedo_color = Color(2.7, 2.5, 2.35)
		_char_mat.uv1_scale = _char_mat.uv1_scale * 2.5
		_char_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _char_mat


func _heat_off(e: Dictionary) -> void:
	for s: Dictionary in e["skins"]:
		if s["skin"] != null:
			(s["skin"] as ShaderMaterial).set_shader_parameter("hot", 0.0)


# ------------------------------------------------------------------------------------------------------ Testmenü

func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Nächstes Zweirad anzünden", func() -> String:
		var list := _near(sys.player_pos(), 40.0)
		var me: Vector3 = sys.player_pos()
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["xf"] as Transform3D).origin.distance_to(me) < (b["xf"] as Transform3D).origin.distance_to(me))
		for t: Dictionary in list:
			if _light(t, "", false) != null:
				return "Es brennt: %s" % t["kind"]
		return "Kein Zweirad in der Nähe")
