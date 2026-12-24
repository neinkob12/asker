extends Node3D
## Hauptszene: baut Welt, Licht, Spieler, Autos, Passanten und das Spiel (Kunden, Hein, Streife, Menüs) zusammen.

const BusVehicle := preload("res://scripts/bus_vehicle.gd")

var world: WorldBuilder
var player: Player
var day_night: DayNight
var hud: Hud
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var vehicles: Node3D
var current_vehicle: Node = null
var peds: PedManager
var menus: Menus
var customers: CustomerManager
var patrol: Patrol
var physprops: PhysProps
var kiosk: Kiosk
var safety: SafetyNet
var riding: Riding
var hein: Pedestrian
var respawn_point := Vector3.ZERO
var respawn_yaw := 0.0
var wake_point := Vector3.INF         # Auftrag 56 (`home`): hier wachst du nach Aufgeben und Festnahme auf; INF = am Büdchen
var wake_yaw := 0.0
var wake_text := "Du wachst am Büdchen auf."
var spawn_point := Vector3.ZERO
var busy_scene := false              # Blende läuft (Festnahme, Aufgeben)
var game_ready := false
var tip_step := -1
var tip_time := 0.0
var shop_visited := false
var traded := false
var args := {}
var _pos_timer := 0.0
var systems := {}                    # geladene Systeme: Kurzname ("traffic", "tram", "shops", "game", "crime", …) -> Node
const PED_COUNT := 30
## Systeme, die sich selbst einhängen (Auftrag 54, docs/auftraege/54-godot-leben-und-spiel.md): je ein Node-Skript mit
## `func setup(game: Node) -> void`. Fehlt die Datei, läuft das Spiel ohne dieses System. Reihenfolge = Ladereihenfolge.
## Auswahl über das Argument `systems` (`all`, `none` oder Kurznamen mit Komma), z. B. `-- --systems=traffic,tram`.
const SYSTEMS := [
	["game", "res://scripts/game/game_system.gd"],                 # Gerüst: Missionen, Marker, Karte
	["traffic", "res://scripts/life/traffic/traffic_system.gd"],   # Straßenverkehr mit Bussen, Rädern, Rollern
	["tram", "res://scripts/life/tram/tram_system.gd"],            # Stadtbahn
	["transit", "res://scripts/life/transit/transit_ride.gd"],     # Mitfahren in Bahn und Bus (Auftrag 56)
	["shops", "res://scripts/shops/shop_system.gd"],               # Läden: Lage, Türen, Innenräume
	["crime", "res://scripts/crime/crime_system.gd"],              # Waffen, Überfälle, Polizei-Reaktion
	["carjack", "res://scripts/carjack/carjack_system.gd"],        # Autoraub: Fahrer wehren sich, Zeugen, Bedrohen
	["soundtest", "res://scripts/soundtest/sound_test_system.gd"], # Klangprobe im Pausenmenü: jeden Ton einzeln anhören
	["cheats", "res://scripts/cheats/cheat_system.gd"],            # Testmenü im Pausenmenü: Geld, Ware, Waffen, Orte per Klick
	["riders", "res://scripts/riders/riders_system.gd"],           # Rad- und Rollerfahrer abwerfen und abschießen (Auftrag 55)
	["impact", "res://scripts/impact/impact_system.gd"],           # Wucht: Autos und Bahn fahren Passanten um und über sie
	["figures", "res://scripts/figures/figure_system.gd"],         # Figuren: Nacht und Nässe im Shader, Zusammenzucken, Galerie im Testmenü
	["life", "res://scripts/life/ambient/life_system.gd"],         # Straßenleben: Wetter, Menschen am Platz, Tauben, Radio
	["wanted", "res://scripts/wanted/wanted_system.gd"],           # Fahndung: Zeugen, Sterne, Streifenwagen, Rettungsdienst (Auftrag 55)
	["deal", "res://scripts/deal/deal_system.gd"],                 # Handel: Ecken, Handy, Bestellungen, Lieferanten, kleine Aufträge (Auftrag 56)
	["actions", "res://scripts/actions/actions_system.gd"],        # Aktionen: ausrauben, Taschendiebstahl, aus dem Auto schießen, werfen, Nahkampf (Auftrag 55)
	["home", "res://scripts/home/home_system.gd"],                 # Eigene Wohnung: Tor, Hof, Zimmer, Küche, Bad, Schlafen (Auftrag 56)
	["carfire", "res://scripts/carfire/carfire_system.gd"],        # Autos: zerschossener Motor raucht, brennt, explodiert (Auftrag 56)
	["finds", "res://scripts/finds/finds_system.gd"],              # Kleinleben: Müll, Graffiti, Laub, Münzen, Scheine, Pfand (Auftrag 56)
	["wheel", "res://scripts/ui/wheel_system.gd"],                 # Auswahlrad: Tab halten (Auftrag 56, Strang hud)
	["feel", "res://scripts/feel/feel_system.gd"],                 # Spielgefühl: erster Tag, Sprüche, Ereignisse, Dinge zum Anfassen, Klang (Auftrag 56)
	["brawl", "res://scripts/brawl/brawl_system.gd"],              # Schlägereien: Umstehende mischen sich ein, Streit wird gesucht (Auftrag 63)
	["underground", "res://scripts/underground/underground_system.gd"],   # U-Bahn-Station unter dem Platz (Auftrag 62)
	["obstacles", "res://scripts/obstacles/obstacles_system.gd"],  # Nichts ist Luft: Räder klauen und umfahren, Masten brechen, Leute gehen außen herum (Auftrag 63)
	["climb", "res://scripts/climb/climb_system.gd"],              # Klettern: drüberschwingen, hochdrücken, hochziehen (Leertaste vor einem Hindernis)
	["details", "res://scripts/details/details_system.gd"],        # Brechende Scheiben, Bremsspuren, Wasser, Fontänen, Strom (Auftrag 67)
	["messfahrt", "res://scripts/messfahrt/messfahrt_system.gd"],  # Messfahrt im Pausenmenü: Bildrate auf dem eigenen Rechner messen (Auftrag 67)
	["hausleben", "res://scripts/hausleben/hausleben_system.gd"],        # Läden und Fenster haben einen Tag: Markisen, Rollgitter, Licht, Balkone (Auftrag 69)
	["loses", "res://scripts/loses/loses_system.gd"],                # Papier im Wind, Flyer, Werfen, Treten, Rollen (Auftrag 69)
	["anprall", "res://scripts/anprall/anprall_system.gd"],            # Gegenfahren: jedes Ding antwortet, danach wird aufgeräumt (Auftrag 69)
	["alltag", "res://scripts/alltag/alltag_system.gd"],              # Was Leute und Tiere nebenbei tun (Auftrag 69)
	["betrieb", "res://scripts/betrieb/betrieb_system.gd"],            # Müllabfuhr, Paketbote, Baustelle, Himmel, Stadtklang (Auftrag 69)
	["platz", "res://scripts/platz/platz_system.gd"],              # Vorzeige-Platz: neues Bild am Chlodwigplatz, Schalter im Pausenmenü (Auftrag 68)
	["saves", "res://scripts/saves/saves_system.gd"],              # Spielstände: Laden im Spiel, Ladeseite, Hauptmenü, Autos und Wetter (Auftrag 56); immer zuletzt
]
const TIPS := [
	["tip_hein", "Geh zum Büdchen und kauf bei Hein."],
	["tip_customer", "Such einen Kunden: Wer am Platz wartet und aufs Handy schaut, will etwas."],
	["tip_patrol", "Pass auf die Streife auf: Verkaufe nicht, wenn sie dich sehen kann."],
]
const HELP_TEXT := "WASD laufen · Umschalt rennen · Leertaste springen · Maus schauen\nLinke Maustaste schlagen · Rechte Maustaste Deckung · E ansprechen / einsteigen / aufsteigen (Rad, Roller)\nLinke Maustaste halten schwerer Schlag · F schubsen · Alt oder A/D doppelt ausweichen · G Ding ablegen · Tab halten Auswahlrad, kurz letzte Waffe · M Karte · L Missionen · Z halten alles zeigen · E vor Flasche aufheben, im Rücken Taschendiebstahl\nEsc Pause · F9 Neues Spiel · N Tageszeit · T Uhr anhalten · F3 FPS · H Hilfe"


