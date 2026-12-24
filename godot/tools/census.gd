extends SceneTree
## Zählwerk für die Leistung (Auftrag 55, Strang `stream`): Knoten, Objekte, Lichter, Körper, Dreiecke, Ladezeit und
## CPU-Zeit je Bild an mehreren Standorten. Ohne Bild (Dummy-Renderer), darum rechnet das Skript die sichtbaren
## Objekte und Dreiecke selbst: Sichtweite (`visibility_range`) und Blickkegel der Kamera wie die Engine, aber ohne
## Verdeckung. Der Bericht kommt als Tabelle auf die Ausgabe.
##   godot --headless --path godot --script tools/census.gd -- [--stream=0] [--frames=600] [--stunde=18.7] [--detail=1]
## `--stream=0` schaltet das Streaming ab (Vergleich „Vorher“), sonst läuft es mit den Stellwerten aus `stream_balance.gd`.
## `--ohne_reichweite=1` rechnet die Schätzung, als gäbe es keine Sichtweiten der Teile (nur der Blickkegel zählt): die obere Grenze.
## Exit-Code immer 0; die Zahlen stehen auf der Ausgabe (und gehören in godot/docs/leistung.md).

const POINTS := [
	["Platz am Tor", Vector3(-4.0, 1.7, 31.5), -10.0],
	["Strasse mit Laeden", Vector3(12.0, 1.7, 100.0), -5.0],
	["Laeden am Platz", Vector3(4.0, 1.7, 24.0), -80.0],          # Auftrag 62: Räume im Haus, Ostseite
	["Haltestelle", Vector3(52.0, 1.7, 56.0), -138.0],
	["Severinstrasse", Vector3(-27.5, 1.7, -46.0), 12.0],          # Auftrag 61: Probe der neuen Fassaden
	["Elsassstrasse", Vector3(-88.0, 1.7, 181.5), 58.6],
	["Merowingerstrasse", Vector3(-160.0, 1.7, 143.5), 105.5],          # Auftrag 66: Häuser nach amtlichen Maßen
	["Bonner Strasse", Vector3(13.0, 1.7, 122.0), 176.0],
	["U-Bahn Halle", Vector3(9.2, -3.5, 108.7), 12.0],          # Auftrag 62
	["U-Bahn Bahnsteig", Vector3(-5.5, -12.9, 77.0), 12.0],
]

var main: Node
var opts := {}
var _tri_cache := {}
var _no_range := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_no_range = String(opts.get("ohne_reichweite", "0")) == "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://census_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "all")), "new": "1", "hour": String(opts.get("stunde", "18.7"))}
	for k in ["grafik", "probe"]:            # Grafikstufe und altes Bild (docs/grafik.md)
		if opts.has(k):
			main.args[k] = String(opts[k])
	if opts.has("stream"):
		main.args["stream"] = String(opts["stream"])
	if opts.has("akteure"):
		main.args["akteure"] = String(opts["akteure"])
	if opts.has("ladezeit"):
		main.args["ladezeit"] = "1"          # main.gd druckt die Zeit je Ladeabschnitt
	var t0 := Time.get_ticks_msec()
	var tp := Time.get_ticks_usec()
	var gaps: Array = []                       # Dauer jedes Bildes beim Laden in Millisekunden (Spitzen, Auftrag 55 Teil B)
	root.add_child(main)
	var guard := 0
	while not main.game_ready and guard < 3000:
		await process_frame
		var tn := Time.get_ticks_usec()
		gaps.append(float(tn - tp) / 1000.0)
		tp = tn
		guard += 1
	var load_ms := Time.get_ticks_msec() - t0
	gaps.sort()
	print("Ladespitzen (Bilddauer in ms): größte %s  |  Bilder über 100 ms: %d  |  über 50 ms: %d  von %d" % [
		str(gaps.slice(maxi(gaps.size() - 4, 0))), gaps.filter(func(g): return float(g) > 100.0).size(),
		gaps.filter(func(g): return float(g) > 50.0).size(), gaps.size()])
	print("== Census  (Streaming %s)" % ["an" if String(opts.get("stream", "1")) != "0" else "AUS"])
	print("Ladezeit bis game_ready: %d ms (%d Bilder)" % [load_ms, guard])
	main.hud.visible = false
	main.day_night.running = false
	var cam := Camera3D.new()
	cam.near = 0.08
	cam.far = 1200.0
	cam.fov = 75.0
	main.add_child(cam)
	cam.make_current()
	main.player.set_physics_process(false)
	var frames := int(opts.get("frames", "600"))
	for p in POINTS:
		main.player.global_position = p[1] - Vector3(0, 1.7, 0) + Vector3(0, 0.3, 0)
		cam.global_position = p[1]
		cam.rotation = Vector3(deg_to_rad(-4.0), deg_to_rad(float(p[2])), 0.0)
		# Streaming einschwingen lassen
		for i in 90:
			await process_frame
		_report_point(String(p[0]), cam)
		await _time_frames(frames)
	quit(0)


