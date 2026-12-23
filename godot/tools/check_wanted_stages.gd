extends SceneTree
## Prüft die Lagestufen der Polizei (Auftrag 65, Themen 6 bis 8): Tabelle, Obergrenze je Stern, Abfahren bei sinkender Lage, gefallene
## Beamte machen es schlimmer und werden in Wellen ersetzt, Tote und Wracks verschwinden sofort von beiden Karten, alte Spielstände.
##   godot --headless --fixed-fps 60 --path godot --script tools/check_wanted_stages.gd      (Teile: -- --only=tafel,deckel,ersatz,karte,stand)
## Den Verlauf über die Zeit zeigt `tools/measure_wanted.gd`.

const GUIDE := [0, 1, 2, 4, 6, 9]        # Richtwert aus dem Auftrag: so viele Einsatzwagen höchstens je Stern

var failures := 0
var checks := 0
var main: Node
var tr: Node
var w: Node
var gs: Node
var ev: Node
var WB
var MM                                    # erst zur Laufzeit: Diese Skripte kennen Autoloads, das Prüfskript beim Laden nicht
var only := ""


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func part(n: String) -> bool:
	return only == "" or n in only.split(",")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	WB = load("res://scripts/wanted/wanted_balance.gd")
	MM = load("res://scripts/game/minimap.gd")
	gs.save_path = "user://check_wanted_stages_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
	if part("tafel"):
		_table()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "game,traffic,crime,wanted", "nocustomers": "1", "hour": "12", "new": "1", "seed": "7"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	ok(main.game_ready, "Spiel ist bereit")
	tr = main.systems.get("traffic")
	w = main.systems.get("wanted")
	await wait(1.0)
	if part("deckel"):
		await _cap()
	if part("ersatz"):
		await _replace()
	if part("karte"):
		await _maps()
	if part("stand"):
		await _saves()
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Spielzeit vergehen lassen; der Spieler bleibt gesund und wird nicht festgenommen. `each` läuft einmal je Sekunde.
func wait(seconds: float, each := Callable()) -> void:
	for i in int(seconds * 60.0):
		gs.health = 100.0
		main.patrol.arrest_pending = true
		if each.is_valid() and i % 60 == 0:
			each.call()
		await physics_frame


func calm() -> void:
	w._reset()
	main.patrol.reset()
	for v in tr.emergency_vehicles():
		tr.sim.remove_vehicle(v, "test")
	tr.call("_handle_events")
	gs.set_attention(0.0)
	w.seen_override = -1
	await wait(0.2)


func duty() -> int:
	return w._on_duty() + w._rescue_near()


# ====================================================================================================== Tabelle

func _table() -> void:
	print("== Tabelle der Lagestufen")
	var st: Array = WB.STAGES
	var rising := true
	var stars := true
	var guide := true
	var maxima := true
	var worse := true
	var top := [0, 0, 0, 0, 0, 0]
	for i in st.size():
		var s: Dictionary = st[i]
		var star := 0
		for at in WB.STAR_AT:
			if float(s["from"]) >= float(at):
				star += 1
		stars = stars and star == int(s["star"])
		guide = guide and int(s["cars"]) <= GUIDE[star]
		maxima = maxima and int(s["blocks"]) <= int(WB.BLOCKS_BY_LEVEL[star]) and int(s["teams"]) <= int(WB.TEAMS_BY_LEVEL[star]) and int(s["cars"]) <= int(WB.CARS_MAX)
		maxima = maxima and int(s["cars"]) - int(s["blocks"]) <= int(WB.CARS_BY_LEVEL[star]) and int(s["officers"]) <= int(WB.TEAM_LIMIT)
		top[star] = maxi(top[star], int(s["cars"]))
		if i > 0:
			rising = rising and float(s["from"]) > float(st[i - 1]["from"])
			worse = worse and int(s["cars"]) >= int(st[i - 1]["cars"]) and float(s["pause"]) <= float(st[i - 1]["pause"])
	ok(st.size() >= 12 and rising, "%d Lagestufen, die Schwellen steigen" % st.size())
	ok(stars, "die Sterne in der Tabelle passen zu STAR_AT")
	ok(guide, "keine Stufe über dem Richtwert (größte Zahl je Stern: %s)" % str(top))
	ok(maxima, "Sperren, Mannschaftswagen, Streifen und Beamte bleiben unter den Größtwerten je Stern")
	ok(worse, "jede Stufe schickt mindestens so viele Wagen und braucht höchstens so lange Pausen wie die davor")


