extends SceneTree
## Prüft die Läden (Auftrag 54, Teil Läden): Daten (shops.json), Namen, Betreten mit E, Innenraum, Verkäufer, Kaufen, Verlassen,
## geschlossene Läden, Speichern im Innenraum und Sicherheitsnetz.   godot --headless --path godot --script tools/check_shops.gd
## Läuft ohne die anderen Systeme (`systems=shops`). Endet immer mit quit().

const REQUIRED := ["doener", "kiosk", "baeckerei", "kneipe", "nudel", "supermarkt", "waschsalon"]

var main: Node
var GS: Node
var EV: Node
var failures := 0
var checks := 0
var sys: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func fold(t: String) -> String:
	return t.to_lower().replace("é", "e").replace("è", "e").replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")


func tokens(t: String) -> Array:
	var out := []
	var re := RegEx.new()
	re.compile("[a-z0-9&'.\\-]+")
	for m in re.search_all(fold(t)):
		var s := String(m.get_string()).strip_edges()
		s = s.lstrip(".-'").rstrip(".-'")
		if s != "":
			out.append(s)
	return out


func press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	await physics_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func wait_for(cond: Callable, limit := 400) -> bool:
	var n := 0
	while not cond.call() and n < limit:
		await physics_frame
		n += 1
	return cond.call()


func start_game(fresh: bool) -> void:
	if main != null:
		main.queue_free()
		await process_frame
		await process_frame
	if fresh:
		GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "shops", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 800:
		await physics_frame
		n += 1
	sys = main.systems.get("shops")
	main.day_night.running = false


func set_time(h: float, weekday: int) -> void:
	main.day_night.hour = h
	main.day_night.target_hour = h
	GS.weekday = weekday


## Stellt den Spieler vor die Tür und lässt ihn hinsehen.
func stand_at_door(p: Node) -> void:
	var pl = main.player
	pl.global_position = p.door_pos
	pl.velocity = Vector3.ZERO
	pl.rotation.y = atan2(p.facing.x, p.facing.z)
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0


