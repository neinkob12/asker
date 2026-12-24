extends SceneTree
## Prüfung von Auftrag 69 H (docs/alltag.md) im echten Spiel, ohne Bild, mit --fixed-fps 60 (Teile lassen sich nebeneinander starten):
##   godot --headless --path godot --fixed-fps 60 --script tools/check_alltag.gd -- [--nur=dinge,rempeln,hund,katze,voegel,orte,lauf]

const D := 1.0 / 60.0

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var sent := {}
var home := Vector3.ZERO               # wo das Spiel beginnt: dort gibt es Bänke und Mauern


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func frames(n: int) -> void:
	var goal := Engine.get_physics_frames() + n
	var run := 0.0
	while run < n / 60.0 - 0.0001 or Engine.get_physics_frames() < goal:
		await process_frame
		run += root.get_process_delta_time()


## Wartet, bis `cond` gilt, höchstens `sec` Spielsekunden
func until(cond: Callable, sec: float) -> bool:
	var run := 0.0
	while run < sec:
		if cond.call():
			return true
		await process_frame
		run += root.get_process_delta_time()
	return bool(cond.call())


func _initialize() -> void:
	var only := "dinge,rempeln,hund,katze,voegel,orte,lauf"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_alltag_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "life,feel,alltag,impact,crime,traffic", "new": "1", "hour": "12", "nocustomers": "1", "weather": "clear"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	for k: String in ["alltag_dropped", "alltag_helped", "alltag_petted"]:
		ev.on(k, func(_d: Dictionary) -> void: sent[k] = int(sent.get(k, 0)) + 1)
	sys = main.systems["alltag"]
	await until(func() -> bool: return sys.ready_now, 60.0)
	while not sys.ready_now:
		await create_timer(0.1).timeout
	await frames(30)
	home = main.player.global_position
	ok(sys.parts.size() == 6, "alle sechs Teile laufen (%d)" % sys.parts.size())
	for k: String in ["dinge", "rempeln", "hund", "katze", "voegel", "orte", "lauf"]:
		if only.contains(k):
			print("— ", k)
			await call("_" + k)
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("  Zähler ", sys.stats)
	print("alltag: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Eine freie Person nah am Spieler
func _someone(from := 0.0, reach := 60.0) -> Node:
	for i in 900:
		for e: Array in sys.near(sys.player_pos(), reach):
			if e[0] >= from and sys.is_free(e[1]):
				return e[1]
		await process_frame
	return null


func _quiet() -> void:
	sys.part("doings")._next = 1.0e9
	sys.part("places")._next_queue = 1.0e9
	sys.part("animals")._next_dog = 1.0e9


func _dinge() -> void:
	var carry: Node = sys.part("carry")
	var lucky := func() -> Array:                               # wer hat laut Los etwas dabei?
		return get_nodes_in_group("pedestrians").filter(func(p: Node) -> bool: return sys.is_free(p) and p.global_position.y > -2.0 and carry._may_have(p) and not carry.roll(p).is_empty())
	ok(await until(func() -> bool: return lucky.call().size() >= 2, 60.0), "in der Stadt tragen mehrere Leute etwas")
	if lucky.call().is_empty():
		return
	var best: Node = lucky.call()[0]
	best.set_meta("keep_live", true)                            # sonst räumt der Streamer sie mitten in der Prüfung weg
	main.player.global_position = best.global_position + Vector3(6, 0.2, 0)
	ok(await until(func() -> bool: return not is_instance_valid(best) or not carry.items_of(best).is_empty(), 8.0) and is_instance_valid(best), "sie hat es in der Nähe in der Hand")
	if is_instance_valid(best):
		best.remove_meta("keep_live")
	var ped: Node = await _someone(4.0)
	ok(ped != null, "eine freie Person gefunden")
	ped.set_meta("keep_live", true)                             # sonst räumt der Streamer sie mitten in der Prüfung weg
	carry.strip(ped)
	carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
	var it: Dictionary = carry.give(ped, "einkauf_papier")
	await frames(20)
	if not is_instance_valid(ped) or not is_instance_valid(it.get("node")):
		print("    Person da: ", is_instance_valid(ped), ", Zustand ", ped.state if is_instance_valid(ped) else -1, ", trägt noch ", carry.has.get(ped.get_instance_id(), {}) if is_instance_valid(ped) else {})
	ok(is_instance_valid(it.get("node")) and is_instance_valid(ped) and it["node"].global_position.distance_to(ped.global_position + Vector3(0, 0.9, 0)) < 0.9, "die Tüte hängt an der Person")
	ped.remove_meta("keep_live")
	var bad := 0
	var dd: Node = sys.part("doings")
	for k: String in load("res://scripts/alltag/doings_data.gd").DOINGS:
		var p: Node = await _someone()
		if p == null or not dd.start(p, k, [], [p.global_position + Vector3(1, 0, 0), p.global_position + Vector3(2, 0, 0)]):
			continue
		await frames(30)
		if not is_instance_valid(p):
			continue
		dd.stop(p)
		await frames(2)
		if is_instance_valid(p) and String(p.get_meta("alltag", "")) == k:     # ein Hund oder eine Schlange darf sie gleich wieder nehmen
			bad += 1
			print("    bleibt hängen: ", k, " an ", p.get_meta("alltag"), ", laufend ", dd.active.map(func(a: Dictionary) -> String: return String(a.get("key", "?"))))
	ok(bad == 0, "jede Handlung lässt sich starten und abbrechen, niemand bleibt belegt")


func _rempeln() -> void:
	_quiet()
	var carry: Node = sys.part("carry")
	var notice: Node = sys.part("notice")
	var drops: Node = sys.part("drops")
	var ped: Node = await _someone()
	carry.strip(ped)
	carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
	carry.give(ped, "einkauf_papier")
	await frames(5)
	main.player.global_position = ped.global_position + Vector3(0, 0.1, 2.5)
	var fell: Array = notice.bump(ped, Vector3(0, 0, -5.0))
	ok(fell.size() >= 3, "beim Rempeln fallen %d Dinge" % fell.size())
	ok(int(sent.get("alltag_dropped", 0)) > 0, "Ereignis alltag_dropped")
	await frames(60)
	var id := ped.get_instance_id()
	var before: int = drops.of_owner(id).size()
	ok(before >= 3, "sie liegen noch da (%d)" % before)
	var low := 1.0e9
	for t: Dictionary in drops.of_owner(id):
		low = minf(low, t["body"].global_position.y - ped.global_position.y)
	ok(low > -0.25, "nichts fällt durch den Boden (tiefstes %.2f m)" % low)
	ok(await until(func() -> bool: return ped.has_meta("interactable"), 12.0), "man kann beim Aufheben helfen")
	if ped.has_meta("interactable"):
		var h: Object = ped.get_meta("interactable")
		ok(h.interact_hint(main.player).begins_with("E"), "Hinweis: " + h.interact_hint(main.player))
		h.interact(main.player)
		await frames(5)
		ok(drops.of_owner(id).size() < before, "ein Druck hebt etwas auf")
	ok(await until(func() -> bool: return drops.of_owner(id).is_empty(), 45.0), "am Ende ist alles aufgesammelt")
	ok(await until(func() -> bool: return int(sent.get("alltag_helped", 0)) > 0, 5.0), "Dank: Ereignis alltag_helped")
	ok(await until(func() -> bool: return not ped.has_meta("alltag") and not ped.has_meta("interactable"), 8.0), "die Person geht weiter")


func _zoo() -> Node:
	var an: Node = sys.part("animals")
	await until(func() -> bool: return an._ready_kinds, 30.0)
	return an


func _hund() -> void:
	_quiet()
	var an: Node = await _zoo()
	ok(an._ready_kinds, "Tiere geladen")
	var ped: Node = await _someone(2.0)
	var b: Dictionary = an.dog_for(ped, "labrador")
	var a: Node3D = b["a"]
	var worst := 0.0
	var off := 0.0
	for i in 600:
		await process_frame
		if not is_instance_valid(ped):
			break
		worst = maxf(worst, a.global_position.distance_to(ped.global_position))
		off = maxf(off, absf(a.global_position.y - ped.global_position.y))
		main.player.global_position = ped.global_position + Vector3(3, 0.2, 0) if i == 0 else main.player.global_position
	ok(worst < 5.5, "der Hund bleibt beim Menschen (höchstens %.1f m)" % worst)
	ok(off < 0.6, "er läuft auf dem Boden (höchstens %.2f m daneben)" % off)
	ok(an.beasts.has(b), "er lebt noch")
	main.player.global_position = a.global_position + Vector3(1.2, 0.1, 0)
	main.player.velocity = Vector3.ZERO
	b["art"] = 0.2
	b["mode"] = "da"
	await frames(4)
	ok(an.may_pet(b), "man darf ihn streicheln")
	an.pet(b)
	await frames(30)
	ok(b["mode"] == "gestreichelt" and int(sent.get("alltag_petted", 0)) == 1, "er freut sich, Ereignis alltag_petted")
	await until(func() -> bool: return b["mode"] == "da", 6.0)
	ok(b["mode"] == "da", "danach geht es weiter")
	an.scare(a.global_position + Vector3(3, 0, 0), 20.0)
	await frames(10)
	ok(b["mode"] == "angst", "bei einem Schuss duckt er sich")
	b["mode"] = "da"
	ped.start_ragdoll(Vector3(2, 1, 0))
	ok(await until(func() -> bool: return b["mode"] == "treu", 5.0), "liegt der Mensch, bleibt der Hund bei ihm")
	an.clear()
	await frames(3)
	ok(an.beasts.is_empty() and (not is_instance_valid(ped) or not ped.has_meta("alltag_hund")), "Aufräumen lässt nichts zurück")


func _katze() -> void:
	_quiet()
	var an: Node = await _zoo()
	an._next_cat = -1.0
	var pp: Vector3 = main.player.global_position
	var b: Dictionary = an.cat_at(pp + Vector3(1.0, 0.0, 0), 0.0)
	main.player.velocity = Vector3.ZERO
	await frames(30)
	ok(an.beasts.has(b) and b["mode"] == "da", "wer ruhig steht, darf neben der Katze stehen")
	ok(an.may_pet(b), "man darf sie streicheln")
	an.scare(pp, 10.0)
	ok(b["mode"] == "flucht", "sie flieht vor dem Knall")
	ok(await until(func() -> bool: return not an.beasts.has(b) or b["a"].global_position.distance_to(pp) > 8.0, 14.0), "und ist weg")
	an.rats_at(pp + Vector3(5, 0, 0), 3)
	for r: Dictionary in an.of("rat"):
		r["cheat"] = true
	await frames(60)
	ok(an.of("rat").size() > 0, "Ratten huschen")
	an.fox_at(load("res://scripts/nav_points.gd").closest(sys.map(), pp + Vector3(20, 0, 0)))
	await frames(60)
	ok(an.of("fox").size() == 1, "der Fuchs läuft")
	an.clear()
	# von selbst: eine Katze auf einer Mauer oder einem Dach
	main.player.global_position = home
	an._next_cat = 0.0
	ok(await until(func() -> bool: return not an.of("cat").is_empty(), 40.0), "eine Katze findet von selbst einen Platz")
	if not an.of("cat").is_empty():
		var c: Dictionary = an.of("cat")[0]
		print("    Katze ", c["a"].global_position)
	an.clear()


func _voegel() -> void:
	_quiet()
	var an: Node = await _zoo()
	var birds: Node = an.birds
	var pp: Vector3 = main.player.global_position
	birds.sparrows_at(pp + Vector3(7, 0, 0), 10)
	await frames(90)
	ok(birds.flocks["spatz"]["birds"].size() == 10, "zehn Spatzen am Boden")
	birds.scare(pp + Vector3(6, 0, 0), 5.0)
	await frames(60)
	var up := 0
	for s: Dictionary in birds.flocks["spatz"]["birds"]:
		up += 1 if s["pos"].y > pp.y + 0.8 else 0
	ok(up >= 8, "%d fliegen auf" % up)
	ok(await until(func() -> bool: return birds.flocks["spatz"]["birds"].all(func(s: Dictionary) -> bool: return s["mode"] == "boden"), 26.0), "sie kommen wieder")
	birds._t = 1.0e9
	birds._next_theft = 1.0e9
	var ped: Node = await _someone()
	main.player.global_position = ped.global_position + Vector3(4, 0.2, 0)
	pp = main.player.global_position
	birds.gulls_at(pp, 5)
	var carry: Node = sys.part("carry")
	carry.strip(ped)
	carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
	carry.give(ped, "doener")
	for i in 5:
		for e: Array in sys.near(pp, 30.0):                      # sonst holt sie sich das Essen von jemand anderem
			if e[1] != ped and not carry.item_of(e[1], ["eis", "brezel", "doener"]).is_empty():
				carry.strip(e[1])
	ok(birds.theft(), "eine Möwe stürzt herab")
	ok(await until(func() -> bool: return int(sys.stats.get("theft", 0)) > 0, 12.0), "und holt sich den Döner")
	birds.clear()


## Drei freie Leute ein paar Schritte neben die Tür, wo der Weg frei ist: Geprüft wird die Schlange, nicht, ob zufällig jemand vorbeikommt
func _crowd(at: Vector3, face: Vector3) -> void:
	var pl: Node = sys.part("places")
	var spots: Array = []
	for r: float in [4.0, 5.0, 6.0, 7.0, 8.0]:
		for side: float in [r, -r]:
			var p: Vector3 = load("res://scripts/nav_points.gd").closest(sys.map(), at + face * 0.8 + face.cross(Vector3.UP) * side)
			if pl._way_open(p, at):
				spots.append(p)
	for p in get_nodes_in_group("pedestrians"):
		if not spots.is_empty() and sys.is_free(p) and not p.walk_call:
			p.global_position = spots.pop_front() + Vector3(0, 0.05, 0)
			pl._gave_up.erase(p.get_instance_id())
			if spots.size() <= 2:
				return


func _orte() -> void:
	_quiet()
	var pl: Node = sys.part("places")
	ok(pl.sites.size() > 8, "%d mögliche Orte" % pl.sites.size())
	pl._t = 1.0e9
	print("    von selbst schon offen: ", pl.live.map(func(l: Dictionary) -> String: return l["key"]))
	pl.clear()                                                  # sonst zählt unten eine Szene mit, die das Spiel schon selbst geöffnet hat (etwa ein Lager)
	var opened := {}
	for s: Dictionary in pl.sites:
		if opened.has(s["key"]):
			continue
		main.player.global_position = Vector3(s["pos"].x, 3.0, s["pos"].z) + Vector3(sin(s["yaw"]), 0, cos(s["yaw"])) * 6.0
		await frames(20)
		var free_map: bool = pl.open_site(s)
		if free_map:
			opened[s["key"]] = s
			await frames(400)
			ok(pl.live.size() == 1 and pl.live[0]["peds"].all(func(p: Variant) -> bool: return is_instance_valid(p) and p.state == 10), "%s: alle sitzen (%s)" % [s["key"], pl.live.map(func(l: Dictionary) -> Array: return [l["key"], l["peds"].map(func(p: Variant) -> int: return p.state if is_instance_valid(p) else -1)])])
			var had: float = gs.clean + gs.dirty
			pl.use(pl.live[0])
			ok(s["key"] == "schach" or gs.clean + gs.dirty < had, "%s: E wirkt" % s["key"])
			pl.clear()
			await frames(3)
	ok(opened.has("schach") and opened.has("lager"), "Schach und Lager finden einen Platz: %s" % [opened.keys()])
	var d: Dictionary = pl._doors[0]
	var tried := 0
	for q: Dictionary in pl._doors:
		if q["pos"].length() < 160.0 and tried < 5 and pl.queue.is_empty():
			tried += 1
			main.player.global_position = Vector3(q["pos"].x, 0.5, q["pos"].z) + q["face"] * 4.0
			await frames(240)
			_crowd(Vector3(q["pos"].x, 0.14, q["pos"].z), q["face"])
			await frames(10)
			pl._next_queue = 0.0
			pl._start_queue(1.0)
			d = q
	ok(not pl.queue.is_empty(), "vor einem Laden (%s) bildet sich eine Schlange" % d["kind"])
	ok(await until(func() -> bool: return int(sys.stats.get("served", 0)) > 0, 90.0), "jemand kommt dran und geht mit der Ware")
	# Wer nicht hinkommt, hält niemanden auf: Der Erste wird immer wieder zurückgesetzt, als stünde eine Wand davor
	if pl.queue.is_empty():
		pl.queue = {"pos": Vector3(d["pos"].x, sys.ground(Vector3(d["pos"].x, 0.5, d["pos"].z)), d["pos"].z), "dir": d["face"].cross(Vector3.UP), "face": d["face"], "kind": d["kind"], "peds": [], "t": 8.0, "door": d, "served": 0, "life": 0.0}
	pl.queue["life"] = 0.0
	while pl.queue["peds"].size() < 2:                          # zwei Freie von irgendwo, ein paar Schritte neben die Tür gestellt
		await until(func() -> bool: return not sys.near(sys.player_pos(), 400.0).filter(func(e: Array) -> bool: return sys.is_free(e[1])).is_empty(), 60.0)
		var who: Node = await _someone(0.0, 400.0)
		if who == null:
			break
		who.global_position = load("res://scripts/nav_points.gd").closest(sys.map(), pl.queue["pos"] + pl.queue["face"] * 0.8 + pl.queue["dir"] * (4.0 + pl.queue["peds"].size())) + Vector3(0, 0.05, 0)
		pl.join(who)
	var two: bool = pl.queue["peds"].size() >= 2
	ok(two, "zwei stehen an")
	if two:
		var stuck: Node = pl.queue["peds"][0]
		var far: Vector3 = stuck.global_position + (pl.queue["face"] as Vector3) * 5.0
		var had := int(sys.stats.get("served", 0))
		var hold := func() -> void:
			if is_instance_valid(stuck) and String(stuck.get_meta("alltag", "")) == "schlange":
				stuck.global_position = Vector3(far.x, stuck.global_position.y, far.z)
		process_frame.connect(hold)
		ok(await until(func() -> bool: return not is_instance_valid(stuck) or String(stuck.get_meta("alltag", "")) != "schlange", 25.0), "wer nicht hinkommt, gibt auf")
		ok(await until(func() -> bool: return int(sys.stats.get("served", 0)) > had, 60.0), "und die anderen kommen trotzdem dran")
		process_frame.disconnect(hold)
	if int(sys.stats.get("served", 0)) == 0:
		print("    Schlange: ", pl.queue.get("peds", []).map(func(p: Variant) -> Array: return [p.state, p.act, p.global_position.distance_to(pl.queue["pos"])]), " frei in 17 m: ", sys.near(pl.queue.get("pos", Vector3.ZERO), 17.0).map(func(e: Array) -> Array: return [snappedf(e[0], 0.1), e[1].state, sys.is_free(e[1])]))
	pl.clear()
	var foreign := get_nodes_in_group("pedestrians").filter(func(p: Node) -> bool: return p.has_meta("reserve") or String(p.name).begins_with("Busgast"))
	ok(foreign.size() > 0 and not foreign.any(func(p: Node) -> bool: return sys.is_free(p)), "Busgäste und andere aus dem Vorrat gehören ihrem System (%d)" % foreign.size())
	pl.party = true
	pl._t = 0.0
	await frames(240)
	pl.clear()
	ok(not pl.party, "Karneval räumt sich ab")


## Zwei Minuten von selbst: Zeit und Obergrenzen
func _lauf() -> void:
	await _zoo()
	for k: String in sys.peak:
		sys.peak[k] = 0.0
	var all: Array = []
	var AP: GDScript = load("res://scripts/alltag/alltag_pose.gd")
	var spent: int = AP.spent
	for i in 60 * 70:
		await process_frame
		var us := float(AP.spent - spent)                        # die Haltungen rechnen im Skelett, nicht im Takt des Systems
		spent = AP.spent
		for k: String in sys.last:
			us += sys.last[k]
		all.append(us)
	all.sort()
	var mean := 0.0
	for v: float in all:
		mean += v / all.size()
	print("    Mittel %.0f µs, 99 %%: %.0f µs, höchstens %.0f µs" % [mean, all[int(all.size() * 0.99)], all.back()])
	ok(mean < 400.0, "im Mittel höchstens 0,4 ms je Bild")
	ok(all[int(all.size() * 0.99)] < 2000.0, "99 von 100 Bildern unter 2 ms")
	ok(sys.part("drops").things.size() <= 40, "Obergrenze der Dinge am Boden")
	print("    Tiere ", sys.part("animals").beasts.map(func(b: Dictionary) -> String: return b["kind"]))
	var stuck := 0
	for p in get_nodes_in_group("pedestrians"):
		if p.has_meta("alltag") and p.get_meta("alltag") == "tun" and not sys.part("doings").busy(p):
			stuck += 1
	ok(stuck == 0, "niemand bleibt belegt zurück")
