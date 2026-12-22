extends SceneTree
## Prüft das System „Gefühl“ (Auftrag 56):  godot --headless --path godot --script res://tools/check_feel.gd  (unter einer Minute)
## Daten der Ereignisse, Sprüche auf Anlässe, Filmen, Schreck vor der Waffe, jedes Ereignis mit jeder Wahl, alle Dinge zum Anfassen,
## Kamerafahrt, Musik, Glocke, Radio, die Mission „Erster Tag“ von vorn bis hinten, Speichern. `-- --nur=daten,mission,…` wählt Teile.

var main: Node
var GS: Node
var EV: Node
var sys: Node
var pl: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK     " if cond else "FEHLER ", what])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func secs(t: float) -> void:
	await create_timer(t, true, true).timeout


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_feel_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.substr(6).split(",", false)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "game,shops,crime,cheats,impact,life,wanted,deal,actions,home,feel", "new": "1", "stunde": "14"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	await frames(5)
	sys = main.systems.get("feel")
	pl = main.player
	ok(sys != null and sys.parts.size() == 6, "System feel läuft mit sechs Teilen")
	if sys == null:
		quit(1)
		return
	sys.parts["happenings"]._wait = 1.0e9              # nur, was die Prüfung selbst startet
	for part: Array in [["daten", part_data], ["sprueche", part_remarks], ["ereignisse", part_happenings], ["dinge", part_touch],
			["kamera", part_camera], ["klang", part_sound], ["mission", part_mission], ["leistung", part_cost], ["stand", part_save]]:
		if only.is_empty() or only.has(part[0]):
			print("== ", part[0])
			await (part[1] as Callable).call()
	print("Ergebnis: %d Prüfungen, %d Fehler" % [checks, failures])
	GS.delete_save()
	main.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures > 0 else 0)


## Freie Figur vor den Spieler stellen (zwei Meter weiter, im Bild).
func place_ped(dist := 4.0, side := 0.0) -> Node:
	for p in get_nodes_in_group("pedestrians"):
		if sys.can_take(p) and p.get_meta("used", 0) == 0:
			p.set_meta("used", 1)
			p.global_position = pl.global_position - pl.global_transform.basis.z * dist + pl.global_transform.basis.x * side
			p.stand_still(false)
			p.set_physics_process(true)
			return p
	return null


func calm() -> void:
	main.hud.set("_sub_left", 0.0)
	sys._talk_left = 0.0


func part_data() -> void:
	var defs: GDScript = load("res://scripts/feel/happen_defs.gd")
	ok((defs.problems() as Array).is_empty(), "Daten der Ereignisse in Ordnung %s" % [defs.problems()])
	ok(defs.DEFS.size() >= 7, "%d Ereignisse" % defs.DEFS.size())
	var quiet_hours: Array = []
	for h in 24:
		GS.hour = float(h) + 0.5
		if (defs.DEFS.keys() as Array).filter(sys.parts["happenings"].fits).size() < 2:
			quiet_hours.append(h)
	GS.hour = 14.0
	ok(quiet_hours.size() <= 4, "Zu fast jeder Stunde passen mindestens zwei Ereignisse (nicht um: %s)" % [quiet_hours])
	var silent: Array = []
	for s in ["bed_voices", "bed_pub", "bed_birds", "bed_river", "bed_night", "bell", "chase_0", "chase_1", "chase_2", "voice_m_0", "voice_f_3", "car_door_open",
			"car_door_shut", "handcuffs", "heartbeat", "bottle_open", "gulp", "lighter", "vending", "doorbell", "bin_lid", "phone_photo", "spray_water", "radio_jingle", "horn_taxi"]:
		if sys.stream(s) == null:
			silent.append(s)
	ok(silent.is_empty(), "Alle Klänge da %s" % [silent])


