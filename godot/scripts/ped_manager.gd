class_name PedManager
extends Node3D
## Navigationsnetz laden und Passanten auf den Gehwegen verteilen.
## Auftrag 55 (Strang `stream2`, Teil B): Die Passanten des Verwalters sind nur gebaut, solange der Betrachter nahe ist. Wer weit weg ist
## und nichts tut, wird ein Datensatz in `pool` (`pool_ped`) und kommt beim Näherkommen mit gleichem Aussehen und am gleichen Ort wieder
## (`wake_record`). `peds` enthält nur die gebauten Figuren. Die Stufen nach Abstand rechnet `ActorLod` (scripts/stream/actor_lod.gd).

var region: NavigationRegion3D
var street_regions: Array[NavigationRegion3D] = []   # Übergänge, Fahrbahn, Gleise (Auftrag 56)
var crossings: Crossings                 # Übergänge für Passanten, Vorrang der Bahn (Auftrag 56)
var peds: Array[Pedestrian] = []         # nur gebaute Figuren (die im Pool fehlen hier)
var actors: ActorStream                 # Laden nach Bedarf für Passanten (Auftrag 55, scripts/stream/actor_stream.gd)
var lod: ActorLod                        # Stufenleiter und Pool (Auftrag 55, Teil B)
var pool: Array = []                     # Datensätze: {"i", "seed", "pos", "yaw", "name"}
var _recycle_t := 0.0
var _recycle_view := Vector3.ZERO
var crowd := 1.0                          # Anteil der Leute, die gerade unterwegs sind (Auftrag 69, betrieb/rhythm.gd): nachts und sonntags früh weniger
var total := 0                           # alle Passanten des Verwalters (gebaute und im Pool)


func setup(count: int, _avoid: Vector3 = Vector3.ZERO) -> void:
	actors = ActorStream.new()
	add_child(actors)
	var main_args = get_parent().get("args") if get_parent() != null else null
	var stream_on: bool = main_args == null or String((main_args as Dictionary).get("stream", "1")) != "0"
	# `-- --akteure=0` schaltet nur Teil B ab (Stufen, Pool, Fahrzeugkörper nach Abstand): für den Vergleich in tools/census.gd
	var lod_on: bool = stream_on and (main_args == null or String((main_args as Dictionary).get("akteure", "1")) != "0")
	actors.enabled = StreamBalance.ACTORS_ENABLED and stream_on
	lod = ActorLod.new()
	add_child(lod)
	lod.enabled = ActorBalance.ENABLED and lod_on
	lod.pooling = ActorBalance.POOL_ENABLED and lod.enabled
	region = NavigationRegion3D.new()
	region.name = "Gehwege"
	region.navigation_mesh = load("res://data/navmesh.res") as NavigationMesh
	add_child(region)
	_add_street_nets()
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Warten, bis das Navmesh wirklich in der Karte steht (die erste Synchronisierung kommt erst nach ein paar Bildern)
	var waited := 0
	var probe := Vector3(-4.0, 0.0, 31.5)
	while waited < 300:
		var nm := region.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(nm) > 0 and NavigationServer3D.region_get_closest_point(region.get_rid(), probe).distance_to(probe) < 6.0:
			break
		await get_tree().physics_frame
		waited += 1
	var map := region.get_world_3d().navigation_map
	NavPoints.setup(region.navigation_mesh, region.global_transform, map)     # schnelle Zufallspunkte (Leistung, 20.12.2026)
	NavPoints.setup_any(_all_nets(), region.get_rid())
	crossings = Crossings.new()
	crossings.name = "Uebergaenge"
	add_child(crossings)
	crossings.setup(get_parent())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	total = count
	# Alle Orte zuerst würfeln (immer dieselbe Reihenfolge), gebaut wird nur, was nahe am Betrachter liegt, und nicht alles in einem Bild
	# Auftrag 56: rund um den Betrachter, nicht über die ganze Karte (die ist fünfmal so groß wie zuerst)
	var view := _view_point()
	var recs: Array = []
	for i in count:
		var p := NavPoints.random_point_near(map, view, 0.0, ActorBalance.CROWD_RADIUS)
		recs.append({"i": i, "seed": 1000 + i, "pos": p, "yaw": 0.0, "name": "Passant%d" % i})
	var built := 0
	for r in recs:
		var d := Vector2((r["pos"] as Vector3).x - view.x, (r["pos"] as Vector3).z - view.z).length()
		var near: bool = not lod.pooling or d < ActorBalance.POOL_IN or built < ActorBalance.MIN_LIVE
		if near:
			spawn_record(r)
			built += 1
			if lod.pooling and built % ActorBalance.START_BUILD_PER_FRAME == 0:
				await get_tree().process_frame            # nicht alle im selben Bild (Spitze beim Start)
		else:
			pool.append(r)


