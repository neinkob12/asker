extends Node
## Die eigene Wohnung (Auftrag 56, Strang `wohnung`, Beschreibung: docs/wohnung.md): Tor und Hof an der Straße, Haustür, Treppenhaus,
## Zimmer, Küche, Bad. Kein Laden, kein Teleport: Man läuft hinein. Die Räume entstehen erst in der Nähe (Netze im Thread).
##
## Ereignisse hinaus: `home_entered {}`, `home_left {}`, `home_slept {hours}`, `player_outfit {id, name, text}`, `player_washed {}`,
## `wanted_cool {amount}`, dazu die Andockstellen `stash_register`, `stash_open`, `phone_charger`, `phone_charge`, `marker_add`.
## Hinein: `game_ready`, `player_bloody`, `wanted_level`, `cheats_collect` und die Signale des Spielstands.

const B := preload("res://scripts/home/home_balance.gd")
const SECTION := "home"

var game: Node
var home := {}
var root: Node3D                          # lokales System des Hauses
var rooms: Node3D                         # Einrichtung und Hülle (nur in der Nähe)
var foot: HomeDoor                        # Torflügel für Fußgänger
var wide: HomeDoor                        # breiter Torflügel (öffnet beide)
var house_door: HomeDoor
var flat_door: HomeDoor
var kitchen_door: HomeDoor
var bath_door: HomeDoor
var state := "none"                       # none, thread, parts, ready
var inside := false                       # Spieler ist in der Wohnung
var in_yard := false
var busy := false                         # schlafen, duschen, umziehen
var bed_view := false                     # Blick aus dem Bett (beim Aufwachen)
var last_problem := ""                    # warum etwas nicht ging (Prüfskripte)
var seen_t := 99.0                        # Sekunden seit der letzten Sichtung durch eine Streife
var level := 0                            # Fahndungsstufe

# Spielstand
var _walls: MeshInstance3D = null
var lights_on := {"room": true, "kitchen": true, "bath": true}
var outfit := "bomber"
var bloody := false
var meals := B.FRIDGE_MEALS
var fridge_day := 0
var bottles_taken: Array = []
var bottles_day := 0
var rack := {}                            # abgelegte Waffe -> {"mag": int, "wear": int}
var station := -1                         # Musik am Computer (−1 = aus)
var cars: Array = []                      # Autos im Hof (geladen, noch nicht aufgestellt)

var _yard_lights: Array = []
var _drive_lights: Array = []              # in der Durchfahrt brennt immer Licht
var _lights := {}                         # Raum -> Array von Lampen
var _parts := {}                          # Raum -> Knoten der Einrichtung
var _shine := {}                          # Raum -> wie stark sich gerade etwas spiegelt
var _shades := {}                         # Raum -> [Leuchte an, Leuchte aus]
var _task := -1
var _made := {}                           # im Thread gefüllte Netze
var _steps: Array[Callable] = []
var _tick := 0.0
var _gate_t := 0.0
var _gate_auto := false
var _bottles: Array = []
var _probes: Array[ReflectionProbe] = []
var _music: AudioStreamPlayer3D
var _stack_mesh: MeshInstance3D
var _drops: CPUParticles3D
var _doors: Array[HomeDoor] = []


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_PAUSABLE
	home = game.world.placement.get("home", {})
	if not B.ENABLED or home.is_empty():
		print("Wohnung: aus (keine Baulücke in placement.json oder HomeBalance.ENABLED)")
		set_process(false)
		return
	root = Node3D.new()
	root.name = "Wohnung"
	root.transform = HomeBuilder.frame(home)
	game.world.add_child(root)
	var o := HomeBuilder.outside(root, home)
	foot = o["foot"]
	wide = o["wide"]
	house_door = o["door"]
	RoomBatch.material()                    # beim Laden, damit es später im Anmarsch nicht hakt
	HomeShell.material()
	_yard_lights = o["lights"]
	_drive_lights = o["always"]
	for m: Node in root.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).visibility_range_end <= 0.0:
			(m as MeshInstance3D).visibility_range_end = B.OUTSIDE_REACH
	wide.hint_fn = func() -> String: return "E  Ganzes Tor %s" % ("schließen" if wide.want_open else "öffnen")
	wide.use_fn = func(_p: Node) -> void: set_gate(not wide.want_open)
	foot.moved.connect(func(on: bool) -> void:
		if not on:
			HomeAudio.play_at(foot, "gate_shut", -5.0))
	HomeNav.build(root, home, game.peds.region.get_world_3d().navigation_map)
	_doors = [foot, wide, house_door]
	Events.send("marker_add", {"id": "home", "pos": to_world(Vector3(float(home["gate_x"]) - 1.2, 0.15, _gate_mid())), "label": B.MARKER_LABEL, "kind": "home"})
	Events.on("game_ready", _on_game_ready)
	Events.on("player_bloody", _on_bloody)
	Events.on("wanted_level", _on_level)
	Events.on("cheats_collect", _on_cheats)
	GameState.new_game_started.connect(_on_new_game)
	GameState.register_section(SECTION, _save, _load, _reset)
	Events.send("stash_register", {"id": B.STASH_ID, "name": B.STASH_NAME, "pos": spot_pos("stash"), "capacity": B.STASH_CAPACITY})


