extends SceneTree
## Der Spieler wird angefahren (Auftrag 66), im Prüfstand ohne die Stadt: Flug, Schaden, Kamera und Aufstehen zu Fuß und auf jedem Zweirad,
## Vergleich mit einem Passanten, dazu alles, was dazwischenkommen kann (zweites Auto, Bahn, Tod und Joint, Aufgeben, Festnahme, Wand, Bus).
##   godot --headless --path godot --fixed-fps 60 --script tools/check_player_hit.gd [-- --teil=stoss|sonder]

var lab
var checks := 0
var failures := 0
var hz := 60.0


## Eine Bahn, wie `impact` sie sieht: ein Wagenteil, fährt geradeaus nach −Z.
class Zug extends Node3D:
	var speed := 8.0
	var parts: Array = []
	var train := {"s": 0.0, "id": 7}
	var track: RefCounted = Gleis.new()

	func _init() -> void:
		var b := Node3D.new()
		add_child(b)
		parts = [{"body": b, "len": 24.0, "half_w": 1.3}]
		add_to_group("trams")

	func _physics_process(dt: float) -> void:
		global_position.z -= speed * dt


class Gleis extends RefCounted:
	func dir_at(_s: float) -> Vector3:
		return Vector3(0, 0, -1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--teil="):
			part = a.trim_prefix("--teil=")
	await process_frame
	seed(5)
	lab = load("res://tools/hit_lab.gd").new()
	await lab.full(self, false)
	if part in ["", "stoss"]:
		await _hits()
	if part in ["", "sonder"]:
		await _special()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _fresh(kind := "", yaw := PI * 0.5):
	await lab.clear()
	lab.gs.down = false
	lab.gs.health = 100.0
	lab.player.down_t = 0.0
	if not lab.player.active:
		lab.player.set_active(true)
	var w = lab.seat_player(kind, Vector3.ZERO, yaw)
	await ticks(6)
	return w


## Ein Auto trifft den Spieler. Gibt die Messwerte zurück und wartet, bis er wieder steht (oder liegen bleibt).
func _run(kind: String, kmh: float, model := "klein", vkind := "car", half := Vector2(0.95, 1.965)) -> Dictionary:
	var w = await _fresh(kind)
	var v0 := kmh / 3.6
	var v = lab.traffic_vehicle(vkind, model, Vector3(0, 0, half.y + 0.6 + v0 * 0.25), v0, half)
	var you = lab.impact.you
	var n0: int = lab.impact.stats["player_hits"]
	var out := {"hit": false, "top": 0.0, "way": 0.0, "steps": [], "jump": 0.0, "low": 9.0, "up": -1.0, "hits": 0, "car": v, "w": w, "cam": true, "drops": 0}
	var hp := 100.0
	var cam_was := Vector3.INF
	var t := 0
	for i in 1300:
		await physics_frame
		if lab.gs.health < hp - 0.01:
			out["drops"] += 1
			hp = lab.gs.health
		if you.active():
			out["hit"] = true
			t += 1
			var h: Vector3 = you.hips()
			out["top"] = maxf(out["top"], h.y)
			out["low"] = minf(out["low"], h.y)
			out["way"] = Vector2(h.x, h.z).length()
			if not you.cam.current:
				out["cam"] = false
			if cam_was != Vector3.INF:
				out["jump"] = maxf(out["jump"], you.cam.global_position.distance_to(cam_was))
			cam_was = you.cam.global_position
			if lab.gs.down and t > 420:
				break
		elif out["hit"]:
			out["up"] = t / 60.0
			break
		elif i > 200:
			break
	out["hits"] = int(lab.impact.stats["player_hits"]) - n0
	out["damage"] = 100.0 - lab.gs.health
	return out


func _hits() -> void:
	print("Stoß")
	for kind: String in ["", "bike", "scooter", "moped", "motorbike"]:
		var who := "zu Fuß" if kind == "" else kind
		var ways := []
		for kmh: float in [15.0, 30.0, 50.0]:
			var r := await _run(kind, kmh)
			ways.append(r["way"])
			ok(r["hit"] and r["hits"] == 1 and r["drops"] == 1, "%s %d km/h: ein Treffer, einmal Schaden (%.0f), %.1f m weit, %.2f m hoch, steht nach %.1f s" % [who, kmh, r["damage"], r["way"], r["top"], r["up"]])
			ok(r["low"] > -0.05 and r["cam"] and r["jump"] < 0.6, "%s %d km/h: nicht durch den Boden, Kamera folgt ruhig (größter Schritt %.2f m)" % [who, kmh, r["jump"]])
			ok(r["up"] > 1.0 and r["up"] < 10.0 and lab.player.active and lab.player.can_act(), "%s %d km/h: danach steht er und kann handeln" % [who, kmh])
			ok(lab.player.camera.current and lab.riding.mounted == null, "%s %d km/h: Blick zurück in den Augen" % [who, kmh])
			ok(r["car"].speed == 0.0, "%s %d km/h: der Wagen hat angehalten" % [who, kmh])
			if kind != "" and kmh == 30.0:
				var t := 0
				while not lab.riding.wheelers.has(r["w"]) and t < 600:
					await physics_frame
					t += 1
				ok(is_instance_valid(r["w"]) and lab.riding.wheelers.has(r["w"]) and r["w"].fallen > 0.0, "%s: das Fahrzeug liegt wieder als Fahrzeug da" % who)
				lab.riding.mount(r["w"])
				ok(lab.riding.mounted == r["w"], "%s: und lässt sich wieder nehmen" % who)
		ok(ways[0] < ways[1] and ways[1] < ways[2] and ways[2] > 9.0, "%s: schneller heißt weiter (%.1f, %.1f, %.1f m)" % [who, ways[0], ways[1], ways[2]])
	var dead := await _run("", 80.0)
	ok(lab.gs.down and dead["damage"] >= 99.9, "80 km/h überlebt er nicht")
	var slow := await _run("", 7.0)
	ok(not slow["hit"] and not lab.gs.down, "7 km/h werfen ihn nicht um (Schaden %.1f)" % slow["damage"])


func _special() -> void:
	print("Was dazwischenkommt")
	var you = lab.impact.you
	for e: Array in [["bus", "bus_solo", Vector2(1.27, 6.0), 40.0], ["police", "kombi", Vector2(0.95, 2.3), 40.0], ["ambulance", "van", Vector2(1.0, 2.6), 40.0]]:
		var r := await _run("bike", e[3], e[1], e[0], e[2])
		ok(r["hit"] and r["way"] > 4.0 and r["drops"] == 1, "%s trifft ihn auf dem Rad (%.1f m, Schaden %.0f)" % [e[0], r["way"], r["damage"]])
	# Zweites Auto, während er liegt
	await _fresh()
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 4.5), 30.0 / 3.6)
	await ticks(110)
	ok(you.active(), "er liegt")
	var hp: float = lab.gs.health
	var at: Vector3 = you.hips()
	var second = lab.traffic_vehicle("car", "klein", Vector3(at.x, 0, at.z + 5.0), 30.0 / 3.6)
	await ticks(40)
	ok(lab.gs.health < hp and int(lab.impact.stats["player_overruns"]) >= 1, "das zweite Auto überrollt ihn (Gesundheit %.0f → %.0f)" % [hp, lab.gs.health])
	var after: float = lab.gs.health
	second.pos = Vector2(80, 80)
	await _until_up()
	ok(is_equal_approx(lab.gs.health, after) and (lab.gs.down or lab.player.active), "danach kein weiterer Schaden")
	# Die Bahn: im Stehen, auf dem Zweirad und im Liegen
	for kind: String in ["", "bike", "motorbike"]:
		var w0 = await _fresh(kind)
		var zug := Zug.new()
		zug.position = Vector3(0, 0, 15.0)
		root.add_child(zug)
		var n: int = lab.impact.stats["player_hits"]
		for i in 60:
			await physics_frame
			if you.active():
				break
		var who := "zu Fuß" if kind == "" else kind
		ok(you.active() and lab.riding.mounted == null, "Bahn mit 29 km/h trifft ihn %s: er fliegt" % who)
		var h1: float = lab.gs.health
		ok(h1 < 100.0 and int(lab.impact.stats["player_hits"]) - n <= 1, "Bahn %s: einmal Schaden (Gesundheit %.0f)" % [who, h1])
		zug.queue_free()
		await _until_up()
		ok(lab.gs.down or (lab.player.active and lab.player.global_position.y > -0.1), "Bahn %s: danach steht er oder ist tot" % who)
		if is_instance_valid(w0) and w0 != null and lab.riding.wheelers.has(w0):
			lab.riding.release(w0)
	await _fresh()
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 4.5), 30.0 / 3.6)
	await ticks(110)
	ok(you.active() and not lab.gs.down, "er liegt im Gleis und lebt")
	var over := Zug.new()
	over.position = you.hips() * Vector3(1, 0, 1) + Vector3(0, 0, 18.0)
	root.add_child(over)
	await ticks(80)
	ok(lab.gs.down and you.active(), "die Bahn überrollt den Liegenden: tot, er bleibt liegen")
	over.queue_free()
	# Tod im Flug, dann Joint
	await _fresh("scooter")
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 8.0), 80.0 / 3.6)
	await ticks(300)
	ok(lab.gs.down and you.active() and lab.player.down_t > 0.9, "tot: er bleibt liegen, die Wahl erscheint")
	ok(lab.player.global_position.distance_to(Vector3(you.hips().x, 0, you.hips().z)) < 0.5, "der Spieler ist dort, wo der Körper liegt")
	lab.gs.joints = maxi(int(lab.gs.joints), 1)
	lab.gs.down = false
	lab.gs.health = 35.0
	lab.player.begin_stand_up(1.0)
	await ticks(90)
	ok(not you.active() and lab.player.active and lab.player.camera.current, "Joint: zurück in den eigenen Augen")
	await ticks(150)
	ok(lab.player.can_act() and lab.player.down_t < 0.05, "und wieder auf den Beinen")
	# Aufgeben: der Spieler wird versetzt
	await _fresh()
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 8.0), 80.0 / 3.6)
	await ticks(200)
	lab.gs.down = false
	lab.gs.health = 100.0
	lab.player.global_position = Vector3(30, 0.1, 30)
	await ticks(3)
	ok(not you.active() and lab.player.active and lab.player.global_position.distance_to(Vector3(30, 0.1, 30)) < 1.0, "versetzt (Aufgeben, neues Spiel): der Sturz endet dort")
	ok(not you.body.visible, "der Körper ist weg")
	# Festnahme mitten im Flug
	await _fresh("moped")
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 5.0), 40.0 / 3.6)
	await ticks(40)
	ok(you.active(), "er fliegt")
	lab.game.busy_scene = true
	await ticks(3)
	ok(not you.active() and lab.player.active, "Festnahme im Flug: sofort wieder er selbst")
	lab.game.busy_scene = false
	# Wand in der Flugbahn
	await _fresh()
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(14, 6, 0.4)
	wall.add_child(cs)
	wall.position = Vector3(0, 3, -5)
	root.add_child(wall)
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 6.0), 50.0 / 3.6)
	await ticks(30)
	await _until_up()
	ok(lab.player.active and lab.player.global_position.z > -4.9 or absf(lab.player.global_position.x) > 7.0, "gegen die Wand: er steht davor auf, nicht dahinter (%.1f | %.1f)" % [lab.player.global_position.x, lab.player.global_position.z])
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, lab.player.global_position + Vector3(0, 0.95, 0))
	q.collision_mask = 1 | 4
	ok(lab.player.get_world_3d().direct_space_state.intersect_shape(q).is_empty(), "und steckt nirgends fest")
	wall.queue_free()
	# Selbst jemanden anfahren
	for kind: String in ["bike", "scooter", "moped", "motorbike"]:
		await _fresh("", 0.0)
		lab.player.global_position = Vector3(20, 0.05, 20)
		var p = lab.ped(Vector3(0, 0.05, -5.0))                 # erst der Passant: Er kommt am Ursprung in die Welt
		await ticks(4)
		var w = lab.seat_player(kind, Vector3.ZERO, 0.0)
		await ticks(2)
		w.speed = 5.5 if kind in ["bike", "scooter"] else 10.0
		var hp0: float = p.health
		var v_was: float = w.speed
		Input.action_press("move_forward")
		for i in 90:
			await physics_frame
			if p.health < hp0:
				break
		Input.action_release("move_forward")
		await ticks(3)
		ok(p.state != p.State.RAGDOLL or lab.hips(p).z < -4.5, "%s: der Passant fliegt nach vorn" % kind)
		ok(p.health < hp0, "%s mit %.0f km/h: der Passant wird umgefahren (Schaden %.0f, %s)" % [kind, v_was * 3.6, hp0 - p.health, "ich stürze" if you.active() else "ich bleibe oben"])
		await _until_up()
		p.queue_free()
	ok(lab.player.global_position.y > -0.1, "am Ende steht er auf dem Boden")


func _until_up() -> void:
	for i in 1100:
		if not lab.impact.you.active() or lab.gs.down:
			return
		await physics_frame
