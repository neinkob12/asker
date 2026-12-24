extends SceneTree
## Rechnet die Umrisse aller Fahrzeuge aus ihren Netzen (Auftrag 66, `CarOutline`). Nach jeder Änderung an einem Modell in assets/vehicles/ laufen lassen.
##   godot --headless --path godot --script tools/build_outlines.gd [-- --nur_messen]


func _initialize() -> void:
	await process_frame
	var out := {}
	var names: Array = CarModels.NAMES.duplicate()
	names.append("bus_solo")
	names.append_array(preload("res://scripts/life/traffic/traffic_balance.gd").SERVICE_MODEL.values().filter(func(m: String) -> bool: return not CarModels.NAMES.has(m)))      # Dienstwagen (Auftrag 69)
	for m: String in names:
		var t := Time.get_ticks_msec()
		var mesh := CarOutline.mesh_of(m)
		var list: Array = []
		var wide := 0.0
		for b: Dictionary in CarOutline.measure(mesh):
			var e: Array = [b["y0"], b["y1"]]
			for v: Vector2 in b["hull"]:
				e.append(snappedf(v.x, 0.001))
				e.append(snappedf(v.y, 0.001))
				wide = maxf(wide, absf(v.x) * 2.0)
			list.append(e)
		var box := mesh.get_aabb()
		out[m] = {"key": CarOutline.key_of(mesh), "bands": list}
		print("%-17s Kasten %.2f × %.2f m, Blech ohne Spiegel %.2f m breit, %d Bänder, %d ms" % [m, box.size.x, box.size.z, wide, list.size(), Time.get_ticks_msec() - t])
	if not OS.get_cmdline_user_args().has("--nur_messen"):
		var f := FileAccess.open(CarOutline.FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "", false))
		f.close()
	quit()
