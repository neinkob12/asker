extends SceneTree
## Dauertest der Verfolgung (Auftrag 56, Strang `verfolgung`): Steckt die Polizei im Stau? Rechnet nur die Verkehrssimulation (`TrafficSim`,
## ohne Szene) im Zeitraffer und stellt nach, was das System `wanted` bestellt: Streifenwagen nach Stern, Halt am letzten bekannten Ort,
## Abfahrt nach einer Weile. Der Spieler steht mit seinem Auto auf oder neben der Spur oder fährt durch das Viertel.
##   godot --headless --path godot --script tools/check_chase.gd
## Optionen: `-- --only=stand|bus|turn|unit` (Teil), `--seconds=240`, `--levels=1,3,5`, `--table=1` (nur messen, keine Urteile), `--why=1`
## (Gründe langer Standzeiten).

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const WB := preload("res://scripts/wanted/wanted_balance.gd")

## Orte: Name, Straße (Teil des Namens), Abstand zur Spurmitte (rechts positiv), fährt der Spieler?
const PLACES := [
	["Karolingerring, neben der Spur auf dem Gleis", "Karolingerring", -4.2, false],
	["Karolingerring, mitten auf der Spur", "Karolingerring", 0.0, false],
	["Chlodwigplatz", "Chlodwigplatz", 1.6, false],
	["Alteburger Straße, auf der Spur", "Alteburger", 0.0, false],
	["Bonner Straße, auf der Spur", "Bonner", 0.0, false],
	["Fahrt durch das Viertel", "Ubierring", 0.0, true],
]

var failures := 0
var checks := 0
var opts := {}
var net: TrafficNet


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	net = TrafficNet.new()
	ok(net.load_net(), "Spurnetz geladen")
	var only := String(opts.get("only", ""))
	if only == "" or only == "stand":
		_stress()
	if only == "" or only == "junction":
		_junction()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Spur (und Stelle) der Straße `street`, möglichst lang und nah an der Kartenmitte.
func _spot(street: String) -> Array:
	var best := [-1, 0.0]
	var best_score := -INF
	for l in net.road_lanes():
		if not net.lane_name[l].contains(street):
			continue
		var score := minf(net.length[l], 40.0) - net.pos_at(l, net.length[l] * 0.5).length() * 0.1
		if score > best_score:
			best_score = score
			best = [l, net.length[l] * 0.5]
	return best


func _stress() -> void:
	var seconds := float(opts.get("seconds", "240"))
	var levels: Array = []
	for s in String(opts.get("levels", "1,2,3,4,5")).split(","):
		levels.append(int(s))
	var total := {}
	print("Ort | Stern | Streifen: Fahrzeit stehend % / längstes Stehen s / Ankunft s (Mittel, angekommen/geschickt) | Zivil: stehend % / längstes s | entfernt nah/fern | Überlappung")
	for pi in PLACES.size():
		var place: Array = PLACES[pi]
		if opts.has("place") and int(opts["place"]) != pi:
			continue
		for level: int in levels:
			var r := _run(place, level, seconds)
			for k in r:
				if r[k] is float or r[k] is int:
					total[k] = maxf(float(total.get(k, 0.0)), float(r[k])) if String(k).begins_with("max") else float(total.get(k, 0.0)) + float(r[k])
			print("%s | %d | %.0f %% / %.0f / %.0f (%d/%d) | %.0f %% / %.0f | %d/%d | %d" % [place[0], level, 100.0 * r["em_still"] / maxf(r["em_time"], 0.01), r["max_em"],
					r["arr_sum"] / maxf(r["arr_n"], 1.0), r["arr_n"], r["sent"], 100.0 * r["civ_still"] / maxf(r["civ_time"], 0.01), r["max_civ"], r["rm_near"], r["rm_far"], r["overlap"]])
	print("Gesamt: Streifen stehen %.1f %% der Fahrzeit, längstes %.0f s, Ankunft im Mittel %.1f s (%d von %d) | Zivil %.1f %%, längstes %.0f s, über 45 s: %d | entfernt nah %d, fern %d | %.0f µs je Schritt" % [
			100.0 * total["em_still"] / maxf(total["em_time"], 0.01), total["max_em"], total["arr_sum"] / maxf(total["arr_n"], 1.0), total["arr_n"], total["sent"],
			100.0 * total["civ_still"] / maxf(total["civ_time"], 0.01), total["max_civ"], total["civ_long"], total["rm_near"], total["rm_far"], total["us"] / maxf(total["steps"], 1.0)])
	if opts.has("table"):
		return
	# Grenzen mit Luft über den Messwerten (docs/fahndung.md); vorher: 68 % stehend, längstes 154 s, 39 von 119 angekommen
	ok(100.0 * total["em_still"] / maxf(total["em_time"], 0.01) < 45.0, "Streifen stehen unter 45 % ihrer Fahrzeit")
	ok(total["max_em"] < 75.0, "keine Streife steht länger als 75 s am Stück (%.0f s)" % total["max_em"])
	ok(total["arr_n"] >= total["sent"] * 0.55, "mehr als die Hälfte kommt in der Zeit an (%d von %d)" % [total["arr_n"], total["sent"]])
	ok(total["overlap"] == 0, "keine Überlappungen")


