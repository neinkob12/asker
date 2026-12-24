extends SceneTree
## Prüft das Kleinleben (Auftrag 56):  godot --headless --path godot --script tools/check_finds.gd
## Verteilung (ganze Karte, mehrere Tage): auf dem Boden, nicht in Wänden, Türen, Gleisen, auf der Fahrbahn; Mengen; fester Zufall.
## Danach im Spiel: Zellen, Aufheben, Geld, Pfand, Geldbörse, Tritte, Tageswechsel, Speichern, Testmenü, Lauf ohne das System.
## `-- --zahlen=1` druckt zusätzlich die Mengen je Ding. Exit-Code 1 bei Fehlern.

const B := preload("res://scripts/finds/finds_balance.gd")

var main: Node
var GS: Node
var EV: Node
var sys: Node
var M: GDScript                          # erst zur Laufzeit laden: beim Übersetzen kennt ein `--script`-Lauf die Autoloads nicht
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
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	await frames(3)
	sys = main.systems.get("finds")


func _initialize() -> void:
	GS = root.get_node("GameState")
	M = load("res://scripts/finds/finds_models.gd")
	EV = root.get_node("Events")
	GS.save_path = "user://check_finds_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	await new_main({"systems": "finds,cheats,shops", "nocustomers": "1", "nopatrol": "1", "new": "1"})
	ok(sys != null, "System finds ist geladen")
	if sys != null:
		sys.finish_setup()
		part_plan()
		await part_cells()
		await part_pick()
		await part_rewards()
		await part_bodies()
		part_bag()
		await part_bins()
		await part_day()
		await part_save()
		part_cheats()
	main.queue_free()
	await frames(4)
	print("Ohne das System")
	await new_main({"systems": "shops,cheats", "nocustomers": "1", "nopatrol": "1", "new": "1"})
	ok(main.game_ready and sys == null, "das Spiel läuft ohne finds")
	EV.send("shop_menu", {"shop": null, "kind": "kiosk", "add": func(_t: String, _c: Callable) -> void: pass})
	main.queue_free()
	await frames(4)
	GS.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------------------------------------------- Verteilung

