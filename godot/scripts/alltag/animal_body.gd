class_name AlltagAnimal
extends Node3D
## Ein Vierbeiner (docs/alltag.md, „Tiere“): Netz aus assets/alltag/tiere/<art>.json, 22 Knochen, alles gerechnet statt aufgenommen. Jeder Fuß steht
## im Stand am Boden und wandert mit genau dem Tempo des Körpers nach hinten; Schritt, Trab und Galopp gehen ineinander über.
## Von außen setzt man nur Wünsche (`speed`, `sit`, `lie`, `sniff`, `look` …) und ruft `step(delta)`.

const DIR := "res://assets/alltag/tiere/"
const FUR_SHELLS := 9
const LEGS := [["fl", 10, 0.0, 0.0, 0.10], ["fr", 13, 0.5, 0.5, 0.0], ["hl", 16, 0.75, 0.5, 0.62], ["hr", 19, 0.25, 0.0, 0.52]]      # Name, Knochen, Takt im Schritt, Trab, Galopp

static var _cache := {}

var kind := ""
var spec := {}
var h := 0.5                             # Schulterhöhe
var speed := 0.0                         # m/s, was der Körper gerade läuft
var turning := 0.0                       # rad/s
# Wünsche 0 bis 1
var sit := 0.0
var lie := 0.0
var sniff := 0.0
var lift := 0.0                          # Hinterbein heben (rechts)
var squat := 0.0
var wag := 0.0
var tail_up := 0.0                       # −1 eingeklemmt bis 1 hoch
var ears := 0.0                          # −1 angelegt bis 1 gespitzt
var jaw := 0.0
var pant := 0.0
var scratch := 0.0
var look := Vector2.ZERO                 # Kopf: Drehung, Neigung (rad)
var crouch := 0.0
var time := 0.0

var skeleton: Skeleton3D
var _a: PackedVector3Array               # Gelenke (Kopf)
var _b: PackedVector3Array               # Gelenke (Ende)
var _s := {}                             # geglättete Werte
var _phase := 0.0
var _w := Vector3(1, 0, 0)               # Anteile Schritt, Trab, Galopp
var _amp := 0.0
var _coat := []
var _meshes: Array = []


static func load_kind(k: String) -> Dictionary:
	if _cache.has(k):
		return _cache[k]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + k + ".json"))
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for j: Array in d["joints"]:
		a.append(Vector3(j[0], j[1], j[2]))
		b.append(Vector3(j[3], j[4], j[5]))
	var out := {"spec": d["spec"], "a": a, "b": b, "mesh": []}
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/tier.gdshader")
	mat.set_shader_parameter("hoehe", float(d["spec"]["h"]))
	for l: Dictionary in d["lods"]:
		var m := _build(l, 0)
		m.surface_set_material(0, mat)
		out["mesh"].append(m)
	if float(d["spec"]["fur"]) > 0.005:
		var fur := _build(d["lods"][0], FUR_SHELLS)
		var fm := ShaderMaterial.new()
		fm.shader = preload("res://shaders/tier_fell.gdshader")
		fm.set_shader_parameter("hoehe", float(d["spec"]["h"]))
		fm.set_shader_parameter("laenge", float(d["spec"]["fur"]))
		fur.surface_set_material(0, fm)
		out["mesh"].append(fur)
	_cache[k] = out
	return out


