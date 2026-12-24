extends "res://tools/check_betrieb.gd"
## Dienstfahrten im laufenden Spiel als Bilderbogen (Auftrag 69), die ganze Stadt lädt mit:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json GALLIVM_PERF=nopt xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x360 --fixed-fps 60 --script tools/film_betrieb.gd -- --out=/abs/ordner [--was=garbage|parcel|cargo|sweeper] [--takt=4] [--stunde=8] [--bilder=12]
## `--blick=heck|seite|vorn`, `--weg=6` Abstand der Kamera. Gezeichnet werden nur die gespeicherten Bilder.

const BB := preload("res://scripts/betrieb/betrieb_balance.gd")

var cam: Camera3D
var shots: Array[Image] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_draw(false)
	await start("traffic,finds,obstacles,feel,tram,betrieb,details", String(opts.get("stunde", "8")))
	_draw(false)
	print("geladen nach %.0f s" % [Time.get_ticks_msec() / 1000.0])
	main.day_night.running = false
	main.hud.visible = false
	cam = Camera3D.new()
	cam.fov = 52.0
	main.add_child(cam)
	var what := String(opts.get("was", "garbage"))
	var service: Node = sys.parts["service"]
	service.auto = false
	main.player.global_position = Vector3(float(opts.get("x", SPOT.x)), 0.3, float(opts.get("z", SPOT.z)))
	if what in ["licht", "himmel", "klein"]:
		await _stadt_bilder(what)
		return
	if what == "bau":
		await _bau_film()
		return
	if what == "garbage":
		var finds: Node = main.systems["finds"]
		await real(func() -> bool: return finds.ready_to_run, 90.0)
		finds.show_collection_day()
		await real(func() -> bool: return finds.chunks.pending.is_empty() and finds.chunks.cells.size() > 20, 90.0)
	for s: String in BB.ROUNDS[what]["staff"]:
		await real(func() -> bool: return sys.staff.has_ready(s, BB.ROUNDS[what]["staff"].count(s)), 60.0)
	print("Personal da nach %.0f s" % [Time.get_ticks_msec() / 1000.0])
	for i in 15:
		if service.send(what, true):
			break
		await secs(2.0)
	if service.rounds.is_empty():
		print("keine Fahrt")
		quit(1)
		return
	var r: RefCounted = service.rounds[0]
	var f0 := Engine.get_process_frames()
	var t0 := Time.get_ticks_msec()
	await until(func() -> bool: return r.phase != "to", 90.0)
	print("%.0f Bilder je Sekunde unterwegs" % ((Engine.get_process_frames() - f0) * 1000.0 / maxf(Time.get_ticks_msec() - t0, 1.0)))
	print("bereit nach %.0f s, Phase %s" % [Time.get_ticks_msec() / 1000.0, r.phase])
	await secs(float(opts.get("von", "0.3")))
	for i in int(opts.get("bilder", "12")):
		_view(r)
		_draw(true)
		for k in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		_draw(false)
		print("%.0f s %s %s" % [r.time, r.phase, r.crew.map(func(a: RefCounted) -> Dictionary: return a.step())])
		await secs(float(opts.get("takt", "4")))
		if r.phase != "work" and what != "sweeper":
			break
	_sheet(what)
	quit()


## Zwischen den Bildern wird nichts gezeichnet, auch die Stadt nicht (sonst rechnet die Software-Grafik je Bild eine Sekunde).
func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	root.disable_3d = not on


## Warten in echter Zeit. Hilfsfäden legen Netze an und warten ohne Bild sonst für immer; jedes Bild wäre zu teuer.
func real(f: Callable, most: float) -> bool:
	var t0 := Time.get_ticks_msec()
	var sync := 0
	while Time.get_ticks_msec() - t0 < most * 1000.0:
		if f.call():
			return true
		if Time.get_ticks_msec() - sync > 200:
			RenderingServer.force_sync()
			sync = Time.get_ticks_msec()
		await process_frame
	return bool(f.call())


func _snap() -> void:
	_draw(true)
	for k in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	shots.append(root.get_texture().get_image())
	_draw(false)


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to)
	cam.make_current()
	cam.reset_physics_interpolation()