## Übergänge, Fahrbahn und Gleise (Auftrag 56, tools/build_street_net.py): eigene Regionen derselben Karte auf Ebene 2. Sie grenzen Kante an
## Kante an die Gehwege. Wer nur Ebene 1 sucht (Schlendern, Kunden beim Erscheinen), merkt nichts davon; wer ein Ziel hat, nimmt beide.
func _add_street_nets() -> void:
	# Ecken unter 0,25 m Abstand (die Karte rastert sonst so grob) bleiben verschieden, sonst fehlten Übergänge an den Kanten
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(get_world_3d().navigation_map, 0.1)
	for row: Array in [["cross", ActorBalance.CROSS_COST], ["road", ActorBalance.ROAD_COST], ["rail", ActorBalance.RAIL_COST]]:
		var r := NavigationRegion3D.new()
		r.name = "Netz_" + String(row[0])
		r.navigation_mesh = load("res://data/navmesh_%s.res" % row[0]) as NavigationMesh
		r.navigation_layers = Pedestrian.NAV_STREET
		r.travel_cost = float(row[1])
		add_child(r)
		street_regions.append(r)


func _all_nets() -> Array[NavigationMesh]:
	var out: Array[NavigationMesh] = [region.navigation_mesh]
	for r in street_regions:
		out.append(r.navigation_mesh)
	return out


## Wo der Betrachter beim Start steht (der Spieler, sonst die Mitte).
func _view_point() -> Vector3:
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	return pl.global_position if pl != null else Vector3.ZERO


## Wer im Pool liegt und weit hinter dem Betrachter zurückbleibt, bekommt einen neuen Ort im Ring um ihn herum (Auftrag 56): So sind immer
## gleich viele Leute in der Nähe, egal, wo in der Südstadt man ist. Im Ring baut niemand sichtbar auf (`POOL_IN` bis `CROWD_RADIUS`);
## nach einem Sprung dürfen sie auch näher stehen.
func _process(delta: float) -> void:
	_recycle_t -= delta
	if _recycle_t > 0.0 or pool.is_empty() or lod == null or not lod.pooling or region == null:
		return
	_recycle_t = ActorBalance.RECYCLE_TICK
	var view := lod.viewpoint
	var jumped := view.distance_to(_recycle_view) > StreamBalance.TELEPORT_DIST
	_recycle_view = view
	var map := region.get_world_3d().navigation_map
	var left := pool.size() if jumped else ActorBalance.RECYCLE_PER_TICK
	for r in pool:
		var p: Vector3 = r["pos"]
		var off := Vector2(p.x - view.x, p.z - view.z).length()
		if fposmod(float(int(r["i"])) * 0.618, 1.0) >= crowd:                # bleibt gerade zu Hause: weit weg, ungesehen
			if off < ActorBalance.RECYCLE_OUT * 2.0:
				r["pos"] = Vector3(view.x + ActorBalance.RECYCLE_OUT * 2.5, p.y, view.z)
			continue
		if off < ActorBalance.RECYCLE_OUT:
			continue
		r["pos"] = NavPoints.random_point_near(map, view, 25.0 if jumped else ActorBalance.POOL_IN + 5.0, ActorBalance.CROWD_RADIUS)
		left -= 1
		if left <= 0:
			break


# --- Pool (Auftrag 55, Teil B) ---------------------------------------------------------------------------------------------------

## Baut die Figur eines Datensatzes und hängt sie ein. Gibt sie zurück.
func spawn_record(r: Dictionary) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.name = String(r["name"])
	add_child(ped)
	ped.setup(int(r["seed"]))
	ped.global_position = r["pos"] as Vector3
	if float(r.get("yaw", 0.0)) != 0.0:
		ped.look_yaw = float(r["yaw"])
		ped.rotation.y = float(r["yaw"])
	ped.set_meta("pool_rec", r)
	peds.append(ped)
	return ped


## Eine Figur wird ein Datensatz und freigegeben. Nur Passanten dieses Verwalters, die nichts tun (die Aufrufer prüfen den Zustand);
## gibt false zurück, wenn es nicht geht.
func pool_ped(ped: Node) -> bool:
	if ped == null or not is_instance_valid(ped) or not peds.has(ped) or not ped.has_meta("pool_rec"):
		return false
	var rec: Dictionary = ped.get_meta("pool_rec")
	rec["pos"] = NavPoints.closest(region.get_world_3d().navigation_map, (ped as Node3D).global_position)      # nie auf der Fahrbahn (Auftrag 56)
	rec["yaw"] = float(ped.get("look_yaw"))
	peds.erase(ped)
	pool.append(rec)
	ped.remove_from_group("pedestrians")      # ab jetzt für alle anderen Systeme weg (queue_free räumt erst am Bildende ab)
	ped.queue_free()
	return true


## Baut die Figur eines Datensatzes wieder auf (aus dem Pool genommen). Gibt false zurück, wenn der Datensatz nicht im Pool liegt.
func wake_record(r: Dictionary) -> bool:
	var idx := pool.find(r)
	if idx < 0:
		return false
	pool.remove_at(idx)
	spawn_record(r)
	return true


## Alle sofort aufbauen (Prüfungen, Teil B aus).
func wake_all() -> void:
	while not pool.is_empty():
		wake_record(pool[0])


func live_count() -> int:
	return peds.size()


func pooled_count() -> int:
	return pool.size()


func pooled_records() -> Array:
	return pool


## Pool und Stufen ein oder aus (Prüfungen, die alle Figuren brauchen, schalten es aus).
func set_pooling(on: bool) -> void:
	if lod == null:
		return
	lod.pooling = on and ActorBalance.POOL_ENABLED
	if not on:
		wake_all()
