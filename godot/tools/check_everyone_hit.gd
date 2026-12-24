extends SceneTree
## Jeder Mensch im Spiel ist treffbar, egal wo er ist (Auftrag 67). Beschreibung: docs/waffen.md, „Trefferflächen“.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_everyone_hit.gd [-- --nur=alle|bahn|steuer|laden|wurf]
##
##  alle    geht durch **jede gezeichnete Figur** der laufenden Stadt (jedes Skelett mit Menschenknochen): Ein Schuss auf ihre Brust muss genau sie
##          finden. Eine neue Figur, die nirgends angemeldet ist, macht diese Prüfung rot, ohne dass sie jemand hier einträgt.
##  bahn    Fahrgast und Fahrer von außen durch die Scheibe und von innen, Schuss, Messer, Faust; Totmann, Panik, Ablösung
##  steuer  der Spieler übernimmt den Fahrerplatz und fährt: Tempo, Halt, Sicherung vor Autos und Zügen, Aussteigen
##  laden   Kunde und Verkäufer mit Schuss, Messer, Faust; Tod mitten im Überfall: Das Geld bleibt erreichbar
##  wurf    Flasche und Wurfmesser gegen Leute im Wagen

const BONE := "DEF-spine.002"

var failures := 0
var checks := 0
var main: Node
var gs: Node
var player


## Skripte erst zur Laufzeit holen: Beim Laden mit --script gibt es die Autoloads noch nicht.
func _c(path: String) -> GDScript:
	return load("res://scripts/%s.gd" % path) as GDScript


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


const SHOT_RISE := 0.45                  # so viel höher steht der Schütze sechs Meter vor der Bahn (m)


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	gs.save_path = "user://check_everyone.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var only := _arg("nur")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"nocustomers": "1", "hour": "13.0", "new": "1"}
	if only in ["bahn", "steuer", "wurf"]:
		main.args["systems"] = "traffic,tram,transit,impact,crime,actions,wanted"
	elif only == "laden":
		main.args["systems"] = "shops,crime,actions,wanted"
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	player = main.player
	main.day_night.running = false
	if only in ["", "alle"]:
		await _part_all()
	if only in ["", "bahn"]:
		await _part_tram()
	if only in ["", "steuer"]:
		await _part_drive()
	if only in ["", "wurf"]:
		await _part_throw()
	if only in ["", "laden"]:
		await _part_shop()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func heal() -> void:
	gs.health = 100.0


# ------------------------------------------------------------------------------------------------ jede gezeichnete Figur

func _part_all() -> void:
	print("Jede gezeichnete Figur der Stadt")
	var seen := {}
	var by_kind := {}
	var bad := {}
	for spot: Vector3 in _spots():
		player.global_position = spot
		player.velocity = Vector3.ZERO
		await wait(3.0)
		heal()
		for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
			if seen.has(sk.get_instance_id()) or not sk.is_visible_in_tree() or sk.find_bone(BONE) < 0 or _is_player(sk):
				continue
			seen[sk.get_instance_id()] = true
			var kind := _kind_of(sk)
			by_kind[kind] = int(by_kind.get(kind, 0)) + 1
			if not _shootable(sk):
				bad[kind] = str(sk.get_path())
		_cars_here(seen, by_kind, bad)
	print("    gesehen: ", by_kind)
	ok(seen.size() >= 40, "genug verschiedene Figuren angesehen (%d)" % seen.size())
	for kind: String in bad:
		ok(false, "nicht treffbar: %s, etwa %s" % [kind, bad[kind]])
	ok(bad.is_empty(), "jede Figur ist treffbar")
	for need: String in ["Fahrgast", "Verkäufer", "Kunde", "Person am Steuer", "auf dem Zweirad"]:
		ok(by_kind.keys().any(func(k: String) -> bool: return k.contains(need)), "dabei war auch: %s" % need)


