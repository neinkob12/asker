extends SceneTree
## Prüfskript Überfall (docs/ueberfaelle.md): godot --headless --path godot --fixed-fps 60 --script tools/check_robbery.gd
##   --nur=raeume [--teil=1/3]  jeder Laden mit Kasse, wie er im Haus steht: Weg zur Kasse, Hände an Lade, Geld und Theke, Füße
##   --nur=ablauf               Wegsehen, Druck, Charaktere, Abbrüche mitten im Griff, Körpergrößen (auch mit --fixed-fps 30 und 45)
##   --nur=weite                je Ladenart: Der Verkäufer steht 2 bis 5 m Fußweg weg (Regal, Küche) und kommt selbst zur Kasse
##   --nur=strasse              Geldbörse auf der Straße: vier Arten, verschiedene Körper, Wegsehen, Abbrüche
## `--laden=<kennung>` prüft einen Raum und nennt die Einzelwerte.

const MISS_MAX := 0.030                  # m: so weit darf die Hand beim Greifen und Ablegen daneben sein
const TIME_MAX := 9.0                     # s: länger lässt der Verkäufer niemanden warten
const SLIP_MAX := 0.16                   # m: Weg des ruhigeren Fußes im ganzen Ablauf (`check_steps` erlaubt im bloßen Stehen 0,35 m in 15 s)

var fails := 0
var total := 0
var late: Node


class Late extends Node:
	signal done

	func _init() -> void:
		process_priority = 100000

	func _process(_delta: float) -> void:
		done.emit()


func ok(good: bool, what: String, more := "") -> void:
	total += 1
	if not good:
		fails += 1
	print("%s  %s%s" % ["ok  " if good else "FEHL", what, "  (%s)" % more if more != "" else ""])


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	late = Late.new()
	root.add_child(late)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 2.2, 1)
	cam.make_current()
	var only := _opt("nur", "")
	if only in ["", "raeume"]:
		await _rooms()
	if only in ["", "ablauf"]:
		await _course()
	if only in ["", "weite"]:
		await _far()
	if only in ["", "strasse"]:
		await _street()
	print("%d geprüft, %d Fehler" % [total, fails])
	quit(1 if fails > 0 else 0)


# --- Alle Läden --------------------------------------------------------------------------------------------------------------------

func _rooms() -> void:
	var part := _opt("teil", "1/1").split("/")
	var only := _opt("laden", "")
	var i := 0
	var tills := 0
	var worst := 0.0
	for shop: Dictionary in ShopKinds.shops():
		if not bool(shop.get("enterable", false)):
			continue
		i += 1
		if (only != "" and String(shop["id"]) != only) or (only == "" and i % int(part[1]) != int(part[0]) - 1):
			continue
		var kind := ShopKinds.interior(shop, ShopKinds.def_of(shop))
		var st: RefCounted = (load("res://tools/robbery_stage.gd") as GDScript).make(self, shop)
		if (st.info["till"] as Dictionary).is_empty():
			ok(kind == "bank", "%s: nur die Bank hat keine Kasse" % shop["id"], kind)
			st.clear()
			continue
		tills += 1
		_look_at_clerk(st)
		await _frames(0.6)                   # steht erst einmal ruhig an seinem Platz
		var r := await _rob(st, "calm", 5)
		worst = maxf(worst, r["miss"])
		var why: Array = []
		if not r["done"]:
			why.append("nicht fertig, Schritt %d" % r["step"])
		if r["jumped"]:
			why.append("kam nicht an die Kasse")
		if float(r["miss"]) > MISS_MAX:
			why.append("Hand %d mm daneben" % int(float(r["miss"]) * 1000.0))
		if float(r["slip"]) > SLIP_MAX:
			why.append("Füße rutschen %d cm" % int(float(r["slip"]) * 100.0))
		if float(r["deep"]) > 0.03:
			why.append("Hand %d mm in der Theke" % int(float(r["deep"]) * 1000.0))
		if int(r["laid"]) != 5:
			why.append("%d von 5 Scheinen" % r["laid"])
		if float(r["time"]) > TIME_MAX:
			why.append("braucht %.1f s" % r["time"])
		ok(why.is_empty(), "%s (%s)" % [shop["id"], kind], ", ".join(why) if not why.is_empty() else "%.1f s, Weg %.1f s, Hand %d mm, Füße %.1f cm" % [r["time"], r["walked"],
				int(float(r["miss"]) * 1000.0), float(r["slip"]) * 100.0])
		if only != "":
			print(r)
		st.clear()
		await process_frame
	print("%d Läden mit Kasse, schlechtester Griff %d mm" % [tills, int(worst * 1000.0)])