## Misst CPU-Zeit je Bild und je Physikschritt über `n` Bilder.
func _time_frames(n: int) -> void:
	var proc := []
	var phys := []
	var t0 := Time.get_ticks_usec()
	for i in n:
		await process_frame
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var wall := float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	proc.sort()
	phys.sort()
	print("  CPU je Bild (ms): _process Mittel %.2f  p95 %.2f  max %.2f  |  Physikschritt Mittel %.2f  p95 %.2f  max %.2f  |  Wanduhr je Bild %.2f"
			% [_mean(proc), proc[int(n * 0.95)], proc[n - 1], _mean(phys), phys[int(n * 0.95)], phys[n - 1], wall])
	print("  Physik: aktive Körper %d  Paare %d  Inseln %d  |  Objekte %d  Ressourcen %d  Speicher %.0f MB" % [
		int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])


func _mean(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s / maxf(float(a.size()), 1.0)


# --- Zählen ---

func _report_point(label: String, cam: Camera3D) -> void:
	var planes := cam.get_frustum()
	var cpos := cam.global_position
	var tot := _new_row()
	var by_owner := {}
	var by_type := {}
	_walk(main, "", cpos, planes, tot, by_owner, by_type)
	print("\n-- Standort: %s  (Kamera %s)" % [label, cpos])
	print("   Knoten gesamt %d  |  davon im Baum sichtbar %d  |  Prozess aus (Disabled) %d" % [tot["nodes"], tot["nodes_visible"], tot["nodes_disabled"]])
	print("   MeshInstance %d  MultiMeshInstance %d (Instanzen %d, davon im Blickfeld/Reichweite %d)  Lichter %d (an %d)  Kollisionsformen %d (aus %d)  Körper %d (aktiv %d)" % [
		tot["mesh"], tot["mmi"], tot["mm_inst"], tot["mm_inst_vis"], tot["lights"], tot["lights_on"], tot["shapes"], tot["shapes_off"], tot["bodies"], tot["rigid_active"]])
	print("   Dreiecke: gesamt im Baum %.2f Mio  |  geschätzt im Bild (Reichweite+Blickkegel, ohne Verdeckung) %.2f Mio  |  Zeichenaufrufe geschätzt %d" % [
		tot["tris"] / 1.0e6, tot["tris_vis"] / 1.0e6, tot["calls_vis"]])
	print("   Skelette %d  AnimationTree %d  AnimationPlayer %d  Partikel %d (emittieren %d)  Audio3D %d  Navigation-Agenten %d" % [
		tot["skel"], tot["animtree"], tot["animplayer"], tot["particles"], tot["particles_on"], tot["audio3d"], tot["navagents"]])
	_report_actors(tot)
	if opts.has("detail"):
		print("   Besitzer (oberste Ebene und Welt-Unterknoten):")
		var keys := by_owner.keys()
		keys.sort_custom(func(a, b): return by_owner[a]["nodes"] > by_owner[b]["nodes"])
		for k in keys:
			var r: Dictionary = by_owner[k]
			print("     %-26s Knoten %6d  Mesh %5d  MM %4d (Inst %6d)  Lichter %3d  Formen %6d (aus %5d)  Körper %5d  Dreiecke(Bild) %8.0f  Aufrufe %5d" % [
				k, r["nodes"], r["mesh"], r["mmi"], r["mm_inst"], r["lights"], r["shapes"], r["shapes_off"], r["bodies"], r["tris_vis"], r["calls_vis"]])
		print("   Typen (Top 14):")
		var tk := by_type.keys()
		tk.sort_custom(func(a, b): return by_type[a] > by_type[b])
		for i in mini(14, tk.size()):
			print("     %-28s %d" % [tk[i], by_type[tk[i]]])


## Akteure (Auftrag 55, Teil B): gebaute Figuren und Pool, Stufen, eingefrorene Animationen, Fahrzeugkörper, aktive Ragdoll-Knochen.
func _report_actors(tot: Dictionary) -> void:
	var a: Dictionary = ActorLod.stats
	var peds := get_nodes_in_group("pedestrians")
	var ragdolls := 0
	var frozen := 0
	var bones_on := 0
	for p in peds:
		if int(p.get("detail")) >= 2:
			frozen += 1
		if p.get("state") != null and str(p.get("state")) == str(_ragdoll_id(p)):
			ragdolls += 1
		for b in p.find_children("*", "PhysicalBone3D", true, false):
			for c in b.get_children():
				if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
					bones_on += 1
					break
	var veh_nodes := get_nodes_in_group("traffic_vehicles").size()
	var veh_total := veh_nodes
	var traffic = main.get("systems").get("traffic") if main.get("systems") != null else null
	if traffic != null and traffic.get("sim") != null:
		veh_total = traffic.sim.vehicles.size()
	print("   Akteure: Figuren in der Welt %d (Pool %d, eingefroren %d, im Sturz %d)  |  Stufen nah/mittel/fern %d/%d/%d  |  Knochenkörper mit Form %d  |  Fahrzeugkörper %d von %d  |  AnimationTree aktiv %d von %d" % [
		peds.size(), int(a.get("pooled", 0)), frozen, ragdolls, int(a.get("tier0", 0)), int(a.get("tier1", 0)), int(a.get("tier2", 0)),
		bones_on, veh_nodes, veh_total, tot["animtree_on"], tot["animtree"]])


func _ragdoll_id(p: Object) -> int:
	var scr := p.get_script() as GDScript
	var st = scr.get_script_constant_map().get("State") if scr != null else null
	return int((st as Dictionary).get("RAGDOLL", -1)) if st is Dictionary else -1


func _new_row() -> Dictionary:
	return {"nodes": 0, "nodes_visible": 0, "nodes_disabled": 0, "mesh": 0, "mmi": 0, "mm_inst": 0, "mm_inst_vis": 0, "lights": 0, "lights_on": 0,
		"shapes": 0, "shapes_off": 0, "bodies": 0, "rigid_active": 0, "tris": 0.0, "tris_vis": 0.0, "calls_vis": 0, "skel": 0,
		"animtree": 0, "animtree_on": 0, "animplayer": 0, "particles": 0, "particles_on": 0, "audio3d": 0, "navagents": 0}


func _add_row(dst: Dictionary, src: Dictionary) -> void:
	for k in dst:
		dst[k] += src[k]


func _walk(n: Node, owner_key: String, cpos: Vector3, planes: Array, tot: Dictionary, by_owner: Dictionary, by_type: Dictionary) -> void:
	var row := _new_row()
	_count_node(n, cpos, planes, row)
	_add_row(tot, row)
	var cls := n.get_class()
	by_type[cls] = int(by_type.get(cls, 0)) + 1
	if owner_key != "":
		if not by_owner.has(owner_key):
			by_owner[owner_key] = _new_row()
		_add_row(by_owner[owner_key], row)
	for c in n.get_children():
		var key := owner_key
		if n == main:
			key = String(c.name)
		elif n.get_parent() == main and n.name == "World":
			key = "World/%s" % c.name
		_walk(c, key, cpos, planes, tot, by_owner, by_type)


func _count_node(n: Node, cpos: Vector3, planes: Array, row: Dictionary) -> void:
	row["nodes"] += 1
	if n is Node3D and (n as Node3D).is_visible_in_tree():
		row["nodes_visible"] += 1
	if n.process_mode == Node.PROCESS_MODE_DISABLED:
		row["nodes_disabled"] += 1
	if n is CollisionShape3D:
		row["shapes"] += 1
		if (n as CollisionShape3D).disabled:
			row["shapes_off"] += 1
	elif n is CollisionObject3D:
		row["bodies"] += 1
		if n is RigidBody3D and not (n as RigidBody3D).sleeping and not (n as RigidBody3D).freeze:
			row["rigid_active"] += 1
	elif n is Light3D:
		row["lights"] += 1
		var l := n as Light3D
		if l.is_visible_in_tree() and (l.light_energy > 0.001):
			row["lights_on"] += 1
	elif n is Skeleton3D:
		row["skel"] += 1
	elif n is AnimationTree:
		row["animtree"] += 1
		if (n as AnimationTree).active:
			row["animtree_on"] += 1
	elif n is AnimationPlayer:
		row["animplayer"] += 1
	elif n is CPUParticles3D:
		row["particles"] += 1
		if (n as CPUParticles3D).emitting:
			row["particles_on"] += 1
	elif n is GPUParticles3D:
		row["particles"] += 1
		if (n as GPUParticles3D).emitting:
			row["particles_on"] += 1
	elif n is AudioStreamPlayer3D:
		row["audio3d"] += 1
	elif n is NavigationAgent3D:
		row["navagents"] += 1
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		row["mmi"] += 1
		var mm := mmi.multimesh
		if mm != null and mm.mesh != null:
			var cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			row["mm_inst"] += cnt
			var t := _mesh_tris(mm.mesh)
			row["tris"] += t * cnt
			# Ohne Bildschirm (Dummy-Renderer) kennt ein MultiMesh seine Box nicht: Teile der Zellen tragen sie als Merkzettel
			var box: AABB = mm.get_aabb()
			var world_box := mmi.has_meta("stream_box")
			if world_box:
				box = mmi.get_meta("stream_box")
			if mmi.is_visible_in_tree() and _drawn(mmi, box, cpos, planes, world_box):
				row["mm_inst_vis"] += cnt
				row["tris_vis"] += t * cnt
				row["calls_vis"] += mm.mesh.get_surface_count()
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		row["mesh"] += 1
		if mi.mesh != null:
			var t := _mesh_tris(mi.mesh)
			row["tris"] += t
			if mi.is_visible_in_tree() and _drawn(mi, mi.mesh.get_aabb(), cpos, planes):
				row["tris_vis"] += t
				row["calls_vis"] += mi.mesh.get_surface_count()


## Wird das Objekt gezeichnet? Sichtweite (Abstand zum nächsten Punkt der Box) und Blickkegel.
func _drawn(g: GeometryInstance3D, local_aabb: AABB, cpos: Vector3, planes: Array, is_world := false) -> bool:
	var wb := local_aabb if is_world else g.global_transform * local_aabb
	var near_pt := Vector3(clampf(cpos.x, wb.position.x, wb.end.x), clampf(cpos.y, wb.position.y, wb.end.y), clampf(cpos.z, wb.position.z, wb.end.z))
	var d := near_pt.distance_to(cpos)
	if not _no_range:
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end:
			return false
		if g.visibility_range_begin > 0.0 and d < g.visibility_range_begin:
			return false
	for pl in planes:
		var p: Plane = pl
		# der Eckpunkt der Box, der am weitesten „innen“ liegt (kleinster Abstand zur nach außen zeigenden Ebene)
		var corner := Vector3(
			wb.position.x if p.normal.x > 0.0 else wb.end.x,
			wb.position.y if p.normal.y > 0.0 else wb.end.y,
			wb.position.z if p.normal.z > 0.0 else wb.end.z)
		if p.distance_to(corner) > 0.0:
			return false
	return true


func _mesh_tris(m: Mesh) -> float:
	var id := m.get_instance_id()
	if _tri_cache.has(id):
		return _tri_cache[id]
	var t := 0.0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			t += (idx as PackedInt32Array).size() / 3.0
		else:
			var v = arr[Mesh.ARRAY_VERTEX]
			if v != null:
				t += (v as PackedVector3Array).size() / 3.0
	_tri_cache[id] = t
	return t