func _exit_tree() -> void:
	if _task >= 0:
		PoolWait.done(_task)
		_task = -1
	for key: String in _made:                # gebaut, aber nie aufgestellt
		if _made[key] is Array and is_instance_valid(_made[key][0]) and (_made[key][0] as Node).get_parent() == null:
			(_made[key][0] as Node).free()
	for e: Array in [["game_ready", _on_game_ready], ["player_bloody", _on_bloody], ["wanted_level", _on_level], ["cheats_collect", _on_cheats]]:
		Events.off(e[0], e[1])


# ====================================================================================================== Orte

func to_world(p: Vector3) -> Vector3:
	return root.global_transform * p


func to_local(p: Vector3) -> Vector3:
	return root.global_transform.affine_inverse() * p


func spot_pos(id: String) -> Vector3:
	return to_world(HomeRooms.spot(id)[1])


## Drehung des Spielers, damit er lokal in Richtung `dir` schaut (x, z).
func yaw_to(dir: Vector2) -> float:
	var d := root.global_transform.basis * Vector3(dir.x, 0.0, dir.y)
	return atan2(-d.x, -d.z)


func _gate_mid() -> float:
	return (float(home["gate"][0]) + float(home["gate"][1])) * 0.5


## Mitte des Flügels für Fußgänger (z).
func foot_z() -> float:
	return float(home["gate"][0]) + 0.09 + HomeBuilder.FOOT_LEAF * 0.5


static func in_flat(p: Vector3) -> bool:
	var q := B.FLAT.affine_inverse() * p
	if p.y < -0.5 or p.y > B.FLAT_H or q.x < B.ROOM_X0 - 0.1 or q.x > B.END_X + 0.2 or q.z < B.ROOM_Z0 - 0.1:
		return false
	return q.z < B.KITCHEN_Z1 + 0.1 if q.x > B.SPLIT_X else q.z < B.ROOM_Z1 + 0.1 and q.x + q.z < B.SLANT.x + B.SLANT.y + 0.15


## Durchfahrt, Hof oder offene Garage.
func in_lot(p: Vector3) -> bool:
	if p.x < float(home["gate_x"]) or p.y < -1.0 or p.y > 4.0:
		return false
	if p.x > B.YARD_END and p.x < B.WING_X and p.z < 5.5:          # Nische vor der Küche
		return p.z > p.x - 21.225
	if p.x > B.YARD_END:
		return p.x < B.PARK_X.y and p.z > B.GARAGE_Z.x and p.z < B.GARAGE_Z.y
	return p.z > 0.0 and p.z < float(home["lot"][1])


## Aufwachen: neben dem Bett, Blick ins Zimmer.
func wake_place() -> Vector3:
	return to_world(Vector3(23.6, B.FLOOR_Y + 0.02, -1.75))


func wake_yaw() -> float:
	return yaw_to(Vector2(-1.0, 0.25))


## Beginnt das Spiel hier? Prüfskripte (die Hauptszene hängt dort nicht als `current_scene`) und Bilder starten weiter am Platz.
func start_enabled() -> bool:
	if not B.START_AT_HOME:
		return false
	match String(game.args.get("home", "auto")):
		"1":
			return true
		"0":
			return false
	return get_tree().current_scene == game and not game.args.has("shot") and not game.args.has("pos")


# ====================================================================================================== Takt

func _process(delta: float) -> void:
	seen_t += delta
	var patrol: Node = game.get("patrol")
	if patrol != null and patrol.enabled and (patrol.last_seen or patrol.chasing):
		seen_t = 0.0
	_step_build()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.1
	var pp: Vector3 = game.player_pos()
	var p := to_local(pp)
	var d := flat_dist(p)
	_stream(d)
	_tick_lights(d)
	if d > B.FREE_DIST:
		return
	_tick_inside(p)
	_tick_gate(p, 0.1)
	_tick_officers()


## Abstand zu Treppenhaus und Wohnung (0 = drin).
static func flat_dist(p: Vector3) -> float:
	return Vector2(maxf(absf(p.x - B.CENTRE.x) - B.HALF.x, 0.0), maxf(absf(p.z - B.CENTRE.y) - B.HALF.y, 0.0)).length()


func _stream(d: float) -> void:
	if state == "none":
		if d < B.BUILD_DIST:
			_begin()
	elif state == "ready":
		if d > B.FREE_DIST and not busy:
			_free_rooms()
			return
		rooms.visible = d < B.SHOW_DIST


func _begin() -> void:
	state = "thread"
	# Baustoffe und Grundlagen hier anlegen, der Thread füllt nur Zahlenlisten
	RoomBatch.material()
	HomeShell.material()
	_task = WorkerThreadPool.add_task(_fill, false, "Wohnung")


func _fill() -> void:
	var sh := HomeShell.new()
	HomeBuilder.shell(sh, home)
	_made["shell"] = sh
	for key: String in ["bau", "room", "kitchen", "bath", "lamp_room_on", "lamp_room_off", "lamp_kitchen_on", "lamp_kitchen_off", "lamp_bath_on", "lamp_bath_off"]:
		_made[key] = HomeRooms.make(key, home)