var _lap_t := 0


## Messhilfe fürs Laden (Auftrag 55, Teil B; nur mit `-- --ladezeit=1`): Zeit seit dem letzten Aufruf, damit Spitzen beim Start sichtbar werden.
func _lap(label: String) -> void:
	if not args.has("ladezeit"):
		return
	var now := Time.get_ticks_usec()
	if _lap_t != 0:
		print("  Laden: bis %-26s %8.1f ms" % [label, float(now - _lap_t) / 1000.0])
	_lap_t = now


func _ready() -> void:
	_parse_args()
	_lap("Start")
	_make_environment()
	world = WorldBuilder.new()
	world.name = "World"
	world.stream_on = String(args.get("stream", "1")) != "0"      # Laden nach Bedarf (Auftrag 55); `-- --stream=0` schaltet es ab
	add_child(world)
	world.build()
	_lap("Welt gebaut")
	print("Welt gebaut: ", world.stats)
	var ground_work := WorldBounds.clean_ground_start(world)          # Bodenkollision ohne Farbstriche und Splitter (Festhängen)
	WorldBounds.build_edge(world)   # glatter Rand mit sichtbarem Bauzaun
	Seats.build(world.placement, WorldBuilder.CURB)      # Sitzplätze auf den Bänken (für Passanten)

	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	day_night.lamp_lights = world.lights
	day_night.lamp_budget = world.lamp_budget
	day_night.setup(env_node, sun, moon)

	var sp: Dictionary = world.placement["spawn"]
	player = Player.new()
	player.name = "Player"
	player.add_to_group("player")
	add_child(player)
	spawn_point = WorldBuilder.at(sp["x"], sp["y"], 0.3)
	player.position = spawn_point
	var look: Array = sp["yaw_look_at"]
	var target := WorldBuilder.at(look[0], look[1], 0.0)
	player.rotation.y = atan2(-(target.x - player.position.x), -(target.z - player.position.z))
	respawn_yaw = player.rotation.y

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.set_help_text(HELP_TEXT)
	menus = Menus.new()
	menus.name = "Menus"
	menus.player = player
	add_child(menus)
	GrafikProbe.setup(self)
	var graphics := GraphicsLevel.new()          # Auftrag 56 (Leistung): Grafikstufen, automatisch nach gemessener Zeit
	graphics.name = "Grafik"
	add_child(graphics)
	graphics.setup(self)
	Fassaden.setup(self)                         # Auftrag 61: Schalter „Neue Häuser“
	ItemLook.setup(self)                         # Auftrag 58: Schalter „Neue Gegenstände“
	HandBox.setup(self)                          # Auftrag 67: Schalter „Neue Schläge“
	GunRecoil.setup(self)                        # Auftrag 65: „Rückstoß“
	SmokeHaze.setup(self)                        # Auftrag 66: „Rausch im Bild“
	HandMotion.setup(self)                       # Auftrag 59: „Kamerabewegung“
	safety = SafetyNet.new()
	safety.name = "Sicherheitsnetz"
	safety.player = player
	safety.hud = hud
	safety.fallback = spawn_point
	add_child(safety)
	menus.trade_finished.connect(_on_trade_finished)
	menus.new_game_requested.connect(_on_new_game)
	menus.quit_requested.connect(_on_quit)
	vehicles = Node3D.new()
	vehicles.name = "Vehicles"
	add_child(vehicles)
	player.request_enter.connect(_on_request_enter)
	player.interact.connect(_on_interact)
	player.punch_hit.connect(_on_punch_hit)
	peds = PedManager.new()
	peds.name = "Passanten"
	add_child(peds)
	day_night.night_changed.connect(_on_night)
	GameState.died.connect(_on_died)
	GameState.gave_up.connect(_on_gave_up)
	GameState.arrested.connect(_on_arrested)
	GameState.new_game_started.connect(_on_new_game_state)
	WorldBounds.clean_ground_finish(ground_work)
	set_process(true)
	_lap("Spieler, Menüs")
	await peds.setup(PED_COUNT)
	_lap("Passanten")
	await _setup_game()
	_dev_args()


