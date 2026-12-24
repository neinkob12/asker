extends SceneTree
## Bilder der realistischen Leute ohne Stadt (Vorzeige-Platz, docs/platz/figuren.md):
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_leute.gd -- <ordner> [Optionen]
## --wer=m1_1,f1_1   --blick=ganz,gesicht,seite,hinten,hand  (je ein Bild)  --anim=Idle|gait/…|mocap/…  --t=0.4
## --licht=tag|abend|nacht|wolken   --alt=<seed>,<seed>  (alte Figuren daneben)   --blink=0..1   --gaze=x,y   --film=<Bilder>:<Sekunden>

const VIEWS := {           # Kamera relativ zur Mitte: Ort, Ziel, Öffnung
	"ganz": [Vector3(0, 1.25, 5.0), Vector3(0, 0.93, 0), 26.0],
	"gesicht": [Vector3(0.10, 1.66, 1.15), Vector3(0, 1.60, 0), 24.0],
	"nah": [Vector3(0.06, 1.66, 0.75), Vector3(0, 1.62, 0), 24.0],
	"dreiviertel": [Vector3(0.85, 1.68, 1.0), Vector3(0, 1.58, 0), 26.0],
	"seite": [Vector3(1.3, 1.64, 0.02), Vector3(0, 1.60, 0.02), 24.0],
	"hinten": [Vector3(-0.5, 1.75, -1.4), Vector3(0, 1.55, 0), 26.0],
	"rueck": [Vector3(0, 1.25, -5.0), Vector3(0, 0.93, 0), 26.0],
	"oben": [Vector3(0.35, 1.55, 2.0), Vector3(0, 1.25, 0), 30.0],
	"huefte": [Vector3(1.0, 1.0, 1.0), Vector3(0, 0.98, 0), 30.0],
	"huefte2": [Vector3(-1.0, 1.0, 1.0), Vector3(0, 0.98, 0), 30.0],
	"hand": [Vector3(0.75, 1.0, 0.9), Vector3(0.28, 0.85, 0.02), 24.0],
	"fuss": [Vector3(0.5, 0.6, 1.5), Vector3(0, 0.12, 0.05), 28.0],
	"handy": [Vector3(-0.75, 1.65, 0.55), Vector3(0.0, 1.22, 0.22), 40.0],
	"handyvorn": [Vector3(0.15, 1.45, 1.5), Vector3(0.0, 1.3, 0.0), 32.0],
	"gang": [Vector3(2.6, 1.35, 3.6), Vector3(0, 0.93, 0), 28.0],
	"weit": [Vector3(0, 1.7, 14.0), Vector3(0, 0.95, 0), 12.0],
	"fern": [Vector3(0, 1.7, 30.0), Vector3(0, 0.95, 0), 6.0],
}


## Ein Aussehen dieser Rolle (Personal der Läden würfelt `ClerkLook` je Raum).
func _look(q: int, role: String) -> Dictionary:
	match role:
		"streife":
			return PersonLook.roll(q, "officer")
		"einsatzzug":
			return PersonLook.roll(q, "officer_team")
		"latz", "halb", "kittel", "anzug":
			var kinds := ClerkLook.ROOMS.keys()
			return ClerkLook.make(kinds[q % kinds.size()], "laden%d" % q)
	return PersonLook.roll(q, role if role != "" else "civil")


class Wearer extends Node3D:
	var skeleton: Skeleton3D
	var model: Node3D


