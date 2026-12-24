extends SceneTree
## Prüft die Kontaktregeln (Auftrag 66, docs/kontakt.md): Wer nicht berührt wird, bleibt in Ruhe, wer berührt wird, reagiert nach der Tabelle.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_contacts.gd -- [--nur=tabelle,luft,verkehr,spiel] [--wagen=klein,van]
##   tabelle  jedes Paar hat eine Regel, jedes Ding der Stadt eine Art, jedes Modell seinen gebackenen Umriss
##   luft     jedes fahrbare Modell knapp an Rädern vorbei (5, 10, 20, 40 cm) und in sie hinein
##   verkehr  dasselbe für Autos und Bus des Verkehrs
##   spiel    die Paare mit dem Auto des Spielers in der echten Stadt
## `luft` mit allen Modellen dauert; am besten mit `--wagen=` auf mehrere Läufe verteilen.

const TOLERANCE := 0.012             # m: feiner sind die Umrisse nicht (Abweichung beim Vereinfachen)
const DECK := 60.0
var opts := {}
var checks := 0
var fails := 0
var game: Node3D
var sys: Node
var main: Node


class FakeGame extends Node3D:
	var world: Node3D
	var riding: Node = null
	var systems := {}
	var eye := Vector3.ZERO
	func player_pos() -> Vector3:
		return eye


class FakeSystem extends Node3D:
	var fx: Node3D
	var masts: Node3D
	var run_over: Node3D
	var loose: Array = []
	func _loosen_own(_w: Node) -> void:
		pass


class FakeVeh extends RefCounted:
	var model := ""
	var kind := "car"
	var pos := Vector2.ZERO
	var dir := Vector2(0, -1)
	var speed := 0.0
	var hl := 0.0
	var hw := 0.0
	var node: Node3D = null


class FakeTraffic extends Node3D:
	var veh: RefCounted