## Alles, was die Navigationsfläche braucht: Büdchen, Hein, Kunden, Streife. Dann Spielstand laden.
func _setup_game() -> void:
	riding = Riding.new()
	riding.name = "Zweiraeder"
	add_child(riding)
	riding.setup(self, player, world, hud)        # fahrbare Fahrräder und E-Roller nahe dem Start
	_lap("Zweiräder")
	var map := peds.region.get_world_3d().navigation_map
	var kd: Dictionary = SpotsData.KIOSK
	var kpos := _snap(map, Vector3(kd["x"], 0.0, kd["z"]))
	kpos.y = _ground_y(kpos)
	kiosk = Kiosk.new()
	kiosk.name = "Buedchen"
	add_child(kiosk)
	kiosk.build()
	kiosk.global_position = kpos
	kiosk.rotation.y = deg_to_rad(float(kd["yaw_deg"]))
	kiosk.set_night(day_night.night)
	# Davor stehen Hein und beim Wiedereinstieg der Spieler
	var front := kiosk.global_transform * Vector3(0, 0, -2.6)
	respawn_point = _snap(map, front) + Vector3(0, 0.3, 0)
	respawn_yaw = kiosk.rotation.y + PI
	hein = Pedestrian.new()
	hein.name = "Hein"
	add_child(hein)
	hein.setup(31337, {}, "dealer")
	hein.remove_from_group("pedestrians")
	hein.add_to_group("dealer")
	hein.global_position = _snap(map, kiosk.global_transform * Vector3(-0.2, 0, -1.9))
	hein.stand_still(false)
	hein.look_yaw = kiosk.rotation.y + PI
	hein.model.rotation.y = hein.look_yaw
	# Kunden
	var spot_list := []
	for s in SpotsData.SPOTS:
		spot_list.append({"name": s["name"], "pos": _snap(map, Vector3(s["x"], 0.0, s["z"]))})
	customers = CustomerManager.new()
	customers.name = "Kunden"
	customers.player = player
	add_child(customers)
	customers.setup(map, spot_list)
	if not args.has("nocustomers"):
		customers.spawn_customer(true)
		customers.spawn_customer(true)
	_lap("Büdchen, Hein, Kunden")
	# Streife
	var route := []
	for w in SpotsData.ROUTE:
		route.append(_snap(map, Vector3(w["x"], 0.0, w["z"])))
	patrol = Patrol.new()
	patrol.name = "Streife"
	add_child(patrol)
	patrol.setup(map, route, func() -> Vector3: return _player_world())
	if args.has("nopatrol"):
		patrol.enabled = false
	GameState.sale_made.connect(func(_t: float, _g: int, _p: Vector3) -> void: patrol.on_sale(_player_world()))
	# Bewegliche Gegenstände (Tonnen, Kisten, Flaschen ...), nur nahe am Spieler als Körper
	physprops = PhysProps.new()
	physprops.name = "Gegenstaende"
	add_child(physprops)
	physprops.setup(world, kiosk, func() -> Vector3: return _player_world())
	physprops.speed_fn = player_speed                        # Auftrag 56
	_lap("Streife, Gegenstände")
	Events.on("vehicle_exit_request", _on_vehicle_exit_request)       # Auftrag 55: Explosion wirft den Fahrer aus dem Wagen
	PhysicsCheats.register(self)                                       # Auftrag 55: Testmenü-Gruppe „Physik“
	GameState.sale_made.connect(func(total: float, grams: int, pos: Vector3) -> void:
		Events.send("sale_made", {"total": total, "grams": grams, "pos": pos}))
	# Systeme (Verkehr, Bahn, Läden, Gerüst, Überfälle): vor dem Laden, damit ihre Abschnitte im Spielstand ankommen
	await _load_systems()
	# Spielstand
	if not args.has("new") and GameState.has_save() and not args.has("shot") and not GameState.hold_saves:      # im Hauptmenü lädt erst „Weiterspielen“
		GameState.load_game()
	if GameState.has_position:
		player.global_position = GameState.position
		player.rotation.y = GameState.yaw
	else:
		player.global_position = spawn_point        # erster Start: auf dem Platz, das Büdchen liegt voraus
	day_night.load_from_state()
	hud.refresh()
	hud.set_clock(day_night.clock_text())
	_lap("Spielstand")
	await StreamWarmup.run(get_tree(), self)       # Auftrag 55: versteckte Dinge einmal zeichnen, kein Ruckeln beim ersten Schuss
	_lap("Aufwärmen")
	game_ready = true
	tip_step = 0 if (GameState.tips_enabled and not GameState.tips_seen.has("tip_patrol")) else -1
	tip_time = 0.0
	if GameState.tips_seen.has("tip_hein") and tip_step == 0:
		tip_step = 1 if not GameState.tips_seen.has("tip_customer") else 2
	Events.send("game_ready", {})