## Leute in Autos sind keine Figuren, die Scheibe zeichnet sie (`CarPeople`). Wer gesteuert wird, hat einen Menschen am Steuer, den man trifft.
func _cars_here(seen: Dictionary, by_kind: Dictionary, bad: Dictionary) -> void:
	for v in main.systems["traffic"].sim.vehicles:
		if v.node == null or not is_instance_valid(v.node) or seen.has("auto%d" % v.id) or not v.node.is_visible_in_tree():
			continue
		if v.kind in ["bike", "scooter", "moped", "motorbike"] or v.kind == "bus" or v.vacant or v.state == "wreck":
			continue                             # Zweirad und Bus tragen echte Figuren, die zählen oben
		seen["auto%d" % v.id] = true
		if v.people == null or v.people.driver() == null:
			bad["leeres Auto fährt"] = "%s %s" % [v.model, v.kind]
			continue
		for i in v.people.seats():
			var p = v.people.in_seat(i)
			if p == null or p.dead:
				continue
			var kind := "Person am Steuer" if p == v.people.driver() else "Person auf dem Beifahrersitz oder hinten"
			by_kind[kind] = int(by_kind.get(kind, 0)) + 1
			var head: Vector3 = v.node.global_transform * v.people.head_of(i)
			var side: Vector3 = v.node.global_transform.basis.x * 2.0
			var hit: Dictionary = _c("body_hit").cast(self, head + side, head - side)
			if hit.is_empty() or not (v.node as Node).is_ancestor_of(hit["collider"]):
				bad[kind] = "%s, Platz %d" % [v.model, i]


## Orte, an denen verschiedene Leute zu sehen sind: der Platz, Läden (Tür), Bahnsteig, U-Bahn-Halle.
func _spots() -> Array:
	var out := [player.global_position]
	for i in 3:
		var shops := get_nodes_in_group("shops")
		if shops.size() > i * 9:
			var s := shops[i * 9]
			out.append((s.get("door_pos") as Vector3) + Vector3(0, 0.1, 0))
	var tram = main.systems.get("tram")
	if tram != null and tram.enabled:
		var rail = tram.rails[0]
		var st: Dictionary = rail.stops[rail.main_stop]
		var d: Vector3 = rail.dir_at(float(st["s"]) - 20.0)
		out.append(rail.pos_at(float(st["s"]) - 20.0) + Vector3(-d.z, 0, d.x) * float(st["side"]) * 3.0 + Vector3(0, 0.8, 0))
	return out


func _is_player(sk: Node) -> bool:
	var n := sk
	while n != null:
		if n == player or n.has_meta("player_body"):
			return true
		n = n.get_parent()
	return false


## Grob, wer das ist: der erste sprechende Knoten darüber.
func _kind_of(sk: Node) -> String:
	var n := sk
	while n != null:
		if n.is_in_group("clerks"):
			return "Verkäufer"
		if n.is_in_group("shoppers"):
			return "Kunde"
		if n.is_in_group("bodies"):
			return "Person " + String(n.get("role"))
		if n.is_in_group("transit_vehicles"):
			return "Fahrgast oder Fahrer " + String(n.get("kind"))
		if n.is_in_group("traffic_vehicles") or n.is_in_group("vehicles"):
			return "auf dem Zweirad"
		n = n.get_parent()
	return "unbekannt"


func _shootable(sk: Skeleton3D) -> bool:
	var c := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(BONE)).origin
	for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(0.7, 0, 0.7), Vector3(0.7, 0, -0.7)]:
		var hit: Dictionary = _c("body_hit").cast(self, c - dir * 0.45, c + dir * 0.45)
		if not hit.is_empty() and _owns(hit["collider"], sk):
			return true
	return false


func _owns(who: Node, sk: Skeleton3D) -> bool:
	return who.get("skeleton") == sk or who.is_ancestor_of(sk)


# ------------------------------------------------------------------------------------------------ Bahn

func _tram():
	return main.systems.get("tram")