func part_remarks() -> void:
	var r: Node = sys.parts["remarks"]
	pl.global_position = main.respawn_point
	pl.rotation.y = main.respawn_yaw + PI       # weg vom Büdchen, auf den Platz
	pl.head.rotation.x = 0.0
	await frames(4)
	var got: Array = []
	var cb := func(d: Dictionary) -> void: got.append(d)
	EV.on("feel_remark", cb)
	var a := place_ped(4.0)
	await frames(20)
	calm()
	ok(r._speak(r.occasion_now()), "Wer nah steht, sagt etwas")
	ok(got.size() == 1 and got[0]["ped"] == a and float(main.hud.get("_sub_left")) > 1.0, "Untertitel steht, Ereignis kam")
	calm()
	ok(not r._speak("day") or got[-1]["ped"] != a, "Dieselbe Person redet nicht gleich wieder")
	calm()
	var b := place_ped(5.0, 1.5)
	var c := place_ped(8.0, -2.0)
	c.temper = "gawk"
	b.temper = "gawk"
	await frames(10)
	var filmed := EV.count("feel_filmed") as int
	EV.send("punch_hit", {"pos": pl.global_position})
	ok(EV.count("feel_filmed") > filmed, "Bei einer Prügelei holt jemand das Handy raus")
	await secs(1.6)
	ok(got.size() >= 2 and got[-1]["kind"] == "fight", "Und jemand kommentiert sie")
	calm()
	r._react_cd = 0.0
	var before: int = sys.stats["scared"]
	place_ped(5.0, 0.5)
	await frames(5)
	pl.weapon_drawn = true
	await secs(1.3)
	pl.weapon_drawn = false
	ok(int(sys.stats["scared"]) > before, "Wer eine gezogene Waffe sieht, läuft")
	EV.off("feel_remark", cb)
	r.reset_state()
	calm()


func part_happenings() -> void:
	var h: Node = sys.parts["happenings"]
	var defs: Dictionary = load("res://scripts/feel/happen_defs.gd").DEFS
	var map: RID = main.peds.region.get_world_3d().navigation_map
	GS.dirty = 5000.0
	GS.clean = 500.0
	GS.add_grams("Gras" if GS.stock.is_empty() else String(GS.stock.keys()[0]), 20)
	var bad: Array = []
	var ran := 0
	for id: String in defs:
		for ci in (defs[id]["choices"] as Array).size():
			pl.global_position = main.respawn_point
			main.systems["wanted"].clear("set")
			GS.health = 100.0
			var at: Vector3 = h._place({}) if ci == 0 else NavPoints.closest(map, main.respawn_point + Vector3(4, 0, 6))
			if at == Vector3.INF:
				at = NavPoints.closest(map, main.respawn_point + Vector3(4, 0, 6))
			if not h.start(id, at):
				bad.append("%s startet nicht" % id)
				continue
			ran += 1
			pl.global_position = at + Vector3(2.5, 0.2, 2.0)
			await frames(6)
			if h.now.is_empty():
				bad.append("%s/%d gleich gestört" % [id, ci])
				continue
			calm()
			if ci == 0:
				var hints := 0
				for i in (defs[id]["cast"] as Array).size():
					hints += 1 if String(h.hint_of(i)) != "" else 0
				if hints == 0:
					bad.append("%s ohne Hinweis" % id)
				await secs(0.9)
				if not h.now.is_empty() and int(h.now["line"]) == 0:
					bad.append("%s: niemand sagt etwas" % id)
			h.choose(defs[id]["choices"][ci])
			await frames(3)
			h.finish("Prüfung")
			for e in h.leaving:
				if is_instance_valid(e["ped"]) and not e["officer"]:
					e["ped"].queue_free()
				elif is_instance_valid(e["ped"]):
					e["ped"].global_position += Vector3(80, 0, 0)
			await frames(2)
			calm()
	ok(bad.is_empty(), "%d Läufe über alle Ereignisse und Antworten %s" % [ran, bad])
	h.leaving = h.leaving.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["ped"]) and not e["ped"].is_queued_for_deletion())
	h.recent.clear()
	pl.global_position = main.respawn_point
	main.systems["wanted"].clear("set")
	GS.set_attention(0.0)
	h.finish("Prüfung")
	h.leaving.clear()
	h._wait = 0.0
	var t := 0
	while h.now.is_empty() and t < 420:
		await physics_frame
		t += 1
	ok(not h.now.is_empty(), "Von selbst passiert etwas (%s)" % [h.now.get("id", "nichts")])
	if not h.now.is_empty():
		var d: float = (h.now["pos"] as Vector3).distance_to(pl.global_position)
		ok(d >= 18.0 and d <= 60.0, "In der Nähe, aber nicht vor der Nase (%.0f m)" % d)
		ok(not h.start("streit", main.respawn_point), "Höchstens eins zur Zeit")
		h.open(0)
		await frames(2)
		if main.menus.is_open():
			main.menus.close()
	h.finish("Prüfung")
	ok(main.systems["wanted"].level == 0, "Zuschauen macht keine Fahndung")
	h._wait = 1.0e9
	await frames(3)


