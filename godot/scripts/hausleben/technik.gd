extends Node3D
## Teil `technik` von `hausleben` (Auftrag 69): Lüfter in Klimageräten drehen sich, wenn es warm ist oder der Laden läuft, und brummen; alte Leuchtreklamen flackern,
## summen und knistern. Was läuft, folgt aus Uhr und festem Wurf je Gerät.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")

var mm: MultiMesh
var stats := {"fans": 0, "neon": 0}
var _sys: HauslebenSystem
var _teile: Node
var _fans: Array[Dictionary] = []        # {o, xf, angle, speed}
var _at := Vector3(1e9, 0, 0)
var _t := 0.0
var _hum: AudioStreamPlayer3D
var _hum_o := -1
var _dark := {}                          # Stromausfall: {"pos", "r", "left"}
var _neon: Array[Dictionary] = []        # {light, mesh, mat, t, on, hum}
var _neon_t := 0.0


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_teile = sys.part("teile")
	Events.on("stromausfall", _on_blackout)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _fan()
	mm.instance_count = B.FAN_MAX
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-3000, -50, -3000), Vector3(6000, 200, 6000))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _exit_tree() -> void:
	Events.off("stromausfall", _on_blackout)


func _on_blackout(d: Dictionary) -> void:
	_dark = {"pos": d["pos"], "r": float(d.get("radius", 60.0)), "left": B.BLACKOUT}


func clear() -> void:
	_dark.clear()
	_fans.clear()
	mm.visible_instance_count = 0
	_at = Vector3(1e9, 0, 0)
	_quiet()
	for n in _neon:
		(n["node"] as Node).queue_free()
	_neon.clear()


func _quiet() -> void:
	if is_instance_valid(_hum):
		_hum.queue_free()
	_hum = null
	_hum_o = -1


static func _fan() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.10, 0.10, 0.11)
	for k in 5:                                              # fünf geschränkte Flügel um die Z-Achse
		var pts := []
		for i in 5:
			var r := 0.035 + 0.155 * i / 4.0
			var a0 := TAU * k / 5.0 + 0.12 * i
			for j in 3:
				var a := a0 + (0.62 - 0.05 * i) * j * 0.5
				pts.append(Vector3(cos(a) * r, sin(a) * r, -0.018 + 0.018 * j))
		for i in 4:
			for j in 2:
				var q := i * 3 + j
				ClerkProps._quad(st, pts[q], pts[q + 3], pts[q + 4], pts[q + 1], col)
				ClerkProps._quad(st, pts[q + 1], pts[q + 4], pts[q + 3], pts[q], col)
	ClerkProps._rod(st, Vector3(0, 0, -0.03), Vector3(0, 0, 0.022), 0.042, Color(0.30, 0.30, 0.31), 14)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	st.set_material(mat)
	return st.commit()


func _runs(o: int) -> bool:
	var h := _sys.hour()
	return HauslebenSystem.luck(str(o), 41 + floori(_sys.clock() * 1.5)) < (0.75 if h > 10.0 and h < 21.5 else 0.25)


func pace() -> int:
	return 1 if _hum != null else 2


func tick(delta: float) -> void:
	if _teile == null or not _teile.ready_:
		return
	var eye := _sys.eye()
	_t -= delta
	if _t <= 0.0:
		_t = 1.0
		if eye.distance_to(_at) > 6.0:
			_find(eye)
		_nearest(eye)
	var n := 0
	for f in _fans:
		f["speed"] = move_toward(float(f["speed"]), 15.0 if f["on"] else 0.0, delta * (5.0 if f["on"] else 2.2))
		f["angle"] = fmod(float(f["angle"]) + float(f["speed"]) * delta, TAU)
		var x: Transform3D = f["xf"]
		x.basis = x.basis * Basis(Vector3.BACK, -float(f["angle"]))
		mm.set_instance_transform(n, x)
		n += 1
	mm.visible_instance_count = n
	_signs(delta, eye)