## Die Kamera nah an den Verkäufer: Weiter weg rechnet das Spiel seine Füße nicht mehr genau (`FEET_RANGE`), dann misst die Prüfung falsch.
func _look_at_clerk(st: RefCounted) -> void:
	root.get_camera_3d().global_position = (st.info["clerk"] as Vector3) + Vector3(0, 1.6, 0) + Vector3(0, 0, 4).rotated(Vector3.UP, float(st.info["clerk_yaw"]))


## Ein ganzer Überfall. Misst je Bild die gezeigten Knochen.
func _rob(st: RefCounted, temper: String, count: int, limit := 14.0) -> Dictionary:
	var ped: Node3D = st.clerk
	var act: Node = st.rob(st.customer(), temper, count)
	var probe := _feet(ped)
	var r := {"done": false, "deep": 0.0}
	var step := 1.0 / _fps()
	var time := 0.0
	var top := float((st.info["till"] as Dictionary)["top"])
	while time < limit:
		await late.done
		time += step
		if time < 0.05:                      # die Messfühler sitzen erst nach dem ersten Bild am Fuß
			_slide(probe)
			probe["slip"] = 0.0
			continue
		var had := float(probe.get("slip", 0.0))
		_slide(probe)
		if (_opt("laden", "") != "" or OS.has_environment("SLIP")) and float(probe.get("slip", 0.0)) - had > 0.004:
			print("    %.2f s rutscht %.1f mm, Schritt %d, %s, Tempo %.2f" % [time, (float(probe["slip"]) - had) * 1000.0, act.now, ped.steps.kind, Vector2(ped.velocity.x, ped.velocity.z).length()])
		if not is_instance_valid(act):
			break
		if int(act.now) == 3:
			var tip: Vector3 = act.tips_world(act._take)
			var rel: Vector3 = tip - (act.till as Transform3D).origin
			if rel.z > -0.26 and rel.z < 0.3:
				r["deep"] = maxf(r["deep"], top - tip.y)
		if act.done:
			r["done"] = true
			break
	if is_instance_valid(act):
		r["jumped"] = act.jumped
		r["miss"] = (act.grabs as Array).max() if not (act.grabs as Array).is_empty() else 9.0
		r["walked"] = act.walked
		r["laid"] = act.laid
		r["step"] = act.now
		r["grabs"] = act.grabs
	if _opt("laden", "") != "":
		print("  Abstand des Ziels vom Arm am Ende ", act.misses if is_instance_valid(act) else {}, " steht ", ped.global_position, " soll ", act.stand, " Rumpf ", act._lean, " Ablage ", act.pad, act.pad_half, " steht (Kasse) ", (act.till as Transform3D).affine_inverse() * act.stand)
	r["time"] = time
	r["slip"] = float(probe.get("slip", 0.0))
	return r


## Bilder je Sekunde dieses Laufs (`--fixed-fps` steht nicht in den Argumenten, die ein Skript sieht).
func _fps() -> float:
	return 1.0 / root.get_process_delta_time()


## Die Ballen so, wie sie im fertigen Bild stehen: gelesen, wenn alle Schichten am Skelett durch sind. Mitten im Bild ist der Körper schon
## vorgerückt, die Füße aber noch nicht zurückgesetzt, dann rutscht scheinbar jeder.
func _feet(ped: Node3D) -> Dictionary:
	var out := {}
	var sk: Skeleton3D = ped.skeleton
	for s: String in ["L", "R"]:
		var bone := sk.find_bone("DEF-toe." + s)
		var here := sk.global_transform * sk.get_bone_global_pose(bone).origin
		out[s] = {"bone": bone, "now": here, "last": here}
	sk.skeleton_updated.connect(func() -> void:
		for s: String in ["L", "R"]:
			out[s]["now"] = sk.global_transform * sk.get_bone_global_pose(out[s]["bone"]).origin)
	return out


