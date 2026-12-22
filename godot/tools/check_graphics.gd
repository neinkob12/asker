extends SceneTree
## Prüfung der Grafikstufen (Auftrag 56, Leistung): Stufen, Automatik mit Hysterese, Merken, Pausenmenü, F3, Verdeckungskörper.
##   godot --headless --path godot --script res://tools/check_graphics.gd

var fails := 0
var count := 0


func ok(cond: bool, text: String) -> void:
	count += 1
	if not cond:
		fails += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", text])


func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "new": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	var g: GraphicsLevel = GraphicsLevel.current
	ok(g != null, "die Grafikstufen sind da")
	ok(g.choice == 1 and g.step == 0, "Prüfskripte laufen auf „hoch“")
	ok(root.msaa_3d == ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d"), "„hoch“ behält die Kantenglättung des Projekts")
	var sun: DirectionalLight3D = main.sun
	ok(sun.directional_shadow_max_distance == 140.0 and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "und die Schatten")
	ok(main.env_node.environment.ssao_enabled and root.scaling_3d_scale == 1.0, "und die volle Auflösung")
	# Grafikprobe (Auftrag 57)
	var env: Environment = main.env_node.environment
	ok(GrafikProbe.on and env.ssr_enabled and env.ssil_enabled and env.volumetric_fog_enabled, "„hoch“ spiegelt, wirft Licht zurück und hat Dunst")
	GrafikProbe.switch(main, false)
	ok(not env.ssr_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled and is_equal_approx(env.ambient_light_sky_contribution, 0.55),
			"„Neue Grafik: aus“ stellt das alte Licht her")
	GrafikProbe.switch(main, true)
	g.choose(2)
	ok(env.ssr_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled, "„mittel“ behält nur die Spiegelung")
	for map: String in ["farbe", "flaeche"]:
		var path := "res://assets/materials/%s.jpg" % map
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))        # ohne Bild hat die geladene Karte keine Maße, darum die Quelle
		ok(load(path) is TextureLayered and img.get_size() == Vector2i(4096, 4096), "Materialkarte %s: 4 x 4 Felder mit 1K" % map)
	g.choose(3)
	ok(not env.ssr_enabled, "„niedrig“ spart auch die Spiegelung")
	ok(g.step == 3 and root.scaling_3d_scale < 1.0 and sun.directional_shadow_max_distance < 100.0, "„niedrig“ greift")
	ok(PerfMonitor.text().contains("niedrig"), "F3 nennt die Stufe")
	ok(PerfMonitor.text().contains("längstes Bild"), "F3 nennt das längste Bild")
	g.choose(0)
	g.apply(0)
	g.judge(30.0)
	ok(g.step == 0, "ein langsames Fenster ändert noch nichts")
	g.judge(30.0)
	ok(g.step == 1, "zwei schon")
	for i in 20:
		g.judge(2.0)
	ok(g.step == 1, "zurück nicht gleich: die Sprosse war eben zu langsam")
	g._clock += GraphicsLevel.RETRY
	for i in GraphicsLevel.FAST_WINDOWS:
		g.judge(2.0)
	ok(g.step == 0, "nach einer Weile wieder hinauf")
	for i in 40:
		g.judge(50.0)
	ok(g.step == GraphicsLevel.LADDER.size() - 1, "unten ist Schluss")
	for i in 10:
		g.judge(0.0)
	ok(g.step == GraphicsLevel.LADDER.size() - 1, "ohne Messwert bleibt alles")
	var cfg := ConfigFile.new()
	ok(cfg.load(GraphicsLevel.PATH) == OK and int(cfg.get_value("grafik", "stufe")) == 0, "die Wahl ist gespeichert")
	var entry: Array = main.menus.pause_toggles.filter(func(t: Dictionary) -> bool: return t["label"] == "Grafik")
	ok(entry.size() == 1 and main.menus._toggle_text(entry[0]) == "Grafik: automatisch", "das Pausenmenü zeigt den Schalter")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GraphicsLevel.PATH))
	_occluders(main)
	print("%d Prüfungen, %d Fehler" % [count, fails])
	quit(1 if fails > 0 else 0)


## Die Verdeckungskörper liegen in den Häusern: Kein Laternenpfahl und keine Spur einer Straße steckt in einem.
func _occluders(main: Node) -> void:
	var node := main.world.get_node_or_null("Verdeckung") as OccluderInstance3D
	ok(node != null and root.use_occlusion_culling, "die Häuser verdecken")
	if node == null:
		return
	var occ := node.occluder as ArrayOccluder3D
	var tm := TriangleMesh.new()
	var faces := PackedVector3Array()
	for i in occ.indices:
		faces.append(occ.vertices[i])
	tm.create_from_faces(faces)
	var bad := 0
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lanes.json"))
	var seen := 0
	for lane in data["lanes"]:
		var pts: Array = lane["pts"]
		for k in range(0, pts.size() - 1, 8):
			seen += 1
			# Von oben auf die Straße: Der Strahl darf auf Augenhöhe nichts über sich haben
			if not tm.intersect_segment(Vector3(pts[k], 60.0, pts[k + 1]), Vector3(pts[k], 0.0, pts[k + 1])).is_empty():
				bad += 1
	ok(bad == 0, "über keiner Fahrspur liegt ein Verdeckungskörper (%d von %d Punkten)" % [bad, seen])
