extends SceneTree
## Prüfung von Auftrag 69 E (docs/hausleben.md). Ohne Bild, in Teilen (sie dürfen nebeneinander laufen):
##   godot --headless --path godot --fixed-fps 60 --script tools/check_hausleben.gd -- [--nur=markisen,gitter,helfer,auslagen,fenster,balkone,technik,tueren]

var fails := 0
var checks := 0
var main: Node
var gs: Node
var ev: Node
var sys: Node
var got := {}


func ok(v: bool, what: String) -> void:
	checks += 1
	if not v:
		fails += 1
	print(("  ok   " if v else "  FEHLT ") + what)


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Wartet auf etwas, das ein Hilfsfaden baut: in echter Zeit, höchstens `sec` Sekunden.
func until(test: Callable, sec := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await process_frame
	return test.call()


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6)
	gs = root.get_node("GameState")
	ev = root.get_node("Events")
	gs.save_path = "user://check_hausleben_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "hausleben,shops,life,details,obstacles", "new": "1", "hour": "12", "nocustomers": "1", "wetter": "clear"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["hausleben"]
	main.day_night.running = false
	gs.weekday = 1
	weather("clear")
	for part: String in ["markisen", "gitter", "helfer", "auslagen", "fenster", "balkone", "technik", "tueren"]:
		if (only == "" or only.split(",").has(part)) and sys.parts.has(part) and has_method("_" + part):
			print(part)
			await call("_" + part, sys.parts[part])
	for k: String in sys.cost:
		print("  Kosten %s: %.0f µs im Mittel, höchstens %.0f µs" % [k, sys.cost[k], sys.peak[k]])
	print("hausleben: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func hour(h: float) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	gs.hour = h


func weather(state: String) -> void:
	var life: Node = main.systems.get("life")
	life.set_weather(state)
	life.model.snap()
	var v: Dictionary = life.model.values
	sys._on_weather({"rain": v["rain"], "wind": v["wind"], "cloud": v["cloud"], "storm": v["storm"]})


func put(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO


func _markisen(part: Node) -> void:
	ok(part.list.size() > 90, "%d Markisen gelesen" % part.list.size())
	hour(12.0)
	await frames(3)
	var out: int = part.list.filter(func(m: Object) -> bool: return m.out == 1.0).size()
	ok(out > 70, "Mittags bei Sonne sind %d draußen" % out)
	hour(4.0)
	await frames(3)
	ok(part.list.filter(func(m: Object) -> bool: return m.out > 0.0).is_empty(), "Nachts sind alle eingerollt")
	hour(12.0)
	await frames(3)
	var m: Object = part.list.filter(func(o: Object) -> bool: return not o.crank and o.kind == "schmuck")[0]
	put(m.xf * Vector3(0, 0.3, 4.0))
	ok(await until(func() -> bool: return m.node != null), "Nah steht das volle Modell")
	ok(part._close.size() <= 14, "Höchstens 14 volle Modelle (%d)" % part._close.size())
	var fronts: Node = get_first_node_in_group("shop_fronts")
	var cell: Dictionary = fronts.cells[m.cell]
	ok(await until(func() -> bool: return cell["node"] != null), "Zelle der Ladenfront geladen")
	var pos: PackedByteArray = RenderingServer.mesh_get_surface(cell["node"].mesh.get_rid(), 0)["vertex_data"]
	if not pos.is_empty():
		ok(pos.decode_u32(int(m.near_runs[0][0]) * 8) == 0, "Die feste Markise ist aus der Front verschwunden")
	await frames(60 * 26)                       # Frist der letzten Entscheidung
	weather("shower")
	await frames(60)
	ok(m.goal == 0.0 and m.speed < 0.0 and m.out > 0.5, "Regen: Sie fährt ein, nicht auf einen Schlag (%.2f)" % m.out)
	await frames(60 * 14)
	ok(m.out == 0.0 and m.swing_v == 0.0 or absf(m.swing) < 0.05, "Nach 15 s ist sie eingerollt")
	var keep: Array = part.list.filter(func(o: Object) -> bool: return o.kind == "restaurant" and o.goal == 1.0)
	ok(keep.size() > 15, "Über %d Restaurants bleibt sie im Regen draußen" % keep.size())
	var k: Object = keep[0]
	put(k.xf * Vector3(0, 0.3, 1.0))
	await until(func() -> bool: return k.node != null)
	await frames(60 * 12)
	ok(k.water > 0.02, "Auf dem Tuch sammelt sich Wasser (%.2f)" % k.water)
	var life: Node = main.systems["life"]
	ok(not life.rain_fx.roofs.is_empty() and k.covers(main.player.global_position), "Darunter fällt kein Regen (%d Dächer gemeldet)" % life.rain_fx.roofs.size())
	k.water = 0.7
	k.out = 1.0
	k.hold = 0.0
	ev.on("got_wet", func(_d: Dictionary) -> void: got["wet"] = true)
	put(k.xf * Vector3(0, 0.3, 1.55))
	weather("storm")
	await frames(60 * 6)
	ok(k.goal == 0.0 and k.out < 0.8, "Bei Sturm holt jeder sie ein")
	ok(got.has("wet"), "Wer unter der Kante steht, bekommt den Guss ab")
	weather("clear")
	hour(12.0)
	for o: Object in part.list:
		o.hold = 0.0
	part.settle()
	var c: Object = part.list.filter(func(o: Object) -> bool: return o.crank)[0]
	put(c.xf * Vector3(c.b - 0.1, 0.3, 1.5))
	await until(func() -> bool: return c.node != null)
	main.player.active = true
	part.crank_use(c)
	await frames(60 * 4)
	ok(c.out < 0.9 and c.out > 0.4, "Der Spieler kurbelt sie ein (%.2f nach 4 s)" % c.out)
	put(c.xf * Vector3(c.b - 0.1, 0.3, 9.0))
	await frames(60)
	var half: float = c.out
	await frames(60 * 2)
	ok(c.out == half and half > 0.3, "Weggehen: Sie bleibt halb draußen stehen (%.2f)" % half)
	var keep_state: Dictionary = part.save()
	ok(keep_state.has(c.key), "Was der Spieler verstellt, steht im Spielstand")
	var mid: Vector3 = c.rail_point(0.5) - c.xf.basis.z * 0.3
	ev.send("weapon_fired", {"pos": mid + Vector3(0, -1.2, 0), "dir": Vector3.UP, "weapon": "pistol", "by": "player", "loudness": 1.0, "silent": false})
	ok(c.holes.size() == 1, "Ein Schuss hinterlässt ein Loch im Tuch")
	part.clear()
	ok(c.holes.is_empty() and c.force < 0.0 and part.save().is_empty(), "Neues Spiel: alles wieder auf Anfang")
	part.load_state(keep_state)
	ok(c.force >= 0.0, "Laden: die verstellte Markise ist wieder da")
	part.clear()


func _gitter(part: Node) -> void:
	hour(12.0)
	var front: Node = part._front
	ok(front != null and front.mover == part, "Die Ladenfront gibt ihre Gitter ab")
	var e: Dictionary = front._list.filter(func(q: Dictionary) -> bool: return q["kind_def"].get("open_on_holiday", false) == false and not part._sys.open_at(q["kind_def"], 10.0))[0]
	put((e["pos"] as Vector3) + Vector3(0, 0.3, 0) + Vector3(3, 0, 3))
	hour(12.0)
	await frames(40)
	var s: Dictionary = part.states[e["key"]]
	ok(s["open"] == 1.0 and front.part_of(e["key"], "gate") == null, "Offen: kein Gitter")
	var h := 12.0
	while part._sys.open_at(e["kind_def"], h - 12.0) and h < 26.0:
		h += 0.02
	hour(h - 0.4)
	await frames(40)
	hour(h - 0.22)
	await frames(40)
	hour(h - 0.02)
	await frames(60 * 12)
	print("  schließt um ", snappedf(h, 0.01), ", Stand davor ", s["open"])
	hour(h + 0.02)
	var seen: Array = []
	for i in 60 * 22:
		await process_frame
		if i % 60 == 0:
			seen.append(snappedf(s["open"], 0.01))
	ok(s["open"] == 0.0 and front.part_of(e["key"], "gate") != null, "Nach Ladenschluss ist es unten")
	ok(seen.filter(func(v: float) -> bool: return v > 0.0 and v < 1.0).size() >= 2, "Es fährt sichtbar herunter %s" % str(seen.slice(0, 8)))
	var node: MeshInstance3D = s["node"]
	ok(node.material_override == part._mat and part._mat.shader.code.contains("gitter.x"), "Eigener Shader hängt daran")
	var mid := node.global_transform * Vector3(node.get_aabb().get_center().x, 1.0, 0.24)
	var out := node.global_basis.z
	ev.send("weapon_fired", {"pos": mid + out * 5.0, "dir": -out, "weapon": "pistol", "by": "player"})
	ok(float(s["shake"]) > 0.005, "Ein Schuss lässt das Blech scheppern")
	await frames(120)
	ok(float(s["shake"]) < 0.001 and part.moving.is_empty(), "und es beruhigt sich wieder")
	s["open"] = 1.0
	s["goal"] = 0.0
	part.moving.append(s)
	put(node.global_transform * Vector3(node.get_aabb().get_center().x, 0.3, 0.5))
	main.player.global_position = node.global_transform * Vector3(node.get_aabb().get_center().x, 0.15, 0.3)
	var was: int = part.stats["blocked"]
	await frames(20)
	ok(part.stats["blocked"] > was, "Steht jemand darunter, wartet es")