func _initialize() -> void:
	RoomPlan.old_way = true               # prüft die alte Art mit Taste E; die Räume im Haus prüft check_shop_doors
	GS = root.get_node("GameState")
	EV = root.get_node("Events")
	GS.save_path = "user://check_shops_save.json"
	GS.autosave_enabled = false

	print("Daten")
	var kinds_doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_kinds.json"))
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	ok(typeof(doc) == TYPE_DICTIONARY and (doc["shops"] as Array).size() > 100, "shops.json lädt (%d Läden)" % (doc["shops"] as Array).size())
	var known := {}
	for k in kinds_doc["kinds"]:
		known[String(k["id"])] = true
	var placement = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var doors: Array = placement["doors"]
	var in_map := true
	var kind_ok := true
	var door_ok := true
	var worst := 0.0
	var names := {}
	var dup := false
	for s in doc["shops"]:
		var d: Array = s["door"]
		if not WorldArea.has(Vector3(float(d[0]), 0.0, -float(d[1]))):
			in_map = false
		if not known.has(String(s["kind"])):
			kind_ok = false
		var best := 1e9
		for dd in doors:
			best = minf(best, Vector2(float(dd[0]) - float(d[0]), float(dd[1]) - float(d[1])).length())
		worst = maxf(worst, best)
		if best > 1.5:
			door_ok = false
		var key := fold(String(s["name"]))
		if names.has(key):
			dup = true
		names[key] = true
	ok(in_map, "jeder Laden liegt in der Karte (WorldArea)")
	ok(kind_ok, "jeder Laden hat eine bekannte Art")
	ok(door_ok, "jede Tür höchstens 1,5 m von einer Tür des Weltbaus (schlimmster Abstand %.2f m)" % worst)
	ok(not dup, "Namen sind eindeutig")
	check_walls(placement, doc)
	# Namen gegen die echten Namen und die Sperrliste
	var raw_path := ProjectSettings.globalize_path("res://").path_join("../docs/recherche/laeden-chlodwigplatz.json")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(raw_path))
	ok(typeof(raw) == TYPE_DICTIONARY, "Rohdaten der Recherche lesbar (%d Orte)" % ((raw["orte"] as Array).size() if typeof(raw) == TYPE_DICTIONARY else 0))
	var generic := {}
	for g in doc["generic"]:
		generic[String(g)] = true
	var block := {}
	for b in doc["blocklist"]:
		block[String(b)] = true
	var real_full := []
	var real_tokens := {}
	for o in raw["orte"]:
		var nm := String(o["name"])
		if nm == "":
			continue
		real_full.append(fold(nm))
		for t in tokens(nm):
			if not generic.has(t) and t.length() >= 3 and not t.is_valid_int():
				real_tokens[t] = true
	var eq_bad := 0
	var tok_bad := 0
	var block_bad := 0
	for s in doc["shops"]:
		var f := fold(String(s["name"]))
		for r in real_full:
			if r.length() >= 5 and (r == f or f.contains(r) or r.contains(f)):
				eq_bad += 1
				print("    gleicht echtem Namen: ", s["name"])
				break
		for t in tokens(String(s["name"])):
			if real_tokens.has(t) and not generic.has(t) and t.length() >= 3:
				tok_bad += 1
				print("    prägendes Wort echt: ", s["name"], " (", t, ")")
			if block.has(t):
				block_bad += 1
				print("    Sperrliste: ", s["name"])
		for b in doc["blocklist"]:
			if String(b).contains(" ") and f.contains(String(b)):
				block_bad += 1
	ok(eq_bad == 0, "kein Name gleicht einem echten Namen (oder steckt darin)")
	ok(tok_bad == 0, "kein erfundener Name teilt ein prägendes Wort mit einem echten Namen")
	ok(block_bad == 0, "kein Name auf der Sperrliste (Ketten, Marken)")
	var enter_kinds := {}
	var enter_n := 0
	for s in doc["shops"]:
		if bool(s.get("enterable", false)):
			enter_n += 1
			enter_kinds[String(s["kind"])] = true
	ok(enter_n >= 10, "mindestens zehn betretbare Läden (%d)" % enter_n)
	var missing := []
	for k in REQUIRED:
		if not enter_kinds.has(k):
			missing.append(k)
	ok(missing.is_empty(), "alle sieben Pflicht-Arten betretbar (fehlt: %s)" % str(missing))

	print("Spiel")
	await start_game(true)
	ok(main.game_ready and sys != null, "Spiel und System shops sind bereit")
	ok(sys.all_shops().size() == enter_n, "Gruppe shops: %d Knoten" % sys.all_shops().size())
	await check_doors(doc)
	var pl = main.player
	var rescues0: int = main.safety.rescues
	var marker_n := 0
	for h in EV.history:
		if h[0] == &"marker_add" and String(h[1]["id"]).begins_with("shop:") and String(h[1]["kind"]) == "shop":
			marker_n += 1
	ok(marker_n == enter_n, "für jeden betretbaren Laden ein Marker (%d)" % marker_n)

	# Ein offener Laden: nehme den Döner-Imbiss (Mittwoch 12 Uhr)
	set_time(12.0, 2)
	var shop: Node = null
	for p in sys.all_shops():
		if p.kind == "doener":
			shop = p
			break
	ok(shop != null and shop.is_open(), "Döner-Imbiss ist mittags offen")
	stand_at_door(shop)
	await frames(8)
	ok(pl.focus == "E  %s betreten" % shop.title, "Hinweis an der Tür stimmt (%s)" % pl.focus)
	EV.clear_history()
	await press("interact")
	ok(await wait_for(func() -> bool: return sys.current_shop() != null), "E betritt den Laden: current_shop gesetzt")
	await frames(20)
	ok(EV.count("shop_entered") == 1, "Ereignis shop_entered kam einmal")
	var entered_ok := false
	for h in EV.history:
		if h[0] == &"shop_entered" and h[1]["shop"] == shop:
			entered_ok = true
	ok(entered_ok, "shop_entered trägt den Laden")
	ok(shop.clerk != null and shop.clerk.is_in_group("clerks") and not shop.clerk.is_in_group("pedestrians"), "Verkäufer da, in clerks, nicht in pedestrians")
	ok(shop.clerk != null and shop.clerk.get_meta("shop") == shop, "Verkäufer trägt Meta shop")
	var room_origin := Vector3(3000, 0, 0)
	ok(shop.counter_pos.distance_to(room_origin) < 10.0, "counter_pos liegt im Raum")
	ok(pl.global_position.distance_to(room_origin) < 10.0 and pl.is_on_floor() and absf(pl.global_position.y) < 0.5, "Spieler steht im Raum auf dem Boden (y %.2f)" % pl.global_position.y)
	ok(main.safety.rescues == rescues0, "Sicherheitsnetz griff beim Betreten nicht ein")
	ok(not main.busy_scene, "Blende vorbei (busy_scene aus)")

	# Verkäufer ansprechen, kaufen
	var cl = shop.clerk
	pl.global_position = Vector3(shop.counter_pos.x, 0.1, shop.counter_pos.z + 1.05)     # frei laut Wegprobe der Räume
	pl.velocity = Vector3.ZERO
	var to_clerk: Vector3 = cl.global_position - pl.global_position
	pl.rotation.y = atan2(-to_clerk.x, -to_clerk.z)
	pl.pitch = 0.0
	pl.head.rotation.x = -0.02
	await frames(12)
	ok(pl.focus == "E  Bei %s kaufen" % shop.title, "Verkäufer ist ansprechbar (%s)" % pl.focus)
	GS.health = 40.0
	GS.dirty = 100.0
	var ware: Dictionary = shop.kind_def["wares"][0]
	await press("interact")
	await frames(6)
	ok(main.menus.is_open() and main.menus.kind == "shop_buy", "Kauf-Fenster öffnet")
	var before_h: float = GS.health
	ok(sys.buy(shop, ware), "Kaufen gelingt")
	ok(absf(GS.dirty - (100.0 - float(ware["price"]))) < 0.01, "Kaufen zieht Geld ab (%.2f)" % GS.dirty)
	ok(GS.health > before_h and absf(GS.health - (before_h + float(ware["heal"]))) < 0.01, "Kaufen heilt (+%d)" % int(ware["heal"]))
	GS.dirty = 0.5
	GS.clean = 0.0                      # bezahlt wird erst mit Schwarzgeld, dann mit sauberem Geld
	ok(not sys.buy(shop, ware) and absf(GS.dirty - 0.5) < 0.001, "ohne Geld kein Kauf")
	main.menus.close()
	await frames(4)
	ok(not main.menus.is_open(), "Fenster schließt")

	# Verlassen
	pl.global_position = room_origin + Vector3(0.0, 0.1, 3.5 - 1.2)
	var d_room: float = (shop.counter_pos - room_origin).length()
	pl.global_position = room_origin + Vector3(0.0, 0.1, 2.0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = PI
	pl.pitch = 0.0
	pl.head.rotation.x = 0.0
	await frames(8)
	ok(pl.focus == "E  Raus", "Tür im Raum: E  Raus (%s)" % pl.focus)
	EV.clear_history()
	await press("interact")
	ok(await wait_for(func() -> bool: return sys.current_shop() == null), "E verlässt den Laden: current_shop null")
	await frames(20)
	ok(EV.count("shop_left") == 1, "Ereignis shop_left kam einmal")
	ok(pl.global_position.distance_to(shop.door_pos) <= 1.5, "Spieler höchstens 1,5 m von door_pos (%.2f m)" % pl.global_position.distance_to(shop.door_pos))
	ok(main.safety.rescues == rescues0, "Sicherheitsnetz griff beim Verlassen nicht ein")
	ok(shop.clerk == null, "Verkäufer weg (Raum freigegeben)")
	ok(d_room > 0.0, "counter_pos blieb bekannt")

	# Geschlossener Laden: nachts der Supermarkt
	set_time(3.0, 2)
	var closed_shop: Node = null
	for p in sys.all_shops():
		if p.kind == "supermarkt":
			closed_shop = p
			break
	ok(closed_shop != null and not closed_shop.is_open(), "Supermarkt ist um 3 Uhr geschlossen")
	stand_at_door(closed_shop)
	await frames(8)
	ok(pl.focus.begins_with("Geschlossen, öffnet um 7 Uhr"), "Hinweis: %s" % pl.focus)
	EV.clear_history()
	await press("interact")
	await frames(30)
	ok(sys.current_shop() == null and EV.count("shop_entered") == 0 and pl.global_position.distance_to(room_origin) > 100.0, "geschlossener Laden lässt niemanden hinein")
	# Sonntag-Bäckerei um 15 Uhr: zu
	set_time(15.0, 6)
	var bk: Node = null
	for p in sys.all_shops():
		if p.kind_def["hours"]["sun"] == null:
			bk = p
			break
	ok(bk != null and not bk.is_open(), "Laden ohne Sonntagszeiten ist sonntags um 15 Uhr geschlossen")
	set_time(12.0, 2)

	# Aus dem Rad oder Auto: nicht betreten
	ok(sys.can_enter_now(), "zu Fuß darf man betreten")

	# Speichern im Innenraum
	var pl_shop: Node = shop
	await sys.enter(pl_shop, false)
	await frames(10)
	ok(sys.current_shop() == pl_shop and pl.global_position.distance_to(room_origin) < 10.0, "wieder im Laden (ohne Blende)")
	GS.position = pl.global_position
	GS.yaw = pl.rotation.y
	GS.has_position = true
	ok(GS.save(), "Speichern im Innenraum")
	var saved_id: String = pl_shop.shop_id
	await start_game(false)
	await frames(10)
	pl = main.player
	var back: Node = sys.shop_by_id(saved_id)
	ok(back != null and pl.global_position.distance_to(back.door_pos) <= 1.5, "nach dem Laden steht der Spieler vor der Tür (%.2f m)" % pl.global_position.distance_to(back.door_pos))
	ok(sys.current_shop() == null and WorldArea.has(pl.global_position), "und ist wieder auf der Karte")
	GS.delete_save()

	await check_rooms()

	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Lage der Fronten (Auftrag 56): am Platz lückenlos, überall höchstens eine Front je Wandstück.
func check_walls(placement: Dictionary, doc: Dictionary) -> void:
	var slots: Array = placement["shop_slots"]
	var overlap := 0
	for i in slots.size():
		var a: Dictionary = slots[i]
		var t := Vector2(-float(a["n"][1]), float(a["n"][0]))
		for j in slots.size():
			var b: Dictionary = slots[j]
			var off := Vector2(float(b["c"][0]) - float(a["c"][0]), float(b["c"][1]) - float(a["c"][1]))
			var same := float(a["n"][0]) * float(b["n"][0]) + float(a["n"][1]) * float(b["n"][1]) > 0.98
			if i < j and same and absf(off.dot(Vector2(a["n"][0], a["n"][1]))) < 1.0 and absf(off.dot(t)) < (float(a["w"]) + float(b["w"])) / 2.0 - 0.15:
				overlap += 1
				print("    übereinander: ", a["key"], " / ", b["key"])
	ok(overlap == 0, "keine Front liegt auf einer anderen (%d Fronten)" % slots.size())
	var right := 0
	var n := 0
	for s in slots:
		if not bool(s["side"]):
			n += 1
			right += int(bool(s["home"]) and bool(s["right"]))
	ok(n == (doc["shops"] as Array).size(), "je Laden genau eine Hauptfront")
	ok(float(right) / n > 0.9, "Läden im Haus und an der Straße ihrer Adresse: %d von %d" % [right, n])
	# Reihenfolge der echten Hausnummern an der West- und Ostseite des Platzes (von Süden nach Norden)
	for side in [[7, 9, 11, 13, 15, 17], [12, 14, 16, 20, 24, 26, 28]]:
		var last := -INF
		var sorted_ok := true
		for nr in side:
			for s in slots:
				if String(s["key"]).begins_with("chlodwigplatz-%d-" % nr) and not bool(s["side"]):
					sorted_ok = sorted_ok and float(s["y"]) > last
					last = maxf(last, float(s["y"]))
					break
		ok(sorted_ok, "Hausnummern %s in der richtigen Reihenfolge" % str(side))


## Jede Tür liegt am Gehwegnetz (das kennt keine Höfe), und vor den Türen der betretbaren Läden steht nichts.
func check_doors(doc: Dictionary) -> void:
	var map: RID = main.player.get_world_3d().navigation_map
	var lost := 0
	var farthest := 0.0
	for s in doc["shops"]:
		var d := Vector3(float(s["door"][0]) + float(s["facing"][0]) * 1.2, 0.1, -float(s["door"][1]) - float(s["facing"][1]) * 1.2)
		var near := NavPoints.closest(map, d)
		var off := Vector2(near.x - d.x, near.z - d.z).length()
		if off > 1.6:
			lost += 1
			print("    kein Gehweg: ", s["id"], " (%.1f m)" % off)
		farthest = maxf(farthest, off)
	ok(lost <= 14 and farthest < 8.0, "vor jeder Ladentür liegt ein öffentlicher Gehweg (kein Hof; %d Häuser stehen hinter Vorgärten)" % lost)
	var space := root.get_world_3d().direct_space_state
	var blocked := 0
	for p in sys.all_shops():
		if not _box_free(space, p.door_pos + Vector3(0.0, 0.95, 0.0), Vector3(0.6, 1.2, 0.6)):
			blocked += 1
			print("    verstellt: ", p.shop_id)
	ok(blocked == 0, "vor jeder betretbaren Tür ist Platz (%d Türen)" % sys.all_shops().size())
	await physics_frame


# --- Räume einzeln (Feinschliff): Erscheinungspunkt, Weg, Sichtlinie, Größe, Bauzeit, Abwechslung ---

func _count_meshes(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D or n is MultiMeshInstance3D:
		c += 1
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


func _bad_layers(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D or n is MultiMeshInstance3D:
		var g := n as GeometryInstance3D
		if g.layers != RoomKit.LAYER or g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			c += 1
	for ch in n.get_children():
		c += _bad_layers(ch)
	return c


func _box_free(space: PhysicsDirectSpaceState3D, center: Vector3, size: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	q.shape = sh
	q.transform = Transform3D(Basis(), center)
	q.collision_mask = 1
	return space.intersect_shape(q, 1).is_empty()


## Ein L-Weg (erst x dann z oder erst z dann x) von `a` nach `b`, 1,2 m breit, 1,2 m hoch (0,3 bis 1,5 m).
func _path_free(space: PhysicsDirectSpaceState3D, org: Vector3, a: Vector3, b: Vector3, x_first: bool) -> bool:
	var corner := Vector3(b.x, 0.0, a.z) if x_first else Vector3(a.x, 0.0, b.z)
	var legs := [[a, corner], [corner, b]]
	for leg in legs:
		var from: Vector3 = leg[0]
		var to: Vector3 = leg[1]
		var along_x := absf(to.x - from.x) > absf(to.z - from.z)
		var n := maxi(int(from.distance_to(to) / 0.15), 1)
		for i in n + 1:
			var p := from.lerp(to, float(i) / float(n))
			var size := Vector3(0.3, 1.2, 1.2) if along_x else Vector3(1.2, 1.2, 0.3)
			if not _box_free(space, org + Vector3(p.x, 0.9, p.z), size):
				return false
	return true


func _ray_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return space.intersect_ray(q).is_empty()


func check_rooms() -> void:
	print("Räume einzeln")
	var space := root.get_world_3d().direct_space_state
	var worst_ms := 0.0
	var k := 0
	for kind in Rooms.ROOMS:
		var org := Vector3(6000.0 + k * 100.0, 0.0, 500.0)
		k += 1
		var node := Node3D.new()
		node.name = "Raum_" + kind
		root.add_child(node)
		node.global_position = org
		var rng := RandomNumberGenerator.new()
		rng.seed = 12345
		RoomKit.light_factor = 1.0
		RoomKit.daylight = 0.0
		var t0 := Time.get_ticks_usec()
		var info: Dictionary = Rooms.build(kind, node, "Prüfung", rng, Color(0.7, 0.2, 0.15))
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		worst_ms = maxf(worst_ms, ms)
		await physics_frame
		await physics_frame
		space = root.get_world_3d().direct_space_state
		var w := float(info["w"])
		var d := float(info["d"])
		var meshes := _count_meshes(node)
		ok(ms < 80.0, "%s: Bauzeit %.1f ms (unter 80)" % [kind, ms])
		ok(meshes <= 450 and meshes > 0, "%s: %d Netze (höchstens 450)" % [kind, meshes])
		ok(_bad_layers(node) == 0, "%s: alle Teile auf der Sichtebene, ohne Schatten" % kind)
		# Erscheinungspunkt frei (Kapsel 0,35 m / 1,7 m)
		var spawn := Vector3(0.0, 0.12, d / 2.0 - 1.4)
		var qs := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.7
		qs.shape = cap
		qs.transform = Transform3D(Basis(), org + spawn + Vector3(0, 0.12 + 0.85, 0))
		qs.collision_mask = 1
		ok(space.intersect_shape(qs, 1).is_empty(), "%s: Erscheinungspunkt frei" % kind)
		# Weg bis vor die Theke
		var reg: Vector3 = info["counter"]
		var target := Vector3(reg.x, 0.0, reg.z + 1.05)
		var a := Vector3(0.0, 0.0, spawn.z)
		var route := _path_free(space, org, a, target, true) or _path_free(space, org, a, target, false)
		ok(route, "%s: Weg von 1,2 m Breite bis vor die Theke frei" % kind)
		# Sichtlinie für den Überfall
		var clerk: Vector3 = info["clerk"]
		var chest := org + clerk + Vector3(0, 1.3, 0)
		var eye := org + spawn + Vector3(0, 1.65, 0)
		var front := org + clerk + Vector3(0, 1.65, 3.0)
		ok(_ray_clear(space, eye, chest) and _ray_clear(space, front, chest), "%s: Sichtlinie Auge → Brust des Verkäufers frei" % kind)
		ok(not _ray_clear(space, eye, org + Vector3(0, 1.7, -d / 2.0 - 0.5)), "%s: Gegenprobe, der Strahl sieht die Rückwand" % kind)
		# Abwechslung: andere Kennung, anderes Bild
		var sigs := {}
		for sd in 6:
			var n2 := Node3D.new()
			root.add_child(n2)
			n2.global_position = org + Vector3(0, 0, 60.0)
			var r2 := RandomNumberGenerator.new()
			r2.seed = 100 + sd * 7919
			Rooms.build(kind, n2, "X", r2, Color(0.7, 0.2, 0.15))
			var sig := ""
			for ch in n2.get_children():
				if ch is MeshInstance3D and ch.name == "Kleinteile":
					var arrs: Array = (ch.mesh as ArrayMesh).surface_get_arrays(0)
					var vs: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
					var cs: PackedColorArray = arrs[Mesh.ARRAY_COLOR]
					var acc := 0.0
					for i in vs.size():
						acc += vs[i].x * float(i % 7 + 1) + vs[i].z * float(i % 5 + 2) + cs[i].r * float(i % 3 + 1)
					sig += "%d/%.2f" % [vs.size(), acc]
				elif ch is MeshInstance3D and String(ch.name).begins_with("Modelle_"):
					# Neue Modelle (Auftrag 64): Es zählt nur, welche Stücke dastehen, kleine Drehungen gelten nicht als Abwechslung
					sig += "|%d" % (ch.mesh as ArrayMesh).surface_get_array_len(0)
				elif ch is MeshInstance3D and ch.material_override is ShaderMaterial and String(ch.material_override.resource_name).begins_with("huelle_"):
					sig += "|%s%s" % [ch.material_override.get_shader_parameter("farbe1"), ch.material_override.get_shader_parameter("sockel1")]
			sigs[sig] = true
			n2.queue_free()
		ok(sigs.size() >= 3, "%s: verschiedene Läden sehen verschieden aus (%d von 6 Abwandlungen)" % [kind, sigs.size()])
		# Warenfächer und Standplätze (Auftrag 55): liegen im Raum, Fächer außerhalb der Theke-Zone nicht hinter der Rückwand
		var bad_st := 0
		for st in info.get("stations", []):
			var sp3: Vector3 = st["pos"]
			if absf(sp3.x) > w / 2.0 + 0.05 or absf(sp3.z) > d / 2.0 + 0.05 or sp3.y < 0.0 or sp3.y > 3.0 or not (st["size"] is Vector2):
				bad_st += 1
				print("    Fach außerhalb: ", kind, " ", sp3, " Raum ", w, "x", d)
		for spt in info.get("spots", []):
			var p3: Vector3 = spt["pos"]
			if absf(p3.x) > w / 2.0 or absf(p3.z) > d / 2.0 or not String(spt.get("act", "")) in ["browse", "sit", "chair", "queue"]:
				bad_st += 1
				print("    Platz außerhalb: ", kind, " ", p3, " Raum ", w, "x", d)
		ok(bad_st == 0, "%s: Warenfächer und Standplätze liegen im Raum (%d Fächer, %d Plätze)" % [kind, (info.get("stations", []) as Array).size(), (info.get("spots", []) as Array).size()])
		node.queue_free()
	print("  Bauzeit am längsten: %.1f ms" % worst_ms)
