extends SceneTree
## Leute schlagen zurück (Auftrag 63, Thema 11): schlägt 100 verschiedene Leute und zählt, was sie danach wirklich tun.
## Dazu: gezogene Waffe, Aufgeben, Deckung und Ausweichen, Umstehende, Streit von selbst.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_brawl.gd [-- --nur=eins|drei|waffe|umfeld] [--n=100]

class Holder extends Node:
	var pl
	var on := false
	func _physics_process(_d: float) -> void:
		if on:
			pl.blocking = true

const DT := 1.0 / 60.0
var failures := 0
var checks := 0
var main: Node
var GS: Node
var pl
var Ped


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Ped = load("res://scripts/pedestrian.gd")
	GS = root.get_node("GameState")
	GS.save_path = "user://check_brawl_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": _arg("systeme", "crime,actions,figures,wanted,feel,brawl"), "nocustomers": "1", "nopatrol": "1", "hour": "13.0", "new": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 1200:
		await physics_frame
		n += 1
	pl = main.player
	main.day_night.running = false
	await frames(20)
	var only := _arg("nur")
	var count := int(_arg("n", "100"))
	if only in ["", "eins"]:
		await _fists(count, 1)
	if only in ["", "drei"]:
		await _fists(count, 3)
	if only in ["", "waffe"]:
		await _gun(count)
	if only in ["", "umfeld"]:
		await _loser()
		await _guard()
		await _bystanders()
		await _trouble()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	GS.delete_save()
	quit(1 if failures > 0 else 0)


func _spawn(i: int, dist: float) -> Node:
	var p = Ped.new()
	main.peds.add_child(p)
	p.setup(3000 + i * 17)
	var fwd: Vector3 = -pl.global_transform.basis.z
	p.global_position = pl.global_position + fwd * dist
	p.look_yaw = p.yaw_to(pl.global_position)
	p.rotation.y = p.look_yaw
	p.stand_still(false)
	return p


## Der Spieler schlägt so oft wie beim Klicken (alle 0,5 s) `punches`-mal zu, dreht sich mit und wartet dann.
func _fists(count: int, punches: int) -> void:
	if true:
		main.systems["brawl"].enabled = false            # hier zählt nur, was der Geschlagene selbst tut
		var tally := {}
		var hits_back := 0
		var hurt := 0.0
		for i in count:
			GS.health = 100.0
			GS.down = false
			GS.set_attention(0.0)
			pl.global_position = main.spawn_point + Vector3(0, 0.1, 0)
			pl.velocity = Vector3.ZERO
			pl.rotation.y = 0.0
			await frames(4)
			var p = _spawn(i, 1.2)
			await frames(6)
			var start: float = GS.health
			var seen := {}
			for k in punches:
				if is_instance_valid(p):
					main._on_punch_hit(p, -pl.global_transform.basis.z)
				for f in 30:
					await physics_frame
					if is_instance_valid(p):
						seen[p.state] = true
			for f in 300:
				await physics_frame
				if not is_instance_valid(p):
					break
				seen[p.state] = true
				if GS.health < start - 0.5:
					break
			var what := "steht nur da"
			if GS.health < start - 0.5:
				what = "schlägt und trifft"
				hits_back += 1
				hurt += start - GS.health
			elif seen.has(Ped.State.FIGHT):
				what = "will kämpfen, trifft nie" + (" (liegt)" if seen.has(Ped.State.RAGDOLL) else "")
			elif seen.has(Ped.State.RAGDOLL):
				what = "liegt"
			elif seen.has(Ped.State.FLEE):
				what = "läuft weg"
			tally[what] = int(tally.get(what, 0)) + 1
			if is_instance_valid(p):
				p.queue_free()
		print("  %d Schläge auf %d Leute: %s" % [punches, count, tally])
		ok(float(hits_back) / count > 0.24 and float(hits_back) / count < 0.45, "%d Schläge: etwa jeder Dritte trifft zurück (%d von %d)" % [punches, hits_back, count])
		main.systems["brawl"].enabled = true


func _reset() -> void:
	GS.health = 100.0
	GS.down = false
	GS.set_attention(0.0)
	pl.weapon_drawn = false
	pl.blocking = false
	pl.global_position = main.spawn_point + Vector3(0, 0.1, 0)
	pl.velocity = Vector3.ZERO
	pl.rotation.y = 0.0
	await frames(4)


## Alle anderen weg, damit nur die gesetzten Leute mitspielen.
func _empty() -> void:
	for n in get_nodes_in_group("pedestrians"):
		if n.role == "civil" and not n.is_in_group("life_people"):
			n.queue_free()
	await frames(3)