## Ein Zug allein auf dem Gleis, steht am Halt; die Figuren an Bord sind da.
func _train(elapsed := 3.0):
	var tram = _tram()
	tram.sim.spawn_enabled = false
	tram.clear_trains()
	await physics_frame
	var trn = tram.sim.spawn_at_stop(0, elapsed)
	await physics_frame
	var v = tram.views[trn.id].wagons[0]
	player.global_position = v.to_world(Vector3(float(v.door_side) * 3.4, 0.7, 5.35), v.phys)
	for i in 240:
		await process_frame
		if v.driver_body != null and v.riders.figures() == v.riders.count():
			break
	return trn


func _hold_gun(id: String) -> Object:
	var a = main.systems.get("crime").armory
	a.give(id)
	a.draw(id)
	return a


func _look_at(p: Vector3) -> void:
	var to: Vector3 = p - player.camera.global_position
	player.rotation.y = atan2(-to.x, -to.z)
	player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.head.rotation.x = player.pitch


func _aim(p: Vector3) -> Vector3:
	return (p - player.camera.global_position).normalized()


## Ein sitzender Fahrgast. Lieber einer, den man von draußen durch die Scheibe sieht: Wer klein ist und am Fenster sitzt, hat die Brust hinter
## dem Blech unter der Scheibe, dort bleibt zu Recht kein Loch im Glas.
func _living(v) -> Variant:
	var any: Variant = null
	for r in v.riders.recs:
		if r["fig"] != null and r["mode"] == "sit" and not bool(r["state"].get("dead", false)):
			var who = (r["fig"] as Node).get_node("Treffbar")
			var lp: Vector3 = v.to_lane(who.chest(), v.draw)
			var wall: float = v.lay["hw"]
			if lp.y + SHOT_RISE * (wall - absf(lp.x)) / (6.0 - absf(lp.x)) > float(_c("life/transit/transit_balance").GLASS_BAND["tram"][0]) + 0.03:
				return who
			if any == null:
				any = who
	return any


func _shoot(who, from: Vector3) -> Dictionary:
	var dir: Vector3 = (who.chest() - from).normalized()
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var hit: Dictionary = _c("weapons/shot").cast(space, from, dir, 40.0, [player.get_rid()])
	if hit.is_empty() or hit["collider"] != who:
		return {"miss": hit.get("collider")}
	return _c("weapons/shot").apply(hit, dir, _c("weapons/weapon_defs").get_def("pistol"), from, main.systems["crime"].gore, 1.0)