## Lädt die Systeme aus `SYSTEMS`, die es gibt und die gewählt sind, hängt sie als Kinder ein und ruft `setup(self)`.
func _load_systems() -> void:
	var wanted := String(args.get("systems", "all"))
	if wanted != "all" and not wanted.split(",").has("underground"):
		UndergroundCover.lay(self)            # ohne Station sind ihre Treppen am Platz zugedeckt (Auftrag 62)
	if wanted == "none":
		return
	var names := wanted.split(",")
	for entry in SYSTEMS:
		var key: String = entry[0]
		var path: String = entry[1]
		if wanted != "all" and not names.has(key):
			continue
		if not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null:
			push_warning("System lässt sich nicht laden: %s" % path)
			continue
		var node: Node = script.new()
		node.name = "System_%s" % key
		add_child(node)
		systems[key] = node
		if node.has_method("setup"):
			await node.call("setup", self)
		_lap("System " + key)
		if ActorBalance.ENABLED and String(args.get("stream", "1")) != "0" and String(args.get("akteure", "1")) != "0":
			await get_tree().process_frame        # Auftrag 55 (Teil B): jedes System in einem eigenen Bild laden statt alle in einem (Spitze von 2 s beim Start)


## Wo der Spieler gerade ist: zu Fuß, im Auto oder auf Rad und Roller.
func player_pos() -> Vector3:
	if current_vehicle != null:
		return (current_vehicle as Node3D).global_position
	if riding != null and riding.mounted != null:
		return riding.mounted.global_position
	return player.global_position


## Wie schnell der Spieler sich selbst bewegt (m/s, waagerecht): zu Fuß, im Auto, auf Rad und Roller; in Bahn und Bus 0 (Auftrag 56).
func player_speed() -> float:
	var v: Vector3 = player.velocity if player.ride == null else Vector3.ZERO
	if current_vehicle != null:
		v = (current_vehicle as RigidBody3D).linear_velocity
	elif riding != null and riding.mounted != null:
		v = riding.mounted.velocity
	return Vector2(v.x, v.z).length()


## Worin der Spieler sitzt: "" zu Fuß, "car" im Auto, "bike" auf Rad oder Roller, "ride" in Bahn oder Bus, "swim" im Fluss.
func player_mode() -> String:
	if current_vehicle != null:
		return "car"
	if riding != null and riding.mounted != null:
		return "bike"
	if player != null and player.ride != null:
		return String(player.ride.get("mode")) if "mode" in player.ride else "ride"      # an Bord von Bahn oder Bus; „swim“ im Fluss (Auftrag 67)
	return ""


## Ort für den Spielstand: zu Fuß, wo er steht; an Bord von Bahn oder Bus die nächste Haltestelle (Auftrag 56).
func _save_pos() -> Vector3:
	if player.ride != null:
		var p: Vector3 = player.ride.save_point()
		if p != Vector3.INF:
			return p
	return player.global_position


func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -3, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y