## Je Bild ein Schritt.
func _step_build() -> void:
	if state == "thread":
		if not WorkerThreadPool.is_task_completed(_task):
			return
		PoolWait.done(_task)
		_task = -1
		_plan_steps()
		state = "parts"
	elif state == "parts":
		var c: Callable = _steps.pop_front()
		c.call()
		if _steps.is_empty():
			state = "ready"


## Alles sofort (Spielstart in der Wohnung, Prüfungen, Bilder).
func build_now() -> void:
	if state == "none":
		_begin()
	if state == "thread":
		PoolWait.done(_task)
		_task = -1
		_plan_steps()
		state = "parts"
	while state == "parts":
		_step_build()


func _plan_steps() -> void:
	rooms = Node3D.new()
	rooms.name = "Raeume"
	root.add_child(rooms)
	_steps = [
		func() -> void:
			_walls = (_made["shell"] as HomeShell).commit(rooms, "Huelle")
			HomeRooms.cast_home(_walls),
		func() -> void: _parts["room"] = HomeRooms.add(_made["room"], rooms),
		func() -> void: _parts["kitchen"] = HomeRooms.add(_made["kitchen"], rooms),
		func() -> void: _parts["bath"] = HomeRooms.add(_made["bath"], rooms),
		func() -> void:
			_parts["hall"] = HomeRooms.add(_made["bau"], rooms)
			HomeBau.windows(rooms, home),
		_make_doors, _make_spots, _make_lights, _make_bottles,
	]
	_steps.append_array(HomeRooms.extras(rooms))
	_steps.append(func() -> void:
		_made.clear()
		if station >= 0:
			set_music(station))


func _free_rooms() -> void:
	_doors = [foot, wide, house_door]
	flat_door = null
	kitchen_door = null
	bath_door = null
	_lights.clear()
	_shades.clear()
	_parts.clear()
	_shine.clear()
	_bottles.clear()
	_music = null
	_drops = null
	_stack_mesh = null
	_probes.clear()
	rooms.queue_free()
	rooms = null
	state = "none"
	for door in _doors:
		door.set_open(false, true)


func _make_doors() -> void:
	var d := HomeBuilder.inner_doors(rooms)
	flat_door = d["flat"]
	kitchen_door = d["kitchen"]
	bath_door = d["bath"]
	kitchen_door.set_open(true, true)
	_doors = [foot, wide, house_door, flat_door, kitchen_door, bath_door]


func _make_spots() -> void:
	var table := {
		"bed": [func() -> String: return "E  Bett", func(_p: Node) -> void: open_bed()],
		"pc": [func() -> String: return "E  Computer", func(_p: Node) -> void: open_pc()],
		"stash": [func() -> String: return "E  Schrank: Versteck", func(_p: Node) -> void: Events.send("stash_open", {"id": B.STASH_ID})],
		"weapons": [func() -> String: return "E  Waffenkiste", func(_p: Node) -> void: open_rack()],
		"clothes": [func() -> String: return "E  Klamotten: umziehen", func(_p: Node) -> void: open_clothes()],
		"fridge": [func() -> String: return "E  Kühlschrank (%s)" % ("etwas essen" if meals_left() > 0 else "leer"), func(_p: Node) -> void: eat()],
		"kitchen": [Callable(), Callable()],
		"shower": [func() -> String: return "E  Duschen", func(_p: Node) -> void: shower()],
		"sink": [func() -> String: return "E  Hände und Gesicht waschen", func(_p: Node) -> void: wash()],
		"light_room": [func() -> String: return "E  Licht", func(_p: Node) -> void: switch_light("room")],
		"light_kitchen": [func() -> String: return "E  Licht", func(_p: Node) -> void: switch_light("kitchen")],
		"light_bath": [func() -> String: return "E  Licht", func(_p: Node) -> void: switch_light("bath")],
	}
	for id: String in table:
		var e: Array = HomeRooms.spot(id)
		HomeSpot.make(rooms, "Spot_" + id, e[0], e[1], table[id][0], table[id][1])


func _make_lights() -> void:
	_lights = HomeRooms.lamps(rooms)
	for key: String in ["room", "kitchen", "bath"]:
		_shades[key] = []
		for on: bool in [true, false]:
			_shades[key].append(HomeRooms.add(_made["lamp_%s_%s" % [key, "on" if on else "off"]], rooms, false))
	_probes = HomeRooms.probes(rooms)
	_tick_lights(0.0)