func _sheet(what: String) -> void:
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var cols := int(opts.get("spalten", "3"))
	var sheet := Image.create(w * cols, h * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(w * (i % cols), h * floori(i / float(cols))))
	sheet.save_jpg("%s/%s%s.jpg" % [opts.get("out", "/tmp"), what, opts.get("name", "")], 0.9)


func _bau_film() -> void:
	var w: Node = sys.parts["works"]
	var s: RefCounted = w.sites[int(opts.get("nr", "0"))]
	main.player.global_position = s.at(Vector3(12.0, 0.6, 9.0))
	await secs(0.5)
	if not s.up:
		s.build()
	await real(func() -> bool: return sys.staff.has_ready("bau", 2), 60.0)
	w.force_hour = 9.0
	await secs(3.0)
	print("arbeitet: ", s.working)
	for i in int(opts.get("bilder", "9")):
		var c: Vector3 = [Vector3(-5.5, 2.6, 1.5), Vector3(2.6, 1.8, 6.5), Vector3(-3.2, 1.7, -2.0)][i % 3]
		_look(s.at(c), s.at(Vector3(0, 0.8, 0.4 if i % 3 != 2 else -3.0)))
		await _snap()
		await secs(1.4)
	_sheet("bau")
	quit()


func _view(r: RefCounted) -> void:
	var xf: Transform3D = r.car_xf
	var mid := xf * Vector3(0, 0.9, r.hl)
	if not r.crew.is_empty():
		mid = Vector3.ZERO
		for a in r.crew:
			mid += a.ped.global_position / r.crew.size()
		mid.y += 0.9
	var side := {"heck": Vector3(-0.55, 0.38, 1.0), "seite": Vector3(-1.0, 0.35, 0.35), "rechts": Vector3(1.0, 0.4, 0.5), "vorn": Vector3(-0.5, 0.4, -1.0)}
	var to: Vector3 = xf.basis * (side[opts.get("blick", "heck")] as Vector3).normalized()
	var far := float(opts.get("weg", "6"))
	var space: PhysicsDirectSpaceState3D = main.get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 0.6, mid + to * far, 1 | 4))
	cam.global_position = mid + to * far if hit.is_empty() else (hit["position"] as Vector3) - to * 0.3
	cam.look_at(mid)
	cam.make_current()
	cam.reset_physics_interpolation()


func _set_hour(h: float) -> void:
	gs.hour = h
	main.day_night.hour = h
	main.day_night.target_hour = h
	main.day_night.apply()