func _snap(map: RID, p: Vector3) -> Vector3:
	return NavPoints.closest(map, p)           # nur auf dem Gehweg (Auftrag 56)


func _player_world() -> Vector3:
	if current_vehicle != null:
		return (current_vehicle as Node3D).global_position
	return player.global_position


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"


func _make_environment() -> void:
	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_sky_affect = 0.6
	env.fog_aerial_perspective = 0.35   # Dunst in der Tiefe
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.ssao_radius = 1.5
	env.ssr_fade_in = 0.1                  # Auftrag 57: Werte der Spiegelung, des Rücklichts und des Dunsts; an schaltet sie `GraphicsLevel`
	env.ssr_fade_out = 1.5
	env.ssr_depth_tolerance = 0.4
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_anisotropy = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.05
	env_node.environment = env
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.shadow_enabled = false
	add_child(moon)


func _process(delta: float) -> void:
	if hud == null or not game_ready:
		return
	hud.set_clock(day_night.clock_text())
	var hint := player.focus if player.active else ""
	if current_vehicle != null:
		hud.set_speed("%d km/h" % int(absf((current_vehicle as Vehicle).forward_speed()) * 3.6))
		hint = "E  Aussteigen"
	elif riding != null and riding.mounted != null:
		hud.set_speed(riding.speed_text())
		hint = "E  Absteigen"
	else:
		hud.set_speed(player.ride.speed_text() if player.ride != null else "")
		if hint == "" and riding != null and player.ride == null:
			hint = riding.hint
	hud.set_hint(hint if not menus.is_open() else "")
	# Position für den Spielstand
	_pos_timer -= delta
	if _pos_timer <= 0.0:
		_pos_timer = 0.5
		if current_vehicle == null and not GameState.down:
			GameState.position = _save_pos()
			GameState.yaw = player.rotation.y
			GameState.has_position = true
	# Am Boden: Bild grau, Wahl anzeigen, Frist
	if GameState.down:
		hud.set_gray(minf(player.down_t * 1.2, 1.0))
		var left := Balance.DOWN_TIMEOUT - GameState.down_time
		hud.show_down(player.down_t > 0.9 and not busy_scene, GameState.can_use_joint(), GameState.joints, left)
		if left <= 0.0 and not busy_scene:
			GameState.give_up()
	else:
		var g := hud.gray_amount
		if g > 0.0:
			hud.set_gray(maxf(g - delta * 0.55, 0.0))
		hud.show_down(false, false, 0, 0.0)
	_update_tips(delta)


func _update_tips(delta: float) -> void:
	if tip_step < 0 or tip_step >= TIPS.size() or menus.is_open() or busy_scene:
		return
	if not GameState.tips_enabled:
		hud.hide_tip()
		return
	tip_time += delta
	if tip_time < 3.0:
		return
	hud.show_tip(TIPS[tip_step][1], tip_step + 1, TIPS.size())
	var done := false
	match tip_step:
		0:
			done = shop_visited or tip_time > 28.0
		1:
			done = traded or tip_time > 32.0
		2:
			done = tip_time > 14.0
	if done:
		GameState.tip_seen(TIPS[tip_step][0])
		tip_step += 1
		tip_time = 0.0
		hud.hide_tip()
		if tip_step >= TIPS.size():
			tip_step = -1


func _unhandled_input(event: InputEvent) -> void:
	if not game_ready:
		return
	if event.is_action_pressed("interact") and current_vehicle != null and not menus.is_open():
		exit_vehicle()
	if menus.is_open():
		return
	if GameState.down and not busy_scene:
		if event.is_action_pressed("revive_joint"):
			_do_joint()
		elif event.is_action_pressed("give_up"):
			GameState.give_up()
		return
	if event.is_action_pressed("cycle_time"):
		day_night.cycle()
	if event.is_action_pressed("toggle_clock"):
		day_night.running = not day_night.running
	if event.is_action_pressed("reset_player") and current_vehicle == null:
		if riding != null:
			riding.force_dismount()
		player.global_position = respawn_point
		player.rotation.y = respawn_yaw


# --- Kunden, Hein ---

func _on_interact(target: Node) -> void:
	if menus.is_open() or busy_scene:
		return
	if target.is_in_group("customers"):
		var ped := target as Pedestrian
		var session := customers.start_trade(ped)
		session.world_pos = player.global_position
		traded = true
		menus.open_trade(session, ped)
	elif target.is_in_group("dealer"):
		shop_visited = true
		_talk_supplier(target as Node3D)
	else:
		var it := Player.find_interactable(target)
		if it != null:
			it.call("interact", player)


## Lieferant angesprochen (Auftrag 56). Hein redet mit jedem, die anderen erst mit Ruf oder Empfehlung.
func _talk_supplier(who: Node3D) -> void:
	var id := String(who.get_meta("supplier", "hein"))
	if not Suppliers.is_met(id):
		if not Suppliers.will_talk(id):
			hud.toast("%s: „Kenn ich nicht. Verzieh dich.“" % Suppliers.def(id)["name"], "warn")
			return
		Suppliers.meet(id)
	menus.open_shop(who, id)


