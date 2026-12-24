extends "res://tools/film_car.gd"
## Wie `tools/film_car.gd` (dieselben Modi und Optionen), aber mit dem Bild des Vorzeige-Platzes: Lack, Glas und die feinen Netze am fahrbaren Auto
## (Auftrag 68). `--mode=verkehr --streife=1` zeigt den Streifenwagen. `--fein=0` zeigt das alte Netz mit neuem Lack, `--tuer=door_l,hood` macht vor dem Bild Türen und Klappen auf.


func _scene() -> void:
	super()
	RenderingServer.global_shader_parameter_set("platz_an", 1.0)
	RenderingServer.global_shader_parameter_set("probe_an", 1.0)
	RenderingServer.global_shader_parameter_set("probe_guete", 2)
	RenderingServer.global_shader_parameter_set("probe_nacht", 1.0 if night else 0.0)
	RenderingServer.global_shader_parameter_set("probe_zenit", Vector3(0.01, 0.015, 0.03) if night else Vector3(0.20, 0.36, 0.66))
	RenderingServer.global_shader_parameter_set("probe_horizont", Vector3(0.05, 0.045, 0.04) if night else Vector3(0.72, 0.80, 0.90))
	load("res://scripts/platz/platz_look.gd").quality = 2
	var look = load("res://scripts/platz/natur/auto_look.gd")
	for model: String in String(opts.get("modell", "klein")).split(","):
		look.furnish(model)
	if String(opts.get("fein", "1")) != "0":
		var fine = load("res://scripts/platz/natur/auto_fein.gd").new()
		root.add_child(fine)
		fine.apply(true)


func _views(v: Node3D, tag: String) -> void:
	if opts.has("tuer"):
		var rig = load("res://scripts/panels/panel_rig.gd").of(v)
		rig.swing(Array(String(opts["tuer"]).split(",")), true)
		for i in 60:
			await process_frame
	await super(v, tag)


## `--mode=verkehr --streife=1`: der Streifenwagen des Verkehrs, dessen Folie und Schrift am alten Blech gemessen sind
func _film_traffic(model: String, kmh: float) -> void:
	if not opts.has("streife"):
		await super(model, kmh)
		return
	var b_c = load("res://scripts/life/traffic/traffic_balance.gd")
	var t = load("res://scripts/life/traffic/traffic_veh.gd").new()
	t.kind = "police"
	t.model = b_c.EM_MODEL["police"]
	t.paint = b_c.EM_PAINT["police"]
	t.show_dir_from = Vector2(0, -1)
	t.show_dir_to = Vector2(0, -1)
	var b = load("res://scripts/life/traffic/traffic_body.gd").new()
	root.add_child(b)
	b.build(t, null)
	b.sync_to_physics = false
	b.apply_pose(1.0)
	b.update_visual(0.1, false)
	cam.make_current()
	cam.fov = 40.0
	for e: Array in [["seite", Vector3(-6.0, 1.3, 0.2)], ["vorn", Vector3(-4.0, 1.6, -5.0)], ["hinten", Vector3(4.0, 1.7, 5.4)]]:
		cam.global_position = b.global_transform * (e[1] as Vector3)
		cam.look_at(b.global_transform * Vector3(0, 0.6, 0))
		for i in 6:
			await process_frame
		await _snap("%s/streife_%s.png" % [out, e[0]])
	b.queue_free()