func part_plan() -> void:
	print("Verteilung")
	var g = sys.ground
	var plan = sys.plan
	var n := ceili(g.bounds / B.CELL)
	var curb := 0
	for c in g.curbs:
		curb += (g.curbs[c] as Array).size()
	ok(curb > 2000, "Bordstein-Punkte aus dem Boden gelesen (%d)" % curb)
	var wall := 0
	for c in g.walls:
		wall += (g.walls[c] as Array).size()
	ok(wall > 2000, "Punkte an Hauskanten (%d an %d Kanten)" % [wall, g.edges.size()])
	var per := {}
	var bad := {"luft": 0, "haus": 0, "gleis": 0, "tuer": 0, "fahrbahn": 0, "fund_haus": 0, "fund_strasse": 0}
	var where := {}
	var total := 0
	var cents := 0
	var loot := {}
	var worst := 0
	var days := 5
	var t0 := Time.get_ticks_msec()
	var cells := 0
	for day in days:
		for x in range(-n, n):
			for z in range(-n, n):
				var res = plan.cell(Vector2i(x, z), day, day)
				cells += 1
				var tris := 0
				for it in res["items"]:
					var key: String = it[0]
					var xf: Transform3D = it[1]
					var p := xf.origin
					total += 1
					per[key] = int(per.get(key, 0)) + 1
					tris += floori((M.parts[key]["pos"] as PackedVector3Array).size() / 3.0)
					if key.begins_with("w_"):
						continue
					var h: Array = g.ground(p.x, p.z)
					var over := p.y - float(h[0])
					var why := ""
					if over < -0.001 or over > (0.35 if key.begins_with("sack") else (0.1 if key == "escooter" else 0.03)):
						why = "luft"
					elif g.inside(p.x, p.z):
						why = "haus"
					elif g.track_near(p.x, p.z, 1.5) or String(h[1]) in ["trackbed", "rail", "groove"]:
						why = "gleis"
					elif not key.begins_with("d_") and g.door_near(p.x, p.z, 0.7):
						why = "tuer"
					elif String(h[1]) in ["asphalt", "marking"]:
						var lane := false          # Rinne und Parkstreifen: höchstens einen halben Meter neben dem Bordstein
						for a in 12:
							if g.height(p.x + cos(a * TAU / 12.0) * 0.55, p.z + sin(a * TAU / 12.0) * 0.55) > 0.1:
								lane = true
						if not lane:
							why = "fahrbahn"
					if why != "":
						bad[why] += 1
						where[why] = "%s bei %s" % [key, p]
				worst = maxi(worst, tris)
				for f in res["loot"]:
					var p: Vector3 = f["pos"]
					loot[f["kind"]] = int(loot.get(f["kind"], 0)) + 1
					if f["kind"] != "wallet":
						cents += int(f["cent"])
					if g.inside(p.x, p.z):
						bad["fund_haus"] += 1
					if g.ground(p.x, p.z)[1] in ["asphalt", "marking", "trackbed", "rail", "groove"]:
						bad["fund_strasse"] += 1
	print("  %d Dinge in %d Zellen (%.1f ms je Zelle), schwerste Zelle %d Dreiecke" % [total, cells, float(Time.get_ticks_msec() - t0) / cells, worst])
	ok(bad["luft"] == 0, "alles liegt auf dem Boden (%d Ausreißer %s)" % [bad["luft"], where.get("luft", "")])
	ok(bad["haus"] == 0, "nichts steckt in einem Haus (%d %s)" % [bad["haus"], where.get("haus", "")])
	ok(bad["gleis"] == 0, "nichts liegt im Gleis (%d %s)" % [bad["gleis"], where.get("gleis", "")])
	ok(bad["tuer"] == 0, "nichts versperrt eine Tür (%d %s)" % [bad["tuer"], where.get("tuer", "")])
	ok(bad["fahrbahn"] == 0, "nichts liegt mitten auf der Fahrbahn (%d %s)" % [bad["fahrbahn"], where.get("fahrbahn", "")])
	ok(bad["fund_haus"] == 0 and bad["fund_strasse"] == 0, "Funde liegen nie im Haus oder auf der Fahrbahn")
	for key in ["sack_black0", "sack_yellow0", "carton", "butts0", "bottle_brown_stand", "can0_stand", "cup_lie", "d_leaves0", "d_gum", "w_poster0", "w_sticker0", "w_tag5",
			"container_blue", "bike_black", "bike_rent", "escooter", "chalkboard", "chairs_red", "parasol_shut", "switchbox", "kranz", "free_box", "cart", "dogbowl"]:
		ok(per.has(key), "es gibt %s (%d in %d Tagen)" % [key, int(per.get(key, 0)), days])
	var coins := float(loot.get("coin", 0)) / days
	var euros := cents / 100.0 / days
	print("  Funde je Tag: %s, zusammen %.0f €" % [str(loot.keys().map(func(k: String) -> String: return "%s %.1f" % [k, float(loot[k]) / days])), euros])
	ok(coins > 15.0 and coins < 120.0, "Münzen je Tag im Rahmen (%.0f)" % coins)
	ok(euros > 15.0 and euros < 130.0, "alles zusammen ist Taschengeld (%.0f € je Tag auf der ganzen Karte)" % euros)
	ok(float(loot.get("wallet", 0)) / days <= 2.0, "Geldbörsen sind selten")
	var a = plan.cell(Vector2i(0, 1), 3, 2)
	var b = plan.cell(Vector2i(0, 1), 3, 2)
	ok(str(a["items"]) == str(b["items"]) and str(a["loot"]) == str(b["loot"]), "gleicher Tag, gleiche Zelle: gleiches Ergebnis")
	ok(str(plan.cell(Vector2i(0, 1), 4, 3)["loot"]) != str(a["loot"]) or str(plan.cell(Vector2i(0, 1), 5, 4)["items"]) != str(a["items"]), "anderer Tag: anders verteilt")
	# Abfuhrtag: deutlich mehr Säcke (ohne die kleinen neben den Straßeneimern, die hängen nicht am Wochentag), über die halbe Karte gezählt
	var sacks := [0, 0]
	for x in range(-8, 8):
		for z in range(-6, 6):
			var mid := Vector3((x + 0.5) * B.CELL, 0, (z + 0.5) * B.CELL)
			var due: int = plan.collection_day(mid)
			for k in 2:
				for it in plan.cell(Vector2i(x, z), 2, due if k == 0 else (due + 3) % 7)["items"]:
					if String(it[0]).begins_with("sack") and it[0] != "sack_small":
						sacks[k] += 1
	ok(sacks[0] > sacks[1] * 2, "am Abfuhrtag stehen mehr Säcke draußen (%d gegen %d)" % sacks)
	if OS.get_cmdline_user_args().has("--zahlen=1"):
		var keys := per.keys()
		keys.sort_custom(func(p: String, q: String) -> bool: return per[p] > per[q])
		for k in keys:
			print("    %-20s %.1f je Tag" % [k, float(per[k]) / days])