func _tick_lights(d: float) -> void:
	var night: float = game.day_night.night
	var yard_on := d < B.YARD_LIGHT_DIST and night > 0.25
	for l: OmniLight3D in _yard_lights:
		l.visible = yard_on
		l.light_energy = 1.5 * smoothstep(0.25, 0.8, night)
	for l: OmniLight3D in _drive_lights:
		l.visible = d < B.YARD_LIGHT_DIST
		l.light_energy = 0.8
	if _lights.is_empty():
		return
	var near := d < B.LIGHT_DIST
	for key: String in _lights:
		var on := near and bool(lights_on.get(key, true))
		for l: OmniLight3D in _lights[key]:
			l.visible = on
		if _lights[key].size() > 0 and key in ["room", "kitchen", "hall"]:       # nie mehr als zwei Lampen mit Schatten: drinnen Zimmer und Küche
			(_lights[key][0] as OmniLight3D).shadow_enabled = inside != (key == "hall")
		if _shades.has(key):
			(_shades[key][0] as Node3D).visible = bool(lights_on.get(key, true))
			(_shades[key][1] as Node3D).visible = not bool(lights_on.get(key, true))
	if is_instance_valid(_walls):
		HomeRooms.bows(_walls, near and bool(lights_on.get("kitchen", true)))
	for key: String in _parts:
		var shine := HomeRooms.reflection(near and bool(lights_on.get(key, true)), night)
		if absf(shine - float(_shine.get(key, -1.0))) > 0.02:
			_shine[key] = shine
			HomeRooms.reflect(_parts[key], shine)
	for p in _probes:
		p.ambient_color_energy = lerpf(0.34, 0.13, night)


func switch_light(key: String) -> void:
	lights_on[key] = not bool(lights_on.get(key, true))
	HomeAudio.play_at(game.player, "switch", -6.0)
	_tick_lights(0.0)


# ====================================================================================================== Drin, draußen, Tor

func _tick_inside(p: Vector3) -> void:
	var now: bool = in_flat(p) and game.player_mode() == ""
	in_yard = in_lot(p)
	if now == inside:
		return
	inside = now
	if now:
		Events.send("phone_charger", {})
		Events.send("phone_charge", {"on": true})        # das Ladekabel liegt neben dem Bett
		Events.send("home_entered", {})
	else:
		Events.send("phone_charge", {"on": false})
		Events.send("home_left", {})


func set_gate(on: bool) -> void:
	wide.set_open(on)
	foot.set_open(on)
	_gate_auto = false


## Funköffner: Wer im Auto langsam auf das Tor zufährt, dem geht es auf; danach fällt es wieder zu.
func _tick_gate(p: Vector3, dt: float) -> void:
	var v := game.get("current_vehicle") as Vehicle
	var gate := Vector3(float(home["gate_x"]), 0.0, (float(home["gate"][0]) + float(home["gate"][1])) * 0.5)
	var to := gate - Vector3(p.x, 0.0, p.z)
	var dist := to.length()
	if v != null and dist < B.GATE_AUTO_DIST and not wide.want_open and absf(v.forward_speed()) < B.GATE_AUTO_SPEED:
		var ahead := root.global_transform.basis.inverse() * (-v.global_transform.basis.z)
		var along := Vector2(ahead.x, ahead.z).normalized().dot(Vector2(to.x, to.z).normalized())
		if absf(along) > 0.72 and absf(ahead.x) > 0.45:
			set_gate(true)
			_gate_auto = true
			_gate_t = B.GATE_AUTO_CLOSE
	if not _gate_auto:
		return
	if dist > 7.0:
		_gate_t -= dt
		if _gate_t <= 0.0:
			set_gate(false)
	else:
		_gate_t = B.GATE_AUTO_CLOSE


## Beamte, die dich verfolgen, machen sich die Türen selbst auf.
func _tick_officers() -> void:
	var patrol: Node = game.get("patrol")
	if patrol == null or not patrol.enabled or not (patrol.chasing or patrol.search_left > 0.0):
		return
	for c: Pedestrian in patrol.all_cops():
		if not is_instance_valid(c) or c.dead:
			continue
		var q := to_local(c.global_position)
		if q.x < float(home["gate_x"]) - 3.0 or q.x > 28.5 or q.z < -6.2 or q.z > 14.0:
			continue
		for door in _doors:
			if door == wide or door.want_open:
				continue
			var mid := door.position + Basis(Vector3.UP, door.rotation.y) * Vector3(door.side * door.width * 0.5, 0.0, 0.0)
			if Vector2(mid.x - q.x, mid.z - q.z).length() < B.PED_OPEN_DIST:
				door.set_open(true)


# ====================================================================================================== Schlafen, Start, Aufwachen

## Warum gerade nicht geschlafen werden kann ("" = geht).
func sleep_block() -> String:
	if GameState.down or busy or game.busy_scene:
		return "Gerade nicht."
	var patrol: Node = game.get("patrol")
	if patrol != null and patrol.enabled and patrol.chasing:
		return "Sie sind hinter dir her. Jetzt nicht."
	if level > 0 and seen_t < B.SLEEP_BLOCK_SEEN:
		return "Sie haben dich gerade erst gesehen. Warte, bis es ruhig ist."
	return ""


func hours_until(h: float) -> float:
	var n := fposmod(h - GameState.hour, 24.0)
	return n if n > 0.5 else n + 24.0


