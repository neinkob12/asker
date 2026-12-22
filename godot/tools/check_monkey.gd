extends SceneTree
## Zufallslauf (Auftrag 55, Strang „qa“): Ein Affe spielt das ganze Spiel mit allen Systemen und tut zufällig, was ein Spieler tun
## kann: laufen, springen, E drücken, Waffen wechseln, schießen, schlagen, Autos und Räder besteigen und verlassen, Läden betreten,
## Passanten erzeugen, sich verletzen, sterben, aufgeben, festgenommen werden, das Pausenmenü öffnen, die Uhr stellen, speichern und
## laden, ein neues Spiel beginnen und alles aus dem Testmenü holen. Nach jedem Schritt schauen die Prüfer (`tools/qa_audit.gd`) die
## ganze Welt an. Jeder Fund steht mit Samen und Schritt im Bericht und lässt sich so wiederholen (die Aktionsfolge ist fest aus dem
## Samen; die Welt würfelt ihren eigenen Zufall, darum ist der Verlauf nicht bis ins Letzte gleich).
##   godot --headless --path godot --script tools/check_monkey.gd -- --sekunden=120 --seed=1 [--stunde=12] [--nur=<Aktion,...>]
##   Spielsekunden laufen mit 60 Bildern je Sekunde; das Protokoll prüft `tools/check_scenarios.sh` (SKRIPT=check_monkey).
## Aktionen: gehen, testmenue, ort, waffe, schiessen, schlagen, auto, fahren, rad, laden, pause, neues, speichern, zeit, verletzen,
## festnahme, passant, warten, interagieren

const Audit = preload("res://tools/qa_audit.gd")
const WD = preload("res://scripts/weapons/weapon_defs.gd")

## Gewichte der Aktionen (größer = öfter). Selten und teuer: Neues Spiel, Speichern und Laden, Festnahme.
const WEIGHTS := {
	"gehen": 10, "testmenue": 9, "ort": 6, "waffe": 9, "schiessen": 8, "schlagen": 5, "auto": 7, "fahren": 7, "rad": 5,
	"laden": 5, "pause": 3, "neues": 1, "speichern": 2, "zeit": 4, "verletzen": 4, "festnahme": 1, "passant": 5, "warten": 4,
	"interagieren": 3,
}
const BUSY_LIMIT := 40.0           # so lange darf eine Blende (busy_scene) laufen, in Spielsekunden
const DOWN_LIMIT := 3.0            # so lange liegt der Affe, bis er einen Joint raucht oder aufgibt

var main: Node
var GS: Node
var EV: Node
var audit
var PedC
var rng := RandomNumberGenerator.new()
var seed_value := 1
var step := 0
var action := ""
var label := ""
var checks := 0
var failures := 0
var only: Array = []
var counts := {}                    # Aktion -> wie oft
var crime: Node
var cj: Node
var rs: Node
var shops: Node
var cheats: Node
var tr: Node
var busy_since := -1.0
var down_since := -1.0
var inert_since := -1.0
var serial := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--%s=" % key):
			return String(a).substr(key.length() + 3)
	return fallback


func frames(n: int) -> void:
	for i in n:
		await physics_frame
		audit.tick(1.0 / 60.0)