func look_at_point(p: Vector3, back := Vector3(0, 0, 1.0)) -> void:
	main.player.global_position = p + back + Vector3(0, 0.05, 0)
	main.player.velocity = Vector3.ZERO
	await frames(3)
	var cam: Camera3D = main.player.camera
	var to := p - cam.global_position
	main.player.rotation.y = atan2(-to.x, -to.z)
	await frames(1)
	to = p - cam.global_position
	main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await frames(1)


# ---------------------------------------------------------------------------------------------------- Im Spiel

func part_cells() -> void:
	print("Zellen")
	var ch = sys.chunks
	ch.view = main.player.global_position
	ch.flush()
	await frames(4)
	ok(ch.cells.size() > 12, "Zellen um den Spieler sind gebaut (%d, %d Dinge, %d Dreiecke)" % [ch.cells.size(), ch.stats["items"], ch.stats["tris"]])
	var nodes := 0
	for c in ch.cells:
		for n in ch.cells[c]["nodes"]:
			if n != null:
				nodes += 1
	ok(nodes <= ch.cells.size() * 3, "höchstens drei Netze je Zelle (%d)" % nodes)
	# Die echte Welt darunter: Strahl nach unten trifft den Boden dort, wo das Ding liegt
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var off := 0
	var tested := 0
	var sample := ""
	for c in ch.cells:
		if ch._dist(c) > 40.0:
			continue
		for it in ch.cells[c]["items"]:
			var key: String = it[0]
			if key.begins_with("w_") or key.begins_with("sack") or key == "escooter":
				continue
			var p: Vector3 = (it[1] as Transform3D).origin
			if sys.plan.ground.ground(p.x, p.z)[1] == "lawn":
				continue                   # Wiese: Kollision liegt in der Welt 16 cm tiefer (WorldBounds), das Bild zählt
			var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.3, 0), p + Vector3(0, -0.5, 0), 1)
			var hit := space.intersect_ray(q)
			tested += 1
			if hit.is_empty() or absf((hit["position"] as Vector3).y - p.y) > 0.05:
				off += 1
				sample += " %s bei %s trifft %s;" % [key, p.snapped(Vector3.ONE * 0.01), hit.get("position", "nichts")]
	ok(tested > 100 and off <= tested * 0.01, "Physik-Boden und Dinge stimmen überein (%d von %d daneben; %s)" % [off, tested, sample])
	var before: int = ch.cells.size()
	ch.update(Vector3(3000, 0, 0))
	ok(ch.cells.size() == before, "im Laden (weit abseits) ruht das System")


