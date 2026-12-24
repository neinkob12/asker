extends SceneTree
## Was das Zeichnen kostet (Auftrag 67): Zeichenaufrufe, Dreiecke, Rechenzeit des Zeichnens und die Zeit der (Software-)Grafikkarte je Ort und
## Grafikstufe. Ohne echte Karte sind die ms nur untereinander vergleichbar, **nie eine Bildrate**.
##   xvfb-run godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/bench_render.gd -- [--orte=platz,severin] [--stufen=0,1,3]
##       [--stunden=13,23] [--frames=12] [--teile] [--bilder=ordner]
## Je Aufruf am besten eine Stufe: Der Wechsel baut mit Lavapipe alle Shader neu und dauert Minuten.
## `--teile` schaltet am ersten Ort die Zutaten von „hoch“ einzeln ab. `--bilder` legt von jeder Lage ein Bild ab.

const PLACES := {
	"platz": [Vector3(-4, 1.7, 31), Vector3(5, 3, -10)],
	"severin": [Vector3(-8, 1.7, -30), Vector3(-45, 3, -150)],
	"ring": [Vector3(35, 1.7, 5), Vector3(150, 4, -30)],
	"bonner": [Vector3(0, 1.7, 80), Vector3(35, 3, 200)],
	"rhein": [Vector3(500, 1.7, -190), Vector3(420, 5, -180)],
}
var main: Node
var opts := {}
var cam: Camera3D
var frames := 12


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	frames = int(opts.get("frames", "12"))
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://bench_render_save.json"
	gs.autosave_enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": String(opts.get("systems", "all")), "new": "1", "hour": "13", "grafik": {"0": "hoch", "1": "mittel", "3": "niedrig"}.get(String(opts.get("stufen", "0")), "hoch")}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	print("geladen nach %.0f s" % (Time.get_ticks_msec() / 1000.0))
	main.day_night.running = false
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.far = main.player.camera.far if main.player.get("camera") != null else 1000.0
	root.add_child(cam)
	main.player.set_physics_process(false)
	print("%-9s %3s %-8s %6s %6s %6s %7s %6s %8s %8s %8s" % ["Ort", "h", "Stufe", "Aufr.", "Schat.", "Objekt", "MioDrei", "VRAM", "zeich-ms", "bau-ms", "karte-ms"])
	var first := true
	for place in String(opts.get("orte", "platz,severin,ring")).split(","):
		main.player.global_position = PLACES[place][0]
		cam.look_at_from_position(PLACES[place][0], PLACES[place][1])
		cam.make_current()
		for h in String(opts.get("stunden", "13,23")).split(","):
			main.day_night.hour = float(h)
			main.day_night.target_hour = float(h)
			main.day_night.apply()
			for i in 25:
				await process_frame
			for lv in String(opts.get("stufen", "0,1,3")).split(","):
				GraphicsLevel.current.apply(int(lv))
				await _m(place, h, "Spr. " + lv)
			if first and opts.has("teile"):
				first = false
				await _parts(place, h)
	quit(0)


func _parts(place: String, h: String) -> void:
	var g := GraphicsLevel.current
	var env: Environment = main.env_node.environment
	for what in ["ssr", "ssil", "ssao", "vol", "schatten", "msaa", "guete0", "glow", "ohne alle"]:
		g.apply(0)
		var all: bool = what == "ohne alle"
		if what == "ssr" or all: env.ssr_enabled = false
		if what == "ssil" or all: env.ssil_enabled = false
		if what == "ssao" or all: env.ssao_enabled = false
		if what == "vol" or all: env.volumetric_fog_enabled = false
		if what == "glow" or all: env.glow_enabled = false
		if what == "schatten" or all: main.sun.shadow_enabled = false
		if what == "msaa" or all: root.msaa_3d = Viewport.MSAA_DISABLED
		if what == "guete0" or all: RenderingServer.global_shader_parameter_set("probe_guete", 0)
		await _m(place, h, "-" + what)
		env.glow_enabled = true
		main.sun.shadow_enabled = true
	g.apply(0)


func _m(place: String, h: String, what: String) -> void:
	var vp := root.get_viewport_rid()
	for i in 4:
		await process_frame
	var cpu := 0.0
	var gpu := 0.0
	var setup := 0.0
	for i in frames:
		await process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		setup += RenderingServer.get_frame_setup_time_cpu()
	var v := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var s := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	print("%-9s %3s %-8s %6d %6d %6d %7.2f %6.0f %8.1f %8.1f %8.1f" % [place, h, what,
			RenderingServer.viewport_get_render_info(vp, v, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, s, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, v, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			(RenderingServer.viewport_get_render_info(vp, v, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
					+ RenderingServer.viewport_get_render_info(vp, s, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)) / 1.0e6,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, cpu / frames, setup / frames, gpu / frames])
	if opts.has("bilder"):
		root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [opts["bilder"], place, h, what.replace(" ", "").replace(".", "")])