## Weg des ruhigeren der beiden Füße, solange ein Ballen am Boden ist (wie `check_steps`): Einer muss immer stehen.
func _slide(probe: Dictionary) -> void:
	var least := INF
	var ground := INF
	for s: String in ["L", "R"]:
		var d: Dictionary = probe[s]
		var at: Vector3 = d["now"]
		var was: Vector3 = d["last"]
		ground = minf(ground, at.y)
		if at.y < 0.06:
			least = minf(least, Vector2(at.x - was.x, at.z - was.z).length())
		d["last"] = at
	if least < 0.1 and ground < 0.03:
		probe["slip"] = float(probe.get("slip", 0.0)) + least


# --- Ablauf an einer Kasse ----------------------------------------------------------------------------------------------------------

func _shop(id: String) -> Dictionary:
	for s: Dictionary in ShopKinds.shops():
		if String(s["id"]) == id:
			return s
	return {}


func _stage(id: String, body := -1, size := 0.0) -> RefCounted:
	return (load("res://tools/robbery_stage.gd") as GDScript).make(self, _shop(id), body, size)


func _count(from: Node, name_of: String) -> int:
	return from.find_children(name_of + "*", "", true, false).size()


func _frames(n: float) -> void:
	for i in int(n * _fps()):
		await late.done


func _course() -> void:
	print("Ablauf (%d Bilder je Sekunde)" % int(_fps()))
	var home := "bonnerstr-11-kiosk"
	# Verschiedene Körper, Charaktere und Bildraten: Die Hand trifft immer
	var times := {}
	for temper: String in ["timid", "calm", "stubborn", "alarm"]:
		for body: int in [3, 14, 27]:
			var st := _stage(home, body, {3: 0.87, 14: 0.96, 27: 1.06}[body])
			await _frames(0.6)
			var knobs := [0]
			var act_of := func() -> void:
				if st.act != null and not st.act.knob.is_connected(_noop):
					st.act.knob.connect(_noop)
					st.act.knob.connect(func() -> void: knobs[0] += 1)
			act_of.call_deferred()
			var r := await _rob(st, temper, 4)
			times[temper] = maxf(float(times.get(temper, 0.0)), r["time"])
			ok(r["done"] and float(r["miss"]) <= MISS_MAX + 0.01 and int(r["laid"]) == 4 and float(r["slip"]) <= SLIP_MAX and not r["jumped"] and knobs[0] == (1 if temper == "alarm" else 0),
					"%s, Person %d (Größe %.2f)" % [temper, body, st.clerk.model.scale.y], "%.1f s, Hand %d mm, Füße %.1f cm, Knopf %d" % [r["time"], int(float(r["miss"]) * 1000.0), float(r["slip"]) * 100.0, knobs[0]])
			st.clear()
			await process_frame
	ok(times["timid"] < times["calm"] and times["stubborn"] > times["calm"] + 0.8, "Ängstliche sind schneller, Trotzige brauchen einen zweiten Anlauf", str(times))

	# Wegsehen und Druck
	var plain := await _timed(home, func(_a: Node, _t: float) -> void: pass)
	var away := await _timed(home, func(a: Node, t: float) -> void: a.set_rate(0.18 if t > 1.0 and t < 3.0 else 1.0))
	var shot := await _timed(home, func(a: Node, t: float) -> void:
		if absf(t - 1.0) < 0.5 / _fps():
			a.warn_shot()
		a.set_rate(1.0))
	var hit := await _timed(home, func(a: Node, t: float) -> void:
		if absf(t - 1.4) < 0.5 / _fps():
			a.ped.take_hit(Vector3(0, 0, -1), 15.0, Vector3.ZERO)
		a.set_rate(1.0))
	ok(hit < plain - 0.2, "Ein Schlag treibt ihn an, er macht weiter", "%.1f statt %.1f s" % [hit, plain])
	ok(away > plain + 1.2, "Zwei Sekunden Wegsehen kosten Zeit", "%.1f statt %.1f s" % [away, plain])
	ok(shot < plain - 0.6, "Ein Warnschuss macht ihn schneller", "%.1f statt %.1f s" % [shot, plain])

	# Abbruch zu jeder Zeit: nichts bleibt in der Luft, die Figur ist frei
	for what: String in ["tot", "umgehauen", "waffe weg", "geht"]:
		for at: float in [0.3, 1.1, 1.5, 1.9, 2.1, 2.3, 2.6, 3.2]:
			var st := _stage(home, 14)
			await _frames(0.6)
			var act: Node = st.rob(st.customer(), "calm", 17)
			await _frames(at)
			var p: Node3D = st.clerk
			var laid: int = act.laid
			match what:
				"tot":
					p.die(Vector3(0, 0, -1))
				"umgehauen":
					p.take_hit(Vector3(0, 0, -1), 500.0, st.customer())
				"waffe weg":
					act.cancel()
					p.release_threat()
				_:
					act.cancel()
			await _frames(0.9)
			var loose := 0
			for v: Node in st.room.find_children("Ding*", "", true, false):
				if v.get_parent() == p.skeleton:
					loose += 1
			ok(p.holdup == null and loose == 0 and st.room.find_child("Geld", true, false).get_child_count() == (laid - 2 if laid > 0 else 0) and absf(float(p.foot_lock.hurry) - 1.0) < 0.01,
					"Abbruch „%s“ nach %.1f s" % [what, at], "%d Scheine abgelegt, %d gefallen" % [laid, _count(st.room, "Gefallen")])
			st.clear()
			await process_frame
	for at: float in [0.4, 1.9, 2.4]:                        # Laden weggeräumt
		var st := _stage(home, 14)
		await _frames(0.6)
		var act: Node = st.rob(st.customer(), "calm", 4)
		await _frames(at)
		st.clear()
		await _frames(0.2)
		ok(not is_instance_valid(act), "Laden nach %.1f s weggestreamt" % at)