func part_pick() -> void:
	print("Aufheben")
	var pk = sys.pickups
	var p: Vector3 = main.player.global_position
	var spot := Vector3(p.x, sys.ground.height(p.x, p.z) + 0.004, p.z - 6.0)
	spot.y = sys.ground.height(spot.x, spot.z) + 0.004
	var clean: float = GS.clean
	var id = pk.add_extra("coin", "coin_eur", 200, spot)
	pk.refresh(spot)
	ok(pk.shown.has(id), "die Münze ist zu sehen")
	ok(absf(GS.clean - clean) < 0.001, "von weitem passiert nichts")
	main.player.global_position = spot + Vector3(0, 0.05, 0.2)
	await frames(6)
	ok(absf(GS.clean - clean - 2.0) < 0.001, "Münze beim Drüberlaufen: +2 €")
	ok(sys.audio.played.has("coin"), "die Münze klimpert")
	clean = GS.clean
	id = pk.add_extra("note", "note10", 1000, spot)
	pk.refresh(spot)
	await look_at_point(spot, Vector3(0, 0, 1.1))
	var o: Array = sys.offer()
	ok(o[0] == "pick" and String(o[2]).contains("10-Euro-Schein"), "Hinweis „%s“" % (o[o.size() - 1]))
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	sys._unhandled_input(ev)
	ok(absf(GS.clean - clean - 10.0) < 0.001, "E hebt den Schein auf: +10 €")
	ok(pk.find(id).is_empty() and not pk.pick(id), "zweimal geht nicht")
	await frames(2)
	ok(sys.offer()[0] != "pick", "danach kein Hinweis mehr")
	# ein echter Fund aus der Verteilung
	var list = pk.available()
	ok(not list.is_empty(), "in der Nähe liegen echte Funde (%d)" % list.size())
	if not list.is_empty():
		var n: int = sys.found_count
		pk.pick(list[0][0])
		ok(sys.found_count == n + 1 and pk.taken.has(list[0][0]), "ein Fund der Verteilung lässt sich aufheben")
		main.menus.close()


func part_rewards() -> void:
	print("Pfand, Stummel, Geldbörse")
	var pk = sys.pickups
	var at: Vector3 = main.player.global_position
	sys.pfand.clear()
	for i in 3:
		pk.pick(pk.add_extra("pfand", "bottle_pet", 25, at))
	ok(sys.pfand_cent() == 75, "drei Flaschen in der Tüte: %s" % sys.euro(sys.pfand_cent()))
	main.player.global_position = main.kiosk.global_transform * Vector3(0, 0.1, -3.4)
	main.player.rotation.y = main.kiosk.rotation.y
	await frames(4)
	main.player.pitch = 0.4
	await frames(1)
	main.player.focus_target = null
	var clean: float = GS.clean
	ok(sys.near_kiosk(), "am Büdchen")
	sys.return_pfand()
	ok(absf(GS.clean - clean - 0.75) < 0.001 and sys.pfand.is_empty(), "Pfand gibt 75 Cent")
	var added: Array = []
	sys.pfand.append(25)
	sys.wallet = 3000
	EV.send("shop_menu", {"shop": null, "kind": "kiosk", "add": func(t: String, _c: Callable) -> void: added.append(t)})
	ok(added.size() == 2, "im Ladenmenü stehen Pfand und Geldbörse (%s)" % str(added))
	sys.pfand.clear()
	var joints: int = GS.joints
	sys.lighter = false
	sys.stubs = 0
	for i in 3:
		pk.pick(pk.add_extra("stub", "stub", 0, at))
	ok(GS.joints == joints + 1, "drei Stummel ergeben einen Joint")
	pk.pick(pk.add_extra("lighter", "lighter", 0, at))
	for i in 2:
		pk.pick(pk.add_extra("stub", "stub", 0, at))
	ok(GS.joints == joints + 2, "mit Feuerzeug reichen zwei")
	sys.wallet = 0
	GS.set_attention(30.0)
	clean = GS.clean
	pk.pick(pk.add_extra("wallet", "wallet", 4000, at))
	ok(sys.wallet == 4000 and main.menus.is_open(), "die Geldbörse öffnet die Wahl")
	main.menus.close()
	sys.return_wallet("police")
	ok(GS.clean > clean + 4.9 and GS.clean < clean + 10.1 and GS.attention < 20.0, "abgeben: Finderlohn %.0f €, Aufmerksamkeit %.0f" % [GS.clean - clean, GS.attention])
	clean = GS.clean
	sys.wallet = 4000
	sys.keep_wallet()
	ok(absf(GS.clean - clean - 40.0) < 0.001 and GS.attention > 15.0, "behalten: +40 € und etwas mehr Aufmerksamkeit")
	await frames(4)


