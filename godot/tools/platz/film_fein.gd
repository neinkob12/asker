extends "res://tools/film_car.gd"
## Wie `tools/film_car.gd` (dieselben Modi und Optionen), aber mit dem Bild des Vorzeige-Platzes: Lack, Glas und die feinen Netze am fahrbaren Auto
## (Auftrag 68). `--fein=0` zeigt das alte Netz mit neuem Lack, `--tuer=door_l,hood` macht vor dem Bild Türen und Klappen auf.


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