func sleep(hours: float) -> bool:
	last_problem = sleep_block()
	if last_problem != "":
		game.hud.toast(last_problem, "warn")
		return false
	busy = true
	var player: Player = game.player
	player.input_enabled = false
	player.velocity = Vector3.ZERO
	await game.hud.fade_to(1.0, 1.0, "%d Stunden später" % int(roundf(hours)) if hours > 1.5 else "Eine Stunde später").finished
	GameState.skip_hours(hours)
	game.day_night.load_from_state()
	GameState.heal(B.HEAL_PER_HOUR * hours)
	GameState.set_attention(0.0)
	Events.send("wanted_cool", {"amount": B.HEAT_COOL_PER_HOUR * hours})
	Events.send("home_slept", {"hours": hours})
	_lie_down()
	save_here()
	await get_tree().create_timer(0.9).timeout
	game.hud.fade_to(0.0, 1.2, "")
	player.input_enabled = true
	busy = false
	return true


## Spieler liegt im Bett und steht auf (der Blick kommt aus der Lage am Boden hoch, wie nach einem Sturz).
func _lie_down() -> void:
	var player: Player = game.player
	player.global_position = wake_place()
	player.rotation.y = wake_yaw()
	player.velocity = Vector3.ZERO
	player.pitch = 0.0
	player.down_t = 1.0
	player.begin_stand_up(2.6)


func save_here() -> bool:
	if game.current_vehicle == null:
		GameState.position = game.player.global_position
		GameState.yaw = game.player.rotation.y
		GameState.has_position = true
	return GameState.save()


func _on_game_ready(_d: Dictionary) -> void:
	if start_enabled():
		if B.WAKE_AT_HOME:
			game.wake_point = wake_place()
			game.wake_yaw = wake_yaw()
			game.wake_text = "Du wachst zu Hause auf."
		if not GameState.has_position and not GameState.hold_saves:      # Auftrag 56: im Hauptmenü beginnt noch kein Spiel
			begin_at_home()
	_place_cars()
	var pd := to_local(game.player_pos())
	if flat_dist(pd) < B.SHOW_DIST:
		build_now()


## Neues Spiel: morgens im eigenen Bett.
func begin_at_home() -> void:
	GameState.hour = B.START_HOUR
	game.day_night.load_from_state()
	build_now()
	_lie_down()
	save_here()
	game.hud.fade_to(1.0, 0.01, "%s, %s Uhr\n%s" % [GameState.weekday_text(), GameState.clock_text(), B.STREET])
	busy = true
	game.player.input_enabled = false
	await get_tree().create_timer(1.8).timeout
	game.hud.fade_to(0.0, 1.6, "")
	game.player.input_enabled = true
	busy = false


func _on_new_game() -> void:
	if not game.game_ready:
		return
	_clear_yard_cars()
	if start_enabled():
		begin_at_home()


# ====================================================================================================== Dinge in der Wohnung

func open_bed() -> void:
	var box := DealUi.vbox(8)
	box.add_child(Glass.label("Bett", 26))
	var block := sleep_block()
	box.add_child(Glass.label("%s, %s Uhr" % [GameState.weekday_text(), GameState.clock_text()] if block == "" else block, 15, Glass.DIM))
	for e: Array in [["Bis zum Morgen schlafen", hours_until(B.MORNING)], ["Bis zum Abend schlafen", hours_until(B.EVENING)], ["Kurz hinlegen", B.NAP_HOURS]]:
		var h: float = e[1]
		var btn: Button = game.menus.button("%s  (%d Std.)" % [e[0], int(roundf(h))], func() -> void:
			game.menus.close()
			sleep(h))
		btn.disabled = block != ""
		box.add_child(btn)
	box.add_child(game.menus.button("Speichern", func() -> void:
		game.menus.close()
		game.hud.toast("Gespeichert." if save_here() else "Speichern ging nicht.", "info")))
	box.add_child(game.menus.button("Zurück", game.menus.close))
	game.menus.open_custom("home_bed", box, 400.0)


func open_pc() -> void:
	var pc := HomePc.new(self)
	pc.done.connect(game.menus.close)
	if game.menus.open_custom("home_pc", pc, 660.0):
		HomeAudio.play_at(game.player, "switch", -10.0)


func _armory() -> Node:
	var crime: Node = game.systems.get("crime")
	return crime.get("armory") if crime != null else null


func open_rack() -> void:
	var a := _armory()
	if a == null:
		game.hud.toast("Die Kiste ist leer.", "info")
		return
	var box := DealUi.vbox(8)
	box.add_child(Glass.label("Waffenkiste", 26))
	var any := false
	for id: String in a.owned_list():
		any = true
		box.add_child(game.menus.button("Ablegen: %s" % WeaponDefs.get_def(id).get("name", id), func() -> void:
			put_weapon(id)
			game.menus.close()
			open_rack()))
	for id: String in rack:
		any = true
		box.add_child(game.menus.button("Mitnehmen: %s" % WeaponDefs.get_def(id).get("name", id), func() -> void:
			take_weapon(id)
			game.menus.close()
			open_rack()))
	if not any:
		box.add_child(Glass.label("Nichts drin, und du hast auch nichts dabei.", 15, Glass.DIM))
	box.add_child(game.menus.button("Zurück", game.menus.close))
	game.menus.open_custom("home_rack", box, 400.0)


