extends SceneTree
## Prüfskript Mitarbeiter (Auftrag 64): godot --headless --path godot --fixed-fps 60 --script tools/check_clerks.gd
## Kleidung je Raum, Vielfalt, Passanten unverändert (Prüfsummen vom Stand davor), Hände nie im Tresen, weiche Bewegung, Handgriffe sofort
## aus bei Überfall, Weg zur Kasse, Schlag und Tod, Nicken beim Hereinkommen, nichts zu rechnen aus der Ferne.

## Prüfsummen über `PersonLook.roll` (300 Seeds je Rolle, Aussehen und Schlüssel), genommen am Stand 20c06997 vor dieser Änderung
const BEFORE := {
	"civil": "6f8fc4ebb03cac8ef8bd79567443cc0b43980d7f974d55912a950a8ca03ca47d",
	"customer": "becd9933680b4188f95f47668d67db7638568ddf5f00df1fbeeb06f195279ead",
	"officer": "cffed9b1f549a52252db7ee128bd5c88a6873419228782cf4a1e5e88a2c3e010",
	"officer_team": "7017d71190d7612dd91a4d70a19351d483b2104ced9465006c229e7a4fdc6cb5",
	"dealer": "84ec360e9bcf72ed90b5650ef4281b80eb711fc18a3e2e797e15a4d5c1ebde8f",
	"clerk": "06315a6867fd34a86c104129688d944b0c84b756be7e6369dd3d6ccc84c2931b",
	"driver": "041da563e6ad3c327efc35cc9f082eb0fbcb13b3c022272cbab2b86eb4868d45",
	"worker": "9d27b2a0e6fa256509a785c67c63e1502382ab68d1ad03ef960fa235ce2f1040",
	"crew_ems": "f2fb6fa98f1017c679ff4b2cf6cc0678176c657174f48beb8d003bedec4d112f",
	"crew_fire": "1fd41cb0b746362d5dfa11a71ba120f3bfab67e000139353154e9105e168b2c1",
}
## Die alten Teile stehen unverändert am Anfang von parts.bin (ausgepackt)
const OLD_BYTES := 27629884
const OLD_SUM := "c1e5603710ee705ae33fd934481d58d3a36c35e69cf1392a62db2633bf90745f"

## Was jeder Laden der Art trägt: mindestens eines dieser Teile (Anfang des Namens)
const DRESS := {
	"baeckerei": ["layer_bib", "layer_half"], "cafe": ["layer_bib", "layer_half"], "blumen": ["layer_bib"], "buecher": ["layer_bib"], "friseur": ["layer_bib"],
	"apotheke": ["layer_kittel"], "optiker": ["layer_kittel"], "elektro": ["top_polo"], "drogerie": ["top_polo"], "supermarkt": ["top_polo"],
	"haushalt": ["top_polo"], "doener": ["hat_chefcap", "hat_bandana"], "imbiss": ["hat_toque", "hat_chefcap", "hat_bandana"],
	"nudel": ["hat_chefcap", "hat_bandana"], "fahrrad": ["layer_work"], "bank": ["layer_blazer", "extra_tie"], "kneipe": ["layer_half"],
}
const WITH_TAG := ["baeckerei", "cafe", "apotheke", "optiker", "supermarkt", "elektro", "drogerie"]

var fails := 0
var total := 0
var figure: GDScript
var work: GDScript
var cam: Camera3D


func ok(good: bool, what: String, more := "") -> void:
	total += 1
	if not good:
		fails += 1
	print("  %s %s %s" % ["ok  " if good else "FEHLER", what, more])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	figure = load("res://scripts/pedestrian.gd")
	work = load("res://scripts/shops/clerk_work.gd")
	var only := OS.get_cmdline_user_args().has("--nur=haende")
	if not only:
		_strangers()
		_clothes()
	_world()
	await _hands()
	if not only:
		await _danger()
		await _stock()
		await _door()
		await _far()
	print("%d Prüfungen, %d Fehler" % [total, fails])
	quit(1 if fails > 0 else 0)


# --- Passanten -------------------------------------------------------------------------------------------------------------------