func _on_trade_finished(session: TradeSession, ped: Node3D) -> void:
	customers.finish_trade(session, ped as Pedestrian, player.hands)


func _on_punch_hit(target: Node3D, dir: Vector3) -> void:
	var ped := target as Pedestrian
	var corpse := ped.dead
	ped.take_hit(dir, Balance.PUNCH_DAMAGE * player.fist_mult, player.global_position)
	if corpse:                                    # ein Toter: gibt nach, aber nichts wird noch einmal gemeldet (Auftrag 65)
		return
	if patrol != null and not ped.has_meta("started_it"):         # wer angegriffen wird, darf sich wehren (Auftrag 63)
		patrol.on_fight(player.global_position)
	Events.send("punch_hit", {"target": ped, "dir": dir, "pos": player.global_position})


# --- Sterben, Festnahme ---

func _on_died() -> void:
	if current_vehicle != null:
		exit_vehicle()
	if riding != null:
		riding.force_dismount()
	player.blocking = false


func _do_joint() -> void:
	if not GameState.can_use_joint():
		Sfx.play("deny")
		hud.toast("Kein Joint mehr.", "warn")
		return
	GameState.revive_with_joint()
	player.begin_stand_up(player.hands.start_smoke("down"))          # Auftrag 66: anzünden, ein Zug, dann ist man wieder da
	hud.show_down(false, false, 0, 0.0)


func _on_gave_up(loss: float, _hours: float) -> void:
	if busy_scene:
		return
	busy_scene = true
	day_night.hold = true             # die neue Uhrzeit steht schon im Zustand, sie gilt erst unter der Schwarzblende
	player.input_enabled = false
	hud.show_down(false, false, 0, 0.0)
	await hud.fade_to(1.0, 1.2, wake_text + "\n6 Stunden später").finished
	day_night.load_from_state()
	_wake_up()
	player.down_t = 0.0
	player.begin_stand_up(0.0)
	hud.set_gray(0.0)
	GameState.position = player.global_position
	patrol.reset()
	await get_tree().create_timer(3.2).timeout
	_feel_shot("wake_shot")
	hud.fade_to(0.0, 1.0, "")
	player.input_enabled = true
	busy_scene = false
	if loss > 0.0:
		hud.toast("−%s" % Glass.euro(loss).replace("−", ""), "loss")


## Aufwachen nach Aufgeben oder Festnahme: am Büdchen, mit eigener Wohnung dort (Auftrag 56).
func _wake_up() -> void:
	var at_home := wake_point != Vector3.INF
	player.global_position = wake_point if at_home else respawn_point
	player.rotation.y = wake_yaw if at_home else respawn_yaw
	player.velocity = Vector3.ZERO


## Auftrag 56: kurzer Kameramoment aus `feel/feel_camera.gd` (Festnahme, Aufwachen); ohne das System passiert nichts.
func _feel_shot(shot: String) -> void:
	var cam: Variant = systems["feel"].parts.get("camera") if systems.has("feel") else null
	if cam != null:
		await cam.call(shot)


func _on_arrested(lost_grams: int, lost_money: float) -> void:
	if busy_scene:
		return
	busy_scene = true
	player.input_enabled = false
	if current_vehicle != null:
		exit_vehicle()
	if riding != null:
		riding.force_dismount()
	Sfx.play("alert", -4.0)
	await _feel_shot("arrest_shot")
	var text := "Festgenommen.\nWare beschlagnahmt: %d g\nSchwarzgeld eingezogen: %s" % [lost_grams, Glass.euro(lost_money)]
	await hud.fade_to(1.0, 0.7, text).finished
	_wake_up()
	GameState.position = player.global_position
	patrol.reset()
	await get_tree().create_timer(Balance.ARREST_FADE).timeout
	_feel_shot("wake_shot")
	hud.fade_to(0.0, 1.0, "")
	player.input_enabled = true
	busy_scene = false


# --- Neues Spiel, Beenden ---

func _on_new_game() -> void:
	var saves: Node = systems.get("saves")
	if saves != null and saves.in_menu:
		saves.main_menu.new_game()          # Auftrag 56: aus dem Hauptmenü
		return
	GameState.new_game()


func _on_new_game_state() -> void:
	if not game_ready:
		return
	day_night.load_from_state()
	if current_vehicle != null:
		exit_vehicle()          # Auftrag 55: sonst säße der Spieler im neuen Spiel noch im brennenden Wrack und bekäme dessen Schaden
	if riding != null and riding.mounted != null:
		riding.force_dismount()  # Auftrag 55 (qa): sonst holt das Rad den Spieler im nächsten Bild vom Startpunkt zurück
	player.global_position = spawn_point
	player.velocity = Vector3.ZERO
	player.down_t = 0.0
	hud.set_gray(0.0)
	customers.reset()
	customers.spawn_customer(true)
	customers.spawn_customer(true)
	patrol.reset()
	shop_visited = false
	traded = false
	tip_step = -1
	GameState.has_position = false
	GameState.save()
	hud.refresh()