func put_weapon(id: String) -> bool:
	var a := _armory()
	if a == null or not a.has_weapon(id) or rack.has(id):
		return false
	if a.current == id:
		a.holster()
	rack[id] = {"mag": int((a.ammo.get(id, {}) as Dictionary).get("mag", 0)), "wear": int(a.wear.get(id, 0))}
	a.owned.erase(id)
	a.ammo.erase(id)
	a.wear.erase(id)
	HomeAudio.play_at(game.player, "switch", -4.0)
	return true


func take_weapon(id: String) -> bool:
	var a := _armory()
	if a == null or not rack.has(id) or a.has_weapon(id):
		return false
	var e: Dictionary = rack[id]
	a.give(id, int(e.get("mag", 0)), 0)
	if int(e.get("wear", 0)) > 0:
		a.wear[id] = int(e["wear"])
	rack.erase(id)
	HomeAudio.play_at(game.player, "switch", -4.0)
	return true


static func outfit_def(id: String) -> Array:
	for o: Array in B.OUTFITS:
		if o[0] == id:
			return o
	return B.OUTFITS[0]


func open_clothes() -> void:
	var box := DealUi.vbox(8)
	box.add_child(Glass.label("Klamottenhaufen", 26))
	box.add_child(Glass.label("Du trägst: %s%s" % [outfit_def(outfit)[1], " (Blutflecken)" if bloody else ""], 15, Glass.DIM))
	for o: Array in B.OUTFITS:
		var id: String = o[0]
		if id == outfit:
			continue
		box.add_child(game.menus.button(String(o[1]), func() -> void:
			game.menus.close()
			change(id)))
	box.add_child(game.menus.button("Zurück", game.menus.close))
	game.menus.open_custom("home_clothes", box, 380.0)


## Umziehen: Zeugen suchen dann nach dem alten Aussehen (nur, wenn dich gerade niemand sieht).
func change(id: String) -> bool:
	if busy or id == outfit:
		return false
	await _pause_player(B.CHANGE_SECONDS, "")
	outfit = id
	bloody = false
	_apply_outfit()
	Sfx.play("cloth", -2.0)
	if seen_t > 2.0:
		Events.send("wanted_cool", {"amount": B.CHANGE_HEAT})
	game.hud.toast("Du trägst jetzt: %s" % outfit_def(id)[1], "info")
	return true


func _apply_outfit() -> void:
	var o := outfit_def(outfit)
	var hands: Node = game.player.get("hands")
	if hands != null and hands.look.get("sleeve") != o[3]:
		hands.set_look({"sleeve": o[3], "cuff": o[4], "sleeve_kind": o[5]})
	Events.send("player_outfit", {"id": o[0], "name": o[1], "text": o[2], "first": o[0] == B.OUTFITS[0][0]})


func _pause_player(seconds: float, sound: String) -> void:
	busy = true
	game.player.input_enabled = false
	game.player.velocity = Vector3.ZERO
	if sound != "":
		HomeAudio.play_at(game.player, sound, -2.0)
	await get_tree().create_timer(seconds).timeout
	game.player.input_enabled = true
	busy = false


func shower() -> bool:
	if busy:
		return false
	_water(true)
	await _pause_player(B.SHOWER_SECONDS, "shower")
	_water(false)
	bloody = false
	Events.send("player_washed", {})
	if seen_t > 2.0:
		Events.send("wanted_cool", {"amount": B.SHOWER_HEAT})
		GameState.set_attention(GameState.attention - B.SHOWER_ATTENTION)
	game.hud.toast("Frisch geduscht.", "info")
	return true


func wash() -> bool:
	if busy:
		return false
	await _pause_player(1.2, "shower")
	game.hud.toast("Hände sauber. Die Klamotten nicht." if bloody else "Kaltes Wasser. Wach.", "info")
	return true


func _water(on: bool) -> void:
	if rooms == null:
		return
	if _drops == null:
		_drops = CPUParticles3D.new()
		_drops.position = B.FLAT * HomeRooms.at_kitchen(Vector3(25.5, B.FLOOR_Y + 1.94, -4.75))
		_drops.amount = 70
		_drops.lifetime = 0.55
		_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_drops.emission_sphere_radius = 0.05
		_drops.direction = Vector3(-0.25, -1.0, 0.0)
		_drops.spread = 9.0
		_drops.initial_velocity_min = 2.2
		_drops.initial_velocity_max = 2.8
		var m := BoxMesh.new()
		m.size = Vector3(0.006, 0.07, 0.006)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material = mat
		_drops.mesh = m
		rooms.add_child(_drops)
	_drops.emitting = on


## Mahlzeiten im Kühlschrank (füllt sich nach einem Tag wieder).
func meals_left() -> int:
	if GameState.day - fridge_day >= B.FRIDGE_REFILL_DAYS and meals < B.FRIDGE_MEALS:
		meals = B.FRIDGE_MEALS
		fridge_day = GameState.day
	return meals


func eat() -> bool:
	HomeAudio.play_at(game.player, "fridge", -3.0)
	if meals_left() <= 0:
		game.hud.toast("Nur noch Senf. Morgen ist wieder was da.", "info")
		return false
	if meals == B.FRIDGE_MEALS:
		fridge_day = GameState.day
	meals -= 1
	GameState.heal(B.FRIDGE_HEAL)
	game.hud.toast("Kalte Pizza. Tut gut.", "gain")
	return true