func _part_tram() -> void:
	print("Bahn: Fahrgäste und Fahrer")
	var trn = await _train()
	var tram = _tram()
	var v = tram.views[trn.id].wagons[0]
	ok(v.driver_body != null and v.riders.figures() > 0, "Fahrer und Fahrgäste sitzen im Wagen (%d)" % v.riders.figures())
	var who = _living(v)
	var lp: Vector3 = v.to_lane(who.chest(), v.draw)
	var outside: Vector3 = v.to_world(Vector3(signf(lp.x) * 6.0, lp.y + SHOT_RISE, lp.z), v.draw)
	var fled0: int = int(tram.stats.get("fled", 0))
	var holes: int = v._holes.size()
	var res := _shoot(who, outside)
	ok(res.get("ped") == who and float(res.get("damage", 0.0)) > 0.0, "Schuss von außen trifft den Fahrgast (%s)" % [res.get("miss", "Schaden %.0f" % float(res.get("damage", 0.0)))])
	ok(v._holes.size() > holes, "die Scheibe hat ein Loch")
	ok(trn.halt and v.riders.fear > 0.0, "Notbremse gezogen, Panik an Bord")
	for i in 5:
		if not who.dead():
			_shoot(who, outside)
	ok(who.dead(), "nach weiteren Treffern ist er tot")
	ok(await until(func() -> bool: return who.stage == null, 5.0), "sein Körper kommt zur Ruhe")
	var c: Vector3 = v.to_lane(who.chest(), v.draw)
	ok(c.y > float(v.lay["floor"]) - 0.05 and c.y < 1.5 and absf(c.x) < 1.4, "er ist im Wagen zusammengesackt und liegt still (%.2f m über Boden)" % (c.y - float(v.lay["floor"])))
	ok(await until(func() -> bool: return trn.doors > 0.95, 6.0), "die Türen gehen auf")
	ok(await until(func() -> bool: return int(tram.stats.get("fled", 0)) >= fled0 + 2, 15.0), "Leute rennen hinaus und laufen draußen weiter (%d)" % int(tram.stats.get("fled", 0)))
	ok(await until(func() -> bool: return not trn.halt, 40.0), "lebt der Fahrer, fährt der Zug nach dem Schreck weiter")
	# Fahrer, während der Zug fährt
	await until(func() -> bool: return trn.v > 6.0, 60.0)
	ok(trn.v > 6.0, "der Zug fährt wieder (%.1f m/s)" % trn.v)
	_ride_in(v, Vector3(0, 0, 3.0))
	await wait(0.2)
	var guard := 0
	while v.driver_body != null and not v.driver_body.dead() and guard < 8:
		var eye: Vector3 = v.to_world(Vector3(0.3, 2.1, 3.0), v.draw)
		_shoot(v.driver_body, eye)
		guard += 1
		await process_frame
	ok(not v.has_driver(), "der Fahrer ist von innen erschossen (%d Schüsse)" % guard)
	var s0: float = trn.s
	ok(await until(func() -> bool: return trn.v <= 0.0, 12.0), "Totmann: Der Zug bremst von selbst und steht nach %.0f m" % (trn.s - s0))
	# Messer und Faust an Bord
	main.systems["transit"].leave(false)
	trn = await _train()
	v = _tram().views[trn.id].wagons[0]
	who = _living(v)
	var a = _hold_gun("knife")
	lp = v.to_lane(who.chest(), v.draw)
	_ride_in(v, Vector3(0.0, 0, lp.z - 0.9))
	await wait(0.6)
	ok(main.player_mode() == "ride" and a.armed(), "die Waffe bleibt an Bord in der Hand")
	_look_at(who.chest())
	await process_frame
	var out: Dictionary = a.resolve_melee(1.0)
	ok(out.get("ped") == who and float(out.get("damage", 0.0)) > 0.0, "das Messer trifft den Sitzenden (%s)" % out.get("kind", ""))
	who = v.driver_body
	_ride_in(v, Vector3(0.0, 0, 2.45))
	await wait(0.2)
	var h0: float = who.state["health"]
	_look_at(who.chest())
	await process_frame
	player.punch_kind = "jab"
	player._resolve_punch()
	ok(float(who.state["health"]) < h0, "die Faust trifft den Fahrer")
	a.holster()
	main.systems["transit"].leave(false)
	_tram().clear_trains()


func _ride_in(v, lp: Vector3) -> void:
	var ride = main.systems["transit"]
	if ride.vehicle != null:
		ride.leave(false)
	lp.y = float(v.lay["floor"])
	player.global_position = v.to_world(lp, v.phys)
	ride._enter(v, lp)
	ride._glide = []


# ------------------------------------------------------------------------------------------------ am Steuer