func part_bodies() -> void:
	print("Bewegliches")
	var ch = sys.chunks
	var bd = sys.bodies
	bd.set_physics_process(false)
	bd.reset()
	var pick := {}
	for c in ch.cells:
		for m in ch.cells[c]["movable"]:
			var kind: String = sys.chunks.REACTIVE[m["key"]]
			if not m["gone"] and not pick.has(kind):
				pick[kind] = [c, m]
	ok(pick.has("sack") and pick.has("can") and pick.has("bottle"), "Säcke, Dosen und Flaschen in der Nähe sind beweglich (%s)" % str(pick.keys()))
	for kind in ["sack", "can", "bottle"]:
		if not pick.has(kind):
			continue
		var c: Vector2i = pick[kind][0]
		var m: Dictionary = pick[kind][1]
		var from: Vector3 = (m["xf"] as Transform3D).origin
		var b = bd.spawn(c, m)
		ok(m["gone"] and b.is_in_group("physprops"), "%s wird zum Körper" % kind)
		await frames(20)
		ok(b.global_position.distance_to(from) < 0.12, "… und bleibt liegen (%.3f m)" % b.global_position.distance_to(from))
		b.sleeping = false
		b.apply_central_impulse(Vector3(0.3, 0.5, 0.2).normalized() * b.mass * (6.0 if kind == "sack" else 3.0))
		await frames(40)
		ok(b.global_position.distance_to(from) > 0.25 and b.global_position.y > -0.5, "… fliegt nach einem Tritt %.1f m weit" % b.global_position.distance_to(from))
	bd.set_physics_process(true)
	var e: Dictionary = bd.bodies[1]
	main.player.global_position = (e["body"] as Node3D).global_position + Vector3(0.3, 0.1, 0)
	main.player.velocity = Vector3(-4, 0, 0)
	e["cd"] = 0.0
	bd._kick(main.player.global_position, Vector3(-4, 0, 0))
	ok(bd.kicked > 0, "der Fuß trifft die Dose")
	e = bd.bodies[0]
	bd.tear(e)
	ok(bd.torn == 1 and e["torn"], "ein Sack platzt")
	var id: String = bd.bodies[1]["id"]
	var cell: Vector2i = bd.bodies[1]["cell"]
	bd._retire(Vector3(500, 0, 500))
	ok(ch.moved.get(id) != null, "weit weg geht das Ding an neuer Stelle zurück ins Netz")
	var back := false
	for m in ch.cells[cell]["movable"]:
		if m["id"] == id and not m["gone"]:
			back = true
	ok(back, "… und ist dort wieder zu sehen")
	await frames(3)
	var n := 0
	for i in 60:
		await physics_frame
		n = maxi(n, bd.bodies.size())
	ok(n <= B.BODY_MAX, "nie mehr als %d Körper (%d)" % [B.BODY_MAX, n])