## Wer eine Schusswaffe sieht, läuft: getroffen (mit der Faust, Waffe in der Hand) und schon im Kampf.
func _gun(count: int) -> void:
	main.systems["brawl"].enabled = false
	for mode in ["Schlag mit gezogener Waffe", "Kampf, dann Waffe gezogen"]:
		var fled := 0
		var fighting := 0
		for i in count:
			await _reset()
			var p = _spawn(i, 2.2)
			await frames(3)
			if mode.begins_with("Kampf"):
				p.confront(pl.global_position, true)
				await frames(10)
			pl.weapon_drawn = true
			if not mode.begins_with("Kampf"):
				main._on_punch_hit(p, -pl.global_transform.basis.z)
				main._on_punch_hit(p, -pl.global_transform.basis.z)
			await frames(45)
			if p.state == Ped.State.FLEE:
				fled += 1
			elif p.state == Ped.State.FIGHT:
				fighting += 1
			p.queue_free()
		print("  %s: %d von %d laufen weg, %d kämpfen weiter" % [mode, fled, count, fighting])
		ok(fled >= count * 0.88 and fighting <= count * 0.12, "%s: fast alle laufen weg (%d von %d)" % [mode, fled, count])
	pl.weapon_drawn = false
	main.systems["brawl"].enabled = true


## Verlierer geben auf oder laufen, und danach greifen sie nicht mehr an.
func _loser() -> void:
	main.systems["brawl"].enabled = false
	var out := {}
	var again := 0
	for i in 24:
		await _reset()
		var p = _spawn(200 + i, 1.2)
		p.temper = "fight"
		var punches := 0
		var what := "steht noch"
		for k in 9:
			main._on_punch_hit(p, -pl.global_transform.basis.z)
			punches += 1
			await frames(6)
			if p.state == Ped.State.THREAT:
				what = "hebt die Hände"
			elif p.state == Ped.State.FLEE:
				what = "läuft weg"
			elif p.state != Ped.State.FIGHT:
				what = "geht zu Boden"
			if what != "steht noch":
				break
			await frames(24)
		var key := "%s nach %d" % [what, punches]
		out[key] = int(out.get(key, 0)) + 1
		if what in ["hebt die Hände", "läuft weg"]:
			main._on_punch_hit(p, -pl.global_transform.basis.z)
			await frames(4)
			if p.state == Ped.State.FIGHT:
				again += 1
		p.queue_free()
	print("  Verlierer: ", out)
	ok(not out.keys().any(func(k: String) -> bool: return k.begins_with("steht noch")), "jeder Kampf hat ein Ende, nach höchstens neun Schlägen")
	ok(out.keys().any(func(k: String) -> bool: return k.begins_with("hebt")) and out.keys().any(func(k: String) -> bool: return k.begins_with("läuft")), "Verlierer: die einen geben auf, die anderen laufen")
	ok(again == 0, "wer verloren hat, fängt nicht wieder an (%d)" % again)
	main.systems["brawl"].enabled = true


func _duel(guard: String) -> Dictionary:
	await _reset()
	var p = _spawn(500, 1.2)
	p.temper = "fight"
	p.confront(pl.global_position, true)
	# Ohne Fenster gibt es keine gefangene Maus und damit keine Deckung: ein Knoten setzt sie nach dem Spieler und vor den Passanten
	var hold := Holder.new()
	hold.pl = pl
	hold.on = guard == "deckung"
	hold.process_physics_priority = -1
	pl.process_physics_priority = -2
	root.add_child(hold)
	var hits := 0
	var tell := 0.0
	var tells: Array = []
	var near: Array = []
	var last: float = GS.health
	for i in 60 * 12:
		await physics_frame
		pl.rotation.y = atan2(-(p.global_position.x - pl.global_position.x), -(p.global_position.z - pl.global_position.z))
		if guard == "ausweichen" and p.fight_hit_pending >= 0.0 and p.fight_hit_pending < 0.2:
			pl.invuln_left = 0.25
		if p.fight_windup >= 0.0 or p.fight_hit_pending >= 0.0:
			tell += DT
		if GS.health < last - 0.2:
			hits += 1
			near.append(_fist_gap(p))
			tells.append(tell)
		if p.fight_windup < 0.0 and p.fight_hit_pending < 0.0:
			tell = 0.0
		last = GS.health
	pl.process_physics_priority = 0
	hold.queue_free()
	var r := {"lost": 100.0 - GS.health, "hits": hits, "tell": tells.min() if not tells.is_empty() else 0.0, "near": near.max() if not near.is_empty() else 9.0}
	p.queue_free()
	return r


## So weit ist die nähere Faust im Augenblick des Treffers von deinem Gesicht weg (m)
func _fist_gap(p: Node) -> float:
	var sk := p.get("skeleton") as Skeleton3D
	var face: Vector3 = pl.camera.global_position
	var best := 9.0
	for b in ["DEF-hand.L", "DEF-hand.R"]:
		best = minf(best, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)) * Vector3(0, 0.1, 0)).distance_to(face))
	return best


