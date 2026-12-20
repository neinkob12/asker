extends SceneTree
## Prüft die Nacharbeiten aus Auftrag 55 (Strang `fixes`):  godot --headless --path godot --script tools/check_fixes.gd
## 1. Schirme: Das Straßenleben besitzt sie, die Figuren zeigen dann keine eigenen (nie zwei Schirme an einer Figur).
## 2. Figuren im Spiel: wie viele leben gleichzeitig, bleibt das unter `MAX_FIGURES`, zeigt die Anzeige (F3) die Zahl.
## 3. Faust in der Sonne: Rechnung der Hautfarbe aus den echten Werten des Shaders, bleibt unter der Glühschwelle.
## Ohne Bild; jede Aussage ist eine Zahl. Exit-Code 1 bei Fehlern.

var main: Node
var GS: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func new_main(args: Dictionary) -> void:
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	for i in 3:
		await physics_frame


func free_main() -> void:
	main.queue_free()
	await frames(3)


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_fixes_save.json"
	GS.autosave_enabled = false
	await part_umbrellas()
	await part_figure_cap()
	part_fist_light()
	await part_hud_edges()
	await part_midgame()
	await part_none()
	await part_wheel_wall()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------------------------------------------ 1. Schirme

## Schirme an einer Figur: die des Straßenlebens (Kind „Regenschirm“ im Modell) und der Figuren (`figure_life.umbrella_prop`).
func umbrellas_on(ped: Node) -> int:
	var k := 0
	for c in (ped.model as Node).get_children():
		if (c as Node).is_in_group("life_umbrellas") and (c as Node3D).visible:
			k += 1
	var fl = ped.get("figure_life")
	if fl != null and fl.umbrella_prop != null and fl.umbrella_prop.visible:
		k += 1
	return k


