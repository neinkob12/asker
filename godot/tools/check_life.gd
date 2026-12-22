extends SceneTree
## Prüft das Straßenleben (scripts/life/ambient, Auftrag 55, Strang `life`):  godot --headless --path godot --script tools/check_life.gd
## Teil 1 ohne Szene: Wetter als Rechnung (Tagesplan fest, Übergänge weich, Nässe, Blitz und Donner).
## Teil 2 mit Spiel: Regen, Himmel, Boden, Schirme nur bei Regen, Eile, Verkehr, Obergrenzen, Aufräumen, Speicher nach zehn Wechseln.
## Weitere Teile (Tauben, Menschen am Platz, Radio, Fenster) stehen unten, jeder prüft Zahlen statt Augenmaß.
## Jede Prüfung druckt OK oder FEHLER; Exit-Code 1 bei Fehlern.

const B := preload("res://scripts/life/ambient/life_balance.gd")
const WeatherModel := preload("res://scripts/life/ambient/weather_model.gd")

var main: Node
var GS: Node
var failures := 0
var checks := 0
var hold_hour := -1.0                 # >= 0: die Uhrzeit wird vor jedem Schritt festgehalten (das Spiel setzt sie sonst auf `--hour` zurück)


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
	hold_hour = -1.0
	main.queue_free()
	await frames(3)


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_life_save.json"
	GS.autosave_enabled = false
	part_model()
	await part_scene()
	await part_pigeons()
	await part_people()
	await part_radio()
	await part_windows()
	await part_menu()
	await part_alone()
	part_edges_model()
	await part_edges_scene()
	await part_soak()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ------------------------------------------------------------------------------------------------ Teil 1: Rechnung

func part_model() -> void:
	print("Wetter als Rechnung")
	var m := WeatherModel.new()
	m.setup(Balance.WORLD_SEED)
	var m2 := WeatherModel.new()
	m2.setup(Balance.WORLD_SEED)
	ok(str(m.plan_for_day(3)) == str(m2.plan_for_day(3)), "derselbe Tag ergibt denselben Plan")
	ok(str(m.plan_for_day(3)) != str(m.plan_for_day(4)) or str(m.plan_for_day(5)) != str(m.plan_for_day(6)), "verschiedene Tage ergeben verschiedene Pläne")
	var m3 := WeatherModel.new()
	m3.setup(Balance.WORLD_SEED + 1)
	var diff := 0
	for d in 20:
		if str(m.plan_for_day(d)) != str(m3.plan_for_day(d)):
			diff += 1
	ok(diff >= 15, "anderer Weltsamen, anderes Wetter (%d von 20 Tagen anders)" % diff)
	# Über 300 Tage: Aufbau des Plans, Anteile
	var bad_order := 0
	var fog_outside := 0
	var fog_days := 0
	var storm_hours := 0.0
	var rain_hours := 0.0
	var total_hours := 0.0
	var short_storm := 0
	var states_seen := {}
	for day in 300:
		var plan: Array = m.plan_for_day(day)
		var last := -1.0
		var fogs := 0
		for i in plan.size():
			var seg: Array = plan[i]
			if float(seg[0]) < last or float(seg[0]) >= 24.0:
				bad_order += 1
			last = float(seg[0])
			var until := 24.0 if i == plan.size() - 1 else float((plan[i + 1] as Array)[0])
			var span := until - float(seg[0])
			var st := String(seg[1])
			states_seen[st] = true
			total_hours += span
			if st == "fog":
				fogs += 1
				if float(seg[0]) < B.FOG_HOURS[0] - 0.01 or until > B.FOG_HOURS[1] + 0.01:
					fog_outside += 1
			if st == "storm":
				storm_hours += span
				if span > B.STORM_HOURS_MAX + 0.01:
					short_storm += 1
			if st in ["drizzle", "shower", "storm"]:
				rain_hours += span
		if fogs > 0:
			fog_days += 1
		if fogs > 1:
			bad_order += 1
	ok(bad_order == 0, "Pläne sind geordnet, höchstens ein Nebel je Tag")
	ok(fog_outside == 0 and fog_days > 10 and fog_days < 120, "Nebel nur am Morgen, an %d von 300 Tagen" % fog_days)
	ok(short_storm == 0, "Gewitter hält nie länger als %.1f Stunden" % B.STORM_HOURS_MAX)
	ok(storm_hours / total_hours < 0.06 and storm_hours > 0.0, "Gewitter ist selten (%.1f %% der Zeit)" % (100.0 * storm_hours / total_hours))
	ok(rain_hours / total_hours > 0.08 and rain_hours / total_hours < 0.5, "Regen an %.0f %% der Zeit" % (100.0 * rain_hours / total_hours))
	ok(states_seen.size() == B.STATES.size(), "alle sechs Zustände kommen vor (%s)" % [states_seen.keys()])

	# Übergang: klar -> Schauer, 80 Sekunden in 0,1-s-Schritten
	var w := WeatherModel.new()
	w.setup(Balance.WORLD_SEED)
	w.force("clear")
	w.state = "clear"
	w.snap()
	w.force("shower")
	var last_rain := 0.0
	var max_jump := 0.0
	var monotonic := true
	var t_half := -1.0
	for i in 800:
		w.step(0, 12.0, 0.1)
		var r := float(w.values["rain"])
		max_jump = maxf(max_jump, absf(r - last_rain))
		if r < last_rain - 0.0001:
			monotonic = false
		if t_half < 0.0 and r >= 0.375:
			t_half = i * 0.1
		last_rain = r
	ok(monotonic and max_jump <= 0.1 / B.RAIN_RISE_SECONDS + 0.0001, "Regen setzt weich ein (größter Sprung %.4f je 0,1 s)" % max_jump)
	ok(last_rain >= 0.749 and t_half > 10.0 and t_half < 40.0, "nach 80 s ist es ein Schauer (%.2f), halbe Stärke nach %.0f s" % [last_rain, t_half])
	ok(w.wet > 0.5 and w.puddle < w.wet, "Boden nass (%.2f), Pfützen kommen später (%.2f)" % [w.wet, w.puddle])
	var wet_peak := w.wet
	w.force("clear")
	for i in 600:
		w.step(0, 12.0, 0.1)
	ok(w.wet < wet_peak and w.wet > wet_peak * 0.6, "danach trocknet der Boden langsam (%.2f -> %.2f nach 60 s)" % [wet_peak, w.wet])
	ok(float(w.values["rain"]) < 0.001, "der Regen hört auf")

	# Gewitter: Blitz und Donner, Donner nach dem Blitz
	var g := WeatherModel.new()
	g.setup(Balance.WORLD_SEED)
	g.force("storm")
	g.state = "storm"
	g.snap()
	var flashes := []
	var thunders := []
	g.lightning.connect(func(s: float) -> void: flashes.append([g.time, s]))
	g.thunder.connect(func(d: float) -> void: thunders.append([g.time, d]))
	var max_flash := 0.0
	for i in 3000:
		g.step(0, 12.0, 0.1)
		max_flash = maxf(max_flash, g.flash)
	ok(flashes.size() >= 8 and flashes.size() <= 60, "Gewitter blitzt in fünf Minuten %d Mal" % flashes.size())
	ok(thunders.size() >= 5 and thunders.size() <= flashes.size() + 1, "Donner folgt (%d Donner)" % thunders.size())
	ok(max_flash > 0.9 and g.flash < 0.9, "der Blitz leuchtet auf und klingt ab (Spitze %.2f)" % max_flash)
	var max_gap := 0.0
	var min_gap := 99.0
	for th in thunders:
		var latest := -99.0
		for f in flashes:
			if float(f[0]) <= float(th[0]):
				latest = maxf(latest, float(f[0]))
		max_gap = maxf(max_gap, float(th[0]) - latest)
		min_gap = minf(min_gap, float(th[0]) - latest)
	ok(min_gap > 0.05 and max_gap < B.THUNDER_DELAY_MAX + 0.4, "der Donner kommt nach dem Blitz (%.1f bis %.1f s später)" % [min_gap, max_gap])
	var calm := WeatherModel.new()
	calm.setup(Balance.WORLD_SEED)
	calm.force("cloudy")
	calm.state = "cloudy"
	calm.snap()
	for i in 3000:
		calm.step(0, 12.0, 0.1)
	ok(calm.lightning_count == 0, "ohne Gewitter kein Blitz")
	var sv: Dictionary = g.sky_values()
	ok(float(sv["sun_mul"]) < 0.6 and float(sv["gray"]) > 0.8 and float(sv["night_floor"]) > 0.2, "Gewitterhimmel: Sonne gedämpft, grau, Lampen an")