func _far() -> void:
	print("Von weiter weg (%d Bilder je Sekunde)" % int(_fps()))
	var seen := {}
	for shop: Dictionary in ShopKinds.shops():
		var kind := ShopKinds.interior(shop, ShopKinds.def_of(shop))
		if not bool(shop.get("enterable", false)) or kind == "bank" or seen.has(kind):
			continue
		seen[kind] = true
		var st := _stage(shop["id"])
		await _frames(0.2)
		var space: PhysicsDirectSpaceState3D = st.room.get_world_3d().direct_space_state
		var probe: Node = st.rob(st.customer(), "calm", 1)      # nur, um seinen Platz an der Kasse zu erfahren
		var goal: Vector3 = probe.stand
		probe.cancel()
		st.clerk.release_threat()
		var best := 0.0
		var from := Vector3.ZERO
		for x in range(-20, 21):
			for z in range(-20, 21):
				var c: Vector3 = goal + Vector3(x, 0, z) * 0.25
				var way: PackedVector3Array = st.grid.path(space, c, goal, 0.0)
				if way.is_empty() or way[0].distance_to(c) > 0.5 or way[way.size() - 1].distance_to(goal) > 0.35:
					continue
				var far := c.distance_to(way[0])
				for i in way.size() - 1:
					far += way[i].distance_to(way[i + 1])
				if far > best and far < 5.0 and st.grid.free_near(space, c).distance_to(c) < 0.15:
					best = far
					from = c
		if best < 1.2:
			print("      %s: hinter der Theke kein weiterer Weg (%.1f m)" % [kind, best])
			st.clear()
			continue
		_look_at_clerk(st)
		st.clerk.global_position = from + Vector3(0, 0.02, 0)
		await _frames(0.6)
		var r := await _rob(st, "calm", 3)
		ok(r["done"] and not r["jumped"] and float(r["miss"]) <= MISS_MAX and float(r["slip"]) <= SLIP_MAX + 0.05 * best, "%s: %.1f m bis zur Kasse" % [kind, best],
				"%.1f s, davon Weg %.1f s, Hand %d mm, Füße %.1f cm, gesetzt %s" % [r["time"], r["walked"], int(float(r["miss"]) * 1000.0), float(r["slip"]) * 100.0, r["jumped"]])
		st.clear()
		await process_frame