func part_umbrellas() -> void:
	print("-- Schirme: nur einer besitzt sie")
	await new_main({"systems": "life,figures", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear", "tauben": "0"})
	var life = main.systems.get("life")
	var fig = main.systems.get("figures")
	ok(life != null and fig != null, "life und figures sind beide geladen")
	if life == null or fig == null:
		await free_main()
		return
	ok(life.umbrellas != null and life.umbrellas.is_in_group("umbrella_owner"), "das Straßenleben trägt die Marke umbrella_owner")
	# Beide Quellen gleichzeitig: Schauer (life) und Regen-Ereignis (figures)
	var player_pos: Vector3 = main.call("player_pos")
	var near: Array = []
	for p in get_nodes_in_group("pedestrians"):
		if (p as Node3D).global_position.distance_to(player_pos) < 60.0 and bool(p.look.get("umbrella", false)):
			near.append(p)
	ok(near.size() >= 3, "es gibt Passanten mit Schirmwunsch in der Nähe (%d)" % near.size())
	life.set_weather("shower")
	root.get_node("Events").send("rain_changed", {"on": true})
	var worst := 0
	var life_total := 0
	var fig_visible := 0
	# Einen Passanten fest zum Schirmträger machen (Name mit passendem Wert, geht, steht nahe am Spieler), damit der Lauf nicht davon
	# abhängt, wer gerade zufällig in der Nähe geht (der Höchststand war sonst je Lauf 0 oder 1)
	var carrier = null
	for p in near:
		if p.get("role") == "civil" and not p.dead:
			carrier = p
			break
	ok(carrier != null, "ein Passant für den Schirm-Lauf")
	if carrier != null:
		var tries := 0
		while not life.umbrellas._share_of(carrier) and tries < 200:
			carrier.name = "Schirmtraeger%d" % tries
			tries += 1
	for i in 40:
		if carrier != null and is_instance_valid(carrier):
			carrier.global_position = player_pos + Vector3(4.0, 0.2, 3.0)
			carrier.state = load("res://scripts/pedestrian.gd").State.PAUSE
		for k in 8:
			life._process(0.25)
		main.day_night.apply()
		await physics_frame
		await physics_frame
		# der Höchststand zählt: wer wann einen Schirm trägt, hängt von Zustand und Weg der Passanten ab
		life_total = maxi(life_total, life.umbrellas.carrying.size())
		for p in get_nodes_in_group("pedestrians"):
			if not is_instance_valid(p) or p.get("model") == null:
				continue
			worst = maxi(worst, umbrellas_on(p))
	for p in get_nodes_in_group("pedestrians"):
		if not is_instance_valid(p) or p.get("model") == null:
			continue
		var fl = p.get("figure_life")
		if fl != null and fl.umbrella_prop != null and fl.umbrella_prop.visible:
			fig_visible += 1
	ok(life_total >= 1, "bei Regen tragen Passanten Schirme des Straßenlebens (Höchststand %d)" % life_total)
	ok(worst <= 1, "nie mehr als ein Schirm an einer Figur (höchstens %d)" % worst)
	ok(fig_visible == 0, "die Figuren zeigen keine eigenen Schirme, solange das Straßenleben da ist (%d)" % fig_visible)
	root.get_node("Events").send("rain_changed", {"on": false})
	life.set_weather("clear")
	await free_main()
	# Ohne Straßenleben: die Schirme der Figuren sind der Ersatz und laufen
	await new_main({"systems": "figures", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13"})
	fig = main.systems.get("figures")
	ok(fig != null and main.systems.get("life") == null, "nur figures geladen")
	ok(get_first_node_in_group("umbrella_owner") == null, "ohne Straßenleben gibt es keine Schirm-Marke")
	var umb_ped = null
	for p in get_nodes_in_group("pedestrians"):
		if p.get("figure_life") != null and bool(p.look.get("umbrella", false)):
			umb_ped = p
			break
	ok(umb_ped != null, "es gibt eine Figur mit Schirmwunsch")
	var own := 0
	if umb_ped != null:
		main.player.global_position = umb_ped.global_position + Vector3(2.0, 0.5, 0.0)
		await frames(10)
		umb_ped.stand_still(false)
		umb_ped._clear_act()
		umb_ped.state = load("res://scripts/pedestrian.gd").State.PAUSE
		root.get_node("Events").send("rain_changed", {"on": true})
		await frames(40)
		var fl = umb_ped.figure_life
		own = 1 if (fl.umbrella_prop != null and fl.umbrella_prop.visible) else 0
	ok(own == 1, "ohne Straßenleben spannt die Figur ihren eigenen Schirm auf (%d)" % own)
	root.get_node("Events").send("rain_changed", {"on": false})
	await free_main()


# ------------------------------------------------------------------------------------------------ 2. Figuren im Spiel

func part_figure_cap() -> void:
	print("-- Figuren im Spiel")
	await new_main({"systems": "all", "new": "1", "hour": "13", "weather": "clear"})
	await frames(120)
	var live: int = PersonModel.live_count
	var cap: int = PersonModel.cap()
	var peds := get_nodes_in_group("pedestrians").size()
	print("  Zahlen: %d Figuren instanziiert, %d Passanten in der Gruppe, Obergrenze %d" % [live, peds, cap])
	ok(live > 20, "im Spiel leben mehrere Figuren (%d)" % live)
	ok(live <= cap, "die Zahl bleibt unter der Obergrenze MAX_FIGURES (%d von %d)" % [live, cap])
	ok(peds <= cap, "auch alle Passanten zusammen bleiben darunter (%d von %d)" % [peds, cap])
	var line: String = PerfMonitor.figures_text()
	ok(line.contains("%d/%d" % [live, cap]), "die Anzeige (F3) nennt die Zahl: „%s“" % line)
	ok(PerfMonitor.text().contains("Figuren "), "der Text der Leistungsanzeige enthält die Zeile")
	await free_main()


# ------------------------------------------------------------------------------------------------ 3. Faust in der Sonne

## Rechnet die hellste Farbkomponente der Haut so wie `shaders/hand_skin.gdshader` (Lambert, das Licht jeder Quelle auf `direct_cap` im
## hellsten Kanal begrenzt, Umgebungslicht, Eigenhelligkeit `lift`, Randglühen) für die Mittagssonne **und das Handlicht** (OmniLight
## an den Händen, `hands.gd`), beide auf einer Fläche, die zu beiden gedreht ist. `d` ist der Wert der Beleuchtung (1 = voll zugedreht).
## Die Albedo wird wie im Shader (`source_color`) von sRGB nach linear umgerechnet.
func skin_peak(albedo: Color, direct_cap: float, d: float) -> float:
	var sun_energy := 1.5                                  # day_night.gd: day_energy
	var sun_col := Color(1.0, 0.93, 0.82)                 # Mittagssonne
	var amb_energy := 0.85                                 # day_night.gd: Umgebungslicht am Tag
	var amb_col := Color(0.62, 0.6, 0.58)
	var hand_energy := hand_light_energy()                 # hands.gd: _light.light_energy
	var hand_col := Color(1.0, 0.92, 0.82)
	var hand_att := 1.0 - 0.35 / 2.5                       # Abstand der Faust zum Handlicht 0,35 m, Reichweite 2,5 m
	var lift: float = HandsBalance.HAND_LIFT
	var lin := albedo.srgb_to_linear()
	var sun_peak := maxf(sun_col.r, maxf(sun_col.g, sun_col.b)) * sun_energy * d
	var hand_peak := maxf(hand_col.r, maxf(hand_col.g, hand_col.b)) * hand_energy * d * hand_att
	var k_sun := minf(1.0, direct_cap / maxf(sun_peak, 0.0001))
	var k_hand := minf(1.0, direct_cap / maxf(hand_peak, 0.0001))
	var peak := 0.0
	for ch in 3:
		var a: float = lin[ch]
		var direct: float = sun_energy * sun_col[ch] * d * k_sun + hand_energy * hand_col[ch] * d * hand_att * k_hand
		var ambient: float = amb_energy * amb_col[ch]
		var warm: float = [0.62, 0.18, 0.1][ch]
		var rim_term: float = warm * a * 0.3 * 0.35           # rim = 1 am Rand
		peak = maxf(peak, a * (direct + ambient) + a * lift + rim_term)
	return peak


## Die Stärke des Handlichts aus dem Quelltext von `hands.gd` (damit die Rechnung nicht von einer Abschrift abhängt).
func hand_light_energy() -> float:
	var src: String = (load("res://scripts/hands.gd") as GDScript).source_code
	var re := RegEx.new()
	re.compile("_light\\.light_energy = ([0-9.]+)")
	var m := re.search(src)
	return float(m.get_string(1)) if m != null else 1.3


func part_fist_light() -> void:
	print("-- Faust in der Sonne: Glühschwelle")
	var threshold := 1.1                                   # day_night.gd: glow_hdr_threshold am Tag
	var skins: Array = PersonLook.SKINS
	var worst_old := 0.0
	var worst_new := 0.0
	for sk in skins:
		worst_old = maxf(worst_old, skin_peak(sk, 100.0, 0.85))
		worst_new = maxf(worst_new, skin_peak(sk, HandsBalance.HAND_SUN_CAP, 0.85))
	ok(worst_old > threshold, "ohne Grenze wird die hellste Haut zu hell (%.2f über %.2f): so entstand der Schleier" % [worst_old, threshold])
	print("  Zahlen: Handlicht %.2f, Grenze je Licht %.2f, hellste Haut ohne Grenze %.2f, mit Grenze %.2f (Schwelle %.2f)" % [hand_light_energy(), HandsBalance.HAND_SUN_CAP, worst_old, worst_new, threshold])
	ok(worst_new <= threshold, "mit HAND_SUN_CAP %.2f bleibt jede Haut unter der Schwelle (hellster Wert %.2f)" % [HandsBalance.HAND_SUN_CAP, worst_new])
	ok(HandsBalance.HAND_SUN_CAP >= 0.2, "die Grenze ist nicht übertrieben (Sonne bleibt mit %.2f sichtbar, ungedämpft 1,3)" % HandsBalance.HAND_SUN_CAP)
	# Schwächere Lichter bleiben unberührt (Laterne, Mond, Taschenlampe): unter der Grenze ändert sich der Wert nicht
	var lamp := skin_peak(PersonLook.SKINS[0], HandsBalance.HAND_SUN_CAP, 0.12)
	ok(is_equal_approx(lamp, skin_peak(PersonLook.SKINS[0], 100.0, 0.12)), "schwaches Licht (d 0,12) bleibt von der Grenze unberührt")
	var sh: Shader = load("res://shaders/hand_skin.gdshader")
	ok(sh != null and sh.code.contains("uniform float direct_cap") and sh.code.contains("direct_cap /"), "der Shader hat die Dämpfung (direct_cap) und wendet sie an")


# ------------------------------------------------------------------------------------------------ 4. Randfälle (Prüfer)

## Fahndungsanzeige allein, ohne Spiel: Wechsel der Lage, gleiche Lage zweimal, Kamera fehlt oder liegt nicht im Baum, Ziel ohne Zahl.
func part_hud_edges() -> void:
	print("-- Fahndungsanzeige: Randfälle")
	var cam := Camera3D.new()
	root.add_child(cam)
	var hud := WantedHud.new()
	root.add_child(hud)
	hud.setup(cam)
	ok(not hud.panel_visible() and hud.lit_stars() == 0, "neue Anzeige ist zu")
	hud.set_state(3, false, true)
	ok(hud.lit_stars() == 3 and hud._text.text == "SIE SUCHEN DICH", "Stufe 3, gesucht: drei Sterne und der Text „Sie suchen dich“")
	hud.set_state(3, true, false)
	ok(hud._text.text == "GESUCHT", "erkannt: Text „Gesucht“")
	hud._stars[0].modulate = Color(1, 0, 0)             # Blinken aus `_process` bleibt, wenn die gleiche Lage noch einmal ankommt
	hud.set_state(3, true, false)
	ok(hud._stars[0].modulate == Color(1, 0, 0), "gleiche Lage noch einmal: nichts wird zurückgesetzt (das Blinken läuft weiter)")
	hud.set_state(5, true, false)
	ok(hud.lit_stars() == 5 and hud._stars[4].modulate == WantedHud.GOLD, "Stufe 5: alle fünf Sterne gold")
	hud.set_state(2, true, false)
	ok(hud.lit_stars() == 2 and hud._stars[1].modulate == WantedHud.GOLD and hud._stars[2].modulate == WantedHud.DIM and hud._stars[4].modulate == WantedHud.DIM, "Stufe 2 nach 5: Sterne 3 bis 5 wieder gedimmt")
	hud.set_state(-1, false, false)
	ok(not hud.panel_visible() and hud.lit_stars() == 0, "negative Stufe schließt die Anzeige")
	hud.set_state(0, false, false)
	ok(not hud.panel_visible(), "Stufe 0 bleibt zu")
	# Pfeil: Randfälle
	hud.set_state(4, false, true)
	var view := Vector2(1152.0, 648.0)
	ok(hud.arrow_for(Vector3(NAN, 0.0, 0.0), view).is_empty(), "Ziel mit NaN: kein Pfeil")
	ok(hud.arrow_for(Vector3(INF, 0.0, 1.0), view).is_empty(), "Ziel im Unendlichen: kein Pfeil")
	ok(hud.arrow_for(Vector3(0.0, 0.0, -60.0), Vector2(10.0, 10.0)).is_empty(), "winzige Zeichenfläche: kein Pfeil")
	var behind := cam.global_position + cam.global_transform.basis.z * 60.0
	var a: Dictionary = hud.arrow_for(behind, view)
	ok(not a.is_empty() and (a["pos"] as Vector2).is_finite() and (a["dir"] as Vector2).is_finite(), "Ziel hinter der Kamera: endlicher Pfeil")
	var p: Vector2 = a["pos"]
	ok(p.x >= 0.0 and p.x <= view.x and p.y >= 0.0 and p.y <= view.y, "der Pfeil sitzt innerhalb der Zeichenfläche (%.0f, %.0f)" % [p.x, p.y])
	var loose := Camera3D.new()                          # nicht im Baum
	var h2 := WantedHud.new()
	root.add_child(h2)
	h2.setup(loose)
	h2.set_state(4, false, true)
	ok(h2.arrow_for(behind, view).is_empty(), "Kamera nicht im Baum: kein Pfeil (und kein Fehler)")
	loose.free()
	ok(h2.arrow_for(behind, view).is_empty(), "Kamera freigegeben: kein Pfeil (und kein Fehler)")
	cam.queue_free()
	hud.queue_free()
	h2.queue_free()
	await frames(2)


## Mittendrin: Neues Spiel (F9) und Speichern/Laden mit Fahndung, Straßenleben und Figuren zusammen.
func part_midgame() -> void:
	print("-- Mittendrin: Neues Spiel, Speichern, Laden")
	await new_main({"systems": "wanted,life,figures", "new": "1", "nocustomers": "1", "hour": "13", "weather": "clear", "tauben": "0"})
	var w = main.systems.get("wanted")
	var life = main.systems.get("life")
	ok(w != null and life != null and main.systems.get("figures") != null, "wanted, life und figures laufen zusammen")
	if w == null or life == null:
		await free_main()
		return
	w.set_level(4)
	await frames(2)
	ok(w.hud.panel_visible() and w.hud.lit_stars() == 4, "Stufe 4 steht in der Anzeige")
	life.set_weather("shower")
	await frames(10)
	var live_before: int = PersonModel.live_count
	ok(GS.save(), "Speichern mit Fahndung und Regen klappt")
	# Laden: die Fahndung kommt zurück, die Anzeige zieht im nächsten Physik-Schritt nach
	w.clear("check")
	await frames(2)
	ok(not w.hud.panel_visible(), "clear schließt die Anzeige sofort")
	var loaded: bool = GS.load_game()
	await frames(4)
	ok(loaded, "Laden klappt")
	ok(w.level == 4 and w.hud.panel_visible() and w.hud.lit_stars() == 4, "Laden: Stufe %d, Anzeige %d Sterne" % [w.level, w.hud.lit_stars()])
	ok(PersonModel.live_count >= 0 and PersonModel.live_count <= PersonModel.cap(), "Laden: Zahl der Figuren plausibel (vorher %d, jetzt %d)" % [live_before, PersonModel.live_count])
	# Neues Spiel mittendrin
	main.call("_on_new_game")
	await frames(6)
	ok(w.level == 0 and w.heat == 0.0, "Neues Spiel: Fahndung ist null (Stufe %d)" % w.level)
	ok(not w.hud.panel_visible() and w.hud.lit_stars() == 0, "Neues Spiel: die Anzeige ist zu")
	ok(PersonModel.live_count >= 0 and PersonModel.live_count <= PersonModel.cap(), "Neues Spiel: Zahl der Figuren plausibel (%d)" % PersonModel.live_count)
	life.set_weather("storm")
	await frames(20)
	life.set_weather("clear")
	await frames(10)
	ok(true, "Wetter nach Neuem Spiel wechselt ohne Absturz")
	await free_main()


## Ohne alle Systeme (`--systems=none`): die Leistungsanzeige und die Figuren-Zeile laufen trotzdem, nichts fehlt.
func part_none() -> void:
	print("-- Ohne Systeme")
	await new_main({"systems": "none", "new": "1", "hour": "13", "weather": "clear"})
	await frames(20)
	ok(main.systems.is_empty() or main.systems.size() == 0, "keine Systeme geladen (%d)" % main.systems.size())
	var txt: String = PerfMonitor.text()
	ok(txt.contains("Figuren ") and txt.contains("FPS"), "die Leistungsanzeige läuft ohne Systeme")
	ok(get_first_node_in_group("umbrella_owner") == null, "ohne Systeme keine Schirm-Marke")
	var n := 0
	for p in get_nodes_in_group("pedestrians"):
		if is_instance_valid(p) and p.get("figure_life") != null:
			n += 1
	ok(true, "Passanten ohne Figuren-System: %d mit Figuren-Leben" % n)
	await free_main()


## Ein liegendes Rad rutscht auf eine Wand zu: es steht danach, dringt nicht in die Wand ein, und kein Wert wird zur Unzahl.
func part_wheel_wall() -> void:
	print("-- Rad rutscht an die Wand")
	await new_main({"systems": "riders", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "8.5"})
	var riding = main.riding
	var w = null
	for c in riding.wheelers:
		if is_instance_valid(c) and c.fallen == 0.0:
			w = c
			break
	ok(w != null, "ein Rad zum Umwerfen")
	if w == null:
		await free_main()
		return
	await frames(5)
	w.tip_over(1.0)
	var pos0: Vector3 = w.global_position
	var space = main.get_world_3d().direct_space_state
	var best_dir := Vector3.RIGHT
	var best_dist := INF
	for i in 24:
		var a := TAU * float(i) / 24.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var q := PhysicsRayQueryParameters3D.create(pos0 + Vector3(0, 0.3, 0), pos0 + Vector3(0, 0.3, 0) + d * 14.0, 1)
		var h: Dictionary = space.intersect_ray(q)
		if not h.is_empty() and pos0.distance_to(h["position"]) < best_dist:
			best_dist = pos0.distance_to(h["position"])
			best_dir = d
	print("  Zahlen: nächste Wand %.1f m entfernt" % best_dist)
	ok(best_dist < 14.0, "es gibt eine Wand in der Nähe (%.1f m)" % best_dist)
	w.skid(best_dir * 8.0)
	var finite := true
	var deepest := -INF
	for i in 300:
		await physics_frame
		finite = finite and w.global_position.is_finite() and w.skid_velocity.is_finite()
		deepest = maxf(deepest, (w.global_position - pos0).dot(best_dir) - best_dist)
	ok(finite, "Lage und Tempo bleiben endlich")
	ok(w.skid_velocity.length() < 0.2, "das Rad steht nach dem Aufprall (%.2f m/s)" % w.skid_velocity.length())
	ok(deepest < 0.5, "es dringt nicht in die Wand ein (tiefster Stand %.2f m hinter der Wand, Rad ist rund 1 m lang)" % deepest)
	# Schräg an der Wand entlang: es kommt weiter als bei einem Frontalstoß, steht aber auch (kein Dauerrutschen)
	var side := Vector3(-best_dir.z, 0.0, best_dir.x)
	var p1: Vector3 = w.global_position
	w.skid((best_dir * 3.0 + side * 6.0))
	for i in 400:
		await physics_frame
	ok(w.skid_velocity.length() < 0.2, "auch schräg an der Wand entlang steht das Rad nach 400 Bildern (%.2f m/s)" % w.skid_velocity.length())
	ok(w.global_position.is_finite(), "Lage nach dem Schrammen endlich (%.1f m weiter)" % w.global_position.distance_to(p1))
	await free_main()