# ====================================================================================================== Obergrenze und Abfahren

func _cap() -> void:
	print("== Obergrenze je Stern, erst hinauf, dann hinunter")
	await calm()
	for star in [1, 2, 4]:
		var heat: float = float(WB.STAR_AT[star]) - 1.0       # oben in diesem Stern: am meisten Wagen
		var most := [0, 0]
		await wait(24.0, func() -> void:
			w.set_heat(heat)
			w._last_seen_t = w._clock
			most[0] = maxi(most[0], duty())
			most[1] = w.level)
		ok(most[1] == star and most[0] >= 1 and most[0] <= GUIDE[star], "%d Sterne: höchstens %d Einsatzwagen im Einsatz (erlaubt %d)" % [star, most[0], GUIDE[star]])
	# Die Lage sinkt, du bleibst da: Überzählige fahren ab (vorher standen bei 2 Sternen elf Wagen)
	var before := duty()
	for star in [2, 1]:
		var heat: float = float(WB.STAR_AT[star]) - 1.0
		await wait(18.0, func() -> void:
			w.set_heat(heat)
			w._last_seen_t = w._clock)
		ok(duty() <= GUIDE[star], "gesunken auf %d Sterne: noch %d im Einsatz (vorher %d, erlaubt %d)" % [star, duty(), before, GUIDE[star]])


# ====================================================================================================== Ersatz

func _down(o: Node3D) -> void:
	var at: Vector3 = o.global_position + Vector3(0, 1.3, 0)
	o.take_shot(Vector3.FORWARD, 900.0, at + Vector3(0, 0, 4), at)


func _replace() -> void:
	print("== Gefallene Beamte machen es schlimmer und werden ersetzt")
	await calm()
	w.set_level(2)
	var o: Node3D = main.patrol.officers[0]
	main.player.global_position = NavPoints.closest(main.patrol.nav_map, o.global_position + Vector3(8, 0, 0)) + Vector3(0, 0.3, 0)
	await wait(1.0)
	var was: int = w.stage
	_down(o)
	await wait(1.0)
	ok(w.stage > was and w.level >= 4, "ein Beamter fällt: Lagestufe %d statt %d (%d Sterne)" % [w.stage, was, w.level])
	ok(not main.patrol.all_cops().has(o), "er zählt nicht mehr zu den Beamten im Einsatz")
	# Alle Wagen verlieren ihre Leute: Nach der Atempause kommt eine neue Welle
	var hot := func() -> void:
		w.set_heat(float(WB.STAR_AT[3]) + 4.0)
		w._last_seen_t = w._clock
	await wait(25.0, hot)
	var lost := 0
	for u in w.units:
		if String(u["role"]) == "patrol" and String(u["state"]) == "arrived":
			for c in (u["officers"] as Array).duplicate():
				if is_instance_valid(c) and not main.patrol.is_fallen(c):
					_down(c)
			u["exits"] = []
			u["veh"].crew = 0
			lost += 1
	ok(lost >= 1, "%d Wagen am Ort verlieren ihre Leute" % lost)
	await wait(1.0, hot)
	var empty := 0
	for u in w.units:
		if String(u["state"]) == "empty":
			empty += 1
	ok(empty >= lost, "ihre Wagen gelten als leer und zählen nicht mehr (%d)" % empty)
	var waves: int = w.stats["waves"]
	var sent: int = w.stats["cars_sent"]
	await wait(5.0, hot)
	ok(int(w.stats["waves"]) == waves, "erst eine Atempause, kein sofortiger Ersatz")
	await wait(25.0, hot)
	ok(int(w.stats["waves"]) > waves and int(w.stats["cars_sent"]) > sent, "dann kommt Ersatz (%d Wellen, %d Wagen)" % [int(w.stats["waves"]) - waves, int(w.stats["cars_sent"]) - sent])
	# Ungesehen kommt keiner nach: Man kann entkommen
	await calm()
	w.seen_override = 0
	w.set_level(4)
	w._wave_left = 0
	w._last_seen_t = w._clock - 100.0
	waves = w.stats["waves"]
	await wait(24.0, func() -> void: w._last_seen_t = w._clock - 100.0)
	ok(int(w.stats["waves"]) == waves, "wer nicht mehr gesehen wird, bekommt keine neue Welle")