func _noop() -> void:
	pass


func _timed(id: String, each: Callable) -> float:
	var st := _stage(id, 14)
	await _frames(0.6)
	var act: Node = st.rob(st.customer(), "calm", 4)
	var t := 0.0
	while t < 15.0 and is_instance_valid(act) and not act.done:
		each.call(act, t)
		await late.done
		t += 1.0 / _fps()
	st.clear()
	await process_frame
	return t


# --- Straße -------------------------------------------------------------------------------------------------------------------------

func _street() -> void:
	print("Straße (%d Bilder je Sekunde)" % int(_fps()))
	var stage: GDScript = load("res://tools/robbery_stage.gd")
	for plan: String in ["notes", "whole", "throw", "fight"]:
		for body: int in [3, 11, 12, 21]:
			for spot: String in ["hose", "jacke", "tasche"]:
				var st: RefCounted = stage.street(self, body)
				await _frames(0.6)
				var act: Node = st.hold_up(Vector3(0, 0, 1.9), plan, spot)
				var probe := _feet(st.clerk)
				var t := 0.0
				var miss := 0.0
				var gap := 0.0
				while t < 6.0 and not act.done:
					await late.done
					t += 1.0 / _fps()
					_slide(probe)
					if t < 0.05:
						probe["slip"] = 0.0
					for s: String in ["L", "R"]:
						if act.arrived(s):
							miss = maxf(miss, act.misses.get(s, 0.0))
						gap = maxf(gap, act.hold_gap.get(s, 0.0))
				await late.done
				var reach_of := 0.0
				var got: Node3D = null
				if plan in ["notes", "whole"]:
					reach_of = act.tips_world(act._o_hand if plan == "notes" else act._t_hand).z
				got = act.hand_over()
				var good: bool = act.done and miss <= MISS_MAX and gap < 0.06 and float(probe.get("slip", 0.0)) <= SLIP_MAX and (got != null) == (plan != "fight")
				if plan in ["notes", "whole"]:
					good = good and reach_of > 0.35
				ok(good and absf(t - ActionsBalance.ROB_TIME) < 0.3, "%s aus %s, Person %d" % [plan, spot, body], "%.1f s, Hand %d mm, Füße %.1f cm, reicht %.2f m vor" % [t, int(miss * 1000.0), float(probe.get("slip", 0.0)) * 100.0, reach_of])
				if got != null and not got is RigidBody3D:
					got.queue_free()
				st.clerk._begin_flee()
				await _frames(1.0)
				var held := 0
				for q in st.room.get_children():
					if q.name.begins_with("Ding") or q.name.begins_with("Scheine") or q.name.begins_with("Boerse"):
						held += 1
				if st.clerk.holdup != null or held > 0:
					ok(false, "danach ist nichts mehr in der Hand", "%d" % held)
				st.clear()
				await process_frame
	for at: float in [0.3, 0.7, 1.0, 1.3, 1.6]:
		for what: String in ["tot", "treffer", "waffe weg", "gelöscht"]:
			var st: RefCounted = stage.street(self, 11)
			await _frames(0.6)
			var act: Node = st.hold_up(Vector3(0, 0, 1.9), "notes", "hose")
			await _frames(at)
			var p: Node3D = st.clerk
			match what:
				"tot":
					p.die(Vector3(0, 0, -1))
				"treffer":
					p.take_hit(Vector3(0, 0, -1), 20.0, Vector3(0, 0, 1.9))
				"waffe weg":
					act.cancel()
					p.release_threat()
				_:
					p.queue_free()
			await _frames(0.9)
			var free := 0
			for q in st.room.get_children():
				if q.name.begins_with("Ding") or q.name.begins_with("Scheine") or q.name.begins_with("Boerse"):
					free += 1
			ok(free == 0 and (what == "gelöscht" or p.holdup == null), "Abbruch „%s“ nach %.1f s: nichts schwebt" % [what, at], "%d gefallen" % _count(st.room, "Gefallen"))
			st.clear()
			await process_frame
