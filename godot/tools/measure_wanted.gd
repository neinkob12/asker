extends SceneTree
## Misst den Verlauf einer Fahndung (Auftrag 65, Thema 6 bis 8): je Sekunde Lagestufe, Sterne, Wagen und Beamte, als Tabelle.
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_wanted.gd -- --szenario=toter [--sekunden=150] [--jede=10] [--csv=/abs/datei]
## Szenarien: `diebstahl` (Ladendiebstahl), `schuss`, `toter`, `beamter` (ein toter Beamter), `kampf` (alle fünf Sekunden fällt einer, fünf
## Minuten), `flucht` (30 s Kampf, dann mit 14 m/s weg und verstecken), `abklingen` (ein Toter, ab 35 s sinkt der Wert von Hand
## von 90 um 0,6 je Sekunde, du bleibst am Ort), `zwei` (Lage von Hand auf 2 Sterne, alle 30 s ein Schuss). Nur messen, keine Urteile: Die stehen in `check_wanted_stages`.
## Die Taten laufen über dieselben Ereignisse und Treffer wie im Spiel; der Spieler bleibt am Leben und wird nicht festgenommen.
##   Wagen: `nah` Einsatzwagen der Polizei mit Besatzung oder in Fahrt bis 120 m (auch auf dem Heimweg), `alle` dasselbe mit Rettung
##   und Feuerwehr (daran misst sich der Richtwert), `dienst` bestellte Streifen,
##   `sperre` Straßensperren, `zug` Mannschaftswagen darunter, `heim` auf dem Heimweg, `leer` verlassen oder Wrack, `rett` Rettung und Feuerwehr.

const NEAR := 120.0
const SECONDS := {"diebstahl": 90, "schuss": 90, "toter": 150, "beamter": 150, "kampf": 300, "flucht": 240, "abklingen": 150, "zwei": 120}
const AWAY := [Vector3(-45, 0, -150), Vector3(-453, 0, -262), Vector3(-473, 0, 210)]

var main: Node
var gs: Node
var ev: Node
var w: Node
var opts := {}
var scene := "toter"
var killed_cops := 0
var _way := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	scene = String(opts.get("szenario", "toter"))
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://measure_wanted_%s.json" % scene
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": "15", "wetter": "klar", "nocustomers": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	w = main.systems["wanted"]
	for i in 240:
		await physics_frame
	await _run()
	quit(0)


func _player() -> Node3D:
	return main.player


func _run() -> void:
	var seconds := int(opts.get("sekunden", SECONDS.get(scene, 120)))
	var every := int(opts.get("jede", "10"))
	var head := ["s", "lage", "wert", "sterne", "nah", "alle", "dienst", "sperre", "zug", "heim", "leer", "rett", "beamte", "tot", "karte", "gesehen"]
	print("Szenario %s" % scene)
	print(" ".join(head.map(func(h: String) -> String: return h.lpad(7))))
	var csv: FileAccess = FileAccess.open(String(opts["csv"]), FileAccess.WRITE) if opts.has("csv") else null
	if csv != null:
		csv.store_line(";".join(head))
	gs.died.connect(func() -> void: print("%s: Spieler am Boden (%s)" % [scene, _pos()]))      # sonst gibt er irgendwann von selbst auf
	gs.gave_up.connect(func(_l: float, _h: float) -> void: print("%s: aufgegeben, ab hier zählt der Lauf nicht mehr" % scene))
	gs.arrested.connect(func(_g: int, _m: float) -> void: print("%s: festgenommen, ab hier zählt der Lauf nicht mehr" % scene))
	var worst := {}                              # Sterne -> [größte Zahl naher Wagen, Sekunde, Sekunden mit mehr als erlaubt]
	for s in seconds:
		_act(s)
		for i in 60:
			gs.health = 100.0
			main.patrol.arrest_pending = true
			if scene == "flucht" and s >= 30:
				_flee_step()
			if scene == "abklingen" and s >= 35:
				w.heat = 90.0 - (s - 35) * 0.6      # überall gleich: von 3 Sternen langsam abwärts
				gs.attention = 20.0
			await physics_frame
		var row := facts(s)
		var lv := int(row[3])
		if not worst.has(lv):
			worst[lv] = [0, 0, 0, 0, 0]
		worst[lv][3] += 1
		if int(row[4]) > int(worst[lv][0]):
			worst[lv][0] = row[4]
			worst[lv][1] = s
		worst[lv][4] = maxi(int(worst[lv][4]), int(row[5]))
		if int(row[5]) > [0, 1, 2, 4, 6, 9][lv]:
			worst[lv][2] += 1
		if csv != null:
			csv.store_line(";".join(row.map(func(v: Variant) -> String: return str(v))))
		if s % every == 0 or s == seconds - 1:
			print(" ".join(row.map(func(v: Variant) -> String: return str(v).lpad(7))))
	var keys := worst.keys()
	keys.sort()
	for lv in keys:
		print("%s: %d Sterne: %d s, höchstens %d Polizeiwagen nah (bei %d s), mit Rettung %d, %d s über dem Richtwert" % [scene, lv, worst[lv][3], worst[lv][0], worst[lv][1], worst[lv][4], worst[lv][2]])
	print("%s: %d Wagen geschickt, %d Sperren, %d Beamte ausgestiegen, %d Beamte getötet, höchste Stufe %d, %s Wellen" % [scene, w.stats["cars_sent"], w.stats["blocks"],
			w.stats["officers_out"], killed_cops, w.stats["level_max"], w.stats.get("waves", "-")])