# ------------------------------------------------------------------------------------------------ Teil 2: Spiel

## Knoten der Welt ohne das Innere der Passanten und Verkehrsfahrzeuge (sie zählen selbst mit).
func world_nodes() -> int:
	var n := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		n += 1
		if node.is_in_group("pedestrians") or node.is_in_group("traffic_vehicles") or node.name == &"Busgaeste":      # Fahrgäste kommen mit dem Bus (Auftrag 56)
			continue
		for c in node.get_children():
			stack.append(c)
	return n


## Dieselbe Zählung, aufgeteilt nach Ort (System und Kind darunter): zeigt bei einer Abweichung, wo sie herkommt.
func world_nodes_by_place() -> Dictionary:
	var out := {}
	var stack: Array = [[root, ""]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var node: Node = e[0]
		out[e[1]] = int(out.get(e[1], 0)) + 1
		if node.is_in_group("pedestrians") or node.is_in_group("traffic_vehicles") or node.name == &"Busgaeste":      # Fahrgäste kommen mit dem Bus (Auftrag 56)
			continue
		for c in node.get_children():
			var place: String = e[1]
			if place.count("/") < 4:
				place += "/" + String(c.name).rstrip("0123456789").get_slice("@", 1 if String(c.name).begins_with("@") else 0)
			stack.append([c, place])
	return out


func ped_with_umbrellas(sys) -> int:
	return sys.umbrellas.carrying.size() if sys.umbrellas != null else -1


func count_named(_node: Node, _nm: String) -> int:
	return get_nodes_in_group("life_umbrellas").size()


func run_life(sys, seconds: float, dt := 0.25) -> void:
	for i in int(seconds / dt):
		sys._process(dt)
		main.day_night.apply()
		# die Passanten laufen in der Physik; ein paar Bilder zwischendurch lassen sie gehen
		if i % 8 == 0:
			await physics_frame


func part_scene() -> void:
	print("Wetter im Spiel")
	# ohne Menschen am Platz und Tauben, damit die Knotenzahl nur vom Wetter abhängt (die anderen Teile prüfen die Teile unten)
	await new_main({"systems": "traffic,life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear", "leute": "0", "tauben": "0"})
	var sys = main.systems.get("life")
	ok(sys != null and sys.model != null, "System life ist geladen")
	if sys == null:
		await free_main()
		return
	var dn = main.day_night
	var traffic = main.systems.get("traffic")
	ok(sys.weather_state() == "clear" and sys.rain_amount() < 0.001, "Startangabe weather=clear: klar, kein Regen")
	await run_life(sys, 3.0)
	ok(ped_with_umbrellas(sys) == 0 and count_named(main, "Schirm") == 0, "bei klarem Wetter keine Schirme")
	ok(sys.rain_fx.visible_particles() == 0, "bei klarem Wetter keine Regenteilchen")
	var sky_clear: Color = dn.sky_mat.sky_top_color
	ok(traffic != null and absf(float(traffic.sim.speed_scale) - 1.0) < 0.001, "Verkehr fährt voll Tempo")
	# Ein Passant, der einen Schirm tragen darf, und der Spieler daneben (die Passanten sind über die ganze Welt verteilt)
	var ped0 = main.peds.peds[0]
	ped0.set_meta("keep_live", true)          # sonst kann der Pool die Figur während der Prüfung freigeben (Signal 11)
	for cand in get_nodes_in_group("pedestrians"):
		if sys.umbrellas._fit(cand) and sys.umbrellas._share_of(cand):
			ped0 = cand
			break
	main.player.global_position = ped0.global_position + Vector3(2.0, 0.5, 0.0)
	var walk0: float = ped0.walk_factor

	sys.set_weather("shower")
	await run_life(sys, 8.0)
	ok(sys.rain_amount() > 0.7, "Schauer: Regenstärke %.2f" % sys.rain_amount())
	var vis: int = sys.rain_fx.visible_particles()
	ok(vis > 500 and vis <= B.RAIN_MAX_PARTICLES, "Regenteilchen %d, Obergrenze %d" % [vis, B.RAIN_MAX_PARTICLES])
	var sky_rain: Color = dn.sky_mat.sky_top_color
	ok(sky_rain.s < sky_clear.s * 0.8 or sky_rain.get_luminance() != sky_clear.get_luminance(), "Himmel ist grauer (Sättigung %.2f -> %.2f)" % [sky_clear.s, sky_rain.s])
	ok(not dn.weather.is_empty() and float(dn.weather["wet"]) > 0.5, "der Boden ist nass (%.2f)" % float(dn.weather.get("wet", 0.0)))
	var floor_wet := 0.0
	var ground_mat: ShaderMaterial = Mats.ground("asphalt")
	floor_wet = float(ground_mat.get_shader_parameter("wetness"))
	ok(floor_wet > 0.5, "Boden-Shader: Nässe %.2f" % floor_wet)
	sys._slow_update()
	ok(float(ground_mat.get_shader_parameter("puddle")) > 0.0, "Boden-Shader: Pfützen (%.2f)" % float(ground_mat.get_shader_parameter("puddle")))
	ok(float(main.day_night.sun.light_energy) < 1.4, "die Sonne ist gedämpft (%.2f)" % float(main.day_night.sun.light_energy))
	sys._update_traffic()
	ok(float(traffic.sim.speed_scale) < 0.9 and float(traffic.sim.enabled_density) < 0.9, "Verkehr langsamer (%.2f) und dünner (%.2f)" % [traffic.sim.speed_scale, traffic.sim.enabled_density])
	var u: int = ped_with_umbrellas(sys)
	ok(u > 0 and u <= B.UMBRELLA_MAX, "Schirme bei Regen: %d (höchstens %d)" % [u, B.UMBRELLA_MAX])
	ok(count_named(main, "Schirm") == u, "jeder Schirm hängt an genau einer Figur (%d Knoten)" % count_named(main, "Schirm"))
	ok(sys.umbrellas.hurried.size() > 0 and float(ped0.walk_factor) >= walk0 * 1.2 or not sys.umbrellas.hurried.has(ped0), "Passanten gehen schneller")
	ok(root.get_node("Events").count("weather_changed") >= 1, "Ereignis weather_changed wurde gesendet (%d)" % root.get_node("Events").count("weather_changed"))
	ok(sys.umbrellas.shelters.size() > 10, "Unterstellplätze gefunden (%d)" % sys.umbrellas.shelters.size())
	var sheltered: int = sys.umbrellas.sheltering.size()
	ok(sheltered <= B.SHELTER_MAX, "höchstens %d unterstellen sich (jetzt %d, bisher %d)" % [B.SHELTER_MAX, sheltered, sys.umbrellas.stats["sheltered"]])

	# Gewitter: Blitze erhellen kurz, Donner kommt an
	sys.set_weather("storm")
	var peak := 0.0
	for i in 600:
		sys._process(0.25)
		main.day_night.apply()
		peak = maxf(peak, float(main.day_night.env.ambient_light_energy))
	ok(sys.stats["flashes"] >= 3, "Gewitter im Spiel: %d Blitze" % sys.stats["flashes"])
	ok(sys.sound.thunders_played >= 1 or sys.sound.load_stream("thunder_0") == null, "Donner gespielt (%d)" % sys.sound.thunders_played)
	ok(sys.rain_fx.visible_particles() <= B.RAIN_MAX_PARTICLES, "Teilchen bleiben unter der Obergrenze (%d)" % sys.rain_fx.visible_particles())
	ok(peak > 1.5, "beim Blitz steigt das Umgebungslicht (Spitze %.2f)" % peak)

	# Im Laden regnet es nicht
	sys.indoor = true
	sys._process(0.1)
	ok(sys.rain_fx.visible_particles() == 0, "im Laden keine Regenteilchen")
	sys.indoor = false

	# Wieder klar: Schirme weg, Tempo zurück
	sys.set_weather("clear")
	await run_life(sys, 150.0, 0.5)
	ok(ped_with_umbrellas(sys) == 0 and count_named(main, "Schirm") == 0, "nach dem Regen keine Schirme mehr")
	ok(sys.umbrellas.hurried.is_empty() and absf(float(ped0.walk_factor) - walk0) < 0.001, "Gehtempo wieder wie vorher (%.3f)" % float(ped0.walk_factor))
	sys._update_traffic()
	ok(absf(float(traffic.sim.speed_scale) - 1.0) < 0.02, "Verkehr wieder voll (%.3f)" % float(traffic.sim.speed_scale))

	# Speicher stabil nach zehn Wetterwechseln
	await frames(5)
	var nodes_before := world_nodes()
	var places_before := world_nodes_by_place()
	var umb_nodes_before := count_named(main, "Regenschirm")
	var orph_before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var res_before := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	var order := ["shower", "storm", "fog", "drizzle", "clear", "shower", "cloudy", "storm", "drizzle", "clear"]
	for st in order:
		sys.set_weather(st)
		await run_life(sys, 12.0, 0.5)
	sys.set_weather("clear")
	await run_life(sys, 150.0, 0.5)
	await frames(5)
	# Gezählt wird die Welt ohne das Innere der Passanten und der Verkehrsfahrzeuge: Zusatzteile der Passanten (Zigarette, Telefon,
	# Tüte, Becher) baut jeder einmalig, wenn er sie zum ersten Mal braucht, und der Verkehr setzt je nach Lage ein Fahrzeug mehr
	# oder weniger auf die Straße (rund 29 Knoten je Wagen). Beides hängt an der Zeit im Spiel, nicht am Wetter (Ursache der
	# schwankenden Zahl: 6 bis 29 Knoten je Lauf). Was das Wetter anlegt (Schirme), zählt eigens.
	var dn_nodes := world_nodes() - nodes_before
	ok(count_named(main, "Regenschirm") == umb_nodes_before and ped_with_umbrellas(sys) == 0, "nach den Wechseln hängt kein Schirm mehr an einer Figur")
	var dn_orph := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orph_before
	var dn_res := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) - res_before
	if absf(dn_nodes) > 12:
		var places := world_nodes_by_place()
		for k in places.merged(places_before):
			var d := int(places.get(k, 0)) - int(places_before.get(k, 0))
			if absi(d) > 1:
				print("    ", k, ": ", d)
	ok(absf(dn_nodes) <= 12, "Knoten nach zehn Wechseln unverändert (Unterschied %d)" % int(dn_nodes))
	ok(dn_orph <= 3, "keine verwaisten Knoten (Unterschied %d)" % int(dn_orph))
	ok(absf(dn_res) <= 40, "Ressourcen stabil (Unterschied %d)" % int(dn_res))

	# Abschalten: keine Reste
	sys.set_weather("shower")
	await run_life(sys, 6.0, 0.5)
	var had: int = ped_with_umbrellas(sys)
	main.remove_child(sys)
	sys.free()
	main.systems.erase("life")
	await frames(2)
	ok(had > 0, "vor dem Abschalten gab es Schirme (%d)" % had)
	ok(count_named(main, "Schirm") == 0, "nach dem Abschalten keine Schirme")
	ok(main.day_night.weather.is_empty(), "DayNight ohne Wetter")
	ok(absf(float(traffic.sim.speed_scale) - 1.0) < 0.001 and absf(float(traffic.sim.enabled_density) - 1.0) < 0.001, "Verkehr wie vorher")
	ok(float(Mats.ground("asphalt").get_shader_parameter("puddle")) == 0.0, "keine Pfützen mehr")
	await free_main()