func press(a: String, on := true) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _part_drive() -> void:
	print("Bahn: Spieler am Steuer")
	var trn = await _train()
	var tram = _tram()
	var ride = main.systems["transit"]
	var v = tram.views[trn.id].wagons[0]
	_ride_in(v, Vector3(0, 0, 2.6))
	await wait(0.1)
	ok(not String(ride.hint(player)).contains("Fahrerplatz"), "solange der Fahrer lebt, ist der Platz besetzt")
	while not v.driver_body.dead():
		v.driver_body.take_shot(Vector3.FORWARD, 60.0, player.global_position, v.driver_body.chest())
	await wait(0.5)
	ok(String(ride.hint(player)).contains("Fahrerplatz"), "Hinweis: %s" % ride.hint(player))
	ride.use(player)
	await wait(2.0)
	ok(ride.driving and trn.manual and not trn.halt, "der Spieler sitzt am Steuer")
	var dead: Vector3 = v.to_lane(v.driver_body.chest(), v.draw)
	ok(dead.z > 2.3 and dead.y < float(v.lay["floor"]) + 0.55, "der Tote liegt im Gang (%.2f m hinter der Nase, %.2f m hoch)" % [dead.z, dead.y - float(v.lay["floor"])])
	press("move_forward")
	await until(func() -> bool: return trn.v > 8.0, 25.0)
	ok(trn.v > 8.0 and trn.doors <= 0.0, "W: Die Türen schließen, die Bahn fährt (%.1f m/s)" % trn.v)
	var pr: Vector3 = tram.rails[trn.track].project(player.global_position, 10.0)
	ok(absf(pr.y) < 0.4 and absf(pr.x - (trn.s - ride.lp.z)) < 0.6, "der Spieler sitzt vorn im Gleis (%.2f m neben der Mitte)" % pr.y)
	var over := 0.0
	for i in 60 * 14:
		await physics_frame
		over = maxf(over, trn.v - minf(12.0, tram.rails[trn.track].cap_at(trn.s)))
	ok(over < 1.0, "in Kurven hält die Sicherung das Tempo (höchstens %.2f m/s zu schnell)" % over)
	press("move_forward", false)
	# ein Auto im Gleis
	var s_car: float = trn.s + 75.0
	var wall := StaticBody3D.new()
	wall.collision_layer = 4
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 1.5, 1.8)
	cs.shape = box
	wall.add_child(cs)
	root.add_child(wall)
	wall.global_position = tram.rails[trn.track].pos_at(s_car) + Vector3(0, 0.8, 0)
	press("move_forward")
	await until(func() -> bool: return trn.v < 0.05 and trn.guard != "", 30.0)
	ok(trn.s < s_car - 1.0 and trn.guard == "obstacle", "vor einem Auto im Gleis bremst die Sicherung (%.1f m davor)" % (s_car - trn.s))
	wall.queue_free()
	await wait(4.0)
	ok(trn.v > 1.0, "ist es weg, geht es weiter")
	# ein Zug davor
	var lead = tram.spawn_test_train(trn.track, trn.s + tram.sim.length + 70.0, 0.0)
	lead.halt = true
	await until(func() -> bool: return trn.v < 0.05 and trn.guard == "train", 40.0)
	ok(lead.s - tram.sim.length - trn.s > 3.0, "hinter einem stehenden Zug hält er Abstand (%.1f m)" % (lead.s - tram.sim.length - trn.s))
	press("move_forward", false)
	await wait(0.1)
	ok(tram.sim.predict_path(trn, 10, 0.2)[10] <= trn.s + 0.01, "der Verkehr weiß: Er steht")
	# Aufstehen, aussteigen, Ablösung
	ride.use(player)
	await wait(1.6)
	ok(not ride.driving and trn.halt and not trn.manual, "E: aufgestanden, der Zug bleibt stehen")
	ok(await until(func() -> bool: return ride.lp.z > 2.4, 3.0), "er steht wieder im Fahrgastraum")
	trn.want_doors = true
	await until(func() -> bool: return trn.doors > 0.95, 5.0)
	ride.board_at(v)
	ride.escort(0)
	ok(await until(func() -> bool: return ride.vehicle == null, 12.0), "durch die Tür hinaus")
	tram.sim.trains.erase(lead)
	tram.sim.events.append(["removed", lead])
	player.global_position += Vector3(0, 0, 60.0)
	player.velocity = Vector3.ZERO
	var t := 0.0
	while trn.halt and t < 80.0:
		await wait(1.0)
		heal()
		t += 1.0
	ok(not trn.halt and v.has_driver(), "nach %.0f s übernimmt eine Ablösung" % t)
	ok(await until(func() -> bool: return trn.v > 3.0 or trn.state == "dwell", 30.0), "der Betrieb geht weiter")
	tram.clear_trains()


# ------------------------------------------------------------------------------------------------ Wurf