static func _build(l: Dictionary, shells: int) -> ArrayMesh:
	var p := Marshalls.base64_to_raw(l["pos"]).to_float32_array()
	var n := Marshalls.base64_to_raw(l["nor"]).to_float32_array()
	var c := Marshalls.base64_to_raw(l["col"]).to_float32_array()
	var bi := Marshalls.base64_to_raw(l["bones"]).to_int32_array()
	var bw := Marshalls.base64_to_raw(l["weights"]).to_float32_array()
	var t := Marshalls.base64_to_raw(l["tri"]).to_int32_array()
	var cnt := int(l["n"])
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var T := PackedInt32Array()
	for s in maxi(shells, 1):
		var hh := float(s + 1) / shells if shells > 0 else 0.0
		for i in cnt:
			V.append(Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]))
			N.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
			C.append(Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3]))
			U.append(Vector2(p[i * 3], p[i * 3 + 1]))
			U2.append(Vector2(p[i * 3 + 2], hh))
		B.append_array(bi)
		W.append_array(bw)
		if s == 0:
			T = t.duplicate()
		else:
			var off := s * cnt
			for i in t:
				T.append(i + off)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_TEX_UV2] = U2
	arr[Mesh.ARRAY_BONES] = B
	arr[Mesh.ARRAY_WEIGHTS] = W
	arr[Mesh.ARRAY_INDEX] = T
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## coat = [Grund, hell, dunkel, Streifen 0..1, Flecken 0..1]
func setup(k: String, coat: Array, size := 1.0) -> void:
	kind = k
	var d := load_kind(k)
	spec = d["spec"]
	h = float(spec["h"])
	_a = d["a"]
	_b = d["b"]
	_coat = coat
	scale = Vector3.ONE * size
	skeleton = Skeleton3D.new()
	add_child(skeleton)
	for i in _a.size():                                   # alle Knochen ohne Eltern: Lage = Lage am Tier, kein Umrechnen
		skeleton.add_bone(str(i))
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, _a[i]))
	var skin := skeleton.create_skin_from_rest_transforms()
	var ranges := [[0.0, 13.0], [13.0, 55.0], [0.0, 6.5]]
	var ca: Color = coat[0]
	var cc: Color = coat[2]
	ca.a = 1.0 - float(coat[3])
	cc.a = 1.0 - float(coat[4])
	for i in d["mesh"].size():
		if i == 2 and AlltagSystem.level() < 1:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = d["mesh"][i]
		mi.skin = skin
		skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.visibility_range_begin = ranges[i][0]
		mi.visibility_range_end = ranges[i][1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i < 2 and h > 0.1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter("fell_a", ca)
		mi.set_instance_shader_parameter("fell_b", coat[1])
		mi.set_instance_shader_parameter("fell_c", cc)
		mi.extra_cull_margin = h
		_meshes.append(mi)
	step(0.0)


func wet(v: float) -> void:
	for mi: MeshInstance3D in _meshes:
		mi.set_instance_shader_parameter("nass", v)


func rest() -> void:
	sit = 0.0
	lie = 0.0
	sniff = 0.0
	lift = 0.0
	squat = 0.0
	jaw = 0.0
	scratch = 0.0
	crouch = 0.0
	look = Vector2.ZERO


## Wo die Schnauze gerade ist (Weltlage), für Schnüffeln, Schlabbern, Leine
func nose() -> Vector3:
	return global_transform * (skeleton.get_bone_pose_position(3) + Basis(skeleton.get_bone_pose_rotation(3)) * (_b[3] - _a[3]))


func collar() -> Vector3:
	return global_transform * (skeleton.get_bone_pose_position(2) + Basis(skeleton.get_bone_pose_rotation(2)) * ((_b[2] - _a[2]) * 0.62 + Vector3(0, 0.06 * h, -0.10 * h)))


func _ease(key: String, to: float, delta: float, rate := 5.0) -> float:
	var v: float = lerpf(float(_s.get(key, to if delta == 0.0 else 0.0)), to, 1.0 - exp(-rate * delta)) if delta > 0.0 else to
	_s[key] = v
	return v


static func _rx(a: float) -> Basis:
	return Basis(Vector3.RIGHT, a)


func _put(i: int, rot: Basis, pos: Vector3) -> void:
	skeleton.set_bone_pose_position(i, pos)
	skeleton.set_bone_pose_rotation(i, rot.get_rotation_quaternion())


var hidden := false


func step(delta: float) -> void:
	time += delta
	var L := h * float(spec["l"])
	var v := maxf(speed, absf(turning) * L * 0.35) / scale.y
	var root := sqrt(h)
	# --- Gangart
	var want := Vector3(1, 0, 0)
	if v > 4.6 * root:
		want = Vector3(0, 0, 1)
	elif v > 1.75 * root:
		want = Vector3(0, 1, 0)
	_w = _w.lerp(want, 1.0 - exp(-7.0 * delta))
	_amp = lerpf(_amp, clampf(v / (0.25 * root), 0.0, 1.0), 1.0 - exp(-10.0 * delta))
	var reach := h * (0.72 * _w.x + 0.95 * _w.y + 1.5 * _w.z) * clampf(0.35 + v / (1.6 * root), 0.35, 1.0)
	var duty := 0.64 * _w.x + 0.46 * _w.y + 0.30 * _w.z
	_phase = fmod(_phase + delta * v * duty / maxf(reach, 0.001), 1.0)
	if hidden:                                               # hinter der Kamera: nur die Schrittlage läuft weiter
		return
	var s_sit := _ease("sit", sit, delta, 4.0)
	var s_lie := _ease("lie", lie, delta, 3.5)
	var s_sniff := _ease("sniff", sniff * float(spec["riech"]), delta, 5.0)
	var s_lift := _ease("lift", lift, delta, 5.0)
	var s_squat := _ease("squat", squat, delta, 4.0)
	var s_crouch := _ease("crouch", crouch, delta, 6.0)
	var s_tail := _ease("tail", tail_up, delta, 5.0)
	var s_ears := _ease("ears", ears, delta, 9.0)
	var s_wag := _ease("wag", wag, delta, 4.0)
	var s_jaw := _ease("jaw", jaw, delta, 16.0)
	var s_pant := _ease("pant", pant, delta, 3.0)
	var s_scr := _ease("scratch", scratch, delta, 6.0)
	var ly := _ease("ly", look.x, delta, 6.0)
	var lp := _ease("lp", look.y, delta, 6.0)
	var bend := _ease("bend", clampf(turning * 0.16, -0.4, 0.4), delta, 6.0)
	# --- Rumpf
	var bob := (sin(_phase * TAU * 2.0) * 0.014 * (_w.x + 1.7 * _w.y) + sin(_phase * TAU) * 0.07 * _w.z) * h * _amp
	var rock := sin(_phase * TAU + 0.6) * 0.16 * _w.z * _amp
	var breath := sin(time * (2.2 + 9.0 * s_pant)) * 0.004 * h
	var hip := _a[0] + Vector3(0, bob + breath * 0.4, 0)
	var stand := 1.0 - maxf(s_sit, s_lie)
	var ang := asin(clampf(0.56 * h / (0.76 * L), 0.0, 0.82)) * s_sit
	hip.y = lerpf(hip.y, 0.25 * h, s_sit)
	hip.z += 0.76 * L * (1.0 - cos(ang)) * 0.9
	hip.y = lerpf(hip.y, 0.20 * h * float(spec["fat"]), s_lie)
	hip.y -= (0.30 * s_squat + 0.20 * s_crouch) * h
	var tilt := -ang - 0.05 * s_lie + rock
	tilt -= 0.34 * s_squat * (1.0 / float(spec["l"]))
	var dip := s_sniff * stand * clampf((float(spec["h"]) - 0.18) * 0.55, 0.0, 0.24)
	tilt += dip
	hip.y += 0.0 * dip
	var roll := -0.20 * s_lift
	var pel := Basis(Vector3.UP, -bend * 0.6) * _rx(tilt) * Basis(Vector3.BACK, roll)
	var mid := hip + pel * (_a[1] - _a[0])
	var che := Basis(Vector3.UP, bend * 0.8) * _rx(tilt - rock * 1.6 + 0.06 * s_sit) * Basis(Vector3.BACK, roll * 0.4)
	_put(0, pel, hip)
	_put(1, che, mid)
	# --- Hals, Kopf
	var up := deg_to_rad(float(spec["up"]))
	var low := lerpf(0.0, up + 0.95, s_sniff) + 0.35 * s_crouch - 0.12 * sin(_phase * TAU * 2.0) * _w.x * _amp * 0.35 + 0.30 * _w.z * _amp + 0.25 * _w.y * _amp
	var neck_pos := mid + che * (_a[2] - _a[1])
	var ne := Basis(Vector3.UP, bend + ly * 0.45) * _rx(lerpf(tilt, 0.0, 0.7) + low + lp * 0.35)
	_put(2, ne, neck_pos)
	var head_pos := neck_pos + ne * (_a[3] - _a[2])
	var snuff := sin(time * 21.0) * 0.03 * s_sniff
	var hd := Basis(Vector3.UP, bend + ly) * _rx(lp + 0.95 * s_sniff + snuff + 0.10 * _w.z * _amp) * Basis(Vector3.BACK, _ease("roll", 0.28 if s_ears > 0.6 and sit > 0.5 and wag < 0.3 else 0.0, delta, 4.0) + 0.5 * s_scr)
	_put(3, hd, head_pos)
	var open := s_jaw * 0.55 + s_pant * (0.26 + 0.05 * sin(time * 24.0))
	_put(4, hd * _rx(open), head_pos + hd * (_a[4] - _a[3]))
	var hang: bool = spec["ear"] == "hang"
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var flop := (sin(_phase * TAU * 2.0 + 0.9) * 0.22 * _amp if hang else 0.0) + sin(time * 0.9 + sx * 2.0) * 0.03
		var e := hd * Basis(Vector3.BACK, sx * (flop - 0.35 * minf(s_ears, 0.0) * (0.0 if hang else -2.2))) * _rx((-0.25 if hang else -0.8) * maxf(-s_ears, 0.0) + (0.16 if hang else 0.10) * maxf(s_ears, 0.0))
		_put(5 + i, e, head_pos + hd * (_a[5 + i] - _a[3]))
	# --- Schwanz
	var wv := sin(time * lerpf(6.0, 17.0, s_wag)) * (0.55 * s_wag + 0.03)
	var tp := hip + pel * (_a[7] - _a[0])
	var tb := pel
	for i in 3:
		var k := 0.45 if i == 0 else 0.30
		var curl := -s_tail * (0.55 if i == 0 else 0.28) if s_tail > 0.0 else -s_tail * (0.95 if i == 0 else 0.45)
		tb = tb * Basis(Vector3.UP, wv * k + sin(time * 1.3 - i) * 0.05) * _rx(-curl + (tilt * -0.7 if i == 0 else 0.0) + (0.25 * s_lie if i == 0 and h > 0.1 else 0.0))
		_put(7 + i, tb, tp)
		tp += tb * (_b[7 + i] - _a[7 + i])
	# --- Beine
	for g: Array in LEGS:
		var i0: int = g[1]
		var front := i0 < 16
		var sx := 1.0 if i0 in [10, 16] else -1.0
		var ph := fposmod(_phase + float(g[2]) * _w.x + float(g[3]) * _w.y + float(g[4]) * _w.z, 1.0)
		var z := 0.0
		var y := 0.0
		var flex := 0.0
		if ph < duty:
			z = reach * (0.5 - ph / duty)
			flex = 0.55 * smoothstep(0.7, 1.0, ph / duty)
		else:
			var u := (ph - duty) / (1.0 - duty)
			z = reach * (-0.5 + u * u * (3.0 - 2.0 * u))
			y = sin(u * PI) * h * (0.13 + 0.05 * _w.y + 0.12 * _w.z)
			flex = 1.25 * sin(minf(u * 1.25, 1.0) * PI) + 0.55 * (1.0 - smoothstep(0.0, 0.3, u))
		var toe := _b[i0 + 2] + Vector3(0, y, z) * _amp
		var foot := flex * _amp
		var top: Vector3
		if front:
			top = mid + che * (_a[i0] - _a[1])
			toe.z += (0.34 * h * s_lie + 0.10 * h * s_sniff * stand)
			toe.x += sx * 0.06 * h * s_sniff
			foot = lerpf(foot, -1.45, s_lie)
		else:
			top = hip + pel * (_a[i0] - _a[0])
			toe += Vector3(sx * 0.10 * h, 0, 0.42 * h + 0.60 * L * (1.0 - cos(ang))) * s_sit + Vector3(sx * 0.13 * h, 0, 0.38 * h) * s_lie + Vector3(sx * 0.05 * h, 0, 0.16 * h) * s_squat
			foot = lerpf(foot, -0.98, maxf(s_sit, s_lie))
			if sx < 0.0 and s_lift > 0.01:                    # Bein heben: Knie nach außen, Pfote hoch
				toe = toe.lerp(top + Vector3(-0.34 * h, -0.10 * h, -0.10 * h), s_lift)
				foot = lerpf(foot, 0.9, s_lift)
			if sx < 0.0 and s_scr > 0.01:                     # am Hals kratzen
				toe = toe.lerp(head_pos + Vector3(-0.05 * h, -0.05 * h + 0.05 * h * sin(time * 34.0), -0.05 * h), s_scr)
				foot = lerpf(foot, -1.2, s_scr)
		var fb := _rx(foot)
		var ank := toe - fb * (_b[i0 + 2] - _a[i0 + 2])
		_leg(i0, top, ank, Vector3(sx * (0.75 * s_lift if not front and sx < 0.0 else 0.05 + 0.25 * s_lie), 0, -1.0 if front else 1.0))
		_put(i0 + 2, fb, skeleton.get_bone_pose_position(i0 + 1) + Basis(skeleton.get_bone_pose_rotation(i0 + 1)) * (_b[i0 + 1] - _a[i0 + 1]))


func _leg(i: int, top: Vector3, ank: Vector3, pole: Vector3) -> void:
	var u := _b[i] - _a[i]
	var l := _b[i + 1] - _a[i + 1]
	var lu := u.length()
	var ll := l.length()
	var d := ank - top
	var long := clampf(d.length(), absf(lu - ll) * 1.02 + 0.0001, (lu + ll) * 0.998)
	var dir := d.normalized()
	var side := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((lu * lu + long * long - ll * ll) / (2.0 * lu * long), -1.0, 1.0)
	var knee := top + dir * lu * ca + side * lu * sqrt(1.0 - ca * ca)
	var end := top + dir * long
	_put(i, Basis(Quaternion(u / lu, (knee - top) / lu)), top)
	_put(i + 1, Basis(Quaternion(l / ll, (end - knee).normalized())), knee)
