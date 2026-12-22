extends SceneTree
## Leistung bei Polizei, Regen und Himmel (Auftrag 56, Strang `tempo`): zählt Bauvorgänge, Knoten, Sichtstrahlen und gesetzte Werte je
## Bild statt nackter Millisekunden (die hängen von der Last des Rechners ab).
##   godot --headless --path godot --fixed-fps 60 --script tools/check_perf_police.gd

const WB := preload("res://scripts/wanted/wanted_balance.gd")

var main: Node
var checks := 0
var fails := 0


func ok(cond: bool, text: String) -> void:
	checks += 1
	if not cond:
		fails += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", text])


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _cpu() -> float:
	OS.delay_usec(1)
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return f.get_line().get_slice(" ", 0).to_int() / 1000000.0 if f != null else Time.get_ticks_usec() / 1000.0


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_perf_police.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": "18.7", "wetter": "klar"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	await _frames(120)
	await _reserve()
	await _chase()
	await _sky_and_rain(gs)
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _reserve() -> void:
	print("== Vorrat")
	var r: Node = main.patrol.reserve
	ok(r.stock("beamter") == WB.OFFICER_RESERVE and r.stock("sanitaeter") == WB.EMS_RESERVE and r.stock("feuerwehr") == WB.FIRE_RESERVE,
			"nach dem Laden stehen alle bereit (%d Beamte, %d Sanitäter, %d Feuerwehr)" % [r.stock("beamter"), r.stock("sanitaeter"), r.stock("feuerwehr")])
	var parked: Node = r.kinds["beamter"]["stock"][0]
	ok(not parked.visible and parked.process_mode == Node.PROCESS_MODE_DISABLED and not parked.is_in_group("pedestrians")
			and not parked.is_in_group("officers") and not parked.agent.avoidance_enabled, "wer im Vorrat steht, ist unsichtbar, rechnet nicht und zählt nirgends mit")
	var built0: int = r.built
	var pos: Vector3 = main.patrol.route[0] + Vector3(4, 0, 0)
	var t := _cpu()
	var o: Node = main.patrol.add_officer_at(pos)
	var take := _cpu() - t
	ok(o != null and o == parked and o.visible and o.is_in_group("officers") and o.is_in_group("pedestrians") and r.built == built0,
			"ein Beamter kommt aus dem Vorrat, ohne Neubau")
	t = _cpu()
	var fresh: Node = load("res://scripts/pedestrian.gd").new()
	main.patrol.add_child(fresh)
	fresh.setup(99123, {}, "officer")
	var build := _cpu() - t
	ok(take < build * 0.7, "das ist billiger als ein Neubau (%.2f gegen %.2f ms, ohne dessen Folgebild)" % [take, build])
	fresh.queue_free()
	for i in 120:
		await physics_frame
		if o.is_on_floor():
			break
	ok(o.global_position.distance_to(pos) < 6.0 and o.is_on_floor(), "er steht auf dem Boden")
	o.set_meta("block", true)
	main.patrol.reinforcements.erase(o)
	r.give(o)
	ok(r.stock("beamter") == WB.OFFICER_RESERVE and not o.visible and not o.has_meta("block") and not o.is_in_group("officers"), "unverletzt geht er zurück in den Vorrat")
	var o2: Node = r.take("beamter", pos)
	o2.health -= 20.0
	r.give(o2)
	ok(o2.is_queued_for_deletion(), "ein Verletzter kommt nicht zurück, er wird freigegeben")
	for i in WB.RESERVE_STEP_FRAMES * 14:         # davor kann gerade noch eine andere Art an der Reihe sein
		await process_frame
		if r.stock("beamter") == WB.OFFICER_RESERVE:
			break
	ok(r.stock("beamter") == WB.OFFICER_RESERVE, "die Lücke ist nachgebaut")


