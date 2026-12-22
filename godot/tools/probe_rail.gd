extends SceneTree
## Messhilfe (Auftrag 56): Wer steht im Verkehr länger als 2,5 s im Gleis, wo und warum? `-- --s=600 --seed=1 --hour=8.5`
const B = preload("res://scripts/life/traffic/traffic_balance.gd")

func _initialize() -> void:
	var secs := 600.0
	var seeds := [1, 2, 3]
	var hour := 8.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--s="): secs = float(a.substr(4))
		if a.begins_with("--seed="): seeds = [int(a.substr(7))]
		if a.begins_with("--hour="): hour = float(a.substr(7))
	var net := TrafficNet.new()
	net.load_net()
	for sd in seeds:
		var sim := TrafficSim.new()
		sim.setup(net, sd)
		sim.hour = hour
		sim.viewer = Vector2(1.0e5, 1.0e5)
		sim.tram_probe = func(_p: Vector3, _r: float, _h: float) -> bool: return fmod(sim.time, 45.0) < 8.0
		sim.fill_initial()
		var open := {}
		for i in int(secs / B.STEP):
			sim.step(B.STEP)
			sim.events.clear()
			for v: TrafficVeh in sim.vehicles:
				if v.rail_still > 2.5:
					open[v.id] = [v.rail_still, v.kind, v.pos, v.lane, v.s, v.block_kind, net.length[v.lane], v.route.slice(v.ri, v.ri + 4)]
				elif open.has(v.id):
					print("seed %d t=%.0f %s" % [sd, sim.time, str(open[v.id])])
					open.erase(v.id)
		print("seed %d: max im Gleis %.1f, Stau %.1f" % [sd, sim.stats["max_rail_still"], sim.stats["max_stuck"]])
	quit()