func press(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func go_to_point(kind: String) -> Dictionary:
	var t: Node = sys.parts["touch"]
	var best := {}
	for p: Dictionary in t.points:
		if p["kind"] == kind and (best.is_empty() or (p["pos"] as Vector3).distance_to(main.respawn_point) < (best["pos"] as Vector3).distance_to(main.respawn_point)):
			best = p
	if best.is_empty():
		return best
	pl.global_position = NavPoints.closest(main.peds.region.get_world_3d().navigation_map, best["pos"]) + Vector3(0, 0.1, 0)
	if pl.global_position.distance_to(best["pos"]) < 1.6 and kind in ["taxi", "bank"]:
		pl.global_position = NavPoints.closest(main.peds.region.get_world_3d().navigation_map, best["pos"] + Vector3(1.2, 0, 0.8)) + Vector3(0, 0.1, 0)
	await frames(3)
	var to: Vector3 = best["pos"] - pl.camera.global_position
	pl.rotation.y = atan2(-to.x, -to.z)
	pl.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	pl.set("pitch", pl.head.rotation.x)
	await secs(0.45)
	return best


func part_touch() -> void:
	var t: Node = sys.parts["touch"]
	GS.clean = 200.0
	GS.dirty = 100.0
	main.systems["wanted"].clear("set")
	var counts := {}
	for p: Dictionary in t.points:
		counts[p["kind"]] = int(counts.get(p["kind"], 0)) + 1
	ok(counts.size() == 9, "Neun Arten von Dingen: %s" % [counts])
	var reach: Array = []
	for kind: String in counts:
		var p: Dictionary = await go_to_point(kind)
		if String(pl.focus) != t.hint_of(p):
			reach.append("%s (%s, %.1f m, %s)" % [kind, pl.focus, pl.camera.global_position.distance_to(p["pos"]), pl.ray.get_collider()])
	ok(reach.is_empty(), "Alle vom Gehweg aus erreichbar, E zeigt den Hinweis %s" % [reach])
	var c: float = GS.clean
	t.use({"kind": "zigaretten", "id": "x"})
	ok(t.cigs == 20 and absf(c - GS.clean - 8.5) < 0.01, "Automat: Schachtel gegen Geld")
	ok(t.smoke() and t.cigs == 19, "U raucht eine")
	await secs(0.2)
	GS.health = 50.0
	t.use({"kind": "koelsch", "id": "k"})
	ok(GS.health > 57.0, "Ein Kölsch tut gut")
	for i in 5:
		t.drink()
	ok(GS.dizzy_left > 5.0, "Das sechste nicht mehr")
	GS.dizzy_left = 0.0
	var washed: int = EV.count("player_washed")
	t.use({"kind": "hydrant", "id": "h"})
	ok(EV.count("player_washed") == washed + 1, "Hydrant wäscht die Hände")
	var bin := {"kind": "papierkorb", "id": "b", "pos": pl.global_position}
	t.use(bin)
	ok(t.hint_of(bin) == "", "Ein Papierkorb je Tag nur einmal")
	t.use({"kind": "klingel", "id": "kl", "pos": pl.global_position})
	ok(float(main.hud.get("_sub_left")) > 0.5, "Die Klingel antwortet")
	calm()
	t.use({"kind": "tonne", "id": "tonne1", "pos": pl.global_position})
	await frames(2)
	ok(main.systems["deal"].stashes.has("feel:tonne1"), "Hinter der Tonne ist ein Versteck")
	main.menus.close()
	await frames(2)
	await go_to_point("bank")
	var hour: float = GS.hour
	var seat: Dictionary = (load("res://scripts/seats.gd").nearest_free(pl.global_position, 6.0))
	t.sit(seat)
	await secs(3.2)
	ok(not t.sitting.is_empty() and pl.sit_drop > 0.5, "Man sitzt")
	ok(GS.hour - hour > 0.1, "Die Zeit vergeht schneller (%.2f h)" % (GS.hour - hour))
	Input.action_press("move_forward")
	await secs(0.3)
	Input.action_release("move_forward")
	ok(t.sitting.is_empty() and pl.sit_drop == 0.0 and not seat["taken"], "Loslaufen steht auf")
	var target: Dictionary = t.taxi_targets()[1]
	var cost: float = t.fare(target["pos"])
	c = GS.clean
	await t.ride_taxi(target, cost)
	ok(pl.global_position.distance_to(target["pos"]) < 8.0 and absf(c - GS.clean - cost) < 0.01 and not main.busy_scene, "Taxi bringt dich hin (%.2f €)" % cost)


func part_camera() -> void:
	var f: Node = sys.parts["camera"]
	pl.global_position = main.respawn_point
	await secs(0.3)
	var v: Node = main.world.parked.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.is_inside_tree())[0]
	pl.global_position = v.global_position + Vector3(0, 0.5, 2.6)
	await frames(4)
	main._on_request_enter(v) if main.has_method("_on_request_enter") else pl.request_enter.emit(v)
	await frames(3)
	ok(main.current_vehicle != null, "Im Auto")
	ok(root.get_camera_3d() == f.cam, "Die Kamera fährt")
	var a: Vector3 = f.cam.global_position
	await frames(6)
	ok(f.cam.global_position.distance_to(a) < 3.0, "Kein Sprung")
	await secs(1.0)
	ok(root.get_camera_3d() == main.current_vehicle.cam, "Danach gehört das Bild dem Auto")
	main.current_vehicle.linear_velocity = Vector3.ZERO
	main.exit_vehicle()
	await secs(1.0)
	ok(root.get_camera_3d() == pl.camera, "Nach dem Aussteigen dem Spieler")