func _initialize() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	PedC = load("res://scripts/pedestrian.gd")
	GS.save_path = "user://check_monkey_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	seed_value = int(_arg("seed", "1"))
	rng.seed = seed_value
	var only_arg := _arg("nur", "")
	if only_arg != "":
		only = only_arg.split(",")
	var seconds := float(_arg("sekunden", "120"))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": _arg("stunde", "12"), "akteure": _arg("akteure", "1"), "stream": _arg("stream", "1")}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	if not main.game_ready:
		quit(1)
		return
	audit = Audit.new(self, main)
	crime = main.systems.get("crime")
	cj = main.systems.get("carjack")
	rs = main.systems.get("riders")
	shops = main.systems.get("shops")
	cheats = main.systems.get("cheats")
	tr = main.systems.get("traffic")
	print("Zufallslauf: Samen %d, %.0f Spielsekunden, Systeme: %s" % [seed_value, seconds, ", ".join(PackedStringArray(main.systems.keys()))])
	GS.joints = 30
	if crime != null:
		for id in WD.ORDER:
			crime.armory.give(id)
	await frames(90)
	audit.scan("Start")
	var nodes0: int = audit.node_count()
	var t_end: float = audit.clock + seconds
	var t0 := Time.get_ticks_msec()
	var menu := _menu()
	while audit.clock < t_end:
		step += 1
		action = _pick(menu)
		counts[action] = int(counts.get(action, 0)) + 1
		label = "Samen %d Schritt %d (%s)" % [seed_value, step, action]
		await call("a_" + action)
		await frames(rng.randi_range(4, 40))
		await _settle()
		audit.scan(label)
		_watch_stuck()
		if step % 25 == 0:
			print("   Schritt %d, Spielzeit %.0f s, Knoten %d, Funde %d" % [step, audit.clock, audit.node_count(), audit.problems.size()])
	# Ruhe: alles wegräumen und sehen, ob die Welt wieder ruhig wird
	label = "Samen %d Ende" % seed_value
	await _restore_calm()
	await frames(60 * 70)
	audit.scan(label)
	ok(audit.oldest_transient() <= Audit.STUCK_SECONDS, "nach der Ruhe hängt keine Figur im Zwischenzustand (älteste: %.0f s)" % audit.oldest_transient())
	var dead: Array = audit.dead_references()
	ok(dead.is_empty(), "keine toten Verweise in den Listen der Systeme (%s)" % "; ".join(PackedStringArray(dead)))
	var nodes1: int = audit.node_count()
	var growth := float(nodes1 - nodes0) / float(maxi(nodes0, 1))
	print("   Knoten %d → %d (%+.1f %%)" % [nodes0, nodes1, growth * 100.0])
	ok(growth <= 0.6, "Knotenzahl wächst im Zufallslauf um höchstens 60 %% (Teile ferner Zellen entstehen erst, wenn jemand hinkommt) (%+.1f %%)" % [growth * 100.0])
	ok(audit.problems.is_empty(), "die Prüfer fanden nichts (%d Funde)" % audit.problems.size())
	for p in audit.problems:
		print("    Fund: ", p)
	print("   Aktionen: ", JSON.stringify(counts))
	print("   (%.0f s echte Zeit für %d Schritte)" % [float(Time.get_ticks_msec() - t0) / 1000.0, step])
	print("\n%d Prüfungen, %d Fehler (%d Prüferläufe, Samen %d)" % [checks, failures, audit.scans, seed_value])
	quit(1 if failures > 0 else 0)


func _menu() -> Array:
	var out: Array = []
	for k in WEIGHTS:
		if only.is_empty() or only.has(k):
			for i in int(WEIGHTS[k]):
				out.append(k)
	return out


func _pick(menu: Array) -> String:
	return String(menu[rng.randi() % menu.size()])


## Nach jeder Aktion: Tod, Blenden und Pausenmenü auflösen, damit der Affe weiterspielen kann (wie ein Spieler es täte).
func _settle() -> void:
	if main.menus != null and main.menus.is_open():
		main.menus.close()
		await frames(3)
	if GS.down:
		await frames(int(DOWN_LIMIT * 60.0))
		if GS.down:
			if GS.joints > 0 and rng.randf() < 0.6:
				main._do_joint()
			else:
				GS.give_up()
			await frames(30)
	var guard := 0
	while main.busy_scene and guard < int(BUSY_LIMIT * 60.0):
		await physics_frame
		audit.tick(1.0 / 60.0)
		guard += 1
	if guard >= int(BUSY_LIMIT * 60.0):
		audit.report("busy:%d" % step, "%s: die Blende (busy_scene) endet nicht innerhalb von %.0f s" % [label, BUSY_LIMIT])
		main.busy_scene = false
	if GS.joints < 5:
		GS.joints = 30