func _strangers() -> void:
	print("Passanten")
	for role: String in BEFORE:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		for i in 300:
			var l := PersonLook.roll(i * 37 + 5, role)
			var key := PersonLook.key(l)
			# Die zwei neuen Farbplätze stehen hinten: Ohne sie muss alles bitgenau wie vorher sein.
			(l["colors"] as Dictionary).erase("tag")
			(l["colors"] as Dictionary).erase("tag2")
			h.update((var_to_str(l) + key.substr(0, key.length() - 14)).to_utf8_buffer())
		ok(h.finish().hex_encode() == BEFORE[role], "Rolle %s: 300 Personen wie vorher" % role)
	var json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/people/parts.json"))
	var raw := FileAccess.get_file_as_bytes("res://assets/characters/people/parts.bin").decompress(int(json["size"]), FileAccess.COMPRESSION_GZIP)
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(raw.slice(0, OLD_BYTES))
	ok(raw.size() > OLD_BYTES and sum.finish().hex_encode() == OLD_SUM, "alte Teile Byte für Byte gleich", "(%d von %d Bytes)" % [OLD_BYTES, raw.size()])
	var m := PersonModel.make_material(PersonLook.roll(77, "civil"))
	ok(m.get_shader_parameter("stain_color") == null and m.get_shader_parameter("ink") == null, "Passanten bekommen keine Arbeitsflecken und Tattoos")


# --- Kleidung und Vielfalt -------------------------------------------------------------------------------------------------------

func _clothes() -> void:
	print("Kleidung")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/people/parts.json"))["parts"]
	var missing := {}
	var wrong := {}
	var untagged := 0
	var worst := 0.0
	var most := [0, 0, 0]
	var builds := {}
	var sexes := {"f": 0, "m": 0}
	var old := 0
	var shapes := {}
	var count := 0
	var dull := []
	for r: String in Rooms.ROOMS:
		if not ClerkLook.ROOMS.has(ClerkLook.SAME.get(r, r)) or not work.ROOMS.has(r):
			wrong[r] = "ohne Eintrag"
			continue
		var here := {}
		for i in 40:
			var look := ClerkLook.make(r, "%s_%d" % [r, i])
			count += 1
			var key := PersonLook.shape_key(look)
			shapes[key] = true
			here[key] = true
			builds[look["build"]] = true
			sexes[look["sex"]] = int(sexes.get(look["sex"], 0)) + 1
			old += 1 if float(look["wrinkle"]) > 0.6 else 0
			worst = maxf(worst, maxf((look["work"]["stain_color"] as Color).a, (look["work"]["dust_color"] as Color).a))
			for lod in 3:
				for n: String in PersonModel.part_names(look, lod):
					if not index.has(n):
						missing[n] = r
				if i < 4:
					most[lod] = maxi(most[lod], PersonModel.triangles_of(look, lod))
			var names: Array = PersonLook.part_list(look)
			if DRESS.has(r) and not names.any(func(n: String) -> bool: return DRESS[r].any(func(d: String) -> bool: return n.begins_with(d))):
				wrong[r] = names
			if r in WITH_TAG and ClerkLook.tag_part(look) == "":
				untagged += 1
			if look["bag"] != "" or look["scarf"] or look["bottom"] in ["skirt", "shorts"]:
				wrong[r] = "Tasche, Schal, Rock oder kurze Hose"
		if here.size() < 30:
			dull.append("%s %d" % [r, here.size()])
	ok(missing.is_empty(), "alle Teile in allen drei Stufen da", str(missing).left(300) if not missing.is_empty() else "")
	ok(wrong.is_empty(), "alle %d Räume haben ihre Kleidung" % Rooms.ROOMS.size(), str(wrong).left(400) if not wrong.is_empty() else "")
	ok(untagged == 0, "Namensschild, wo man bedient wird", "(%d ohne)" % untagged)
	ok(worst <= 0.45, "Gebrauchsspuren bleiben maßvoll", "(höchstens %.2f)" % worst)
	ok(dull.is_empty(), "je Raum mindestens 30 Gestalten unter 40 Läden", str(dull) if not dull.is_empty() else "")
	ok(shapes.size() > count * 0.9, "Gestalten insgesamt", "(%d von %d verschieden)" % [shapes.size(), count])
	ok(builds.size() >= 6 and mini(sexes["f"], sexes["m"]) > count * 0.35 and old > count * 0.08, "Körperbau, Geschlecht, Alter gemischt", "(%d Körper, %s, %d Alte)" % [builds.size(), sexes, old])
	ok(PersonLook.key(ClerkLook.make("cafe", "x1")) == PersonLook.key(ClerkLook.make("cafe", "x1")), "gleicher Laden, gleiche Person")
	ok(most[0] <= 13500 and most[1] <= 4000 and most[2] <= 1400, "Dreiecke nah, mittel, fern", str(most))