func _on_quit() -> void:
	if current_vehicle == null:
		GameState.position = _save_pos()
		GameState.yaw = player.rotation.y
		GameState.has_position = true
	GameState.save()
	get_tree().quit()


## Entwicklungshilfe: `godot --path godot -- --shot=bild.png --pos=x,y,z --yaw=Grad --pitch=Grad --hour=19` macht ein Bild und beendet.
func _dev_args() -> void:
	if args.has("hour"):
		day_night.hour = float(args["hour"])
		day_night.target_hour = day_night.hour
		day_night.apply()
	if args.has("pos"):
		var p: PackedStringArray = String(args["pos"]).split(",")
		player.global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	if args.has("yaw"):
		player.rotation.y = deg_to_rad(float(args["yaw"]))
	if args.has("pitch"):
		player.pitch = deg_to_rad(float(args["pitch"]))
		player.head.rotation.x = player.pitch
	if args.has("ped"):
		# Ein Passant direkt vor dem Spieler (für Bilder); mit --punch wird er geschlagen
		await get_tree().physics_frame
		await get_tree().physics_frame
		var ped: Pedestrian = peds.peds[0]
		ped.global_position = player.global_position + player.global_transform.basis * Vector3(0, 0, -float(args["ped"]))
		ped.state = Pedestrian.State.PAUSE
		ped.pause_time = 999.0
		ped.model.rotation.y = player.rotation.y
		ped.look_yaw = player.rotation.y
		if args.has("punch"):
			await get_tree().create_timer(float(args["punch"])).timeout
			ped.hit(-player.global_transform.basis.z)
	if args.has("car"):
		var pp := player.global_position + player.global_transform.basis * Vector3(0, 0, -7.0)
		var v := spawn_vehicle(String(args["car"]), Color(0.55, 0.06, 0.07), Transform3D(Basis(Vector3.UP, player.rotation.y + float(args.get("carturn", "0.4"))), pp))
		if args.has("drive"):
			enter_vehicle(v)
	_dev_game_args()
	if args.has("nohud"):
		hud.visible = false
	if args.has("shot"):
		var delay := int(args.get("frames", "40"))
		for i in delay:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png(String(args["shot"]))
		print("Bild gespeichert: ", args["shot"])
		get_tree().quit()




## Entwicklungshilfe für Bilder des Spiels (`--teleport=kiosk|customer|cop|spot<n>`, `--hands=...`, `--trade`, `--shop`, `--pause`, `--down`).
func _dev_game_args() -> void:
	if not game_ready:
		return
	match String(args.get("teleport", "")):
		"kiosk":
			player.global_position = respawn_point + Vector3(0, 0, 1.0)
			player.rotation.y = respawn_yaw
		"customer":
			var c := customers.active[0]
			player.global_position = c.global_position + Vector3(0, 0.1, 2.2)
			player.rotation.y = 0.0
			c.look_yaw = PI
			c.model.rotation.y = PI
			c.stand_yaw = PI
		"cop":
			var o := patrol.officers[0]
			player.global_position = o.global_position + Vector3(0, 0.2, 5.0)
			player.rotation.y = 0.0
			o.look_yaw = PI
			o.model.rotation.y = PI
	if args.has("spot"):
		var sp: Dictionary = customers.spots[int(args["spot"])]
		player.global_position = (sp["pos"] as Vector3) + Vector3(0, 0.3, 2.4)
		player.rotation.y = 0.0
	if args.has("hands"):
		var h := player.hands
		match String(args["hands"]):
			"guard":
				h.guard_time = 9999.0
			"block":
				h.blocking = true
				h.mode = Hands.Mode.BLOCK
				player.blocking = true
			"punch":
				h.punch_len = 1e6
				h.punch_t = h.contact_ratio()          # Trefferbild (Auftrag 56)
				h.punch_side = 1
			"punchl":
				h.punch_len = 1e6
				h.punch_t = h.contact_ratio("", 0)
				h.punch_side = 0
			"handover":
				h.start_handover(9999.0, true)
			"joint":
				h.start_joint(9999.0)
	if args.has("down"):
		GameState.hurt(999.0)
	if args.has("hurt"):
		GameState.hurt(float(args["hurt"]))
		GameState.since_hit = 0.0
	if args.has("attention"):
		GameState.set_attention(float(args["attention"]))
	if args.has("pause"):
		menus.open_pause()
	if args.has("shop"):
		await get_tree().create_timer(0.3).timeout
		menus.open_shop(hein)
	if args.has("trade"):
		await get_tree().create_timer(0.3).timeout
		var c: Pedestrian = customers.active[0]
		var session := customers.start_trade(c)
		menus.open_trade(session, c)
		if args.has("offer"):
			menus.trade.price_slider.value = float(args["offer"])
			menus.trade.offer()
	if args.has("tip"):
		hud.show_tip(TIPS[int(args["tip"])][1], int(args["tip"]) + 1, TIPS.size())
	if args.has("toast"):
		GameState.toast.emit("+45 €", "gain")