func part_sound() -> void:
	var s: Node = sys.parts["sound"]
	pl.global_position = main.respawn_point
	GS.health = 100.0
	main.patrol.reset()                          # die Beamten aus der Kontrolle von vorhin sollen hier niemanden festnehmen
	await secs(1.2)
	main.systems["wanted"].set_level(3)
	main.systems["wanted"].set_heat(88.0)
	await secs(2.6)
	ok(s.music.playing and float(s.music_level[0]) > 0.5 and float(s.music_level[2]) > 0.5, "Drei Sterne: alle Spuren laufen (%s, Stufe %d, spielt %s, am Boden %s)" % [s.music_level, main.systems["wanted"].level, s.music.playing, GS.down])
	main.systems["wanted"].clear("set")
	await secs(2.6)
	ok(not s.music.playing, "Ohne Fahndung ist Ruhe")
	GS.hour = 14.99
	main.day_night.load_from_state()
	s._hour = 14
	await secs(1.4)
	ok(int(s._strokes) > 0 or s._bell.playing, "Um drei schlägt die Glocke")
	calm()
	ok(s.radio_text(1) != "" and s.announce(0), "Das Radio redet")
	s._set_lowpass(500.0)
	var idx := AudioServer.get_bus_index("Effects")
	var k := AudioServer.get_bus_effect_count(idx)
	s._set_lowpass(20500.0)
	ok(AudioServer.get_bus_effect_count(idx) == k - 1, "Der dumpfe Ton geht wieder weg")
	calm()