## Zustände, die sich nie lösen, obwohl nichts sie hält: Spieler ohne Eingabe, Blende ohne Ende.
func _watch_stuck() -> void:
	var pl = main.player
	var idle: bool = main.current_vehicle == null and (main.riding == null or main.riding.mounted == null) \
			and (shops == null or shops.current_shop() == null)
	if idle and not GS.down and not main.busy_scene and not pl.input_enabled:
		if inert_since < 0.0:
			inert_since = audit.clock
		elif audit.clock - inert_since > 30.0:
			audit.report("inert:%d" % step, "%s: der Spieler reagiert seit 30 s nicht (input_enabled false, zu Fuß, nicht am Boden)" % label)
			inert_since = -1.0
	else:
		inert_since = -1.0


## Bringt die Welt zurück in einen ruhigen Zustand (Ende des Laufs).
func _restore_calm() -> void:
	if main.menus != null and main.menus.is_open():
		main.menus.close()
	if main.current_vehicle != null:
		main.exit_vehicle()
	if main.riding != null and main.riding.mounted != null:
		main.riding.force_dismount()
	if shops != null and shops.current_shop() != null:
		await shops.leave(false)
	if GS.down:
		GS.joints = maxi(GS.joints, 1)
		main._do_joint()
	await frames(10)
	GS.heal(Balance.HEALTH_MAX)
	GS.set_attention(0.0)
	if cheats != null:
		cheats.calm_police()
	if crime != null:
		crime.armory.holster()
	main.player.global_position = main.spawn_point + Vector3(0, 0.2, 0)
	await _settle()


# ====================================================================================================== Hilfen

func on_foot() -> bool:
	return main.current_vehicle == null and (main.riding == null or main.riding.mounted == null) \
			and (shops == null or shops.current_shop() == null) and not GS.down and not main.busy_scene


func look_at_point(target: Vector3) -> void:
	var pl: Node3D = main.player
	var eye: Vector3 = pl.camera.global_position
	var d := target - eye
	pl.rotation.y = atan2(-d.x, -d.z)
	var p := atan2(d.y, Vector2(d.x, d.z).length())
	pl.pitch = p
	pl.head.rotation.x = p


## Der nächste Knoten einer Gruppe (außer dem Spieler), mit Abstand.
func nearest(group: String, limit := 40.0) -> Node3D:
	var best: Node3D = null
	var best_d := limit
	var here: Vector3 = main.player_pos()
	for n in get_nodes_in_group(group):
		var n3 := n as Node3D
		if n3 == null or n3.is_queued_for_deletion() or not n3.is_inside_tree():
			continue
		var d := here.distance_to(n3.global_position)
		if d < best_d:
			best_d = d
			best = n3
	return best


func random_nav_point() -> Vector3:
	var nav: RID = main.get_world_3d().navigation_map
	for i in 6:
		var p := NavigationServer3D.map_get_random_point(nav, 1, true)
		if p != Vector3.ZERO and WorldArea.has(p, 10.0):
			return p
	return main.spawn_point


# ====================================================================================================== Aktionen

func a_gehen() -> void:
	if not on_foot():
		await frames(20)
		return
	main.player.rotation.y = rng.randf_range(-PI, PI)
	var sprint := rng.randf() < 0.4
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	var n := rng.randi_range(30, 150)
	for i in n:
		await frames(1)
		if rng.randf() < 0.03:
			Input.action_press("jump")
			await frames(2)
			Input.action_release("jump")
		if rng.randf() < 0.02:
			main.player.rotation.y += rng.randf_range(-1.5, 1.5)
	Input.action_release("move_forward")
	Input.action_release("sprint")


func a_interagieren() -> void:
	Input.action_press("interact")
	await frames(2)
	Input.action_release("interact")
	await frames(10)


func a_warten() -> void:
	await frames(rng.randi_range(20, 120))