func _guard() -> void:
	main.systems["brawl"].enabled = false
	var open := await _duel("")
	var block := await _duel("deckung")
	var dodge := await _duel("ausweichen")
	print("  12 s Kampf: ohne Deckung %.0f Leben weg (%d Treffer), mit Deckung %.0f, mit Ausweichen %.0f; Ausholen bis Treffer %.2f s" % [open["lost"], open["hits"], block["lost"], dodge["lost"], open["tell"]])
	ok(int(open["hits"]) >= 4 and float(open["lost"]) < 90.0, "ein Gegner trifft regelmäßig, ohne dass man in 12 s umfällt")
	ok(float(block["lost"]) < float(open["lost"]) * 0.45, "Deckung hilft")
	ok(float(dodge["lost"]) < 1.0, "Ausweichen im richtigen Moment hilft ganz")
	if HandBox.enabled():
		ok(float(open["near"]) < 0.55, "jede Faust ist im Treffer vor deinem Gesicht (höchstens %.2f m weg)" % float(open["near"]))
	ok(float(open["tell"]) >= 0.5, "man sieht jeden Schlag mindestens 0,5 s vorher kommen")
	main.systems["brawl"].enabled = true


func _bystanders() -> void:
	var br = main.systems["brawl"]
	await _empty()
	var with := 0
	var most := 0
	var rounds := 24
	var fled := 0
	for i in rounds:
		await _reset()
		br._quiet = 99.0
		var v = _spawn(700 + i, 1.2)
		v.temper = "flee"
		var others: Array = []
		for k in 6:
			var o = Ped.new()
			main.peds.add_child(o)
			o.setup(9000 + i * 10 + k)
			o.temper = ["fight", "flee", "gawk"][k % 3]
			var a := TAU * k / 6.0 + 0.3
			o.global_position = pl.global_position + Vector3(cos(a), 0, sin(a)) * (3.6 + k * 0.4)
			o.stand_still(false)
			others.append(o)
		await frames(5)
		main._on_punch_hit(v, -pl.global_transform.basis.z)
		var n_max := 0
		for f in 170:
			await physics_frame
			var c := 0
			for o in others:
				if o.state == Ped.State.FIGHT:
					c += 1
			n_max = maxi(n_max, c)
		if n_max > 0:
			with += 1
		most = maxi(most, n_max)
		for o in others:
			if o.state == Ped.State.FLEE:
				fled += 1
			o.queue_free()
		v.queue_free()
		await frames(2)
	print("  Umstehende: bei %d von %d Schlägereien mischt sich jemand ein, höchstens %d zugleich; %d gehen aus dem Weg" % [with, rounds, most, fled])
	ok(with >= rounds * 0.2 and with <= rounds * 0.75, "manchmal mischt sich jemand ein, nicht immer")
	ok(most >= 1 and most <= 2, "höchstens zwei kommen dazu")
	ok(fled > 0, "Ängstliche gehen aus dem Weg")


func _trouble() -> void:
	var br = main.systems["brawl"]
	await _empty()
	var bumps := 0
	var attacks := 0
	var rounds := 14
	for i in rounds:
		await _reset()
		var p = _spawn(900 + i, 7.0)
		p.temper = "fight"
		ok(br.start_trouble(p), "Runde %d: einer kommt her" % i) if i == 0 else br.start_trouble(p)
		var was: int = br.stats["bumps"]
		var att: int = br.stats["attacked"]
		var f := 0
		while f < 60 * 14 and not br.trouble.is_empty():
			await physics_frame
			f += 1
		bumps += int(br.stats["bumps"]) - was
		attacks += int(br.stats["attacked"]) - att
		if br.stats["attacked"] > att and attacks == 1:
			ok(p.state == Ped.State.FIGHT, "nach dem Spruch schlägt er zu")
			var before: float = GS.attention
			main._on_punch_hit(p, -pl.global_transform.basis.z)
			ok(is_equal_approx(GS.attention, before), "wer angegriffen wird, darf sich wehren (keine Aufmerksamkeit)")
		p.queue_free()
		await frames(2)
	print("  Streit: %d von %d rempeln, %d schlagen zu" % [bumps, rounds, attacks])
	ok(bumps >= rounds - 2, "wer Streit sucht, kommt an und rempelt")
	ok(attacks >= 3 and attacks <= rounds - 2, "manche schlagen zu, manche ziehen ab")
	# weggehen
	await _reset()
	var q = _spawn(990, 5.0)
	q.temper = "fight"
	br.start_trouble(q)
	var g := 0
	while g < 900 and not br.trouble.is_empty() and String(br.trouble["phase"]) == "come":
		await physics_frame
		g += 1
	pl.global_position += Vector3(6.5, 0, 0)
	var left: int = br.stats["left"]
	await frames(20)
	ok(br.trouble.is_empty() and int(br.stats["left"]) > left and q.state != Ped.State.FIGHT, "gehst du weiter, lässt er es gut sein")
	q.queue_free()