func _initialize() -> void:
	var out := "/tmp"
	var o := {"wer": "m1_1,f1_1", "blick": "ganz,gesicht", "anim": "gait/Stand", "t": "0.4", "licht": "tag", "alt": "", "blink": "0", "gaze": "0,0", "film": "", "nur": "", "schatten": "1", "wurf": "0", "handy": "0", "miene": "", "stufe": "", "abstand": "1.0", "helm": "0", "roh": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
		elif not a.begins_with("--"):
			out = a
	_light(o["licht"])
	var who := []
	for w in String(o["wer"]).split(",", false):
		who.append(w)
	for s in String(o["alt"]).split(",", false):
		who.append(int(s))
	if o["schatten"] == "0":
		for l in root.find_children("*", "Light3D", true, false):
			(l as Light3D).shadow_enabled = false
	if o["roh"] != "0":              # Bilder unverdichtet: Der Software-Renderer entpackt sonst jeden Bildpunkt neu
		LeuteModell.raw(int(o["roh"]))
	var people: Array[Node3D] = []
	var gap := float(o["abstand"])
	for i in who.size():
		var look := PersonLook.roll(int(who[i]) if who[i] is int else 100 + i, "civil")
		var p := PersonModel.instance(look)
		p.set_meta(&"leute_fest", true)          # hier zieht nur dieses Werkzeug um
		p.position.x = (i - (who.size() - 1) * 0.5) * gap
		root.add_child(p)
		if who[i] is String:
			var lk := look                       # ein Aussehen, zu dem diese Person gehört (Farben wie im Spiel)
			for q in 4000:
				lk = _look(q + int(o["wurf"]) * 4000, String(LeuteDaten.who(who[i])["role"]).get_slice(" ", 0))
				if LeuteModell.pool_of(lk).has(who[i]) and LeuteModell.pool_of(lk)[hash("leute%d" % int(lk["seed"])) % LeuteModell.pool_of(lk).size()] == who[i]:
					break
			p.set_meta("look", lk)
			LeuteModell.dress(p, who[i], LeuteModell.colors_of(lk, who[i]))
			if LeuteDaten.who(who[i])["sex"] == "f":
				p.scale = Vector3.ONE * 0.94
			if o["nur"] != "":        # zum Suchen: nur diese Flächen zeigen
				for mi: MeshInstance3D in PersonModel.lod_nodes(p):
					var m := ArrayMesh.new()
					for q in mi.mesh.get_surface_count():
						if String(o["nur"]).split(",").has(mi.mesh.surface_get_name(q)):
							m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(q), [], {}, mi.mesh.surface_get_format(q))
							m.surface_set_material(m.get_surface_count() - 1, mi.get_surface_override_material(q))
					mi.mesh = m
		if o["stufe"] != "":                     # eine Detailstufe erzwingen (0 nah, 1 mittel, 2 fern)
			for lv in 3:
				var g := PersonModel.lod_nodes(p)[lv] as MeshInstance3D
				g.visible = lv == int(o["stufe"])
				g.visibility_range_begin = 0.0
				g.visibility_range_end = 0.0
		if o["handy"] != "0":                    # schaut aufs Handy, wie `Pedestrian` es anbringt
			var sk := p.find_child("Skeleton3D", true, false) as Skeleton3D
			var pose := PhonePose.new()
			pose.amount = 1.0
			sk.add_child(pose)
			var prop := BoneAttachment3D.new()
			prop.bone_name = "DEF-hand.R"
			prop.name = "HandyHand"
			sk.add_child(prop)
			var view := ItemLook.passer_phone()
			view.position = Vector3(0, 0.05, 0.06)
			prop.add_child(view)
		if o["helm"] != "0":                     # Einsatzzug: Helm, Visier, Schultern, jeder Zweite mit Schild
			var h := Wearer.new()
			h.model = p
			h.skeleton = p.find_child("Skeleton3D", true, false) as Skeleton3D
			load("res://scripts/wanted/team_kit.gd").dress(h, i % 2 == 1)
			h.free()
		people.append(p)
	var cam := Camera3D.new()
	cam.current = true
	cam.near = 0.05
	root.add_child(cam)
	var gz := String(o["gaze"]).split(",")
	for p in people:
		PersonModel.set_eyes(p, Vector2(float(gz[0]), float(gz[1])), float(o["blink"]), Vector3.RIGHT, Vector3.UP)
	var moods := String(o["miene"]).split(",", false)       # Stimmungen aus LeuteMimik.MOODS: je Bild des Films eine
	await process_frame
	var film := String(o["film"]).split(":", false)
	var frames := int(film[0]) if film.size() == 2 else 1
	for f in frames:
		var t := float(o["t"]) + (f * float(film[1]) / frames if film.size() == 2 else 0.0)
		for i in people.size():
			var ap := people[i].find_child("AnimationPlayer", true, false) as AnimationPlayer
			if not ap.has_animation_library(&"mocap"):
				ap.add_animation_library(&"mocap", MocapStyle.library())
			if ap.has_animation(o["anim"]):
				ap.play(o["anim"])
				ap.seek(fmod(t + i * 0.13, ap.current_animation_length), true)
				ap.pause()
			(people[i].find_child("Skeleton3D", true, false) as Skeleton3D).advance(0.0)
		if not moods.is_empty():
			var m: Array = LeuteMimik.MOODS[moods[f % moods.size()]]
			for p in people:
				var body := p.find_child("Body", true, false) as GeometryInstance3D
				var sk := p.find_child("Skeleton3D", true, false) as Skeleton3D
				var hb := sk.find_bone("DEF-head")
				var rel := sk.get_bone_global_pose(hb).basis.orthonormalized() * sk.get_bone_global_rest(hb).basis.orthonormalized().inverse()
				LeuteModell.set_face(body, &"miene", Vector4(m[0], m[1], m[2], m[3]))
				PersonModel.set_eyes(p, Vector2(float(gz[0]), float(gz[1])), maxf(m[4], float(o["blink"])), rel * Vector3.RIGHT, rel * Vector3.UP)
		for v in String(o["blick"]).split(","):
			var c: Array = VIEWS[v]
			var single: bool = v in ["gesicht", "nah", "dreiviertel", "seite", "hinten", "hand", "oben", "fuss", "gang", "handy", "handyvorn", "huefte", "huefte2"]
			for i in (people.size() if single else 1):
				var x := Vector3(people[i].position.x if single else 0.0, 0, 0)
				var k := people[i].scale.y if single else 1.0
				for j in people.size():
					people[j].visible = not single or i == j
				cam.fov = c[2]
				cam.look_at_from_position(x + c[0] * Vector3(1, k, 1), x + c[1] * Vector3(1, k, 1))
				for q in 3:
					await process_frame
				var name := v + ("_%s" % who[i] if single else "") + ("_%02d" % f if frames > 1 else "")
				root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
				print("Bild ", name)
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen


func _light(kind: String) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)     # wie Grafikstufe „hoch“
	env.ssao_radius = 0.25
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	sun.light_angular_distance = 0.5
	sm.sky_top_color = Color(0.30, 0.47, 0.72)
	sm.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sm.ground_bottom_color = Color(0.20, 0.19, 0.18)
	sm.ground_horizon_color = Color(0.55, 0.54, 0.52)
	match kind:
		"abend":
			sun.light_color = Color(1.0, 0.70, 0.45)
			sun.light_energy = 1.6
			sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(55), 0)
			env.ambient_light_energy = 0.7
		"wolken":
			sun.light_energy = 0.35
			sun.light_angular_distance = 8.0
			sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(35), 0)
			env.ambient_light_energy = 1.1
		"nacht":
			sm.sky_top_color = Color(0.01, 0.013, 0.03)
			sm.sky_horizon_color = Color(0.05, 0.045, 0.05)
			sm.ground_horizon_color = Color(0.03, 0.028, 0.026)
			sm.ground_bottom_color = Color(0.01, 0.01, 0.01)
			sun.light_energy = 0.0
			for q in [[Vector3(1.8, 3.6, 1.8), Color(1.0, 0.72, 0.42), 5.0], [Vector3(-2.4, 2.6, -1.4), Color(0.55, 0.7, 1.0), 2.0]]:
				var l := OmniLight3D.new()
				l.position = q[0]
				l.light_color = q[1]
				l.light_energy = q[2]
				l.omni_range = 9.0
				l.shadow_enabled = true
				root.add_child(l)
		_:
			sun.light_energy = 1.35
			sun.light_color = Color(1.0, 0.96, 0.90)
			sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(38), 0)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	root.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.30, 0.29, 0.28)
	fm.roughness = 0.9
	fl.material_override = fm
	root.add_child(fl)