## Auftrag 65: Volle Tonnen und Container stehen still; bekommen sie einen Stoß vom Auto, kippen Säcke heraus und liegen auf der Straße.
## Auftrag 66: Die gestreifte Tüte fliegt selten und nur bei Wind, und sie ist eine Folie, kein Klumpen.
func part_bag() -> void:
	print("Tüte im Wind")
	var b = sys.bodies
	ok(b.bags.size() == 1, "höchstens eine Tüte")
	var bag: Dictionary = b.bags[0]
	var box: AABB = bag["node"].mesh.get_aabb()
	ok(box.size.z < 0.01 and box.size.x > 0.25, "dünne Folie (%.2f x %.2f x %.3f m)" % [box.size.x, box.size.y, box.size.z])
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	var share := {}
	for w: Array in [["klar", 0.12, 0.0], ["bewölkt", 0.3, 0.0], ["Sturm, trocken", 0.85, 0.0], ["Regen", 0.45, 0.9]]:
		var turn := WindBag.Turn.new()
		var t := 0.0
		var flights := 0
		for i in 36000:                                   # eine Stunde in Zehntelsekunden
			turn.step(0.1, w[1], w[2], rng)
			if turn.active:
				t += 0.1
				if turn.left <= 0.0:
					turn.finish(rng)
					flights += 1
		share[w[0]] = t / 3600.0
		print("         %s: %d Flüge je Stunde, %.0f %% der Zeit" % [w[0], flights, t / 36.0])
	ok(share["klar"] == 0.0 and share["Regen"] == 0.0, "bei Windstille und Nässe keine Tüte")
	ok(share["bewölkt"] > 0.03 and share["bewölkt"] < 0.2, "bei etwas Wind selten")
	ok(share["Sturm, trocken"] > share["bewölkt"] and share["Sturm, trocken"] < 0.5, "bei starkem Wind öfter, nie ständig")
	var wind: float = b.wind
	var wet: float = b.wet
	b.wind = 0.6
	b.wet = 0.0
	bag["turn"].active = true
	bag["turn"].left = 30.0
	bag["placed"] = false
	var top := 0.0
	var bad := false
	for i in 900:
		b.wind = 0.6
		b.wet = 0.0
		b._fly(main.player.global_position, 1.0 / 30.0)
		if bag["placed"]:
			var p: Vector3 = bag["node"].global_position
			bad = bad or not p.is_finite() or not bag["node"].quaternion.is_finite()
			top = maxf(top, p.y - float(bag.get("floor", p.y)))
	ok(not bad and top > 0.3 and top < 12.0, "sie hebt ab (%.1f m hoch) und bleibt im Rahmen" % top)
	b.wind = wind
	b.wet = wet


func part_bins() -> void:
	print("Tonnen umfahren")
	var bd = sys.bodies
	bd.set_physics_process(false)
	bd.reset()
	var at: Vector3 = main.player.global_position + Vector3(0, 0, 3)
	for key: String in bd.SPILL:
		var want: int = (bd.SPILL[key][1] as Array).size()
		at.y = sys.ground.height(at.x, at.z)
		var b = bd.spawn(sys.chunks.cell_of(at) if sys.chunks.has_method("cell_of") else Vector2i(floori(at.x / 32.0), floori(at.z / 32.0)), {"id": "", "key": key, "xf": Transform3D(Basis.IDENTITY, at), "gone": true})
		var full: Mesh = b.get_node("Bild").mesh
		b.sleeping = false
		for i in 40:
			await physics_frame
			bd._watch(1.0 / 60.0)
		ok(bd.bodies.size() == 1 and b.global_position.distance_to(at) < 0.15, "%s steht still und behält die Säcke" % key)
		b.linear_velocity = Vector3(5.0, 1.0, 0)
		b.angular_velocity = Vector3(0, 0, -4.0)
		for i in 90:
			await physics_frame
			bd._watch(1.0 / 60.0)
		var low := 1e6
		var far := 0
		for e in bd.bodies:
			var p: Vector3 = e["body"].global_position
			low = minf(low, p.y - sys.ground.height(p.x, p.z))
			if e["body"] != b and p.distance_to(b.global_position) > 0.4:
				far += 1
		var hull: CollisionShape3D = b.get_child(0)
		var half: Vector3 = (hull.shape as BoxShape3D).size * 0.5
		var stuck := 0
		for e in bd.bodies:
			var c: Vector3 = (hull.global_transform.affine_inverse() * (e["body"].global_transform * e["body"].com)).abs()
			if e["body"] != b and c.x < half.x and c.y < half.y and c.z < half.z:
				stuck += 1
		ok(stuck == 0, "… nichts steckt in der liegenden Tonne (%d)" % stuck)
		ok(bd.bodies.size() == 1 + want and far >= want - 1, "… nach dem Stoß liegen %d Dinge daneben (%d weiter als 40 cm)" % [bd.bodies.size() - 1, far])
		ok(low > -0.1, "… nichts fällt durch den Boden (%.2f m)" % low)
		ok(b.get_node("Bild").mesh != full, "… und die Tonne ist leer")
		bd.reset()
		await frames(2)
	bd.set_physics_process(true)