func ok(good: bool, text: String) -> void:
	checks += 1
	if not good:
		fails += 1
	print("  %s %s" % ["OK    " if good else "FEHLER", text])


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var parts := String(opts.get("nur", "tabelle,luft,verkehr,spiel")).split(",")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_contacts_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	await process_frame
	if "tabelle" in parts:
		_table()
	if "luft" in parts or "verkehr" in parts:
		_lab()
		if "luft" in parts:
			await _air()
		if "verkehr" in parts:
			await _traffic()
		game.queue_free()
		await process_frame
	if "spiel" in parts:
		await _play()
	print("\ncheck_contacts: %d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ====================================================================================================== Tabelle

func _table() -> void:
	print("Tabelle")
	var R = load("res://scripts/contact/contact_rules.gd")
	var CO = load("res://scripts/contact/car_outline.gd")
	var missing: Array = []
	for who: String in ["person", "player", "rider", "car", "bus", "tram"]:
		for whom: String in R.KINDS:
			if who in ["person", "player"] and whom != "light":
				continue                             # zu Fuß stößt man nur Leichtes an, alles andere hält einen auf
			if not R.known(who, whom):
				missing.append(who + "|" + whom)
	ok(missing.is_empty(), "jedes Paar hat eine Regel (%s fehlen)" % str(missing))
	var odd: Array = []
	for key: String in R.PAIRS:
		for k: String in key.split("|"):
			if not k in R.KINDS:
				odd.append(key)
	for rule: Array in R.VEHICLE.values() + R.PAIRS.values():
		for i in rule.size() - 1:
			if float(rule[i][0]) >= float(rule[i + 1][0]):
				odd.append(rule)
	ok(odd.is_empty(), "keine unbekannte Art, Tempi steigen (%s)" % str(odd))
	ok(R.outcome("car", "gibt es nicht", 5.0) != "none", "Unbekanntes bekommt eine Regel")
	# Dinge der Stadt
	var known := {}
	var OB = load("res://scripts/obstacles/obstacles_balance.gd")
	for k: String in OB.BREAK:
		known[k] = "mast"
	var specs: Dictionary = load("res://scripts/balance.gd").PROP_SPECS
	var bodies: Dictionary = load("res://scripts/finds/finds_bodies.gd").SPECS
	for k: String in specs:
		known[k] = "heavy" if float(specs[k]["mass"]) >= R.HEAVY_FROM else "light"
	var FC = load("res://scripts/finds/finds_chunks.gd")
	var none: Array = []
	for k: String in FC.SOLID:
		if FC.TWO.has(k):
			if not load("res://scripts/contact/bike_damage.gd").PARTS.has(FC.TWO[k][0]):
				none.append(k)
		elif FC.KNOCK.has(k):
			if not bodies.has(FC.KNOCK[k]):
				none.append(k)
		elif k != "switchbox":                       # der Schaltkasten ist angeschraubt: „fixed“
			none.append(k)
	var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var models := {}
	for e: Dictionary in pl["props"]:
		models[e["model"]] = true
	for k: String in models:
		if not known.has(k) and not k in R.FIXED_PROPS and not k in R.SOFT_PROPS:
			none.append(k)
	ok(none.is_empty(), "jedes Ding der Stadt hat eine Art (ohne: %s)" % str(none))
	_fronts(R, OB, pl)
	for kind: String in load("res://scripts/two_wheeler.gd").SPECS:
		ok(load("res://scripts/contact/bike_damage.gd").PARTS.has(kind) and load("res://scripts/contact/bike_damage.gd").FRAIL.has(kind), "Zweirad %s hat einen Schaden" % kind)
	var stale: Array = []
	for model: String in load("res://scripts/car_models.gd").NAMES + ["bus_solo"]:
		if CO.bands(model).is_empty() or not CO.baked(model) or CO.baked_key(model) != CO.key_of(CO.mesh_of(model)):
			stale.append(model)
	ok(stale.is_empty(), "jedes Modell hat seinen Umriss, sonst tools/build_outlines.gd (%s)" % str(stale))


## Was der Weltbau ohne Körper aufstellt und warum das so bleiben darf. Alles andere aus `NO_COLLIDER` ist ein Fehler.
const BODYLESS := {"manhole": "Gullydeckel, liegt bündig", "drain": "Rinne, liegt bündig", "bikewreck": "liegt als Wrack flach am Bügel"}
## Dinge von `Shopfront`, die an der Wand hängen oder flach liegen: nichts zum Dagegenfahren
const WALL_KINDS := ["wallbox", "mat", "bell", "number_a", "number_b", "number_c", "cellar", "vent", "poster_a", "poster_b", "poster_c", "sign_a", "sign_b", "sign_c"]
const SEEN_TALL := 0.35              # m über dem Gehweg: Was höher ragt, muss eine Art haben …
const SEEN_OUT := 0.75               # … und so weit vor der Wand steht es auf dem Gehweg


## Vor den Läden: Jede Auslage, jeder Schirm und jedes Möbel ist beweglich, und im Netz steht nichts, was keiner kennt.
func _fronts(R: GDScript, OB: GDScript, pl: Dictionary) -> void:
	var FT = load("res://scripts/obstacles/front_things.gd")
	var odd: Array = []
	for k: String in load("res://scripts/world_builder.gd").NO_COLLIDER:
		if not BODYLESS.has(k):
			odd.append(k)
	for k: String in R.SOFT_PROPS:
		if not BODYLESS.has(k):
			odd.append(k)
	ok(odd.is_empty(), "wer keinen Körper hat, hat einen Grund (ohne: %s)" % str(odd))
	var sf: Dictionary = pl["shopfront"]
	var loose: Array = []
	for it: Array in sf["items"]:
		var k: String = sf["kinds"][int(it[0])]
		if not k in WALL_KINDS and not sf["movable"].has(k) and not k in loose:
			loose.append(k)
	ok(loose.is_empty(), "Säcke, Kartons und Kisten der Erdgeschosse sind beweglich (nicht: %s)" % str(loose))
	var fronts: Node3D = load("res://scripts/shops/shop_fronts.gd").new()
	root.add_child(fronts)
	fronts.open("res://data/shop_fronts.bin")
	fronts.load_all()
	var none := {}
	for it: Dictionary in fronts.items:
		if it.get("goods") is Dictionary:
			for s: Array in it["goods"]["solid"]:
				var k: String = FT.stand_kind(Vector3(s[3], s[4], s[5]))
				if k == "" or not OB.FLAT.has(k):
					none["Auslage %s %s" % [k, str(s.slice(3, 6))]] = true
	for c: Dictionary in fronts.cells:
		for s: Array in c["solid"]:
			var size := Vector3(s[3], s[4], s[5])
			if not size.is_equal_approx(fronts.PARASOL_BOX) and not size.is_equal_approx(fronts.TABLE_BOX):
				none["Kasten %s" % str(size)] = true
	ok(none.is_empty(), "jeder Kasten vor den Läden hat eine Art (ohne: %s)" % str(none.keys()))
	# Umgekehrt: Steht im Netz der Straße etwas auf dem Gehweg, das zu keinem bekannten Stück gehört?
	var known := {}
	for p: Dictionary in fronts.pieces:
		_mark(known, (p["xf"] as Transform3D).origin)
	for p: Dictionary in fronts.parasols:
		_mark(known, (p["xf"] as Transform3D).origin)
	var strange := {}
	var seen := 0
	for c: Dictionary in fronts.cells:
		var node: MeshInstance3D = c["node"]
		var near: Array = fronts.items.filter(func(i: Dictionary) -> bool: return absf(i["x"] - c["x"]) < 45.0 and absf(i["z"] - c["z"]) < 45.0)
		var verts: PackedVector3Array = (node.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in range(0, verts.size(), 4):
			var q := verts[v] + node.position
			if q.y < 0.14 + SEEN_TALL or q.y > 1.9 or known.has(Vector2i(floori(q.x * 2.0), floori(q.z * 2.0))):
				continue
			var out := INF
			for i: Dictionary in near:
				var l := Transform3D(Basis(Vector3.UP, i["yaw"]), Vector3(i["x"], 0, i["z"])).affine_inverse() * q
				if absf(l.x) < float(i["w"]) * 0.5 + 0.3 and l.z > -1.0:
					out = minf(out, l.z)
			if out < INF:
				seen += 1
				if out > SEEN_OUT:
					strange[Vector2i(roundi(q.x), roundi(q.z))] = snappedf(out, 0.1)
	ok(strange.is_empty() and seen > 1000, "im Netz steht nichts Unbekanntes auf dem Gehweg (%d Ecken angesehen, unbekannt bei %s)" % [seen, str(strange).left(300)])
	fronts.queue_free()


static func _mark(known: Dictionary, at: Vector3) -> void:
	for x in range(-1, 2):
		for z in range(-1, 2):
			known[Vector2i(floori(at.x * 2.0) + x, floori(at.z * 2.0) + z)] = true


# ====================================================================================================== Knapp vorbei

func _lab() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 9000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	load("res://scripts/finds/finds_models.gd").load_all()
	game = FakeGame.new()
	game.add_child(ground)
	game.world = Node3D.new()
	var props := Node3D.new()
	props.name = "Props"
	game.world.add_child(props)
	game.add_child(game.world)
	root.add_child(game)
	sys = FakeSystem.new()
	game.add_child(sys)
	for e: Array in [["fx", "wreck_fx"], ["masts", "poles"], ["run_over", "run_over"]]:
		var n: Node = load("res://scripts/obstacles/%s.gd" % e[1]).new()
		sys.set(e[0], n)
		sys.add_child(n)
	sys.masts.setup(game, sys.fx)
	sys.run_over.setup(game, sys)


static func _fine(t: PackedVector3Array) -> Array:
	var cuts := PackedFloat32Array()
	for i in 70:
		cuts.append(i * 0.05)
	return load("res://scripts/contact/shape_bands.gd").of_triangles(t, cuts)


func _bike(what: String, yaw: float, at: Vector3) -> Node3D:
	var w = load("res://scripts/two_wheeler.gd").new()
	w.setup(what)
	w.set_physics_process(false)
	w.collision_layer = 0
	w.collision_mask = 0
	var thing: Node3D = load("res://scripts/riders/fallen_bike.gd").new()
	game.world.add_child(thing)
	thing.stand(w, what, Transform3D(Basis(Vector3.UP, yaw), at))
	return thing


## Seitlicher Versatz, bei dem genau `air` zwischen Blech und Rad bleibt, aus den Netzen in Streifen von 5 cm (unabhängig vom Spiel gerechnet).
func _offset(model: String, thing: Node3D, at: Vector3) -> float:
	var CO = load("res://scripts/contact/car_outline.gd")
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and mi.is_visible_in_tree():
			tris.append_array(Transform3D(Basis.IDENTITY, -at) * mi.global_transform * CO.triangles(mi.mesh))
	var need := -INF
	if not _car_bands.has(model):
		_car_bands[model] = _fine(CO.without_mirrors(CO.mesh_of(model)))
	var bike := _fine(tris)
	for a: Dictionary in _car_bands[model]:
		for b: Dictionary in bike:
			if absf(a["y0"] - b["y0"]) < 0.001:
				var right := -INF
				var left := INF
				for p: Vector2 in a["hull"]:
					right = maxf(right, p.x)
				for p: Vector2 in b["hull"]:
					left = minf(left, p.x)
				need = maxf(need, right - left)
	return need

var _car_bands := {}
var _lane := 0
var _why := ""


func _air() -> void:
	print("Knapp vorbei: Auto des Spielers")
	var models: Array = String(opts["wagen"]).split(",") if opts.has("wagen") else load("res://scripts/car_models.gd").NAMES
	for model: String in models:
		var early := 0
		var late := 0
		var n := 0
		for what: String in ["bike", "scooter"]:
			for yaw: float in [0.12, PI * 0.5]:
				for kmh: float in [8.0, 50.0, 110.0]:
					for air: float in [-0.08, 0.05, 0.1, 0.2, 0.4]:
						var fell: bool = await _pass(model, what, yaw, kmh / 3.6, air)
						n += 1
						early += int(fell and air > TOLERANCE)
						late += int(not fell and air < -TOLERANCE)
						if fell and air > TOLERANCE or not fell and air < -TOLERANCE:
							print("         %s %s %3.0f km/h, Luft %3.0f cm: %s" % [what, "quer" if yaw > 1.0 else "längs", kmh, air * 100.0, _why])
		ok(early == 0 and late == 0, "%-17s %d Vorbeifahrten: %d ohne Berührung umgefallen, %d trotz Berührung stehen geblieben" % [model, n, early, late])


func _pass(model: String, what: String, yaw: float, speed: float, air: float) -> bool:
	_lane += 1
	var at := Vector3(0, 0, 4000.0 - 8.0 * (_lane % 990))
	var thing := _bike(what, yaw, at)
	await physics_frame
	var x := -_offset(model, thing, at) - air
	game.eye = at
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(model, Color(0.14, 0.26, 0.42))
	game.add_child(v)
	v.place(Transform3D(Basis.IDENTITY, at + Vector3(x, 0, v.size.z * 0.5 + 1.2 + speed * 0.05)), Vector3(0, 0, -speed))
	v.set_driver(true)
	var high: float = v.global_position.y
	var hits: int = sys.run_over.stats["hits"]
	var fell := false
	while v.global_position.z > at.z - v.size.z * 0.5 - 1.2:
		v.linear_velocity = Vector3(0, 0, -speed)
		v.angular_velocity = Vector3.ZERO
		v.global_position = Vector3(x, high, v.global_position.z)        # auf der Schiene: Wer die Lage setzt, nimmt den Federn die Kraft
		sys.run_over.tick(v, 1.0 / 60.0)
		await physics_frame
		if not is_instance_valid(thing) or sys.run_over.stats["hits"] > hits or not thing.parked:
			fell = true
			_why = "Treffer" if sys.run_over.stats["hits"] > hits else "gestoßen"
			break
	if not fell:
		_why = "steht"
	await _clear(thing, v)
	return fell


func _clear(thing: Node, car: Node) -> void:
	if is_instance_valid(thing):
		thing.queue_free()
	sys.run_over.clear()
	sys.run_over._scan = 0.0
	car.queue_free()
	await physics_frame


func _traffic() -> void:
	print("Knapp vorbei: Verkehr")
	var TB = load("res://scripts/life/traffic/traffic_balance.gd")
	for model: String in ["bus_solo", "van", "kompakt", "firetruck"]:
		var early := 0
		var late := 0
		for yaw: float in [0.12, PI * 0.5]:
			for speed: float in [4.0, 13.0]:
				for air: float in [-0.08, 0.05, 0.2, 0.4]:
					_lane += 1
					var at := Vector3(0, 0, 4000.0 - 8.0 * (_lane % 990))
					var thing := _bike("bike", yaw, at)
					await physics_frame
					var x := -_offset(model, thing, at) - air
					game.eye = at
					var car := FakeTraffic.new()
					car.add_to_group("traffic_vehicles")
					var veh := FakeVeh.new()
					veh.model = model
					veh.hl = TB.DIMS[model][0]
					veh.hw = TB.DIMS[model][1]
					veh.speed = speed
					veh.node = car
					car.veh = veh
					game.add_child(car)
					var hits: int = sys.run_over.stats["hits"]
					var z: float = at.z + veh.hl + 1.5
					var fell := false
					while z > at.z - veh.hl - 1.2 and not fell:
						z -= speed / 60.0
						veh.pos = Vector2(x, z)
						car.global_position = Vector3(x, 0, z)
						sys.run_over.tick(null, 1.0 / 60.0)
						await physics_frame
						fell = not is_instance_valid(thing) or sys.run_over.stats["hits"] > hits or not thing.parked
					early += int(fell and air > TOLERANCE)
					late += int(not fell and air < -TOLERANCE)
					await _clear(thing, car)
		ok(early == 0 and late == 0, "%-17s 16 Vorbeifahrten: %d ohne Berührung umgefallen, %d trotz Berührung stehen geblieben" % [model, early, late])


# ====================================================================================================== Im Spiel

func _play() -> void:
	print("Paare in der Stadt")
	var R = load("res://scripts/contact/contact_rules.gd")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,riders,impact,finds,obstacles", "nocustomers": "1", "nopatrol": "1", "new": "1", "hour": "12", "stern": "0"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1500:
		await physics_frame
		n += 1
	main.day_night.running = false
	var traffic: Node = main.systems["traffic"]
	traffic.set_process(false)
	traffic.set_physics_process(false)
	for b in traffic.bodies.values():
		b.collision_layer = 0
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(60, 2, 300)
	cs.shape = sh
	deck.add_child(cs)
	main.add_child(deck)
	deck.global_position = Vector3(0, DECK - 1.0, 0)
	await physics_frame
	for whom: String in ["light", "heavy", "person", "bike", "rider", "mast", "car", "fixed"]:
		for speed: float in [2.8, 13.0]:
			var want: String = R.outcome("car", whom, speed)
			var got: Dictionary = await _meet(whom, speed)
			ok(not got.is_empty(), "Versuch „%s“ mit %.1f m/s kam zustande" % [whom, speed])
			if got.is_empty():
				continue
			ok(got["kind"] == whom, "%s wird als „%s“ erkannt (%s)" % [got["what"], whom, got["kind"]])
			ok(want in got["did"], "car trifft %-6s mit %4.1f m/s: erwartet %s, geschehen %s" % [whom, speed, want, str(got["did"])])


## Fährt einmal hinein und beschreibt, was geschah.
func _meet(whom: String, speed: float) -> Dictionary:
	var R = load("res://scripts/contact/contact_rules.gd")
	var at := Vector3(0, DECK, 0)
	var thing: Node3D = null
	var ob: Node = main.systems["obstacles"]
	var pole := {}
	match whom:
		"light":
			thing = main.physprops.make_body("chair", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.02, 0)))
		"heavy":
			thing = main.physprops.make_body("planter", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.02, 0)))
		"person":
			thing = load("res://scripts/pedestrian.gd").new()
			main.peds.add_child(thing)
			thing.setup(4711 + int(speed), {}, "civil")
			thing.stand_still(false)
			thing.global_position = at + Vector3(0, 0.05, 0)
			thing.set("keep_live", true)
		"bike":
			thing = main.riding._make_wheeler("bike", Transform3D(Basis(Vector3.UP, 0.4), at))
		"rider":
			# steht dort gerade jemand auf der Spur, entsteht keiner: nächster Ort, nächster Augenblick
			for i in 40:
				thing = main.systems["riders"].spawn_rider("bike", [Vector3(-4, 0, 31), Vector3(12, 0, 100), Vector3(-88, 0, 181), Vector3(60, 0, 150)][i % 4], Vector3.ZERO, 0.0)
				if thing != null:
					break
				await physics_frame
			if thing == null:
				return {}
			thing.veh.dir = Vector2(0, -1)
			thing.veh.speed = 0.0
			thing.veh.pos = Vector2.ZERO
			thing.sync_to_physics = false
			thing.global_transform = Transform3D(Basis.IDENTITY, at)
		"mast":
			thing = StaticBody3D.new()
			thing.set("name", "Pfosten")
			var mi := MeshInstance3D.new()
			var rod := CylinderMesh.new()
			rod.height = 2.6
			rod.top_radius = 0.03
			rod.bottom_radius = 0.03
			var st := SurfaceTool.new()
			st.append_from(rod, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
			mi.mesh = st.commit()
			main.add_child(mi)
			mi.global_position = at
			mi.add_child(thing)
			thing.set_meta("contact_kind", "mast")
			_round(thing, 0.06)
			pole = {"kind": "sign", "pos": at, "xf": mi.global_transform, "r": 0.06, "down": false, "node": mi}
			ob.masts.add(pole)
		"car":
			thing = main.spawn_vehicle("kompakt", Color.WHITE, Transform3D(Basis.IDENTITY, at))
		"fixed":
			thing = StaticBody3D.new()
			main.add_child(thing)
			thing.global_position = at
			_round(thing, 0.4)
	var kind: String = R.kind_of(thing)
	var what := String(thing.name)
	for i in 8:
		await physics_frame
	var z := 6.0 + speed * 0.8
	var car = main.spawn_vehicle("limousine", Color(0.2, 0.3, 0.6), Transform3D(Basis.IDENTITY, Vector3(0, DECK, z)))
	await physics_frame
	main.enter_vehicle(car)
	for i in 10:
		await physics_frame
	car.global_position = Vector3(0, car.global_position.y, z)
	car.linear_velocity = Vector3(0, 0, -speed)
	var start := thing.global_position
	var did := {}
	var events: Node = root.get_node("Events")
	var bike := func(p: Dictionary) -> void:
		did[["tip", "scratch", "break"][mini(int(p["stage"]), 2)] if int(p["stage"]) < 2 else "break"] = true
	var thrown := func(_p: Dictionary) -> void: did["throw"] = true
	events.on("bike_damaged", bike)
	events.on("traffic_rammed", thrown)
	var before: float = car.damage
	var seen: int = main.systems["impact"].stats.get("hits", 0) if main.systems["impact"].get("stats") != null else 0
	for i in int((z / speed + 1.2) * 60.0):
		car.test_input = Vector2(1.0 if car.forward_speed() < speed else 0.0, 0.0)
		if whom == "rider" and is_instance_valid(thing):
			main.systems["traffic"]._check_rams(car)
		await physics_frame
		if whom in ["light", "heavy"] and is_instance_valid(thing) and thing.global_position.distance_to(start) > 0.15:
			did["push"] = true
		if whom == "car" and thing.global_position.distance_to(start) > 0.1:
			did["push"] = true
		if whom == "car" and car.damage > before + 0.5:
			did["dent"] = true
		if whom == "fixed" and car.global_position.z < 6.0 and car.linear_velocity.length() < speed * 0.35:
			did["stop"] = true
		if whom == "mast" and (pole["down"] or not ob.masts.bent.is_empty()):
			did["tear" if pole["down"] and speed >= 11.0 else "kink"] = true
		if whom == "person" and is_instance_valid(thing):
			if thing.global_position.distance_to(start) > 0.15:
				did["nudge"] = true
				did["stumble"] = true
			if main.systems["impact"]._is_down(thing):
				did["fall"] = true
				if speed > 9.0:
					did["hard"] = true
	events.off("bike_damaged", bike)
	events.off("traffic_rammed", thrown)
	if main.current_vehicle != null:
		main.exit_vehicle()
	main.vehicles.remove_child(car)
	car.queue_free()
	if whom == "mast":
		ob.masts.mend_all()
		ob.masts.cells.erase(Vector2i(0, 0))
	for g: String in ["fallen_bikes", "twowheelers", "physprops"]:
		for x in get_nodes_in_group(g):
			if x is Node3D and x.global_position.y > DECK - 10.0:
				if x.is_in_group("twowheelers") and x in main.riding.wheelers:
					main.riding.release(x)
				else:
					x.queue_free()
	ob.run_over.clear()
	main.systems["riders"]._clear_all()
	if is_instance_valid(thing):
		if whom == "car":
			main.vehicles.remove_child(thing)
		thing.queue_free()
	for i in 4:
		await physics_frame
	return {"kind": kind, "what": what, "did": did.keys(), "seen": seen}


func _round(body: Node3D, r: float) -> void:
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	body.add_child(cs)
