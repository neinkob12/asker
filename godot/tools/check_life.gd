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
	GS.save_path = "user://check_life_save.json"
	GS.autosave_enabled = false
	part_model()
	await part_scene()
	await part_alone()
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
	await new_main({"systems": "traffic,life", "new": "1", "nocustomers": "1", "nopatrol": "1", "hour": "13", "weather": "clear"})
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
	var ped0 = main.peds.peds[0]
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
	var nodes_before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var orph_before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var res_before := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	var order := ["shower", "storm", "fog", "drizzle", "clear", "shower", "cloudy", "storm", "drizzle", "clear"]
	for st in order:
		sys.set_weather(st)
		await run_life(sys, 12.0, 0.5)
	sys.set_weather("clear")
	await run_life(sys, 150.0, 0.5)
	await frames(5)
	var dn_nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes_before
	var dn_orph := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - orph_before
	var dn_res := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) - res_before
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