func _find(eye: Vector3) -> void:
	_at = eye
	var old := {}
	for f in _fans:
		old[f["o"]] = f
	_fans.clear()
	for o: int in _teile.near("klima", eye, B.FAN_RANGE):
		if _fans.size() >= B.FAN_MAX:
			break
		if _teile.name_of(o) != "klima":
			continue
		if old.has(o):
			_fans.append(old[o])
			continue
		var on := _runs(o)
		_fans.append({"o": o, "xf": (_teile.xf(o) as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(-0.14, 0.30, 0.372)), "angle": randf() * TAU, "speed": 15.0 if on else 0.0, "on": on})
	stats["fans"] = _fans.size()


func _nearest(eye: Vector3) -> void:
	var best := {}
	var least := 12.0
	for f in _fans:
		f["on"] = _runs(f["o"])
		var d: float = (f["xf"] as Transform3D).origin.distance_to(eye)
		if f["on"] and d < least:
			least = d
			best = f
	if best.is_empty():
		_quiet()
	elif int(best["o"]) != _hum_o:
		_quiet()
		_hum_o = best["o"]
		_hum = HausTon.loop(self, "klimageraet", (best["xf"] as Transform3D).origin, -13.0, 14.0)


# --- Leuchtreklame --------------------------------------------------------------------------------------------------------------------------------

## Ausleger mit Leuchtröhren an manchen Läden, die abends offen haben: summt, eine Röhre zuckt, ein Buchstabe ist tot.
func _signs(delta: float, eye: Vector3) -> void:
	_neon_t -= delta
	if _neon_t <= 0.0:
		_neon_t = 1.3
		_seek_signs(eye)
	if not _dark.is_empty():
		_dark["left"] = float(_dark["left"]) - delta
		if float(_dark["left"]) <= 0.0:
			_dark.clear()
	for n in _neon:
		var on: bool = _sys.night > 0.25 and _sys.open_at(n["def"]) and (_dark.is_empty() or (n["node"] as Node3D).global_position.distance_to(_dark["pos"]) > float(_dark["r"]))
		if on != n["on"]:
			n["on"] = on
			n["t"] = 0.0
			n["start"] = 1.2 if on else 0.0
			if on:
				HausTon.at(self, "neon_zucken", (n["node"] as Node3D).global_position, -10.0, 16.0)
		n["start"] = maxf(float(n["start"]) - delta, 0.0)
		n["t"] = float(n["t"]) - delta
		if float(n["t"]) <= 0.0:                              # der nächste Aussetzer
			n["dip"] = 0.35 if on else 0.0
			n["t"] = randf_range(2.0, 11.0)
			if on and randf() < 0.5:
				HausTon.at(self, "neon_zucken", (n["node"] as Node3D).global_position, -14.0, 11.0)
		n["dip"] = maxf(float(n["dip"]) - delta, 0.0)
		if on and not is_instance_valid(n["hum"]):
			n["hum"] = HausTon.loop(n["node"], "neon", (n["node"] as Node3D).global_position, -20.0, 9.0)
		elif not on and is_instance_valid(n["hum"]):
			(n["hum"] as Node).queue_free()
			n["hum"] = null
		var shaky: bool = float(n["dip"]) > 0.0 or float(n["start"]) > 0.0
		var k := 0.0 if not on else (1.0 if not shaky or randf() < 0.45 else 0.12)
		var sum := k + (2.0 if on else 0.0) + (4.0 if float(n["start"]) <= 0.0 else 0.0)
		if sum == float(n["last"]):
			continue
		n["last"] = sum
		for i in (n["letters"] as Array).size():
			var l: Label3D = n["letters"][i]
			var bright := k if i == n["bad"] else (1.0 if on and float(n["start"]) <= 0.0 else k)
			if i == n["dead"]:
				bright = 0.0
			l.modulate = (n["color"] as Color).darkened(0.72).lerp((n["color"] as Color) * 1.9, bright)
			l.modulate.a = 1.0
		(n["light"] as OmniLight3D).light_energy = 0.22 * (0.7 + 0.3 * k) if on and float(n["start"]) <= 0.0 else 0.22 * k


