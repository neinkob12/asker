extends SceneTree
## Bilder der U-Bahn-Station ohne die Stadt (Sekunden statt Minuten). Aufruf (Bildschirm nötig, im Container xvfb und lavapipe):
##   godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_underground.gd -- --ordner=/abs [--nur=halle,…] [--tag=1]
## Standorte in örtlichen Achsen der Station: u nach Norden, v nach Westen (tools/underground_suedtor.py).

const VIEWS := {
	"treppe_oben": [[-73.0, 1.9, -2.6], [-60.0, -3.5, -3.0]],
	"treppe_unten": [[-57.0, -3.52, -3.1], [-68.0, -0.2, -2.8]],
	"gang": [[-58.5, -3.52, -3.0], [-40.0, -3.4, -1.0]],
	"halle": [[-49.5, -3.52, -5.0], [-20.0, -3.7, 3.0]],
	"halle2": [[-12.0, -3.52, 9.5], [-36.0, -3.2, -5.0]],
	"kiosk": [[-29.5, -3.52, 5.0], [-23.0, -3.8, 13.0]],
	"automaten": [[-30.5, -3.52, -8.0], [-24.0, -4.0, -14.5]],
	"fenster": [[-1.0, -3.52, 4.5], [22.0, -6.5, 0.0]],
	"rolltreppe": [[-17.0, -3.52, -2.0], [-30.0, -7.5, -0.5]],
	"rolltreppe_hoch": [[-7.0, -12.92, 1.6], [-20.0, -5.0, 0.0]],
	"bahnsteig": [[-6.0, -12.92, 4.4], [30.0, -12.80, 1.0]],
	"bahnsteig2": [[33.0, -12.92, 4.4], [-20.0, -13.00, 2.0]],
	"tunnel": [[-50.5, -12.92, 5.3], [-75.0, -13.80, 7.6]],
	"kante": [[-14.0, -12.92, -4.2], [-50.0, -13.40, -6.6]],
	"fleck1": [[-20.0, -12.92, -5.4], [-23.0, -7.7, -9.6]],
	"fleck2": [[-55.5, -3.52, -3.0], [-51.5, -2.9, -4.6]],
	"fleck3": [[-2.0, -12.92, -2.5], [6.0, -12.30, -9.0]],
	"oberlicht": [[-31.0, -3.52, 3.0], [-31.3, -0.5, -1.5]],
	"aufzug": [[-4.5, -12.92, 2.2], [1.6, -12.80, -0.4]],
}


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var out := _arg("ordner", "/tmp")
	var only := _arg("nur", "").split(",", false)
	var day := _arg("tag", "0") == "1"
	RenderingServer.global_shader_parameter_set("probe_guete", 2)          # sonst fehlen Körnung und Spiegelung
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.75) if day else Color(0.03, 0.03, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = UndergroundLook.AMBIENT
	env.ambient_light_energy = UndergroundLook.AMBIENT_ENERGY
	UndergroundLook.tone(env, 1.0)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var st := UndergroundStation.new()
	root.add_child(st)
	st.build("res://data/underground/suedtor.json")
	st.look.set_sky(Color(0.75, 0.85, 1.0) * 1.2 if day else Color(0.03, 0.035, 0.05))
	var cam := Camera3D.new()
	cam.fov = 72.0
	root.add_child(cam)
	cam.make_current()
	for k: String in VIEWS:
		if not only.is_empty() and not only.has(k):
			continue
		var v: Array = VIEWS[k]
		cam.global_position = st.at(v[0][0], v[0][1], v[0][2])
		cam.look_at(st.at(v[1][0], v[1][1], v[1][2]))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, k], 0.9)
	print("Bilder fertig")
	quit(0)