func _on_night(amount: float) -> void:
	if kiosk != null:
		kiosk.set_night(amount)
	for v in vehicles.get_children():
		if v is Vehicle:                          # abgerissene Teile liegen im selben Knoten (Auftrag 66)
			(v as Vehicle).set_night(amount)


func _on_request_enter(collider: Node) -> void:
	var v: Vehicle
	var source := "own"
	var info := {}
	var gone: Array[RID] = []          # Auftrag 56: die Kulisse, die gerade verschwindet, zählt nicht als Boden unter dem neuen Auto
	if collider is CollisionObject3D and not collider is Vehicle:
		gone.append((collider as CollisionObject3D).get_rid())
	if collider is Vehicle and not (collider as Vehicle).enterable():      # Auftrag 66: brennt oder ist ein Wrack
		hud.toast("Da fährt nichts mehr.", "info")
		return
	if collider.has_meta("parked_car"):
		info = world.take_parked(collider as StaticBody3D)
		v = spawn_vehicle(info["model"], info["paint"], info["transform"], Vector3.ZERO, gone)
		source = "parked"
	elif collider.has_method("hijack"):
		# Fahrzeug des Verkehrs: gibt {model, paint, transform, velocity?, driver?} zurück und nimmt sich selbst heraus
		info = collider.call("hijack")
		if info.is_empty():
			return
		v = spawn_vehicle(info["model"], info["paint"], info["transform"], info.get("velocity", Vector3.ZERO), gone)
		HailBrand.apply_to(v, String(info.get("hail", "")))       # ein geklauter Fahrdienst bleibt einer (Auftrag 66)
		if info.has("glass"):                                     # Einschüsse bleiben (Auftrag 67)
			v.car_damage.glass.restore(info["glass"])
			CarFx.show_glass(v)
		source = "traffic"
	else:
		v = collider as Vehicle
		if v != null and v.has_meta("stolen_from"):
			source = String(v.get_meta("stolen_from"))
	if v == null:
		return
	if source != "own":
		v.set_meta("stolen_from", source)
	enter_vehicle(v)
	Events.send("vehicle_entered", {"vehicle": v, "source": source, "first_time": not info.is_empty(), "info": info})


## Auftrag 56: Das Auto entsteht in der Ruhelage seiner Federn auf dem gemessenen Boden (`Vehicle.place`), nicht mehr 25 cm darüber.
## `cabin`: der begehbare Wagen, wenn ein Linienbus aus dem Verkehr übernommen wird (Auftrag 67); ohne ihn bekommt der Bus einen leeren.
func spawn_vehicle(model: String, paint: Color, xf: Transform3D, velocity := Vector3.ZERO, ignore: Array[RID] = [], cabin: Node3D = null) -> Vehicle:
	var v: Vehicle = BusVehicle.new() if model == "bus_solo" else Vehicle.new()
	vehicles.add_child(v)
	v.setup(model, paint)
	if v is BusVehicle:
		(v as BusVehicle).board(self, cabin)
	v.place(xf, velocity, ignore)
	CarSpot.nudge(v, velocity, ignore)              # steckt es in einem Pfosten, rückt es davon ab
	v.set_night(day_night.night)
	return v


func enter_vehicle(v: Vehicle) -> void:
	current_vehicle = v
	player.set_active(false)
	player.global_position = v.global_position
	v.set_driver(true)
	v.set_night(day_night.night)


func _on_vehicle_exit_request(d: Dictionary) -> void:
	if current_vehicle != null and current_vehicle == d.get("vehicle"):
		exit_vehicle()


func exit_vehicle() -> void:
	var v := current_vehicle as Vehicle
	current_vehicle = null
	v.set_driver(false)
	var left := Vector3(-(v.size.x * 0.5 + 0.8), 0.25, 0)
	var right := Vector3(v.size.x * 0.5 + 0.8, 0.25, 0)
	var pos := v.global_transform * left
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3(0, 1, 0), pos + Vector3(0, 1, 0), 1)
	if v is BusVehicle:                              # neben der vorderen Tür, sonst wo Platz ist (Auftrag 67)
		var spots: Array[Vector3] = (v as BusVehicle).exit_spots()
		pos = spots[0]
		for p in spots:
			q.to = p + Vector3(0, 1, 0)
			if space.intersect_ray(q).is_empty():
				pos = p
				break
	elif not space.intersect_ray(q).is_empty():
		pos = v.global_transform * right
	pos += Vector3(0, 0.3, 0)
	# Auftrag 63: gleich auf den Boden. Vorher fiel er einen halben Meter, und die Kamera sackte beim Aufkommen ein
	var down := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.5, 0), pos + Vector3(0, -2.6, 0), 1)
	down.exclude = [v.get_rid()]
	var ground := space.intersect_ray(down)
	if not ground.is_empty():
		pos.y = float(ground["position"].y) + 0.02
		player.was_on_floor = true
		player.landing_dip = 0.0
		player.landing_vel = 0.0
	player.global_position = pos
	player.rotation.y = v.rotation.y
	player.set_active(true)
	Events.send("vehicle_exited", {"vehicle": v, "pos": player.global_position})