# --- Pfandflaschen ---

func _make_bottles() -> void:
	if GameState.day - bottles_day >= B.BOTTLES_REFILL_DAYS:
		bottles_taken = []
		bottles_day = GameState.day
	_bottles = []
	for i in HomeRooms.BOTTLES.size():
		var s: HomeSpot = null
		if not bottles_taken.has(i):
			var pos: Vector3 = HomeRooms.bottle(i)
			s = HomeSpot.make(rooms, "Flasche%d" % i, Vector3(0.09, 0.28, 0.09), pos + Vector3(0, 0.14, 0),
					func() -> String: return "E  Pfandflasche mitnehmen", func(_p: Node) -> void: take_bottle(i))
			var mi := HomeBuilder.litter(s, "home_b_" + String(HomeRooms.BOTTLE_MODELS[i]), [[HomeRooms.BOTTLE_MODELS[i], Vector3.ZERO, 0.0, 1.0]], 18.0)
			if mi != null:
				mi.position = Vector3(0, -0.14, 0)
				mi.rotation.y = i * 1.3
		_bottles.append(s)


func take_bottle(i: int) -> bool:
	var finds: Node = game.systems.get("finds")
	if finds == null or bottles_taken.has(i) or i >= _bottles.size() or _bottles[i] == null:
		return false
	if finds.pfand.size() >= int(finds.B.PFAND_MAX):
		game.hud.toast("Die Tüte ist voll. Bring sie zum Pfand.", "warn")
		return false
	finds.pfand.append(int(B.PFAND_CENT[i]))
	if bottles_taken.is_empty():
		bottles_day = GameState.day
	bottles_taken.append(i)
	(_bottles[i] as Node).queue_free()
	_bottles[i] = null
	game.hud.toast("Pfand: %d Stück" % finds.pfand.size(), "info")
	return true


# --- Musik am Computer ---

static func stations() -> Array:
	return preload("res://scripts/life/ambient/life_balance.gd").RADIO_STATIONS


func set_music(n: int) -> void:
	station = clampi(n, -1, stations().size() - 1)
	if rooms == null:
		return
	if _music == null:
		_music = AudioStreamPlayer3D.new()
		_music.position = B.FLAT * Vector3(20.87, 1.1, 1.8)
		_music.unit_size = 3.0
		_music.max_distance = 18.0
		_music.volume_db = -9.0
		_music.bus = "Ambience" if AudioServer.get_bus_index("Ambience") != -1 else "Master"
		rooms.add_child(_music)
	_music.stop()
	if station < 0:
		return
	var path := "res://assets/audio/life/%s.wav" % stations()[station][1]
	if ResourceLoader.exists(path):
		var st := (load(path) as AudioStream).duplicate() as AudioStream
		if st is AudioStreamWAV:
			(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(st as AudioStreamWAV).loop_end = int((st as AudioStreamWAV).get_length() * (st as AudioStreamWAV).mix_rate)
		_music.stream = st
		_music.play()


# ====================================================================================================== Autos im Hof

func yard_vehicles() -> Array:
	var out: Array = []
	for v in game.vehicles.get_children():
		var car := v as Vehicle
		if car != null and not car.is_queued_for_deletion() and not car.wrecked and not car.burning and in_lot(to_local(car.global_position)):
			out.append(car)
	return out


func _cars_out() -> Array:
	if not game.game_ready:
		return cars
	var out: Array = []
	for car: Vehicle in yard_vehicles():
		var p := to_local(car.global_position)
		var f := root.global_transform.basis.inverse() * (-car.global_transform.basis.z)
		out.append({"model": car.model_name, "paint": car.paint_color.to_html(false), "pos": [p.x, p.y, p.z], "yaw": atan2(-f.x, -f.z), "damage": car.damage,
				"hail": String(car.get_meta("hail", ""))})
	return out


func _clear_yard_cars() -> void:
	for car: Vehicle in yard_vehicles():
		if car != game.current_vehicle:
			car.queue_free()


## Stellplätze im Hof für ein Auto, das auf dem Grundstück gespeichert war und dort nicht mehr stehen kann (`CarSpot`); für andere leer.
func yard_spots(v: Vehicle) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if root != null and in_lot(to_local(v.global_position)):
		for s: Vector2 in B.YARD_CARS:
			out.append(root.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s.x, HomeBuilder.GROUND, s.y)))
	return out


func _place_cars() -> void:
	var list := cars
	cars = []
	for e: Variant in list:
		if typeof(e) != TYPE_DICTIONARY or not CarModels.SPECS.has(String(e.get("model", ""))):
			continue
		var a: Array = e.get("pos", [0, 0, 0])
		var p := Vector3(float(a[0]), HomeBuilder.GROUND, float(a[2]))
		if not in_lot(p):
			continue
		var xf := root.global_transform * Transform3D(Basis(Vector3.UP, float(e.get("yaw", 0.0))), p)
		var v: Vehicle = game.spawn_vehicle(String(e["model"]), Color.from_string(String(e.get("paint", "888888")), Color.GRAY), xf)
		HailBrand.apply_to(v, String(e.get("hail", "")))
		CarSpot.settle(v, yard_spots(v))
		v.damage = clampf(float(e.get("damage", 0.0)), 0.0, 95.0)
		v.set_meta("stolen_from", "own")