# ====================================================================================================== Karten

func _maps() -> void:
	print("== Karten: Tote und Zerstörtes verschwinden sofort")
	await calm()
	var markers: Node = main.systems["game"].markers
	var o: Node3D = main.patrol.officers[1]
	ok(MM.shown_officers(self).has(o), "ein Beamter auf den Beinen steht auf der Karte")
	_down(o)
	await physics_frame
	ok(not MM.shown_officers(self).has(o), "gefallen: ein Bild später nicht mehr")
	# Kunden und Kontakte mit Marker
	var ped: Node3D = null
	for p in get_nodes_in_group("pedestrians"):
		if p.role == "civil" and p.on_feet() and not p.is_protected():
			ped = p
			break
	ev.send("marker_add", {"id": "test:kunde", "node": ped, "label": "Kunde", "kind": "contact"})
	await physics_frame
	ok(_has(markers, "test:kunde"), "ein lebender Kontakt hat seinen Marker")
	_down(ped)
	await physics_frame
	ok(ped.dead and not _has(markers, "test:kunde"), "tot: der Marker ist weg, auf beiden Karten")
	ev.send("marker_remove", {"id": "test:kunde"})
	# Streifenwagen
	w.set_level(3)
	var u: Dictionary = {}
	for i in 10:
		u = w.dispatch_patrol_car(main.player_pos())
		if not u.is_empty():
			break
		await wait(1.0)
	ok(not u.is_empty(), "ein Wagen fährt los")
	if u.is_empty():
		return
	var id := String(u["marker"])
	await physics_frame
	ok(_has(markers, id), "er steht auf der Karte")
	u["veh"].state = "wreck"
	u["veh"].hazard = true
	await physics_frame
	await physics_frame
	ok(not _has(markers, id) and not w._is_on_duty(u), "zerstört: weg von der Karte und nicht mehr im Einsatz")


func _has(markers: Node, id: String) -> bool:
	for m in markers.all():
		if String(m["id"]) == id:
			return true
	return false


# ====================================================================================================== Spielstände

func _saves() -> void:
	print("== Alte Spielstände")
	await calm()
	var same := true
	for h in [0.0, 23.9, 24.0, 50.0, 70.0, 95.0, 120.0, 160.0]:
		var want := 0
		for at in [24.0, 46.0, 68.0, 92.0, 118.0]:       # die Schwellen vor Auftrag 65
			if h >= at:
				want += 1
		w._load({"heat": h, "last_known": [1.0, 0.0, 2.0], "description": {}, "stats": {"arrests": 2}})
		same = same and w.level == want and w.stage == w.stage_for(h) and int(w.stats["arrests"]) == 2
	ok(same, "Stände ohne Lagestufe laden mit denselben Sternen")
	w._load({})
	ok(w.level == 0 and w.stage == 0, "ein leerer Abschnitt lädt ohne Fahndung")
	w.set_heat(150.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(w._save()))
	w.set_heat(0.0)
	w._load(d)
	ok(w.level == 5 and is_equal_approx(w.heat, 150.0), "speichern und laden behält die Lage")
	await calm()
