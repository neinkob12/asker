extends SceneTree
## Bogen aller Porträts (Auftrag 56, Strang hud): Kunden, Lieferanten, je fünf Stimmungen.
##   xvfb-run … godot --path godot --rendering-driver vulkan --resolution 1600x900 --script res://tools/shot_faces.gd -- --out=/abs/bild.png [--mood|--all]

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	var out := "user://faces.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var moods := OS.get_cmdline_user_args().has("--mood")
	var P: GDScript = load("res://scripts/ui/hud_portrait.gd")
	var grid := GridContainer.new()
	grid.columns = 10 if not OS.get_cmdline_user_args().has("--all") else 14
	root.add_child(grid)
	var looks: Array = []
	for i in 24:
		looks.append(P.call("customer", i))
	for id in ["hein", "mirella", "pfoertner", "linden", "kranich", "bo"]:
		looks.append(P.call("supplier", id))
	if OS.get_cmdline_user_args().has("--all"):               # jede Frisur und jeder Hut einmal, je Geschlecht
		looks.clear()
		var seen := {}
		var pl: GDScript = load("res://scripts/person_look.gd")
		for i in 6000:
			var l: Dictionary = pl.call("roll", i * 7919, "civil" if i % 2 == 0 else "customer")
			for k in ["%s%s" % [l["sex"], l["hair"] if l["hat"] in ["", "none"] else ""], "%s-%s" % [l["sex"], l["hat"]]]:
				if not seen.has(k):
					seen[k] = true
					looks.append(l)
					print(looks.size(), " ", k, " ", l["hair"], " ", l["hat"], " ", l["glasses"])
					break
	if moods:
		looks = [looks[0], looks[2], looks[1], looks[13], looks[15], looks[24]]
	for l in looks:
		for m in (5 if moods else 1):
			var f: Control = P.new(l, 156.0 if grid.columns == 10 else 112.0)
			f.set("mood", m if moods else 3)
			grid.add_child(f)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit(0)
