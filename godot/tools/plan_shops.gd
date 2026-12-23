extends SceneTree
## Grundrisse der Läden im Haus (Auftrag 65): baut jeden Raum aus data/shop_rooms.json ohne Stadt und schreibt auf, was wo steht und was
## `RoomKit` weggelassen hat. tools/plan_shops.py malt daraus ein Blatt zum Ansehen.
##   godot --headless --path godot --script tools/plan_shops.gd -- --aus=/tmp/plaene.json [--nur=<Teil der Kennung>]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/plaene.json"
	var only := ""
	var turn := ""                                 # --spiegel=0|1: alle Räume richtig oder seitenverkehrt, sonst wie im Plan
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aus="):
			out = a.substr(6)
		if a.begins_with("--nur="):
			only = a.substr(6)
		if a.begins_with("--spiegel="):
			turn = a.substr(10)
	ShopModels.warm()
	var shops := {}
	for s: Dictionary in ShopKinds.shops():
		shops[String(s["id"])] = s
	var list := []
	for id: String in RoomPlan.all():
		if only != "" and not id.contains(only):
			continue
		list.append(build(id, shops[id], turn))
		await process_frame
	if OS.get_cmdline_user_args().has("--eintragen"):
		_enter_lanes(list)
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(list))
	f.close()
	print("%d Grundrisse in %s" % [list.size(), out])
	quit(0)


## Wie weit der Querweg vor der Theke wirklich frei ist, kommt als `lane_x` in data/shop_rooms.json: Darauf laufen Beamte und Kunden.
func _enter_lanes(list: Array) -> void:
	var text := FileAccess.get_file_as_string(RoomPlan.FILE)
	var lines := text.split("\n")
	for r: Dictionary in list:
		var plan: Dictionary = r["plan"]
		var z := float(plan["lane_z"])
		var ends := []
		for s: float in [-1.0, 1.0]:
			var x := float(plan["door_x"])
			while absf(x) < float(plan["w"]) * 0.5 - 0.42 and not _hits(r["solids"], x + s * 0.05, z):
				x += s * 0.05
			ends.append(snappedf(x + s * 0.1, 0.01))
		for i in lines.size():
			if lines[i].contains('"id": "%s"' % r["id"]):
				var at := lines[i].find(', "lane_x"')
				if at >= 0:
					lines[i] = lines[i].substr(0, at) + lines[i].substr(lines[i].find("]", at) + 1)
				lines[i] = lines[i].replace(', "door_w"', ', "lane_x": [%s, %s], "door_w"' % ends)
	var f := FileAccess.open(RoomPlan.FILE, FileAccess.WRITE)
	f.store_string("\n".join(lines))


## Stößt ein Körper von 35 cm Halbmesser hier an ein Möbel?
static func _hits(solids: Array, x: float, z: float) -> bool:
	for s: Array in solids:
		if float(s[1]) + float(s[4]) * 0.5 < 0.15 or float(s[1]) - float(s[4]) * 0.5 > 1.6:
			continue
		var q := Vector2(x - float(s[0]), z - float(s[2])).rotated(float(s[6]))
		if absf(q.x) < float(s[3]) * 0.5 + 0.35 and absf(q.y) < float(s[5]) * 0.5 + 0.35:
			return true
	return false


static func build(id: String, shop: Dictionary, flip := "") -> Dictionary:
	var plan := RoomPlan.of(id)
	var node := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	RoomKit.plan_thread = OS.get_thread_caller_id()
	if flip != "":
		plan = plan.duplicate()
		plan["flip"] = flip == "1"
	RoomKit.plan = RoomKit.mirrored(plan)
	RoomKit.solids = []
	ShopModels.protocol = []
	var kd := ShopKinds.def_of(shop)
	var t0 := Time.get_ticks_usec()
	var info := Rooms.build(ShopKinds.interior(shop, kd), node, String(shop["name"]), rng, Color(String(kd["sign"]["bg"])))
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var solids := []
	for s: Array in RoomKit.solids:
		var x: Transform3D = s[1]
		var size: Vector3 = s[0] if s[0] is Vector3 else Vector3(s[0].x * 2.0, s[0].y, s[0].x * 2.0)
		var e := x.basis.get_euler().y
		solids.append([x.origin.x, x.origin.y, x.origin.z, size.x, size.y, size.z, e])
	var puts := []
	for q: Array in ShopModels.protocol:
		var b: AABB = (q[1] as Transform3D) * ShopModels.size_of(q[0])
		puts.append([q[0], b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z])
	ShopModels.protocol = null
	var gone := []
	for g: Array in RoomKit.gone:
		var b: AABB = g[0]
		if RoomKit.flipped():
			b.position.x = -b.end.x
		gone.append([g[1], b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z])
	var lanes := []
	for r in RoomKit.lanes():
		lanes.append([-r.end.x if RoomKit.flipped() else r.position.x, r.position.y, r.size.x, r.size.y])
	RoomKit.plan = {}
	RoomKit.plan_thread = -1
	node.free()
	var v := func(p: Vector3) -> Array: return [p.x, p.y, p.z]
	return {"id": id, "kind": plan["kind"], "plan": plan, "solids": solids, "puts": puts, "gone": gone, "lanes": lanes, "ms": ms,
			"counter": v.call(info["counter"]), "clerk": v.call(info["clerk"]),
			"stations": (info["stations"] as Array).map(func(s: Dictionary) -> Array: return v.call(s["pos"]) + [s["yaw"], s["ware"]]),
			"spots": (info["spots"] as Array).map(func(s: Dictionary) -> Array: return v.call(s["pos"]) + [s["yaw"]])}
