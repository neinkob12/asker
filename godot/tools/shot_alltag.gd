extends SceneTree
## Bilder zu System `alltag` ohne die Stadt (Auftrag 69 H, docs/alltag.md):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1600x900 --script res://tools/shot_alltag.gd -- --out=/pfad/name [--was=…]
##   --was=modelle [--nur=a,b]                alle eigenen Modelle im Raster
##   --was=tragen [--dinge=a,b] [--seed=] [--clip=Idle|walk] [--yaws=0,90]    je Ding eine Figur, die es trägt
##   --was=tiere [--arten=a,b] [--akte=…]     Tiere nebeneinander

func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_stage()
	await process_frame
	var part := {"modelle": "res://tools/alltag_shots/modelle.gd", "tragen": "res://tools/alltag_shots/tragen.gd", "orte": "res://tools/alltag_shots/orte.gd", "tun": "res://tools/alltag_shots/tun.gd", "tiere": "res://tools/alltag_shots/tiere.gd"}
	var s: RefCounted = (load(part[_opt("was", "modelle")]) as GDScript).new()
	await s.call("run", self, _opt, _opt("out", "/tmp/alltag"))
	quit()


func shot(path: String) -> void:
	for k in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(path)


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.68, 0.76)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	root.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.41, 0.40)
	fm.roughness = 0.95
	fl.material_override = fm
	fl.name = "Boden"
	root.add_child(fl)