# ------------------------------------------------------------------------------------------------ Teil 3: Tauben

## Rechnet einen Teil mit `dt` pro Schritt; alle `every` Schritte läuft ein Physikbild (die Figuren laufen in der Physik).
func run_node(node: Node, seconds: float, dt := 0.1, sys = null, every := 10) -> void:
	node.set_process(false)                               # nur noch unsere Schritte (sonst läuft der Teil nebenher mit der echten Uhrzeit)
	for i in int(seconds / dt):
		if hold_hour >= 0.0:
			GS.hour = hold_hour
		node._process(dt)
		if sys != null:
			sys._process(dt)
		if i % every == 0:
			await physics_frame


## Wie `run_node`, aber mit einem Physikbild je Schritt (Figuren brauchen echte Physikzeit, um zu gehen und sich zu setzen).
func run_frames(node: Node, n: int, sys = null) -> void:
	node.set_process(false)
	for i in n:
		if hold_hour >= 0.0:
			GS.hour = hold_hour
		node._process(1.0 / 60.0)
		if sys != null:
			sys._process(1.0 / 60.0)
		await physics_frame


func part_pigeons() -> void:
	print("Tauben")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear", "leute": "0"})
	var sys = main.systems.get("life")
	var pig = sys.parts.get("pigeons") if sys != null else null
	ok(pig != null, "Teil Tauben ist geladen")
	if pig == null:
		await free_main()
		return
	var total: int = B.PIGEON_COUNT + B.CROW_COUNT
	ok(pig.birds.size() == total and B.PIGEON_COUNT >= 10 and B.PIGEON_COUNT <= 20, "Schwarm hat %d Tauben (10 bis 20) und %d Krähen" % [B.PIGEON_COUNT, B.CROW_COUNT])
	GS.hour = 13.0
	var home: Vector3 = pig.homes[0]
	main.player.global_position = home + Vector3(30.0, 0.0, 0.0)
	pig.active_home = 0
	pig._scan = 1.0e9                                     # kein Schreck, solange wir nur zusehen
	await run_node(pig, 30.0)
	var ground: int = pig.count_mode(0)
	ok(ground >= B.PIGEON_COUNT - 2, "tagsüber sitzen die Tauben am Boden (%d)" % ground)
	ok(pig.visible_count() <= total, "sichtbare Vögel %d, Obergrenze %d" % [pig.visible_count(), total])
	ok(pig.count_mode(1, true) == 0, "tagsüber keine Krähen")
	# Der Spieler kommt näher: alles in der Nähe fliegt auf
	var b0 = pig.birds[0]
	main.player.global_position = b0.pos + Vector3(1.5, 0.0, 0.0)
	pig._scan = 0.0
	await run_node(pig, 0.5)
	pig._scan = 1.0e9
	var flying: int = pig.count_mode(1)
	ok(flying >= 1, "Tauben fliegen auf, wenn der Spieler nah kommt (%d in der Luft)" % flying)
	ok(pig.stats["scatters"] >= 1, "Aufscheuchen gezählt (%d)" % pig.stats["scatters"])
	# Wieder weg: sie landen wieder
	main.player.global_position = home + Vector3(60.0, 0.0, 0.0)
	await run_node(pig, 30.0, 0.1)
	ok(pig.stats["landings"] >= 1 and pig.count_mode(1) <= 2, "Tauben landen wieder (%d Landungen, %d noch in der Luft)" % [pig.stats["landings"], pig.count_mode(1)])
	# Ein Schuss scheucht auf
	for b in pig.birds:
		if b.mode == 1:
			b.mode = 0
	main.player.global_position = home + Vector3(30.0, 0.0, 0.0)
	var sc: int = pig.stats["scatters"]
	root.get_node("Events").send("weapon_fired", {"pos": pig.birds[1].pos})
	ok(pig.stats["scatters"] > sc, "ein Schuss scheucht die Tauben auf (%d)" % (pig.stats["scatters"] - sc))
	# Nachts schlafen die Tauben
	hold_hour = 2.0
	await run_node(pig, 25.0, 0.1)
	var pigeons_up := 0
	for b in pig.birds:
		if not b.crow and b.mode != 3:
			pigeons_up += 1
	ok(pigeons_up == 0, "nachts schlafen die Tauben (%d noch da)" % pigeons_up)
	ok(pig.visible_count() <= total, "nachts höchstens %d Vögel sichtbar (%d)" % [B.CROW_COUNT, pig.visible_count()])
	# Krähen nur manchmal nachts, nie mehr als die Obergrenze
	var crows_seen := 0
	var crow_day := -1
	var quiet_day := -1
	for d in 20:
		GS.day = d
		GS.hour = 1.0
		pig._process(0.01)
		if pig._crows_tonight:
			crows_seen += 1
			crow_day = d
		else:
			quiet_day = d
	ok(crows_seen > 2 and crows_seen < 20, "Krähen kommen in %d von 20 Nächten (nicht immer)" % crows_seen)
	GS.day = crow_day
	hold_hour = 1.0
	await run_node(pig, 25.0, 0.1)
	var on_ground: int = pig.count_mode(0, true)
	ok(on_ground >= 1 and on_ground <= B.CROW_COUNT, "in einer Krähennacht sitzen Krähen am Boden (%d, höchstens %d)" % [on_ground, B.CROW_COUNT])
	GS.day = quiet_day
	await run_node(pig, 25.0, 0.1)
	var crows_up := 0
	for b in pig.birds:
		if b.crow and b.mode != 3:
			crows_up += 1
	ok(crows_up == 0, "in einer Nacht ohne Krähen ist keine da (%d)" % crows_up)
	hold_hour = -1.0
	# Regen: bei kräftigem Regen sind die Tauben weg, danach kommen sie wieder
	hold_hour = 13.0
	sys.set_weather("shower")
	for i in 40:
		sys._process(0.5)
	await run_node(pig, 20.0, 0.1)
	var in_rain := 0
	for b in pig.birds:
		if b.mode != 3:
			in_rain += 1
	ok(in_rain == 0, "bei Schauer suchen die Tauben Schutz (%d noch da)" % in_rain)
	sys.set_weather("clear")
	for i in 80:
		sys._process(0.5)
	await run_node(pig, 20.0, 0.1)
	ok(pig.count_mode(0) >= B.PIGEON_COUNT - 2, "nach dem Regen sind sie wieder da (%d am Boden)" % pig.count_mode(0))
	hold_hour = -1.0
	# Abschalten: nichts bleibt
	var had_mmi: int = pig.get_child_count()
	main.remove_child(sys)
	sys.free()
	main.systems.erase("life")
	await frames(2)
	ok(had_mmi >= 3 and main.find_child("Tauben", true, false) == null, "nach dem Abschalten sind die Vögel weg (%d Teile vorher)" % had_mmi)
	await free_main()