# --- Bühne -----------------------------------------------------------------------------------------------------------------------

func _world() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	root.add_child(body)
	cam = Camera3D.new()
	cam.position = Vector3(0, 1.6, 4.0)
	root.add_child(cam)
	cam.make_current()


## Ein Raum mit einem Mitarbeiter. `stand` = Abstand zur Thekenmitte, `reg_x` = Lage der Kasse.
func _clerk(kind: String, id: String, at: Vector3, act := "", stand := 0.75, reg_x := 0.84) -> Dictionary:
	var room := Node3D.new()
	room.position = at
	root.add_child(room)
	var c = figure.new()
	room.add_child(c)
	c.setup(7000 + (hash(id) & 0xFFFF), ClerkLook.outfit(kind, id), "dealer")
	c.position = Vector3(0, 0.05, 0)
	c.look_yaw = 0.0
	c.stand_still(false)
	c.stand_yaw = 0.0
	c.stand_timer = 1.0e9
	c.model.rotation.y = -c.rotation.y
	c.begin_act("idle")
	c.act_time = 1.0e9
	var w = work.attach(c, kind, {"w": 5.0, "d": 7.0, "counter": Vector3(reg_x, 1.07, stand), "clerk": Vector3.ZERO})
	w.force = act
	var tips := []
	for s: String in ["R", "L"]:
		for b: String in ["DEF-hand.", "DEF-f_index.03.", "DEF-f_middle.03.", "DEF-f_pinky.03.", "DEF-thumb.03."]:
			var ba := BoneAttachment3D.new()
			ba.bone_name = b + s
			c.skeleton.add_child(ba)
			tips.append(ba)
	return {"room": room, "ped": c, "work": w, "tips": tips, "act": act}