func _run(place: Array, level: int, seconds: float) -> Dictionary:
	var sim := TrafficSim.new()
	sim.setup(net, 7 + level)
	sim.hour = 17.0
	sim.window = B.WINDOW
	var sp := _spot(String(place[1]))
	var lane: int = sp[0]
	var at := net.pos_at(lane, sp[1])
	var dir := net.dir_at(lane, sp[1])
	at += TrafficNet.right_of(dir) * float(place[2])
	sim.viewer = at
	sim.tram_probe = func(_p: Vector3, _r: float, _h: float) -> bool: return fmod(sim.time, 45.0) < 8.0
	sim.fill_initial()
	var driving: bool = place[3]
	var ghost := {"lane": lane, "s": float(sp[1])}
	var grng := RandomNumberGenerator.new()
	grng.seed = 5
	var out := {"em_time": 0.0, "em_still": 0.0, "max_em": 0.0, "civ_time": 0.0, "civ_still": 0.0, "max_civ": 0.0, "civ_long": 0, "arr_sum": 0.0, "arr_n": 0,
			"sent": 0, "rm_near": 0, "rm_far": 0, "overlap": 0, "us": 0.0, "steps": 0}
	var units: Array = []
	var next_at := 2.0
	var still := {}              # Kennung -> Sekunden Stillstand am Stück (ohne Haltestelle)
	var long := {}
	var steps := int(seconds / B.STEP)
	# Der Verkehr läuft sich 30 s ein, dann beginnt die Fahndung
	for i in 750:
		sim.obstacles = [_car(at, dir)]
		sim.step(B.STEP)
	sim.events.clear()
	var serial := 0
	for i in steps:
		var t := float(i) * B.STEP
		if driving:
			ghost["s"] = float(ghost["s"]) + 11.0 * B.STEP
			if ghost["s"] >= net.length[ghost["lane"]]:
				ghost["s"] = 0.0
				var nx: PackedInt32Array = net.next[ghost["lane"]]
				if nx.is_empty():
					ghost["lane"] = lane
				else:
					ghost["lane"] = nx[grng.randi() % nx.size()]
			at = net.pos_at(ghost["lane"], ghost["s"])
			dir = net.dir_at(ghost["lane"], ghost["s"])
			sim.viewer = at
		sim.obstacles = [_car(at, dir)]
		# Bestellungen wie `wanted_system`
		var going := 0
		for u in units:
			if not u["leaving"]:
				going += 1
		if t >= next_at and going < int(WB.CARS_BY_LEVEL[level]):
			next_at = t + WB.CAR_INTERVAL
			serial += 1
			var a := float(serial) * 2.4
			var target := at if level < WB.SURROUND_FROM_LEVEL else at + Vector2(cos(a), sin(a)) * WB.SURROUND_RADIUS
			var v := sim.spawn_emergency("police", target, {"job": serial})
			if v != null:
				units.append({"veh": v, "t0": t, "arr": -1.0, "leaving": false, "aim": at})
				out["sent"] += 1
		for u in units.duplicate():
			var v: TrafficVeh = u["veh"]
			if not sim.vehicles.has(v):
				units.erase(u)
				continue
			if v.arrived and float(u["arr"]) < 0.0:
				u["arr"] = t
				out["arr_sum"] += t - float(u["t0"])
				out["arr_n"] += 1
			if not u["leaving"] and float(u["arr"]) >= 0.0 and t - float(u["arr"]) > WB.CAR_STAY:
				u["leaving"] = true
				sim.release_emergency(v)
			elif sim.has_method("retarget_emergency") and not v.arrived and not u["leaving"] and at.distance_to(u["aim"]) > 25.0 and i % 50 == 0:
				u["aim"] = at
				sim.call("retarget_emergency", v, at)
		var t0 := Time.get_ticks_usec()
		sim.step(B.STEP)
		out["us"] += float(Time.get_ticks_usec() - t0)
		out["steps"] += 1
		for e in sim.events:
			if String(e["type"]) == "removed" and String(e.get("reason", "")) in ["stuck", "wreck"]:
				var near: bool = (e["veh"] as TrafficVeh).pos.distance_to(at) < B.VISIBLE_RADIUS
				out["rm_near" if near else "rm_far"] += 1
		sim.events.clear()
		if i % 25 == 0:
			out["overlap"] += sim.overlaps(0.05)
		for v in sim.vehicles:
			if v.state != "drive" or v.kind == "bike" or v.kind == "scooter":
				still.erase(v.id)
				continue
			var key := "em" if v.is_emergency() else "civ"
			out[key + "_time"] += B.STEP
			if absf(v.speed) < 0.3:
				out[key + "_still"] += B.STEP
				still[v.id] = float(still.get(v.id, 0.0)) + B.STEP
				if still[v.id] > out["max_" + key]:
					out["max_" + key] = still[v.id]
				if still[v.id] > 45.0 and key == "civ" and not long.has(v.id):
					long[v.id] = true
					out["civ_long"] += 1
				if opts.has("why") and not (v.lead != null and v.lead.state == "drive" and v.lead.speed < 0.3 and v.block_kind == "vehicle" and v.lead.lead != v) and fmod(still[v.id], 20.0) > 20.0 - B.STEP * 0.51:
					print("    t=%.0f %s %d steht %.0f s: %s refuse=%s blocked_by=%d lane=%s %d arc=%s df=%.1f em_yield=%s lat=%.2f gap=%.1f pos=%s Spieler %.0f m" % [t, v.kind, v.id, still[v.id], v.block_kind, v.refuse,
							v.blocked_by, net.lane_name[v.lane], v.lane, net.is_arc[v.lane], v.next_df, v.em_yield, v.lat, v.lead_gap, v.pos.round(), v.pos.distance_to(at)], _who(sim, v))
			else:
				still.erase(v.id)
	return out