## Eine Zeile der Tabelle.
func facts(s: int) -> Array:
	var pl: Vector3 = main.player_pos()
	var by := {}
	for u in w.units:
		by[u["veh"]] = u
	var n := {"nah": 0, "alle": 0, "dienst": 0, "sperre": 0, "zug": 0, "heim": 0, "leer": 0, "rett": 0}
	for v in main.systems["traffic"].emergency_vehicles():
		var close: bool = Vector2(v.pos.x - pl.x, v.pos.y - pl.z).length() <= NEAR
		if v.kind != "police":
			n["rett"] += 1
			if close and not v.hazard:
				n["alle"] += 1
			continue
		var u: Dictionary = by.get(v, {})
		var st := String(u.get("state", ""))
		var gone: bool = st == "empty" or v.hazard
		if gone:
			n["leer"] += 1
			continue
		if close:
			n["nah"] += 1
			n["alle"] += 1
		if st == "leaving" or st == "boarding":
			n["heim"] += 1
		elif String(u.get("role", "")) == "block":
			n["sperre"] += 1
		elif not u.is_empty():
			n["dienst"] += 1
			if bool(u.get("team", false)):
				n["zug"] += 1
	var up := 0
	var down := 0
	for o in main.patrol.all_cops():
		if main.patrol._active(o):
			up += 1
		elif o.dead or o.stay_down:
			down += 1
	return [s, w.get("stage") if w.get("stage") != null else "-", snappedf(w.heat, 0.1), w.level, n["nah"], n["alle"], n["dienst"], n["sperre"], n["zug"], n["heim"], n["leer"],
			n["rett"], up, down, _on_map(), 1 if main.patrol.last_seen else 0]


## So viele Tote, Bewusstlose, Wracks und verlassene Wagen zeigt die Karte noch (soll 0 sein).
func _on_map() -> int:
	var n := 0
	var mm: Node = main.systems["game"].get("minimap")
	var list: Array = mm.call("shown_officers", self) if mm != null and mm.has_method("shown_officers") else get_nodes_in_group("officers")
	for o in list:
		if not main.patrol._active(o) and (o.dead or o.stay_down):
			n += 1
	var ids := {}
	for m in main.systems["game"].markers.all():
		ids[m["id"]] = true
	for u in w.units:
		if u.has("marker") and ids.has(u["marker"]) and (String(u["state"]) == "empty" or u["veh"].hazard):
			n += 1
	return n


# ---------------------------------------------------------------------------------------------------- Taten

func _act(s: int) -> void:
	match scene:
		"diebstahl":
			if s == 2:
				ev.send("crime", {"kind": "theft", "pos": _pos(), "severity": 20})
		"schuss":
			if s == 2:
				_shot()
		"toter":
			if s == 2:
				_kill(_nearest("civil"))
		"abklingen":
			if s == 2:
				_kill(_nearest("civil"))
		"zwei":
			if s == 2:
				w.set_level(2)
			if s > 2 and s % 30 == 20:
				_shot()
		"beamter":
			if s == 2:
				_to_cop()
			if s == 4:
				_kill(_nearest("officer"))
		"kampf":
			if s == 2:
				_to_cop()
			if s >= 4 and s % 5 == 4:
				_kill(_nearest("officer", 60.0))
		"flucht":
			if s == 2:
				_to_cop()
			if s >= 4 and s < 30 and s % 8 == 4:
				_kill(_nearest("officer", 60.0))


func _pos() -> Vector3:
	return _player().global_position


func _shot() -> void:
	ev.send("weapon_fired", {"pos": _pos(), "dir": Vector3.FORWARD, "weapon": "pistol", "by": "player", "loudness": 60.0, "silent": false})
	ev.send("crime", {"kind": "shot", "pos": _pos(), "severity": 40})


func _nearest(role: String, reach := 90.0) -> Node:
	var best: Node = null
	var best_d := reach
	for n in get_nodes_in_group("officers" if role == "officer" else "pedestrians"):
		if n.role != role or n.dead or n.stay_down or not n.on_feet() or n.is_protected():
			continue
		var d: float = n.global_position.distance_to(_pos())
		if d < best_d:
			best_d = d
			best = n
	return best


## Der Spieler steht zehn Meter vor der Streife.
func _to_cop() -> void:
	var o: Node3D = main.patrol.officers[0]
	_player().global_position = NavPoints.closest(main.patrol.nav_map, o.global_position + Vector3(10, 0, 0)) + Vector3(0, 0.3, 0)


func _kill(ped: Node) -> void:
	_shot()
	if ped == null:
		return
	var at: Vector3 = ped.global_position + Vector3(0, 1.3, 0)
	var r: Dictionary = ped.take_shot((at - _pos()).normalized(), 900.0, _pos(), at)
	if bool(r["killed"]):
		if ped.role == "officer":
			killed_cops += 1
		ev.send("crime", {"kind": "kill", "pos": ped.global_position, "severity": 100})


func _flee_step() -> void:
	if _way >= AWAY.size():
		return
	var pl := _player()
	pl.set_physics_process(false)
	var to: Vector3 = AWAY[_way]
	var d := Vector3(to.x - pl.global_position.x, 0, to.z - pl.global_position.z)
	if d.length() < 1.0:
		_way += 1
		return
	pl.global_position += d.normalized() * minf(14.0 / 60.0, d.length())