func a_testmenue() -> void:
	if cheats == null:
		return
	cheats.collect()
	var list: Array = cheats.entries
	if list.is_empty():
		return
	if rng.randf() < 0.06:
		cheats.take_all()
		return
	var e: Dictionary = list[rng.randi() % list.size()]
	if String(e["label"]).begins_with("Unverwundbar"):
		return
	cheats.run_entry(e)
	await frames(4)


func a_ort() -> void:
	if not on_foot():
		return
	var p := random_nav_point()
	main.player.global_position = p + Vector3(0, 0.3, 0)
	main.player.velocity = Vector3.ZERO
	await frames(10)


func a_waffe() -> void:
	if crime == null:
		return
	var arm = crime.armory
	match rng.randi() % 7:
		0:
			arm.select_slot(rng.randi_range(1, 6))
		1:
			arm.cycle(1 if rng.randf() < 0.5 else -1)
		2:
			arm.draw(String(WD.ORDER[rng.randi() % WD.ORDER.size()]))
		3:
			arm.holster()
		4:
			arm.start_reload()
		5:
			arm.give(String(WD.ORDER[rng.randi() % WD.ORDER.size()]))
		_:
			arm.draw(String(WD.ORDER[rng.randi() % WD.ORDER.size()]))
			arm.start_reload()
	await frames(rng.randi_range(2, 30))


func a_schiessen() -> void:
	if crime == null:
		return
	var arm = crime.armory
	var ids: Array = []
	for id in WD.ORDER:
		if WD.is_ranged(id):
			ids.append(id)
	arm.draw(String(ids[rng.randi() % ids.size()]))
	await frames(10)
	var target := nearest("pedestrians", 30.0)
	if target == null:
		target = nearest("traffic_vehicles", 40.0)
	if target != null:
		look_at_point(target.global_position + Vector3(0, 1.1, 0))
	else:
		main.player.rotation.y = rng.randf_range(-PI, PI)
	for k in rng.randi_range(1, 6):
		arm.cooldown = 0.0
		arm.try_fire()
		await frames(rng.randi_range(3, 16))
	if rng.randf() < 0.5:
		arm.holster()


func a_schlagen() -> void:
	if crime == null:
		return
	var arm = crime.armory
	var melee: Array = []
	for id in WD.ORDER:
		if not WD.is_ranged(id):
			melee.append(id)
	if not melee.is_empty() and rng.randf() < 0.7:
		arm.draw(String(melee[rng.randi() % melee.size()]))
		await frames(10)
	var target := nearest("pedestrians", 6.0)
	if target == null:
		target = nearest("twowheelers", 6.0)
	if target != null:
		look_at_point(target.global_position + Vector3(0, 1.1, 0))
	for k in rng.randi_range(1, 4):
		arm.try_melee(rng.randf(), rng.randf() < 0.5)
		await frames(rng.randi_range(6, 30))
	arm.holster()


func a_auto() -> void:
	if main.busy_scene or GS.down:
		return
	if main.current_vehicle != null:
		main.exit_vehicle()
		await frames(10)
		return
	if not on_foot():
		return
	var body: Node3D = nearest("traffic_vehicles", 25.0)
	if body == null or not body.has_method("hijack") or rng.randf() < 0.3:
		if cj != null and cj.enabled and rng.randf() < 0.6:
			body = cj.spawn_test_car(["angry", "scared", "armed", "angry"][rng.randi() % 4]) as Node3D
			if body != null:
				await frames(2)
				main.player.global_position = body.global_position + body.global_transform.basis.x * -3.0 + Vector3(0, 0.3, 0)
				await frames(2)
		else:
			var v = main.spawn_vehicle("klein", Color(0.3, 0.4, 0.7), Transform3D(Basis.IDENTITY, main.player.global_position + Vector3(2.5, 0.2, 0.0)))
			body = v
	if body != null and is_instance_valid(body):
		main._on_request_enter(body)
	await frames(10)