func _steps(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


# --- Hände -----------------------------------------------------------------------------------------------------------------------

func _hands() -> void:
	print("Hände")
	var all := []
	cam.position = Vector3(0, 1.8, 10.6)
	cam.fov = 90.0
	for a: String in work.ACTS:
		if a == "stock":
			continue
		var kind := "kiosk"
		for r: String in work.ROOMS:
			if work.ROOMS[r]["acts"].has(a):
				kind = r
				break
		# drei Leute je Handgriff, alle im Bild und nah (sonst läuft die Figur mit gedrosselter Bildfolge); einer steht im Raum weiter weg, einer nah an der Kasse
		for k in 3:
			var one := _clerk(kind, "hand_%s_%d" % [a, k], Vector3((all.size() % 7) * 1.0 - 3.0, 0, floorf(all.size() / 7.0)), a, [0.75, 0.95, 0.75][k], [0.84, 0.84, -0.25][k])
			one.merge({"deep": 0.0, "fast": 0.0, "bad": "", "reach": 0.0, "last": [], "tools": 0, "when": "", "late": 0})
			all.append(one)
	var ms := 0.0
	var n := 0
	for f in 60 * 12:
		for o: Dictionary in all:
			o["ped"].cam_dist = 3.0
		await process_frame
		for o: Dictionary in all:
			var w = o["work"]
			var inv: Transform3D = (o["room"] as Node3D).global_transform.affine_inverse()
			var now := []
			for t: BoneAttachment3D in o["tips"]:
				var rel: Vector3 = inv * (t.global_position + t.global_basis.y.normalized() * (0.0 if t.bone_name.begins_with("DEF-hand") else 0.02)) - w.place.origin
				now.append(rel)
				# im Tresen: vor der Kante und unter der Platte (die Finger sind rund 8 mm dick)
				if rel.z > w.edge and rel.y < 1.074:
					var d := minf(rel.z - w.edge, 1.074 - rel.y)
					if d > float(o["deep"]):
						o["deep"] = d
						o["bad"] = "%s %s Phase %d nach %.2f s" % [t.bone_name, rel.snappedf(0.001), w.phase, f / 60.0]
			if not (o["last"] as Array).is_empty():
				for k: int in [0, 5]:
					var v: float = (now[k] as Vector3).distance_to(o["last"][k]) * 60.0
					if v > float(o["fast"]):
						o["fast"] = v
						o["when"] = "%.1f m/s Phase %d nach %.2f s, act %s arm %s" % [v, w.phase, f / 60.0, o["ped"].act, o["ped"].layers.arm_want]
			o["last"] = now
			o["tools"] = maxi(o["tools"], w.tools().size())
			if w.phase == 2 and w._phase_t > 1.5 and w.act != "cross":
				for k in 2:
					var goal: Dictionary = w._want["R" if k == 0 else "L"]
					if not goal.is_empty():
						var gap := (now[k * 5] as Vector3).distance_to(goal["at"])
						o["late"] = int(o["late"]) + 1 if gap > 0.09 else 0          # beim Wechsel der Taste darf er kurz hinterher sein
						if int(o["late"]) > 20 and gap > float(o["reach"]):
							o["reach"] = gap
							o["miss"] = "%.3f %s, Ziel %s, Hub %.3f" % [gap, (now[k * 5] as Vector3).snappedf(0.001), (goal["at"] as Vector3).snappedf(0.001), w._hand["R" if k == 0 else "L"].get("lift", 0.0)]
			ms += w.last_ms
			n += 1
	var deep := {}
	var fast := {}
	var short := {}
	var still := []
	for o: Dictionary in all:
		var who := "%s/%s" % [o["act"], o["ped"].look["build"]]
		if float(o["deep"]) > 0.004:
			deep[who] = "%.3f %s" % [o["deep"], o["bad"]]
		# die Arme verschränkt die vorhandene Schicht der Figuren (ActLayers, 3,5 m/s bei allen Leuten), der Rest ist ClerkWork
		if float(o["fast"]) > (4.0 if o["act"] == "cross" else 2.6):
			fast[who] = o["when"]
		if float(o["reach"]) > 0.09:
			short[who] = o["miss"]
		if o["act"] != "cross" and o["work"].weight <= 0.0 and o["work"].acts_done == 0:
			still.append(who)
	ok(deep.is_empty(), "keine Hand steckt im Tresen (%d Leute, %d Handgriffe, 12 s)" % [all.size(), work.ACTS.size() - 1], str(deep).left(1500) if not deep.is_empty() else "")
	ok(fast.is_empty(), "kein Handgelenk schneller als 2,6 m/s (kein Zappeln)", str(fast) if not fast.is_empty() else "")
	ok(short.is_empty(), "Hände erreichen ihre Ziele", str(short) if not short.is_empty() else "")
	ok(still.is_empty(), "alle arbeiten", str(still) if not still.is_empty() else "")
	ok(all.all(func(o: Dictionary) -> bool: return o["tools"] <= 2), "höchstens zwei Dinge in den Händen")
	print("       Arme: im Mittel %.3f ms je Mitarbeiter und Bild" % (ms / n))
	for o: Dictionary in all:
		(o["room"] as Node3D).queue_free()
	cam.position = Vector3(0, 1.6, 4.0)
	cam.fov = 75.0
	await _steps(0.1)


# --- Überfall, Weg, Schlag, Tod ----------------------------------------------------------------------------------------------------

func _danger() -> void:
	print("Überfall")
	var c := _clerk("kneipe", "ueberfall", Vector3.ZERO, "polish")
	var ped = c["ped"]
	var w = c["work"]
	await _steps(4.0)
	ok(w.weight >= 1.0 and w.tools() == ["cloth", "glass"], "poliert ein Glas", str(w.tools()))
	ped.add_to_group("clerks")                  # wie im Spiel: Mitarbeiter ducken sich nicht weg
	ped.threaten(Vector3(0, 0, 3))
	await _steps(0.25)
	ok(w.weight <= 0.0 and w.tools().is_empty(), "Hände frei nach 0,25 s Bedrohung", "(Gewicht %.2f)" % w.weight)
	await _steps(1.0)
	var up := minf(c["tips"][0].global_position.y, c["tips"][5].global_position.y)
	ok(up > 1.35, "Hände oben", "(%.2f m)" % up)
	ped.release_threat()
	ped.stand_still(false)
	ped.stand_yaw = 0.0
	ped.stand_timer = 1.0e9
	await _steps(8.0)
	ok(w.weight > 0.0 or w.acts_done > 0, "danach arbeitet er weiter", "(Zustand %d, Phase %d)" % [ped.state, w.phase])
	ped.walk_path(PackedVector3Array([Vector3(1.2, 0, 0)]))
	await _steps(0.25)
	ok(w.weight <= 0.0 and w.tools().is_empty(), "auf dem Weg zur Kasse nichts in der Hand")
	(c["room"] as Node3D).queue_free()
	c = _clerk("cafe", "kreuz", Vector3.ZERO, "cross")
	await _steps(3.5)
	ok(c["ped"].layers.arm_want["main"] == "cross_main", "verschränkt die Arme")
	c["ped"].threaten(Vector3(0, 0, 3))
	await _steps(0.25)
	ok(not String(c["ped"].layers.arm_want["main"]).begins_with("cross"), "Arme auf bei Bedrohung")
	(c["room"] as Node3D).queue_free()
	c = _clerk("doener", "schlag", Vector3.ZERO, "cut")
	await _steps(4.0)
	ok(c["work"].tools() == ["doener_knife"], "schneidet mit dem langen Messer", str(c["work"].tools()))
	c["ped"].hit(Vector3(0, 0.1, -1).normalized())
	await _steps(0.3)
	ok(c["work"].tools().is_empty() and c["work"].weight <= 0.0, "Schlag: Messer weg")
	(c["room"] as Node3D).queue_free()
	c = _clerk("bank", "tod", Vector3.ZERO, "write")
	await _steps(3.5)
	var before: Array = c["work"].tools()
	c["ped"].die(Vector3(0, 0, -1))
	await _steps(0.3)
	ok(before == ["pen"] and c["work"].tools().is_empty() and c["work"].weight <= 0.0, "Tod: Stift weg", str(before))
	(c["room"] as Node3D).queue_free()
	await _steps(0.1)


# --- Regal, Tür, Ferne ---------------------------------------------------------------------------------------------------------------

func _stock() -> void:
	print("Regal")
	var c := _clerk("kiosk", "regal", Vector3.ZERO)
	await _steps(3.5)
	c["ped"].stand_yaw = PI
	await _steps(4.0)
	ok(c["work"].act == "stock" and c["work"].weight >= 1.0, "weggedreht räumt er ein", "(%s)" % c["work"].act)
	c["ped"].stand_yaw = 0.0
	await _steps(5.0)
	ok(c["work"].act != "stock", "zurückgedreht wieder an der Theke", "(%s)" % c["work"].act)
	(c["room"] as Node3D).queue_free()
	await _steps(0.1)


func _door() -> void:
	print("Tür")
	var guest := Node3D.new()
	guest.position = Vector3(0, 0, 9)
	root.add_child(guest)
	var c := _clerk("cafe", "tuer", Vector3.ZERO, "wipe")
	c["ped"].player_ref = guest
	await _steps(3.0)
	ok(c["work"].nods == 0, "nickt nicht, solange niemand da ist")
	guest.position = Vector3(0.8, 0, 2.6)
	await _steps(2.5)
	ok(c["work"].nods == 1, "nickt einmal, wenn der Spieler hereinkommt", "(%d mal)" % c["work"].nods)
	c["work"]._gaze_mode = "player"
	c["work"]._gaze_t = 5.0
	await _steps(1.5)
	var want := atan2(0.8, 2.6)
	ok(absf(c["ped"].look_pose.yaw - want) < 0.15, "sieht den Spieler an", "(%.2f, soll %.2f)" % [c["ped"].look_pose.yaw, want])
	guest.position = Vector3(0, 0, 9)
	await _steps(1.0)
	guest.position = Vector3(0, 0, 2.6)
	await _steps(2.0)
	ok(c["work"].nods == 1, "nickt nicht bei jedem Schritt über die Schwelle")
	c["ped"].player_ref = null
	(c["room"] as Node3D).queue_free()
	guest.queue_free()
	await _steps(0.1)


func _far() -> void:
	print("Ferne")
	var c := _clerk("kneipe", "fern", Vector3.ZERO, "polish")
	await _steps(4.0)
	var w = c["work"]
	ok(w.runs > 60, "nah wird gerechnet")
	cam.position.z = 16.0
	await _steps(3.0)
	var before: int = w.runs
	await _steps(2.0)
	ok(w.runs == before and w.weight <= 0.0 and w.tools().is_empty(), "jenseits von 12 m rechnet die Schicht nichts", "(%d Durchläufe)" % (w.runs - before))
	cam.position.z = 4.0
	await _steps(5.0)
	ok(w.weight > 0.0 or w.acts_done > 0, "zurück in der Nähe arbeitet er wieder")
	(c["room"] as Node3D).queue_free()
	await _steps(0.1)