func _part_throw() -> void:
	print("Wurf an Bord")
	var trn = await _train()
	var v = _tram().views[trn.id].wagons[0]
	var acts = main.systems["actions"]
	var who = _living(v)
	var lp: Vector3 = v.to_lane(who.chest(), v.draw)
	_ride_in(v, Vector3(0.0, 0, lp.z - 1.6))
	await wait(0.2)
	var h0: float = who.state["health"]
	acts.throwing.carried.append("bottle")
	_look_at(who.chest() + Vector3(0, 0.05, 0))
	await process_frame
	var t = acts.throwing.throw_now(0.7)
	ok(t != null, "Flasche geworfen")
	await wait(0.8)
	ok(float(who.state["health"]) < h0, "die Flasche trifft den Fahrgast")
	acts.throwing.carried.append("can")
	_look_at(v.to_world(Vector3(1.3, 1.9, lp.z + 3.0), v.draw))
	await process_frame
	var can = acts.throwing.throw_now(0.6)
	await wait(1.0)
	if is_instance_valid(can):
		var q: Vector3 = v.to_lane(can.global_position, v.draw)
		ok(absf(q.x) < 1.4 and q.y > 0.4 and q.y < 1.0, "was an die Wand fliegt, liegt danach im Wagen (%.2f, %.2f)" % [q.x, q.y])
	main.systems["transit"].leave(false)
	_tram().clear_trains()


# ------------------------------------------------------------------------------------------------ Laden

const SHOP := "chlodwigplatz-9-kiosk"


## Der Raum steht, der Spieler steht drin, ein Verkäufer ist da.
func _enter_shop(id: String):
	var shops = main.systems["shops"]
	var r = shops.rooms[id]
	player.global_position = r.door_at(2.5) + Vector3(0, 0.1, 0)
	player.rotation.y = r.global_rotation.y
	await until(func() -> bool: return r.is_up(), 15.0)
	player.global_position = r.door_at(-1.0) + Vector3(0, 0.1, 0)
	await until(func() -> bool: return shops.current_shop() != null and is_instance_valid(r.place.clerk), 8.0)
	return r


func _to_till(clerk: Node3D) -> void:
	var spot: Dictionary = clerk.get_meta("till", {})
	var room := clerk.get_parent() as Node3D
	player.global_position = room.global_transform * (spot["at"] as Vector3 + Vector3(0, 0, 1.3))
	player.global_position.y = room.global_position.y + 0.1
	player.velocity = Vector3.ZERO


## Nach den Toten davor sucht die Polizei den Spieler. Hier geht es um den Verkäufer: Eine Festnahme läuft zu Ende, danach ist Ruhe.
## (Wer am Boden liegt oder abgeführt wird, kann niemanden überfallen.)
func _no_police() -> void:
	main.patrol.enabled = false
	await until(func() -> bool: return not main.busy_scene and not gs.down, 20.0)
	main.systems["wanted"]._reset()
	main.patrol.reset()
	main.patrol.dismiss_reinforcements()
	main.patrol.enabled = false
	gs.set_attention(0.0)
	heal()


## Ein neuer Verkäufer, der alte ist tot: Raum einmal ab- und wieder aufbauen.
func _fresh_shop(id: String):
	var shops = main.systems["shops"]
	main.systems["crime"].robbery.reset()
	await _no_police()
	player.global_position = shops.rooms[id].door_at(2.5) + Vector3(0, 0.1, 0)
	await wait(1.0)
	player.global_position = Vector3(400, 3, 400)
	await wait(6.0)
	heal()
	return await _enter_shop(id)


func _hit_ped(ped: Node3D, how: String) -> bool:
	var a = main.systems["crime"].armory
	var chest: Vector3 = ped.skeleton.global_transform * ped.skeleton.get_bone_global_pose(ped.skeleton.find_bone(BONE)).origin
	var h: float = ped.health
	match how:
		"Schuss":
			var from := chest + Vector3(0.5, 0.2, 0.5)
			var dir := (chest - from).normalized()
			var hit: Dictionary = _c("weapons/shot").cast(main.get_world_3d().direct_space_state, from, dir, 3.0, [player.get_rid()])
			if hit.is_empty() or _c("weapons/shot").ped_of(hit["collider"]) != ped:
				return false
			_c("weapons/shot").apply(hit, dir, _c("weapons/weapon_defs").get_def("pistol"), from, main.systems["crime"].gore, 1.0)
		"Messer", "Faust":
			var toward: Vector3 = (player.global_position - ped.global_position) * Vector3(1, 0, 1)
			toward = toward.normalized() if toward.length() > 0.1 else Vector3.BACK
			player.global_position = ped.global_position + toward * 0.85
			player.velocity = Vector3.ZERO
			if how == "Messer":
				a.give("knife")
				a.draw("knife")
			else:
				a.holster()
			await physics_frame
			_look_at(chest)
			if how == "Messer":
				a.resolve_melee(1.0)
			else:
				player._resolve_punch()
	return ped.health < h