func part_day() -> void:
	print("Tageswechsel")
	var ch = sys.chunks
	sys.pickups.taken["9:9:9"] = true
	GS.day += 1
	GS.weekday = (GS.weekday + 1) % 7
	await frames(3)
	ok(ch.day == GS.day and sys.pickups.taken.is_empty(), "neuer Tag: neue Funde, Eingesammeltes vergessen")
	var n := 0
	while n < 400:
		var stale := 0
		for c in ch.cells:
			if int(ch.cells[c]["day"]) != ch.day and ch._dist(c) > B.REFRESH_MIN and ch._dist(c) <= B.LOAD_RADIUS:
				stale += 1
		if stale == 0:
			break
		await process_frame
		n += 1
	ok(n < 400, "ferne Zellen sind neu bestückt (nach %d Bildern)" % n)


func part_save() -> void:
	print("Spielstand")
	var pk = sys.pickups
	sys.chunks.rebuild()
	sys.chunks.view = main.player.global_position
	sys.chunks.flush()
	var list = pk.available()
	ok(list.size() > 0, "Funde nach dem Neubau (%d)" % list.size())
	var id: String = list[0][0] if list.size() > 0 else ""
	pk.taken[id] = true
	sys.pfand = [25, 8]
	sys.stubs = 1
	sys.lighter = true
	sys.wallet = 2500
	ok(GS.save(), "gespeichert")
	sys._reset()
	ok(sys.pfand.is_empty() and not sys.lighter and pk.taken.is_empty(), "zurückgesetzt")
	ok(GS.load_game(), "geladen")
	ok(pk.taken.has(id) and sys.pfand_cent() == 33 and sys.stubs == 1 and sys.lighter and sys.wallet == 2500, "alles wieder da, der Fund bleibt weg")
	await frames(3)
	ok(pk.taken.has(id), "auch nach ein paar Bildern")
	GS.new_game()
	await frames(2)
	ok(sys.wallet == 0 and sys.pfand.is_empty() and pk.taken.is_empty(), "Neues Spiel räumt auf")
	GS.from_dict({"sections": {"finds": {"pfand": "kaputt", "taken": 3, "wallet": -5}}})
	ok(sys.pfand.is_empty() and sys.wallet == 0, "ein kaputter Abschnitt bricht nichts")


func part_cheats() -> void:
	print("Testmenü")
	var labels: Array = []
	var runs := {}
	EV.send("cheats_collect", {"add": func(_g: String, t: String, run: Callable, _all := false) -> void:
		labels.append(t)
		runs[t] = run, "place": func(_t: String, _p: Variant) -> void: pass})
	ok(labels.has("Geldbörse vor dir") and labels.has("10 Pfandflaschen"), "Einträge im Testmenü (%d)" % labels.size())
	ok(String(runs["Schein vor dir"].call()).contains("vor dir"), "„Schein vor dir“ legt einen Schein hin")
	runs["10 Pfandflaschen"].call()
	ok(sys.pfand.size() == 10, "zehn Pfandflaschen")
	runs["Müllabfuhr: Säcke an die Straße"].call()
	ok(sys.chunks.weekday == sys.plan.collection_day(main.player_pos()), "Abfuhrtag zum Ansehen")
