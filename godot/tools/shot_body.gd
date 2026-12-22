extends SceneTree
## Bilder für Körperbau und Bewegung (Auftrag 56, Strang figuren), ohne Welt:
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1400x500 --script tools/shot_body.gd -- --out=/pfad/name [Optionen]
##   --row=12            so viele Figuren nebeneinander (Seeds ab --seed=), ein Bild je Blickwinkel in --yaws=0,45,90,180
##   --seeds=1,2,3       bestimmte Seeds;  --builds=m_norm,f_pear  erzwingt Körperbauten;  --set=top:hoodie,layer:jacket  erzwingt Teile
##   --strip=Walk,Jog    Bildfolge: eine Figur in --phases=10 Phasen des Clips, von der Seite (--yaws=90)
##   --anim=Idle --t=0.4 Haltung für --row;  --dist, --cy, --fov  Kamera;  --bones  zeichnet Knochenpunkte;  --lod=0|1|2  erzwingt die Detailstufe


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	var out := _opt("out", "/tmp/body")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.68, 0.76)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	root.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.41, 0.40)
	fl.material_override = fm
	root.add_child(fl)
	var strip := _opt("strip", "")
	var yaws := _opt("yaws", "0,45,90,180" if strip == "" else "90").split(",")
	var role := _opt("role", "civil")
	var looks: Array = []
	var seeds: Array = []
	if _opt("seeds", "") != "":
		for s in _opt("seeds", "").split(","):
			seeds.append(int(s))
	else:
		for i in int(_opt("row", "12")):
			seeds.append(int(_opt("seed", "100")) + i)
	var builds := _opt("builds", "")
	for i in seeds.size():
		var l := PersonLook.roll(seeds[i], role)
		if builds != "":
			var b := builds.split(",")
			l["build"] = b[i % b.size()]
		for kv in _opt("set", "").split(",", false):
			var many := kv.get_slice(":", 1).split("|")          # hair:bob|long|bun  verteilt die Werte auf die Reihe
			l[kv.get_slice(":", 0)] = many[i % many.size()]
		looks.append(l)
	var jobs: Array = []                  # [Name, Liste von [look, clip, t]]
	if strip == "":
		var row: Array = []
		for l in looks:
			row.append([l, _opt("anim", "Idle"), float(_opt("t", "0.4"))])
		jobs.append(["", row])
	else:
		var n := int(_opt("phases", "10"))
		for clip in strip.split(","):
			var row: Array = []
			for i in n:
				row.append([looks[0], clip, -float(i) / n])
			jobs.append(["_" + clip.replace("/", "-"), row])
	var cam := Camera3D.new()
	cam.fov = float(_opt("fov", "22"))
	cam.current = true
	root.add_child(cam)
	var dist := float(_opt("dist", "9.5"))
	var cy := float(_opt("cy", "0.95"))
	cam.look_at_from_position(Vector3(0, cy + 0.35, dist), Vector3(0, cy, 0))
	await process_frame
	for job in jobs:
		var row: Array = job[1]
		var people: Array = []
		for i in row.size():
			var p := PersonModel.instance(row[i][0])
			var sc: float = row[i][0]["scale"]
			p.scale = Vector3.ONE * sc
			p.position = Vector3((i - (row.size() - 1) * 0.5) * float(_opt("spacing", "0.8")), 0, 0)
			root.add_child(p)
			people.append(p)
		if _opt("lod", "") != "":
			for f in 40:                      # die groben Stufen entstehen verteilt über mehrere Bilder
				await process_frame
			for p in people:
				for lv in 3:
					var mi := (p as Node3D).find_child("Body" if lv == 0 else "BodyL%d" % lv, true, false) as MeshInstance3D
					if mi != null:
						mi.visibility_range_begin = 0.0
						mi.visibility_range_end = 0.0
						mi.visible = lv == int(_opt("lod", "0"))
		await process_frame
		for i in row.size():
			var ap := (people[i] as Node3D).find_child("AnimationPlayer", true, false) as AnimationPlayer
			var clip: String = row[i][1]
			if ap.has_animation(clip):
				ap.play(clip)
				var t: float = row[i][2]
				ap.seek(t if t >= 0.0 else -t * ap.current_animation_length, true)
				ap.pause()
			else:
				print("Clip fehlt: ", clip)
			((people[i] as Node3D).find_child("Skeleton3D", true, false) as Skeleton3D).advance(0.0)
		for y in yaws:
			for p in people:
				(p as Node3D).rotation.y = deg_to_rad(float(y))
			for k in 3:
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s%s_%s.png" % [out, job[0], y])
		for p in people:
			(p as Node3D).queue_free()
		await process_frame
	quit()