func part_mission() -> void:
	var m: Node = main.systems["game"]
	var f: Node = sys.parts["first_day"]
	GS.new_game()
	await secs(0.5)
	ok(not m.runner.is_active(), "Am Platz startet die Mission nicht von selbst")
	ok(f.start(), "Erster Tag läuft")
	await frames(3)
	ok(main.tip_step == -1, "Die alten Hinweise schweigen")
	var steps: Array = f.MISSION["steps"]
	var at := func() -> int: return int(m.runner.step_index)
	EV.send("home_left", {})
	await frames(3)
	ok(at.call() == 1, "1 Wohnung verlassen")
	pl.global_position = main.respawn_point
	await frames(12)
	ok(at.call() == 2, "2 am Büdchen")
	EV.send("goods_bought", {"supplier": "hein", "grams": 10, "total": 60.0})
	await frames(3)
	ok(at.call() == 3, "3 Ware gekauft")
	GS.sale_made.emit(80.0, 5, pl.global_position)
	EV.send("sale_made", {"total": 80.0, "grams": 5, "pos": pl.global_position})
	await frames(12)
	ok(at.call() == 4, "4 verkauft")
	sys.parts["touch"].drink()
	await frames(3)
	ok(at.call() == 5, "5 Kölsch getrunken")
	EV.send("transit_boarded", {"kind": "bus", "line": "1", "dest": "x"})
	await frames(3)
	EV.send("transit_left", {})
	await frames(3)
	ok(at.call() == 7, "7 Bahn gefahren")
	EV.send("vehicle_entered", {"vehicle": main.world.parked[0], "source": "parked"})
	await frames(12)
	ok(at.call() == 8, "8 Auto genommen")
	await secs(2.2)
	ok(main.systems["wanted"].level >= 1, "Die Polizei weiß Bescheid")
	await secs(7.0)
	ok(at.call() == 8, "Solange Sterne da sind, geht es nicht weiter")
	main.systems["wanted"].clear("set")
	await secs(2.8)
	ok(at.call() == 9, "9 abgehängt")
	pl.global_position = sys.parts["touch"].taxi_targets()[1]["pos"]
	await frames(12)
	EV.send("home_entered", {})
	await frames(5)
	ok(m.is_done("erster_tag") and not m.runner.is_active(), "Geschafft")
	ok(steps.size() == 11 and not f.start(), "Kein zweites Mal")
	var texts: Array = (main.systems["deal"].orders.threads.get("s:hein", {"msgs": []}) as Dictionary)["msgs"]
	ok(texts.size() >= 3, "Hein hat geschrieben (%d Nachrichten)" % texts.size())
	main.menus.close()


## Was das System selbst kostet: Die Teile laufen hier von Hand, mit der Uhr daneben. Ein laufendes Ereignis ist dabei.
func part_cost() -> void:
	pl.global_position = main.respawn_point
	var h: Node = sys.parts["happenings"]
	h.recent.clear()
	h._wait = 0.5
	var sum := 0.0
	var worst := 0.0
	var by := {}
	for key: String in sys.parts:
		sys.parts[key].set_process(false)
	for i in 900:
		await process_frame
		var one := 0.0
		for key: String in sys.parts:
			var t := Time.get_ticks_usec()
			sys.parts[key]._process(1.0 / 60.0)
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			one += ms
			by[key] = maxf(float(by.get(key, 0.0)), ms)
		sum += one
		worst = maxf(worst, one)
	for key: String in sys.parts:
		sys.parts[key].set_process(true)
	print("    schlimmste Bilder je Teil: ", by)
	ok(sum / 900.0 < 0.3, "Kosten im Mittel %.3f ms je Bild" % (sum / 900.0))
	print("    schlimmstes Bild %.2f ms (hängt von der Last des Rechners ab)" % worst)
	h._wait = 1.0e9
	h.finish("Prüfung")


func part_save() -> void:
	sys.parts["touch"].cigs = 7
	sys.parts["sound"].music_on = false
	var data: Dictionary = JSON.parse_string(JSON.stringify(sys._save()))
	sys._reset()
	sys.parts["touch"].cigs = 0
	sys._load(data)
	ok(sys.parts["touch"].cigs == 7 and not sys.parts["sound"].music_on, "Speichern und Laden")
	sys._load({"touch": null, "sound": 3})
	ok(sys.parts["touch"].cigs == 0, "Kaputter Stand schadet nicht")