func a_fahren() -> void:
	var car = main.current_vehicle
	if car == null:
		return
	var n := rng.randi_range(40, 220)
	for i in n:
		if main.current_vehicle != car or not is_instance_valid(car):
			break
		if i % 20 == 0:
			car.test_input = Vector2(rng.randf_range(-0.2, 1.0), rng.randf_range(-1.0, 1.0))
		await frames(1)
	if is_instance_valid(car):
		car.test_input = Vector2(INF, 0)


func a_rad() -> void:
	if main.riding == null:
		return
	if main.riding.mounted != null:
		main.riding.dismount()
		await frames(10)
		return
	if not on_foot() or main.riding.wheelers.is_empty():
		return
	var w = main.riding.wheelers[rng.randi() % main.riding.wheelers.size()]
	if not is_instance_valid(w):
		return
	main.player.global_position = w.global_position + Vector3(0.8, 0.1, 0.0)
	await frames(3)
	main.riding.mount(w)
	await frames(rng.randi_range(5, 40))


func a_laden() -> void:
	if shops == null:
		return
	if shops.current_shop() != null:
		await shops.leave(rng.randf() < 0.5)
		return
	if not on_foot():
		return
	var list: Array = []
	for p in shops.all_shops():
		if bool(p.data.get("enterable", false)):
			list.append(p)
	if list.is_empty():
		return
	var shop = list[rng.randi() % list.size()]
	await shops.enter(shop, rng.randf() < 0.5)
	await frames(rng.randi_range(10, 60))
	# im Laden: noch etwas tun
	if crime != null and rng.randf() < 0.5:
		crime.armory.draw("pistol")
		await frames(20)
		crime.armory.cooldown = 0.0
		crime.armory.try_fire()
		await frames(20)


func a_pause() -> void:
	if main.menus == null or main.busy_scene:
		return
	main.menus.open_pause()
	await frames(rng.randi_range(3, 30))
	if cheats != null and rng.randf() < 0.4:
		cheats.open_page()
		await frames(5)
	main.menus.close()
	await frames(3)


func a_neues() -> void:
	GS.new_game()
	await frames(20)
	if crime != null:
		for id in WD.ORDER:
			crime.armory.give(id)
	GS.joints = 30


func a_speichern() -> void:
	ok(GS.save(), "Schritt %d: Speichern gelingt" % step)
	await frames(rng.randi_range(5, 60))
	if rng.randf() < 0.7:
		ok(GS.load_game(), "Schritt %d: Laden gelingt" % step)
		await frames(30)


func a_zeit() -> void:
	var dn: Node = main.day_night
	if dn == null:
		return
	var hour := rng.randf_range(0.0, 24.0)
	dn.hold = false
	dn.hour = hour
	dn.target_hour = hour
	GS.hour = hour
	dn.apply()
	await frames(rng.randi_range(10, 120))


func a_verletzen() -> void:
	match rng.randi() % 4:
		0:
			GS.hurt(rng.randf_range(5.0, 40.0))
		1:
			GS.hurt(999.0)
		2:
			GS.set_attention(rng.randf_range(20.0, 100.0))
		_:
			GS.heal(Balance.HEALTH_MAX)
	await frames(rng.randi_range(5, 60))


func a_festnahme() -> void:
	GS.dirty = maxf(GS.dirty, 500.0)
	GS.arrest()
	await frames(30)


func a_passant() -> void:
	var here: Vector3 = main.player_pos()
	for i in rng.randi_range(1, 4):
		serial += 1
		var p = PedC.new()
		main.peds.add_child(p)
		p.setup(9700 + serial, {}, ["civil", "civil", "dealer"][rng.randi() % 3])
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(3.0, 12.0)
		# nur auf begehbarem Grund (Navigationsnetz): neben dem Netz liegt Wasser oder ein Haus, dort fällt jede Figur durch die Welt
		var want := here + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var on_nav := NavigationServer3D.map_get_closest_point(main.get_world_3d().navigation_map, want)
		p.global_position = on_nav + Vector3(0, 0.3, 0)
		if rng.randf() < 0.5:
			p.stand_still(false)
	await frames(rng.randi_range(5, 40))