# ====================================================================================================== Ereignisse, Spielstand

func _on_bloody(_d: Dictionary) -> void:
	bloody = true


func _on_level(d: Dictionary) -> void:
	level = int(d.get("level", 0))


func _save() -> Dictionary:
	return {"lights": lights_on.duplicate(), "outfit": outfit, "bloody": bloody, "meals": meals, "fridge_day": fridge_day, "bottles": bottles_taken.duplicate(),
		"bottles_day": bottles_day, "rack": rack.duplicate(true), "station": station, "cars": _cars_out()}


func _load(d: Dictionary) -> void:
	_reset_values()
	var l: Variant = d.get("lights", {})
	if l is Dictionary:
		for k: String in lights_on:
			lights_on[k] = bool(l.get(k, true))
	outfit = String(outfit_def(String(d.get("outfit", "")))[0])
	bloody = bool(d.get("bloody", false))
	meals = clampi(int(d.get("meals", B.FRIDGE_MEALS)), 0, B.FRIDGE_MEALS)
	fridge_day = int(d.get("fridge_day", 0))
	bottles_day = int(d.get("bottles_day", 0))
	for i: Variant in (d["bottles"] if d.get("bottles") is Array else []):
		bottles_taken.append(int(i))
	var r: Variant = d.get("rack", {})
	if r is Dictionary:
		for id: String in r:
			if WeaponDefs.allowed(id) and r[id] is Dictionary:
				rack[id] = {"mag": int(r[id].get("mag", 0)), "wear": int(r[id].get("wear", 0))}
	station = clampi(int(d.get("station", -1)), -1, stations().size() - 1)
	cars = (d["cars"] as Array).duplicate(true) if d.get("cars") is Array else []
	if game != null and game.game_ready:
		_clear_yard_cars()
		_place_cars()
	_after_state()


func _reset_values() -> void:
	lights_on = {"room": true, "kitchen": true, "bath": true}
	outfit = String(B.OUTFITS[0][0])
	bloody = false
	meals = B.FRIDGE_MEALS
	fridge_day = 0
	bottles_taken = []
	bottles_day = 0
	rack = {}
	station = -1
	cars = []
	level = 0
	seen_t = 99.0


func _reset() -> void:
	_reset_values()
	_after_state()


## Zustand auf die gebauten Dinge übertragen.
func _after_state() -> void:
	_apply_outfit()
	if state != "ready":
		return
	for b: Variant in _bottles:
		if b != null and is_instance_valid(b):
			(b as Node).queue_free()
	_make_bottles()
	_tick_lights(0.0)
	set_music(station)


# ====================================================================================================== Testmenü

func _on_cheats(d: Dictionary) -> void:
	var add: Callable = d["add"]
	var g := "Wohnung"
	add.call(g, "Nach Hause (ins Zimmer)", func() -> String:
		go_inside()
		return "Zu Hause")
	add.call(g, "Vor das Tor", func() -> String:
		put_player(Vector3(float(home["gate_x"]) - 2.2, 0.16, _gate_mid()), Vector2(1, 0))
		return "Vor dem Tor")
	add.call(g, "Tor auf oder zu", func() -> String:
		set_gate(not wide.want_open)
		return "Tor %s" % ("geht auf" if wide.want_open else "geht zu"), true)
	add.call(g, "Bis zum Morgen schlafen", func() -> String:
		go_inside()
		sleep(hours_until(B.MORNING))
		return "Gute Nacht")
	add.call(g, "Nächstes Outfit", func() -> String:
		var i := 0
		for k in B.OUTFITS.size():
			if B.OUTFITS[k][0] == outfit:
				i = (k + 1) % B.OUTFITS.size()
		outfit = String(B.OUTFITS[i][0])
		_apply_outfit()
		return "Outfit: %s" % B.OUTFITS[i][1], true)
	add.call(g, "Auto in den Hof stellen", func() -> String:
		var xf := root.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(9.0, HomeBuilder.GROUND, 8.4))
		game.spawn_vehicle("kombi", Color(0.12, 0.2, 0.35), xf)
		return "Steht im Hof")
	add.call(g, "Kühlschrank und Pfandflaschen auffüllen", func() -> String:
		meals = B.FRIDGE_MEALS
		bottles_taken = []
		_after_state()
		return "Aufgefüllt", true)
	var place: Variant = d.get("place")
	if place is Callable:
		(place as Callable).call("Wohnung", to_world(Vector3(float(home["gate_x"]) - 2.2, 0.16, _gate_mid())))


func put_player(local: Vector3, dir: Vector2) -> void:
	if game.current_vehicle != null:
		game.exit_vehicle()
	if game.riding != null and game.riding.mounted != null:
		game.riding.force_dismount()
	var p: Player = game.player
	p.global_position = to_world(local)
	p.rotation.y = yaw_to(dir)
	p.velocity = Vector3.ZERO


func go_inside() -> void:
	build_now()
	put_player(Vector3(22.7, B.FLOOR_Y + 0.02, -1.5), Vector2(1, 0.1))