## Standbilder von Laternen (`licht`), Himmel (`himmel`) und Kleinkram an Leuten, Autos, Bahn und Kellern (`klein`).
func _stadt_bilder(what: String) -> void:
	if what in ["himmel", "licht"]:
		main.player.global_position = Vector3(float(opts.get("x", "134")), 0.3, float(opts.get("z", "150")))
	var me: Vector3 = main.player.global_position + Vector3(0, 34.0 if what in ["himmel", "licht"] else 1.7, 0)          # über den Dächern
	match what:
		"licht":
			var lamps: Node = sys.parts["lamps"]
			for h: float in [18.0, 18.2, 18.35, 18.5, 18.7, 19.2]:
				_set_hour(h)
				_look(me, me + Vector3(-30, -16, -45))
				await secs(1.5)
				print("%.1f Uhr: Nacht %.2f" % [h, main.day_night.night])
				await _snap()
			var best: Vector3 = Vector3.INF
			for l: Dictionary in main.day_night.lamp_budget.lamps:
				if (l["pos"] as Vector3).distance_to(me) < best.distance_to(me):
					best = l["pos"]
			main.player.global_position = best * Vector3(1, 0, 1) + Vector3(3, 0.3, 3)
			_look(best + Vector3(1.6, -0.9, 1.6), best)
			await secs(2.0)
			print("Motten: ", lamps._moths.visible)
			await _snap()
		"himmel":
			var sky: Node = sys.parts["sky"]
			sky.set_process(false)
			for row: Array in [["plane", 16.0, 14.0], ["plane", 19.6, 14.0], ["plane", 23.0, 14.0], ["geese", 17.0, 24.0], ["starlings", 19.0, 20.0], ["balloon", 18.8, 62.0], ["balloon", 20.5, 66.4], ["heli", 17.0, 30.0], ["heli", 22.0, 30.0]]:
				_set_hour(row[1])
				_look(me, me + Vector3(0, 10, -20))
				await secs(1.0)
				sky.clear()
				var th: Dictionary = sky.send(row[0])
				th["t"] = row[2]
				if th.has("side"):
					th["side"] = -90.0 if row[0] == "plane" else 12.0
				th["trail"] = 1.0
				await secs(0.4)
				cam.fov = 40.0 if row[0] in ["heli", "geese"] else 62.0
				_look(me, th["node"].global_position - (Vector3(0, 40, 0) if row[0] in ["balloon", "heli"] else Vector3.ZERO))
				await process_frame
				await _snap()
		"klein":
			cam.fov = 45.0
			var rhythm: Node = sys.parts["rhythm"]
			_set_hour(15.0)
			_look(me, me + Vector3(0, 0, -5))
			gs.weekday = 5
			rhythm.forced = "spieltag"
			rhythm._goals_day = gs.day
			await until(func() -> bool: return rhythm._scarves.size() > 2 and rhythm._flags.size() > 0, 60.0)
			print("Schals %d, Fähnchen %d" % [rhythm._scarves.size(), rhythm._flags.size()])
			for p: Node3D in rhythm._scarves.keys().slice(0, 2):
				var f: Vector3 = p.global_position + Vector3(0, 1.45, 0)
				_look(f + Vector3(sin(p.look_yaw), 0.08, cos(p.look_yaw)).rotated(Vector3.UP, 0.4) * 1.5, f - Vector3(0, 0.12, 0))
				await _snap()
			for v: RefCounted in rhythm._flags.keys().slice(0, 1):
				var g: Vector3 = v.node.global_position
				_look(g + v.node.global_transform.basis * Vector3(-3.4, 1.7, 2.6), g + Vector3(0, 1.1, 0))
				await _snap()
			var c: Node = sys.parts["cellars"]
			_set_hour(20.6)
			main.player.global_position = Vector3(134, 0.6, 150)
			_look(Vector3(134, 2, 150), Vector3(134, 2, 140))
			await until(func() -> bool: return c.stats["shown"] > 2, 20.0)
			await secs(3.0)
			var got: Array = c.spots.values().filter(func(q: Variant) -> bool: return q != null and (q["xf"] as Transform3D).origin.distance_to(main.player.global_position) < 40.0)
			for i in mini(2, got.size()):
				got[i]["party"] = i == 1
				got[i]["seed"] = posmod((10 if i == 1 else 95) - gs.day * 37, 100)          # an diesem Abend sicher an
				c._show()
				var xf: Transform3D = got[i]["xf"]
				print("Keller %s, Spieler %s, Licht %.2f, Uhr %.1f" % [xf.origin, main.player.global_position, c._lit(got[i]), gs.hour])
				for k: float in [0.0, 1.0] if i == 0 else [1.0]:
					_look(xf.origin + xf.basis.z * (1.5 + k * 2.4) + xf.basis.x * (0.5 + k * 1.6) + Vector3(0, 0.7 + k * 0.6, 0), xf.origin)
					await secs(0.8)
					await _snap()
			var tram: Node = main.systems["tram"]
			var life: Node = sys.parts["tram"]
			_set_hour(22.0)
			await until(func() -> bool: return tram.sim.trains.any(func(q: Variant) -> bool: return q.v > 4.0), 40.0)
			for trn: Variant in tram.sim.trains:
				if trn.v > 4.0:
					var at: Vector3 = tram.rails[trn.track].pos_at(trn.s - 15.0)
					var side: Vector3 = (tram.rails[trn.track].dir_at(trn.s - 15.0) as Vector3).cross(Vector3.UP)
					main.player.global_position = at + side * 9.0 + Vector3(0, 0.6, 0)
					_look(at + side * 10.0 + Vector3(0, 1.8, 0), at + Vector3(0, 4.0, 0))
					await secs(0.5)
					for s: float in [0.05, 0.2]:
						life.spark(trn)
						await secs(s)
						await _snap()
					break
	_sheet(what)
	quit()