func _customers(shops) -> Array:
	return get_nodes_in_group("shoppers").filter(func(n) -> bool: return is_instance_valid(n) and not n.dead and n.is_visible_in_tree())


func _part_shop() -> void:
	print("Laden: Kunden")
	var shops = main.systems["shops"]
	var crime = main.systems["crime"]
	main.day_night.hour = 13.0
	gs.weekday = 2
	var tried := 0
	for id: String in shops.rooms:
		if tried >= 3:
			break
		var r = await _enter_shop(id)
		await wait(1.0)
		var people := _customers(shops)
		if people.is_empty():
			continue
		var how: String = ["Messer", "Schuss", "Faust"][tried]
		tried += 1
		var c = people[0]
		ok(await _hit_ped(c, how), "%s trifft den Kunden (%s, %d im Laden)" % [how, id, people.size()])
		if people.size() > 1 and how != "Faust":
			var other = people[1]
			var calm := [int(other.state)]
			ok(await until(func() -> bool: return not is_instance_valid(other) or other.dead or not other.state in calm, 3.0), "die anderen bekommen es mit")
		heal()
	ok(tried == 3, "in drei Läden waren Kunden (%d)" % tried)
	print("Laden: Tod mitten im Überfall")
	for step in 4:
		var r = await _fresh_shop(SHOP)
		var clerk = r.place.clerk
		ok(is_instance_valid(clerk) and not clerk.dead, "ein lebender Verkäufer steht da")
		_to_till(clerk)
		crime.armory.give("pistol")
		crime.armory.draw("pistol")
		await wait(0.3)
		var rob = crime.robbery
		rob.locks.clear()
		if not rob.begin(clerk):
			ok(false, "Überfall beginnt nicht: %s" % rob.last_reason)
			continue
		var t := 0.0
		var name_of: String = ["beim Schreck", "auf dem Weg und an der Lade", "mit dem Geld in den Händen", "danach"][step]
		while t < 16.0:
			_look_at(clerk.global_position + Vector3(0, 1.3, 0))
			await physics_frame
			t += 1.0 / 60.0
			if not is_instance_valid(rob.act):
				break
			var act = rob.act
			if (step == 0 and t > 0.4) or (step == 1 and act.drawer != null and act.drawer.open_t >= 0.0) or (step == 2 and act.pile != null and act.pile.held) or (step == 3 and act.done):
				break
		var money: float = gs.dirty
		var hit := await _hit_ped(clerk, "Schuss")
		for i in 6:
			if not clerk.dead:
				await _hit_ped(clerk, "Schuss")
		ok(hit and clerk.dead, "%s (%.1f s): der Schuss trifft, er stirbt" % [name_of, t])
		await wait(0.3)
		ok(clerk.holdup == null or not clerk.holdup.on, "sein Ablauf ist zu Ende")
		_to_till(clerk)
		await wait(2.5)
		var now: float = gs.dirty
		ok(now - money >= rob.loot - 1.0 and rob.loot > 0.0, "das Geld ist erreichbar (%.0f € von %.0f €)" % [now - money, rob.loot])
		var floats := 0
		for n in clerk.get_parent().find_children("*", "MeshInstance3D", true, false):
			if n.is_visible_in_tree() and n.get_parent() is RigidBody3D and n.get_parent().name.begins_with("Gefallen") and absf(n.get_parent().linear_velocity.y) < 0.01 and n.global_position.y > clerk.global_position.y + 1.4:
				floats += 1
		ok(floats == 0, "nichts bleibt in der Luft hängen")
