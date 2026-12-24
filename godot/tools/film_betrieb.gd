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
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(w * (i % cols), h * (i / cols)))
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