func _seek_signs(eye: Vector3) -> void:
	for n in _neon.duplicate():
		if (n["node"] as Node3D).global_position.distance_to(eye) > B.NEON_RANGE + 8.0:
			(n["node"] as Node).queue_free()
			_neon.erase(n)
	var helfer := _sys.part("helfer")
	if helfer == null or _neon.size() >= B.NEON_MAX:
		return
	for id: String in helfer.places:
		var p: Dictionary = helfer.places[id]
		var xf: Transform3D = p["xf"]
		if _neon.size() >= B.NEON_MAX or xf.origin.distance_to(eye) > B.NEON_RANGE or not B.NEON_WORDS.has(p["kind"]):
			continue
		if HauslebenSystem.luck(id, 71) > B.NEON_SHARE or _neon.any(func(q: Dictionary) -> bool: return q["id"] == id):
			continue
		_put_sign(id, p)
		return


## Senkrecht untereinander stehende Buchstaben auf einem schmalen Ausleger, von beiden Seiten zu lesen.
func _put_sign(id: String, p: Dictionary) -> void:
	var def: Dictionary = p["def"]
	var word: String = B.NEON_WORDS[p["kind"]]
	var col: Color = B.NEON_COLORS[int(HauslebenSystem.luck(id, 72) * B.NEON_COLORS.size())]
	var half := float(p["plan"]["w"]) * 0.5
	var node := Node3D.new()
	add_child(node)
	var high := 0.24 * word.length() + 0.16
	node.global_transform = (p["xf"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0.45 - half, 3.75 + high * 0.5, 0.46))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.055, 0.06, 0.075)
	ClerkProps._box(st, Vector3(0.10, high, 0.34), Vector3.ZERO, dark)
	for y: float in [high * 0.5, -high * 0.5]:
		ClerkProps._box(st, Vector3(0.12, 0.025, 0.36), Vector3(0, y, 0), Color(0.34, 0.33, 0.31))
	for y: float in [high * 0.36, -high * 0.36]:
		ClerkProps._rod(st, Vector3(0, y, -0.46), Vector3(0, y, -0.16), 0.016, Color(0.20, 0.20, 0.21), 8)
		ClerkProps._box(st, Vector3(0.10, 0.10, 0.012), Vector3(0, y, -0.452), Color(0.20, 0.20, 0.21))
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.5
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.visibility_range_end = B.NEON_RANGE + 10.0
	node.add_child(mi)
	var letters := []
	for side: float in [1.0, -1.0]:
		for i in word.length():
			var l := Label3D.new()
			l.text = word[i]
			l.font = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
			l.font_size = 96
			l.pixel_size = 0.0034
			l.outline_size = 0
			l.double_sided = false
			l.shaded = false
			l.position = Vector3(0.054 * side, high * 0.5 - 0.20 - 0.24 * i, 0)
			l.rotation.y = PI * 0.5 * side
			l.visibility_range_end = B.NEON_RANGE + 10.0
			node.add_child(l)
			letters.append(l)
	var light := OmniLight3D.new()
	light.light_color = col
	light.omni_range = 2.8
	light.light_energy = 0.0
	light.position = Vector3(0, 0, 0.35)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24.0
	light.distance_fade_length = 8.0
	node.add_child(light)
	var len_ := word.length()
	var bad := int(HauslebenSystem.luck(id, 73) * len_)
	_neon.append({"id": id, "node": node, "def": def, "light": light, "letters": letters, "color": col, "bad": bad,
			"dead": len_ + (bad + 1) % len_ if HauslebenSystem.luck(id, 74) < 0.5 else -1, "on": false, "t": 1.0, "dip": 0.0, "start": 0.0, "last": -1.0, "hum": null})
	stats["neon"] += 1


func cheats(_add: Callable, place: Callable) -> void:
	var helfer := _sys.part("helfer")
	if helfer == null:
		return
	for id: String in helfer.places:
		var p: Dictionary = helfer.places[id]
		if B.NEON_WORDS.has(p["kind"]) and HauslebenSystem.luck(id, 71) <= B.NEON_SHARE:
			place.call("Leuchtreklame, die flackert (abends)", (p["xf"] as Transform3D) * Vector3(1.5, 0.2, 5.0))
			return