## Wer hält die Kreuzung oder steht vorn? (nur für `--why`)
func _who(sim: TrafficSim, v: TrafficVeh) -> String:
	var out := " siren=%s arr=%s jam=%.1f/%d plan=%.1f" % [v.siren, v.arrived, v.jam, v.jam_stage, v.plan_free]
	var near: TrafficVeh = null
	for u in sim.vehicles:
		if u != v and (u.pos - v.pos).dot(v.dir) > 0.5 and (near == null or u.pos.distance_to(v.pos) < near.pos.distance_to(v.pos)):
			near = u
	var touch: TrafficVeh = null
	for u in sim.vehicles:
		if u.id == v.blocked_by:
			touch = u
	for u: TrafficVeh in [near, v.plan_blocker, touch]:
		if u != null:
			out += (" | TOUCH: " if u == touch else " | vorn: ") + "%s %d %s v=%.1f arr=%s sir=%s lane=%d vor=%.1f quer=%.1f lat=%.2f %s still=%.0f pass=%s" % [u.kind, u.id, u.state, u.speed, u.arrived, u.siren, u.lane, (u.pos - v.pos).dot(v.dir),
					(u.pos - v.pos).dot(TrafficNet.right_of(v.dir)), u.lat, u.block_kind, u.still, u.passing]
	if v.next_j >= 0 and v.next_df < 12.0:
		var arc: int = v.route[v.next_j]
		for c in net.conflicts[arc]:
			for u: TrafficVeh in sim.users.get(c, []):
				out += " | hält %d: %s %d %s v=%.1f lane=%d arc=%s still=%.0f %s df=%.1f %s" % [c, u.kind, u.id, u.state, u.speed, u.lane, net.is_arc[u.lane], u.still, u.block_kind, u.next_df, u.refuse]
	return out