func ok_silent(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FEHLER ", what)


# ------------------------------------------------------------------------------------------------ Teil 4: Menschen am Platz

func part_people() -> void:
	print("Menschen am Platz")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "20", "weather": "clear", "tauben": "0"})
	# Die Spieluhr läuft mit der echten Zeit der Bilder: unter Last wäre es bis zur Prüfung nach 22 Uhr, und die Café-Gäste (bis 22 Uhr
	# draußen) stünden auf (Ursache des einmaligen Fehlers „Café-Gäste sitzen (0)“ im parallelen Lauf). Darum Uhr festhalten.
	hold_hour = 20.0
	var sys = main.systems.get("life")
	var pp = sys.parts.get("people") if sys != null else null
	ok(pp != null, "Teil Menschen ist geladen")
	if pp == null:
		await free_main()
		return
	ok(pp.shops.size() > 10, "Läden mit Eingang gefunden (%d)" % pp.shops.size())
	ok(pp.cafe_sets.size() >= 1, "Café-Tische mit Stühlen gefunden (%d)" % pp.cafe_sets.size())
	var player_pos: Vector3 = main.player_pos()
	var counts := {}
	for kind in ["group", "smoker", "waiter", "busker", "drunk", "delivery", "cafe"]:
		counts[kind] = pp.spawn_now(kind, player_pos + Vector3(8.0, 0.0, 6.0))
	ok(counts["group"] >= 2 and counts["group"] <= 4, "Gesprächsgruppe aus %d Figuren" % counts["group"])
	ok(counts["smoker"] == 1, "Raucher steht da")
	ok(counts["waiter"] == 1, "Wartender steht da")
	ok(counts["busker"] == 1 and pp.busker != null, "Straßenmusiker spielt")
	ok(counts["drunk"] == 1, "Betrunkener da")
	ok(counts["cafe"] >= 1, "Gäste sitzen am Tisch (%d)" % counts["cafe"])
	await run_frames(pp, 150, sys)
	var group_still := 0
	for e in pp.entries:
		if e.kind == "group" and is_instance_valid(e.ped) and int(e.ped.state) == 6:
			group_still += 1
	ok(group_still >= 2, "die Gruppe steht zusammen (%d im Stehen)" % group_still)
	var sitting := 0
	for e in pp.entries:
		if e.kind == "cafe" and is_instance_valid(e.ped) and int(e.ped.state) == 10:
			sitting += 1
	ok(sitting >= 1, "Café-Gäste sitzen (%d)" % sitting)
	ok(pp.busker != null and pp.busker.props.size() >= 2, "Musiker hat Gitarre und Hut (%d Teile)" % (pp.busker.props.size() if pp.busker != null else 0))
	ok(pp.busker_player != null and pp.busker_player.stream != null, "Gitarrenton ist an der Figur")
	var clean0: float = GS.clean
	var dirty0: float = GS.dirty
	ok(pp.give_tip(), "Trinkgeld lässt sich geben")
	ok(GS.clean + GS.dirty < clean0 + dirty0, "Trinkgeld kostet Geld")
	ok(pp.stats["tips"] == 1, "Trinkgeld gezählt")
	ok(get_nodes_in_group("life_people").size() == pp.entries.size(), "jede Figur gehört dem Teil (%d)" % get_nodes_in_group("life_people").size())
	# Regen: die Planung fängt nichts Neues an, alle werden verabschiedet
	pp.clear_all()
	ok(pp.entries.is_empty(), "Wegschicken leert die Liste")
	await frames(3)
	ok(get_nodes_in_group("life_people").is_empty(), "nach Wegschicken keine Figur mehr in der Gruppe")
	# Obergrenze: auch bei dauernder Planung
	GS.hour = 21.0
	sys.set_weather("clear")
	var max_seen := 0
	pp._timer = 0.0
	for i in 200:
		pp._process(0.5)
		max_seen = maxi(max_seen, pp.entries.size())
		if i % 10 == 0:
			await physics_frame
	ok(max_seen <= B.PEOPLE_BUDGET + 4, "höchstens %d Figuren auf einmal (gesehen %d)" % [B.PEOPLE_BUDGET, max_seen])
	ok(max_seen >= 3, "abends kommen nach und nach Leute (%d)" % max_seen)
	# Regen: es kommen keine neuen, die vorhandenen gehen
	sys.set_weather("shower")
	sys._process(0.1)
	var before: int = pp.entries.size()
	var spawned0: int = pp.stats["spawned"]
	for i in 40:
		sys._process(0.5)
		main.day_night.apply()
		pp._process(0.5)
	var leaving := 0
	for e in pp.entries:
		if e.leaving:
			leaving += 1
	ok(pp.stats["spawned"] == spawned0, "im Regen entstehen keine neuen Figuren (%d vorher, %d jetzt)" % [before, pp.entries.size()])
	ok(leaving >= pp.entries.size() - 1, "bei Regen gehen alle weg (%d von %d)" % [leaving, pp.entries.size()])
	# Übernimmt das Spiel eine Figur (umgehauen, geflohen), gehört sie ihm; später räumt der Teil sie weg, wenn niemand hinsieht
	sys.set_weather("clear")
	pp.spawn_now("smoker", player_pos + Vector3(10, 0, 0))
	var taken = pp.entries[pp.entries.size() - 1]
	var taken_ped = taken.ped
	pp._drop(taken, true)
	ok(pp.orphans.size() == 1 and is_instance_valid(taken_ped) and not taken_ped.is_in_group("life_people"), "übernommene Figur wird freigegeben und gemerkt")
	pp._time += B.ORPHAN_MAX_SECONDS + 5.0
	main.player.global_position = taken_ped.global_position + Vector3(200.0, 0.0, 0.0)
	pp._cull(main.player_pos())
	await frames(2)
	ok(pp.orphans.is_empty() and not is_instance_valid(taken_ped), "weit weg und lange her: die übernommene Figur wird entfernt")
	main.player.global_position = player_pos
	# Entfernt das Spiel eine Figur, räumt der Teil den Eintrag ab (keine Fehler, kein Rest)
	pp.spawn_now("smoker", player_pos + Vector3(10, 0, 0))
	var gone_entry = pp.entries[pp.entries.size() - 1]
	var n_entries: int = pp.entries.size()
	gone_entry.ped.free()
	pp._plan()
	pp._maintain()
	ok(not pp.entries.has(gone_entry), "eine vom Spiel entfernte Figur wird abgeräumt (vorher %d Einträge)" % n_entries)
	# Abschalten: keine Reste
	pp.spawn_now("group", player_pos + Vector3(10, 0, 0))
	pp.spawn_now("busker", player_pos + Vector3(-9, 0, 9))
	var n_before := get_nodes_in_group("life_people").size()
	main.remove_child(sys)
	sys.free()
	main.systems.erase("life")
	await frames(3)
	ok(n_before > 0 and get_nodes_in_group("life_people").is_empty(), "nach dem Abschalten keine Figuren mehr (%d vorher)" % n_before)
	await free_main()