func _chase() -> void:
	print("== Fahndung Stufe 5")
	var w: Node = main.systems["wanted"]
	var r: Node = main.patrol.reserve
	var gs := root.get_node("GameState")
	main.patrol.arrest_pending = true                 # keine Festnahme während der Prüfung
	var cops: Dictionary = r.kinds["beamter"]
	var demand0: int = cops["on_demand"]
	var out0: int = w.stats["officers_out"]
	var built_last: int = cops["serial"]
	var rays_last: int = main.patrol.sight_rays
	var max_rays := 0
	var most := 0
	var built_busy := 0
	var frames := 0
	var ordered := 0
	while frames < 3600 and (int(w.stats["officers_out"]) - out0 < 6 or frames < 1500):
		if frames % 60 == 0:
			w.set_level(5)
			gs.health = 100.0
		await process_frame
		frames += 1
		max_rays = maxi(max_rays, int(main.patrol.sight_rays) - rays_last)
		rays_last = main.patrol.sight_rays
		if int(cops["serial"]) != built_last:
			built_busy += 1
			built_last = cops["serial"]
		most = maxi(most, main.patrol.all_cops().size())
		if main.patrol.chasing:
			ordered += 1
	print("   %d Bilder, %d Beamte gleichzeitig, %d ausgestiegen, höchstens %d Sichtstrahlen in einem Bild" % [frames, most, int(w.stats["officers_out"]) - out0, max_rays])
	ok(int(w.stats["officers_out"]) - out0 >= 4, "Streifen kommen an und Beamte steigen aus")
	ok(int(cops["on_demand"]) == demand0, "kein Beamter wird erst beim Aussteigen gebaut")
	ok(built_busy <= 6, "während der Jagd wird kaum nachgebaut (%d Beamte)" % built_busy)
	ok(ordered == 0 or max_rays <= most * 2 + 2, "Sichtprüfungen verteilt (höchstens %d in einem Bild bei %d Beamten)" % [max_rays, most])
	w.clear("check")
	main.patrol.reset()
	await _frames(5)
	ok(main.patrol.all_cops().size() == main.patrol.officers.size(), "nach dem Zurücksetzen ist nur die Streife da")
	await _frames(WB.RESERVE_STEP_FRAMES * 5 * WB.OFFICER_RESERVE)
	ok(r.stock("beamter") == WB.OFFICER_RESERVE, "der Vorrat ist wieder voll (%d)" % r.stock("beamter"))
	var seen := {}
	var twice := false
	for p in r.kinds["beamter"]["stock"]:
		twice = twice or seen.has(p) or p.visible
		seen[p] = true
	ok(not twice, "niemand steht doppelt oder sichtbar im Vorrat")


func _sky_and_rain(gs: Node) -> void:
	print("== Himmel und Regen")
	var dn: Node = main.day_night
	var life: Node = main.systems["life"]
	for hour in [14.0, 18.7]:
		gs.hour = hour
		dn.load_from_state()
		await process_frame
		var s0: int = dn.sky_sets
		var turned := 0
		var secs := 0.0
		var last: Vector3 = dn.sun.rotation
		for i in 300:
			await process_frame
			secs += root.get_process_delta_time()
			if dn.sun.rotation != last:
				turned += 1
				last = dn.sun.rotation
		ok(dn.sky_sets - s0 <= 8.0 * secs + 5 and turned <= 8.0 * secs + 5, "%d Uhr: Himmel in %.1f s %d-mal gesetzt, Sonne %d-mal gedreht (vorher in jedem Bild)" % [int(hour), secs, dn.sky_sets - s0, turned])
	life.model.force("shower")
	life.model.snap()
	var fx: Node = life.rain_fx
	for i in 3000:
		await process_frame
		if fx.visible_particles() > 500 and i > 200:
			break
	ok(fx.visible_particles() > 500 and fx.drops.visible, "im Schauer fällt Regen (%d Striche in einem Zeichenaufruf)" % fx.visible_particles())
	var p0: int = fx.param_sets
	var wet := 0.0
	while wet < 5.0:
		await process_frame
		wet += root.get_process_delta_time()
	ok(fx.param_sets - p0 <= 150, "im Dauerregen kaum gesetzte Werte (%d in fünf Sekunden)" % (fx.param_sets - p0))
	ok(fx.find_children("*", "GPUParticles3D", true, false).is_empty() and fx.drops.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"kein Teilchensystem, kein Schatten")
	root.get_node("Events").send("rain_shelter", {"on": true})
	await _frames(3)
	ok(not fx.drops.visible, "unter einem Dach (`rain_shelter`) kostet der Regen nichts")
	root.get_node("Events").send("rain_shelter", {"on": false})
	await _frames(3)
	ok(fx.drops.visible, "draußen fällt er wieder")