func _car(at: Vector2, dir: Vector2) -> Dictionary:
	return {"pos": at, "dir": dir, "hl": 2.2, "hw": 0.95, "kind": "player"}


## Kreuzungen unter Last: Eine Streife mit Blaulicht steht an der Haltelinie, der Querverkehr fließt. Früher blieb sie dort stehen
## (`_try_grant` verlangte freie Bögen, freie Ecken und Platz dahinter wie bei jedem Auto). Heute hat sie nach `EM_PATIENCE` Sonderrecht.
func _junction() -> void:
	print("-- Kreuzungen unter Last")
	var lanes: Array = []
	for l in net.road_lanes():
		if not net.next[l].is_empty() and net.length[l] > 9.0 and net.pos_at(l, net.length[l]).length() < 260.0 and net.conflicts[net.next[l][0]].size() >= 3:
			lanes.append(l)
	var worst := 0.0
	var sum := 0.0
	var n := 0
	var over := 0
	var overlap := 0
	var why := {}
	for i in 40:
		var lane: int = lanes[(i * 37) % lanes.size()]
		var at := net.pos_at(lane, net.length[lane])
		var sim := TrafficSim.new()
		sim.setup(net, 100 + i)
		sim.hour = 17.0
		sim.window = B.WINDOW
		sim.viewer = at
		sim.fill_initial()
		for k in 750:
			sim.step(B.STEP)
		var v := sim.spawn_at("police", net.pos_at(lane, maxf(net.length[lane] - 12.0, 3.0)), net.dir_at(lane, net.length[lane] * 0.5), 0.0)
		if v == null:
			continue
		v.siren = true
		var from := v.lane
		var t := 0.0
		var refuse := ""
		while t < 60.0 and sim.vehicles.has(v) and v.lane == from:
			sim.step(B.STEP)
			t += B.STEP
			if opts.has("why") and t > 20.0 and fmod(t, 4.0) < B.STEP:
				print("    Nr. %d t=%.0f lane %d %s v=%.1f wait %.0f %s df %.1f lat %.2f still %.0f blocked_by %d" % [i, t, v.lane, v.refuse, v.speed, v.wait, v.block_kind, v.next_df, v.lat, v.still, v.blocked_by], _who(sim, v))
			if v.wait > 0.5:
				refuse = v.refuse.get_slice(" ", 0)
			if int(t / B.STEP) % 25 == 0:
				overlap += sim.overlaps(0.05)
		n += 1
		sum += t
		worst = maxf(worst, t)
		if t > 25.0:
			over += 1
			why[refuse] = int(why.get(refuse, 0)) + 1
	print("   %d Kreuzungen: im Mittel %.1f s bis in die Kreuzung, längstes %.0f s, über 25 s: %d %s, Überlappungen %d" % [n, sum / maxf(n, 1.0), worst, over, why, overlap])
	if not opts.has("table"):
		ok(n >= 25 and over <= 1 and sum / n < 12.0, "Streifen mit Blaulicht kommen in die Kreuzung (über 25 s: %d von %d, eine enge Stelle ist erlaubt)" % [over, n])
		ok(overlap == 0, "keine Überlappungen dabei")