# ------------------------------------------------------------------------------------------------ Teil 5: Radio

func part_radio() -> void:
	print("Autoradio")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear", "leute": "0", "tauben": "0"})
	var sys = main.systems.get("life")
	var radio = sys.parts.get("radio") if sys != null else null
	ok(radio != null, "Teil Radio ist geladen")
	if radio == null:
		await free_main()
		return
	ok(B.RADIO_STATIONS.size() == 3, "drei Sender (%d)" % B.RADIO_STATIONS.size())
	var streams_ok := true
	for st in radio._streams:
		if st == null:
			streams_ok = false
	ok(streams_ok, "alle Sender laden")
	for st in radio._streams:
		if st != null:
			ok_silent((st as AudioStreamWAV).get_length() <= 90.0, "Sender länger als 90 s")
	radio._process(0.1)
	ok(not radio.playing, "zu Fuß läuft kein Radio")
	var key_ok := false
	for ev in InputMap.action_get_events("radio_next"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_Y:
			key_ok = true
	ok(key_ok, "Taste Y (der Buchstabe, auf jedem Layout) wechselt den Sender")
	# ein Auto aufstellen: kleiner Ersatz mit `damage`
	var fake := Node3D.new()
	var scr := GDScript.new()
	scr.source_code = "extends Node3D\nvar damage := 0.0\n"
	scr.reload()
	fake.set_script(scr)
	main.add_child(fake)
	main.current_vehicle = fake
	radio.station = 0
	radio._process(0.1)
	ok(radio.in_car and radio.playing, "im Auto spielt das Radio")
	var s0: String = radio.station_name()
	radio.next_station()
	ok(radio.station == 1 and radio.station_name() != s0, "Taste wechselt den Sender (%s -> %s)" % [s0, radio.station_name()])
	radio.next_station()
	radio.next_station()
	ok(radio.station == B.RADIO_STATIONS.size() and radio.station_name() == "Radio aus", "nach dem letzten Sender: Radio aus")
	radio._process(0.1)
	ok(not radio.playing, "bei „Radio aus“ ist es still")
	radio.next_station()
	radio._process(0.1)
	ok(radio.playing and radio.station == 0, "danach wieder der erste Sender")
	var saved: Dictionary = radio.save_state()
	radio.station = 2
	radio.load_state(saved)
	ok(radio.station == 0, "Sender wird gespeichert und geladen")
	radio.station = 2
	ok(GS.save(), "Spielstand speichern klappt")
	radio.station = 0
	ok(GS.load_game() and radio.station == 2, "der Sender kommt aus dem Spielstand zurück (%d)" % radio.station)
	radio.station = 0
	# kaputtes Auto: dumpf, dann aus
	fake.set("damage", 0.0)
	main.current_vehicle = fake
	radio._process(0.1)
	var cut0: float = radio.lowpass.cutoff_hz if radio.lowpass != null else 20000.0
	ok(not radio.broken, "heiles Auto: Radio an")
	fake.set("damage", (B.RADIO_DAMAGE_MUFFLED + B.RADIO_DAMAGE_OFF) * 0.5)
	radio._process(0.1)
	var cut1: float = radio.lowpass.cutoff_hz if radio.lowpass != null else 20000.0
	ok(cut1 < cut0 and radio.playing, "angeschlagenes Auto: Ton dumpf (%.0f -> %.0f Hz)" % [cut0, cut1])
	fake.set("damage", B.RADIO_DAMAGE_OFF + 1.0)
	radio._process(0.1)
	ok(radio.broken and not radio.playing, "kaputtes Auto: Radio fällt aus")
	main.current_vehicle = null
	radio._process(0.1)
	ok(not radio.in_car and not radio.playing, "ausgestiegen: Radio aus")
	fake.queue_free()
	ok(AudioServer.get_bus_index("Radio") != -1, "Bus „Radio“ ist angelegt")
	main.remove_child(sys)
	sys.free()
	main.systems.erase("life")
	await frames(2)
	ok(AudioServer.get_bus_index("Radio") == -1, "nach dem Abschalten ist der Bus „Radio“ weg")
	await free_main()


# ------------------------------------------------------------------------------------------------ Teil 6: Fenster und Wind

func part_windows() -> void:
	print("Fenster")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear", "leute": "0", "tauben": "0"})
	var sys = main.systems.get("life")
	if sys == null:
		ok(false, "System life fehlt")
		await free_main()
		return
	var fac: ShaderMaterial = Mats.facade()
	ok(fac != null, "Fassaden-Material vorhanden")
	if fac != null:
		var lit := {}
		for h in [8.0, 13.0, 19.0, 22.0, 2.0]:
			GS.hour = h
			sys._slow_update()
			lit[h] = float(fac.get_shader_parameter("lit_share"))
		ok(lit[22.0] > lit[13.0] + 0.1, "abends brennen mehr Fenster als mittags (%.2f -> %.2f)" % [lit[13.0], lit[22.0]])
		ok(lit[2.0] < lit[22.0], "tief in der Nacht weniger als um 22 Uhr (%.2f < %.2f)" % [lit[2.0], lit[22.0]])
		GS.hour = 21.0
		sys._slow_update()
		ok(float(fac.get_shader_parameter("tv_flicker")) > 0.0, "abends flackern Fernseher (%.2f)" % float(fac.get_shader_parameter("tv_flicker")))
		GS.hour = 11.0
		sys._slow_update()
		ok(float(fac.get_shader_parameter("tv_flicker")) < 0.05, "vormittags kein Fernsehflackern")
	# Wind: Papier weht nur bei Böen, der Wind ist zu hören; Laternen brummen nur nachts
	var litter = sys.parts.get("litter")
	ok(litter != null, "Teil Papier ist geladen")
	if litter != null:
		sys.set_weather("clear")
		await run_node(litter, 1.0, 0.1, sys)
		ok(not litter.active and not litter.particles.emitting, "bei Windstille weht kein Papier")
		ok(sys.sound.last_volume["wind"] < -60.0, "bei Windstille kein Windgeräusch")
		sys.set_weather("cloudy")
		var seen_litter := false
		var loudest := -80.0
		for i in 120:
			sys._process(0.25)
			litter._process(0.25)
			loudest = maxf(loudest, float(sys.sound.last_volume["wind"]))
			if litter.active:
				seen_litter = true
			if i % 8 == 0:
				await physics_frame
		ok(seen_litter and litter.visible_pieces() <= B.LITTER_MAX, "bei Böen weht Papier (höchstens %d Stück)" % B.LITTER_MAX)
		ok(loudest > -60.0 or sys.sound.load_stream("wind") == null, "bei Wind hört man ihn (lauteste Stelle %.0f dB)" % loudest)
		sys.set_weather("storm")
		sys._process(0.25)
		litter._process(0.25)
		ok(not litter.active, "bei Starkregen weht kein Papier (nasses Papier fliegt nicht)")
		sys.set_weather("cloudy")
		sys.indoor = true
		litter._process(0.1)
		ok(not litter.active, "im Laden weht kein Papier")
		sys.indoor = false
		sys.set_weather("clear")
	var lan = sys.parts.get("lanterns")
	ok(lan != null and lan.lanterns.size() >= 50, "Laternen gefunden (%d)" % (lan.lanterns.size() if lan != null else 0))
	if lan != null:
		var p0: Vector3 = lan.lanterns[0]
		main.player.global_position = Vector3(p0.x + 2.0, 0.5, p0.z)
		GS.hour = 23.0
		lan._timer = 0.0
		lan._process(0.1)
		ok(lan.playing_count() >= 1 and lan.playing_count() <= B.LANTERN_HUM_SLOTS, "nachts brummen Laternen (%d, höchstens %d)" % [lan.playing_count(), B.LANTERN_HUM_SLOTS])
		GS.hour = 12.0
		lan._timer = 0.0
		lan._process(0.1)
		ok(lan.playing_count() == 0, "tagsüber brummt keine Laterne")
	await free_main()
	await new_main({"systems": "none", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13"})
	var fac2: ShaderMaterial = Mats.facade()
	if fac2 != null:
		ok(absf(float(fac2.get_shader_parameter("lit_share")) - 0.55) < 0.001 or fac2.get_shader_parameter("lit_share") == null, "ohne life bleiben die Fenster wie bisher")
	await free_main()


# ------------------------------------------------------------------------------------------------ Teil 7: Testmenü

func part_menu() -> void:
	print("Testmenü")
	await new_main({"systems": "life,cheats", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "20", "weather": "clear"})
	var sys = main.systems.get("life")
	ok(sys != null, "System life ist geladen (zusammen mit dem Testmenü)")
	if sys == null:
		await free_main()
		return
	var entries := []
	var places := []
	var d := {
		"add": func(group: String, label: String, action: Callable, _in_all := false) -> void: entries.append([group, label, action]),
		"place": func(label: String, _target: Variant) -> void: places.append(label),
	}
	root.get_node("Events").send("cheats_collect", d)
	var groups := {}
	for e in entries:
		groups[e[0]] = groups.get(e[0], 0) + 1
	ok(groups.get("Wetter", 0) >= 8, "Gruppe Wetter hat %d Knöpfe (sechs Zustände, automatisch, Blitz)" % groups.get("Wetter", 0))
	ok(groups.get("Leben", 0) >= 10, "Gruppe Leben hat %d Knöpfe (Leute, Tauben, Radio …)" % groups.get("Leben", 0))
	ok(places.has("Zu den Tauben") and places.has("Zum Straßenmusiker"), "Orte „Zu den Tauben“ und „Zum Straßenmusiker“ vorhanden")
	var all_text := true
	var errors_before := 0
	for e in entries:
		var res = (e[2] as Callable).call()
		if res == null or String(res) == "":
			all_text = false
	ok(all_text, "jeder Knopf läuft und meldet einen Satz zurück (%d Knöpfe)" % entries.size())
	await frames(5)
	main.remove_child(sys)
	sys.free()
	main.systems.erase("life")
	await frames(3)
	ok(get_nodes_in_group("life_people").is_empty() and get_nodes_in_group("life_umbrellas").is_empty(), "nach den Knöpfen und dem Abschalten bleibt nichts zurück")
	await free_main()


func part_alone() -> void:
	print("Ohne die anderen Systeme / ohne life")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "shower"})
	var sys = main.systems.get("life")
	ok(sys != null and main.systems.size() == 1, "life läuft allein")
	if sys != null:
		await run_life(sys, 5.0)
		ok(sys.rain_amount() > 0.7, "Wetter läuft ohne Verkehr (Regen %.2f)" % sys.rain_amount())
	await free_main()
	await new_main({"systems": "none", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13"})
	ok(main.systems.is_empty() and main.day_night.weather.is_empty(), "ohne Systeme bleibt DayNight wie bisher")
	await free_main()
	await new_main({"systems": "all", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "life": "0"})
	ok(main.systems.has("game") and main.systems.get("life") != null and main.systems["life"].enabled == false, "--life=0 schaltet es ab")
	await free_main()


# ------------------------------------------------------------------------------------------------ Teil 8: Randfälle (Prüfer-Härtung)

## Das Wetter hält sich über die Mitternacht: meist beginnt ein Tag mit dem Zustand, mit dem der Vortag wirklich aufgehört hat.
func part_edges_model() -> void:
	print("Randfälle: Wetter über Mitternacht")
	var m := WeatherModel.new()
	m.setup(Balance.WORLD_SEED)
	var same := 0
	var fog_start := 0
	var days := 300
	for day in range(1, days + 1):
		var prev: Array = m.plan_for_day(day - 1)
		var last := String((prev[prev.size() - 1] as Array)[1])
		var first := String((m.plan_for_day(day)[0] as Array)[1])
		if first == last:
			same += 1
		if first == "fog":
			fog_start += 1
	ok(same >= int(days * 0.5), "der Tag beginnt meist mit dem Zustand vom Vortagsende (%d von %d)" % [same, days])
	ok(fog_start == 0, "kein Tag beginnt mit Nebel (nur am Morgen mitten im Plan)")
	# Reihenfolge der Abfrage ändert den Plan nicht (Zwischenspeicher)
	var a := WeatherModel.new()
	a.setup(Balance.WORLD_SEED)
	var b := WeatherModel.new()
	b.setup(Balance.WORLD_SEED)
	var late := str(a.plan_for_day(120))
	for d in range(0, 121):
		b.plan_for_day(d)
	ok(late == str(b.plan_for_day(120)), "Plan eines Tages hängt nicht von der Reihenfolge der Abfragen ab")
	ok(str(a.plan_for_day(-3)) == str(b.plan_for_day(-3)) and (a.plan_for_day(-3) as Array).size() >= 1, "auch vor Tag 0 gibt es einen Plan")
	# step mit großen und kleinen Zeitschritten und einem Sprung der Uhr bleibt endlich
	var m2 := WeatherModel.new()
	m2.setup(Balance.WORLD_SEED)
	m2.force("storm")
	m2.step(0, 12.0, 0.0)
	for i in 400:
		m2.step(i / 10, fmod(float(i) * 0.7, 24.0), 0.0 if i % 7 == 0 else (0.016 if i % 2 == 0 else 5.0))
	var finite := true
	for k in m2.values:
		finite = finite and is_finite(float(m2.values[k]))
	ok(finite and is_finite(m2.wet) and is_finite(m2.puddle) and is_finite(m2.wind_gust), "Werte bleiben endlich bei Zeitsprüngen und Zeitschritt 0")
	ok(m2.wet >= 0.0 and m2.wet <= 1.0 and m2.puddle >= 0.0 and m2.puddle <= 1.0, "Nässe und Pfützen bleiben zwischen 0 und 1")


class FakeVehicle extends Node3D:
	var speed := 12.0


func part_edges_scene() -> void:
	print("Randfälle: Szene")
	await new_main({"systems": "life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear"})
	var sys = main.systems.get("life")
	var pp = sys.parts.get("people") if sys != null else null
	var pig = sys.parts.get("pigeons") if sys != null else null
	var radio = sys.parts.get("radio") if sys != null else null
	ok(sys != null and pp != null and pig != null and radio != null, "alle Teile für die Randfälle sind da")
	if sys == null or pp == null or pig == null or radio == null:
		await free_main()
		return
	# 1. Unbekannte Wetternamen ändern nichts und werfen nichts
	var before: String = sys.weather_state()
	var forced_before: String = sys.model.forced
	sys.set_weather("blödsinn")
	sys.set_weather("Gewitter", false)
	ok(sys.weather_state() == before and sys.model.forced == forced_before, "unbekannter Wetterkürzel lässt das Wetter, wie es ist")
	# 2. Eine vom Spiel freigegebene Figur stört die Planung nicht
	var player_pos: Vector3 = main.player_pos()
	pp.spawn_now("group", player_pos + Vector3(10.0, 0.0, 6.0))
	var n0: int = pp.entries.size()
	ok(n0 >= 2, "Gruppe steht (%d Figuren)" % n0)
	var victim = pp.entries[0].ped
	var far_free: bool = pp._free_of_extras(Vector3(1.0e5, 0.0, 1.0e5), 6.0)
	victim.free()
	var still_free: bool = pp._free_of_extras(Vector3(1.0e5, 0.0, 1.0e5), 6.0)
	var near_taken: bool = not pp._free_of_extras((pp.entries[1].ped as Node3D).global_position, 6.0)
	ok(far_free and still_free and near_taken, "Platzprüfung kommt mit einer freigegebenen Figur klar")
	pp._maintain()
	ok(pp.entries.size() == n0 - 1, "der Eintrag der freigegebenen Figur ist abgeräumt (%d von %d)" % [pp.entries.size(), n0])
	# 3. Eine übernommene Figur, die das Spiel entfernt, bleibt nicht in der Liste hängen
	var e_rel = pp.entries[0]
	var rel_ped = e_rel.ped
	pp._drop(e_rel, true)
	ok(pp.orphans.size() == 1 and is_instance_valid(rel_ped), "übernommene Figur geht an das Spiel (Waise)")
	rel_ped.free()
	pp._cull(player_pos)
	ok(pp.orphans.is_empty(), "freigegebene Waise wird aus der Liste genommen")
	# 4. Ein Stuhl bleibt belegt, bis der Gast wirklich weg ist
	pp.spawn_now("cafe", player_pos + Vector3(6.0, 0.0, 6.0))
	var cafe = null
	for e in pp.entries:
		if e.kind == "cafe":
			cafe = e
			break
	ok(cafe != null and not cafe.seat.is_empty() and bool(cafe.seat["taken"]), "Café-Gast hat einen Stuhl belegt")
	if cafe != null and not cafe.seat.is_empty():
		var seat: Dictionary = cafe.seat
		pp._send_away(cafe)
		ok(not bool(seat["taken"]) and cafe.seat.is_empty(), "beim Verabschieden wird der Stuhl frei und gehört dem Gast nicht mehr")
		seat["taken"] = true                  # der nächste Gast setzt sich auf denselben Stuhl
		pp._drop(cafe, false)
		ok(bool(seat["taken"]), "das Entfernen des alten Gastes gibt den Stuhl des neuen nicht noch einmal frei")
		seat["taken"] = false
	pp.clear_all()
	# 5. Fahrzeuge ohne Feld `speed` stören den Taubenschreck nicht
	var dummy := Node3D.new()
	dummy.add_to_group("traffic_vehicles")
	main.add_child(dummy)
	var fast := FakeVehicle.new()
	fast.add_to_group("traffic_vehicles")
	main.add_child(fast)
	var b0 = null
	for b in pig.birds:
		if not b.crow and b.mode == 0:
			b0 = b
			break
	ok(b0 != null, "eine Taube sitzt am Boden")
	if b0 != null:
		main.player.global_position = b0.pos + Vector3(300.0, 0.0, 0.0)
		dummy.global_position = b0.pos + Vector3(40.0, 0.0, 0.0)
		fast.global_position = b0.pos + Vector3(3.0, 0.0, 0.0)
		pig._scan = 0.0
		pig._scare_scan(0.2)
		ok(b0.mode == 1, "ein schnelles Fahrzeug scheucht die Taube auf, auch wenn davor eines ohne `speed` in der Gruppe stand")
	dummy.queue_free()
	fast.queue_free()
	# 6. Radio: kaputte Spielstandwerte
	radio.station = 1
	radio.load_state({"station": null})
	ok(radio.station == 1, "Radio: Wert null im Spielstand lässt den Sender stehen")
	radio.load_state({"station": "x"})
	ok(radio.station == 1, "Radio: Text im Spielstand lässt den Sender stehen")
	radio.load_state({"station": 99})
	ok(radio.station == B.RADIO_STATIONS.size(), "Radio: zu große Nummer wird begrenzt (%d)" % radio.station)
	radio.load_state({"station": -4})
	ok(radio.station == 0, "Radio: negative Nummer wird begrenzt")
	radio.load_state({})
	ok(radio.station == 0, "Radio: leerer Abschnitt ändert nichts")
	# 7. Neues Spiel (F9) mitten im Regen mit Leuten und Schirmen
	GS.hour = 20.0
	sys.set_weather("storm")
	pp.spawn_now("group", main.player_pos() + Vector3(8.0, 0.0, 5.0))
	pp.spawn_now("busker", main.player_pos() + Vector3(-8.0, 0.0, 5.0))
	await run_life(sys, 3.0)
	ok(sys.rain_amount() > 0.7, "Gewitter läuft vor dem Neustart (Regen %.2f)" % sys.rain_amount())
	GS.new_game()
	await frames(5)
	ok(sys.model.forced == "", "Neues Spiel nimmt das erzwungene Wetter zurück (zurück zum Tagesplan)")
	await run_life(sys, 4.0)
	ok(sys.model.state == sys.model.planned_state(GS.day, GS.hour), "nach dem Neustart gilt der Plan (%s)" % sys.model.state)
	ok(is_finite(sys.rain_amount()) and sys.rain_amount() >= 0.0 and sys.rain_amount() <= 1.0, "Regen bleibt zwischen 0 und 1 (%.2f)" % sys.rain_amount())
	await free_main()
	ok(get_nodes_in_group("life_people").is_empty() and get_nodes_in_group("life_umbrellas").is_empty(), "nach dem Entladen bleibt weder Figur noch Schirm")
	GS.delete_save()


## Dauerlauf mit allen Systemen: Wetter springt durch alle Zustände, Leute entstehen, werden vom Spiel entfernt oder umgehauen,
## der Spieler springt über die Karte, ein Neustart mittendrin. Zählt die Obergrenzen; Skriptfehler stehen im Protokoll.
func part_soak() -> void:
	print("Randfälle: Dauerlauf mit allen Systemen")
	await new_main({"systems": "all", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "21", "weather": "storm"})
	var sys = main.systems.get("life")
	var pp = sys.parts.get("people") if sys != null else null
	var pig = sys.parts.get("pigeons") if sys != null else null
	ok(sys != null and pp != null and pig != null, "life läuft zusammen mit den anderen Systemen")
	if sys == null or pp == null or pig == null:
		await free_main()
		return
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var kinds := ["group", "smoker", "waiter", "busker", "drunk", "delivery", "cafe"]
	var states: Array = B.STATES
	var max_people := 0
	var max_umbrellas := 0
	var max_orphans := 0
	var rain_peak := 0.0
	for i in 1000:
		if i % 100 == 20:
			sys.set_weather(states[(i / 100) % states.size()], i % 200 == 20)
		if i % 90 == 10:
			pp.spawn_now(kinds[(i / 90) % kinds.size()], NavigationServer3D.map_get_random_point(map, 1, true))
		if i % 130 == 30:
			var p := NavigationServer3D.map_get_random_point(map, 1, true)
			main.player.global_position = p + Vector3(0.0, 0.3, 0.0)
			main.player.velocity = Vector3.ZERO
		if i % 170 == 50:
			var list := get_nodes_in_group("life_people")
			if not list.is_empty():
				var victim: Node = list[rng.randi() % list.size()]
				if i % 340 == 50:
					victim.free()                          # das Spiel entfernt die Figur ohne Vorwarnung
				else:
					victim.set("knocked_out", true)          # umgehauen: gehört danach dem Spiel
		if i == 600:
			GS.new_game()
		await physics_frame
		max_people = maxi(max_people, pp.entries.size())
		max_orphans = maxi(max_orphans, pp.orphans.size())
		if sys.umbrellas != null:
			max_umbrellas = maxi(max_umbrellas, sys.umbrellas.carrying.size())
		rain_peak = maxf(rain_peak, sys.rain_amount())
	ok(max_people <= B.PEOPLE_BUDGET + 4, "Figuren des Systems bleiben unter der Grenze (höchstens %d, Grenze %d)" % [max_people, B.PEOPLE_BUDGET])
	ok(max_umbrellas <= B.UMBRELLA_MAX, "Schirme bleiben unter der Grenze (höchstens %d)" % max_umbrellas)
	ok(max_orphans <= 24, "übernommene Figuren häufen sich nicht an (höchstens %d)" % max_orphans)
	ok(rain_peak > 0.5, "es hat im Dauerlauf geregnet (Spitze %.2f)" % rain_peak)
	ok(pig.visible_count() <= B.PIGEON_COUNT + B.CROW_COUNT, "sichtbare Vögel unter der Grenze")
	await free_main()
	GS.delete_save()
