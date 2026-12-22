class_name HandReload
extends RefCounted
## Nachladen von Revolver (Trommel) und Schrotflinte (einzelne Patronen) mit beiden Händen (Auftrag 59, gehört zu `HandMotion`).
## Hier stehen die Zeiten (Anteile der Ladezeit), die Wege der linken Hand und der Schnelllader bzw. die Patrone, die sie bringt.
## Der Magazinwechsel (Pistole, Maschinenpistole) steht in `HandMotion`.

# Revolver: Trommel auf, Hülsen heraus, Schnelllader hinein, Trommel zu
const CYL_OPEN := 0.11
const EJECT := 0.25
const LOAD_SEEN := 0.35
const LOAD_NEAR := 0.47
const LOAD_IN := 0.55
const LOAD_OFF := 0.62
const CYL_SHUT := 0.77
const CYL_SWING := Vector3(-0.041, -0.012, 0.0)    # so weit schwenkt die Trommel heraus (Raum der Waffe)
# Schrot: je Patrone einmal
const SHELL_SEEN := 0.34
const SHELL_AT := 0.68
const SHELL_IN := 0.84
const SHELL_PORT := Vector3(0.0, 0.03, -0.115)      # Ladeklappe unter dem Gehäuse

var hands
var motion
var loader: MeshInstance3D
var shell: MeshInstance3D
var empty: MeshInstance3D                # dunkler Boden der Trommel, solange keine Patronen darin stecken
var falling: MeshInstance3D              # leerer Schnelllader
var fall_v := Vector3.ZERO
var fall_age := 9.0
var ejected := false
var in_a_row := 0                        # Schrot: Patronen seit Beginn des Ladens


func _init(h, m) -> void:
	hands = h
	motion = m


func _mesh(kit: ModelKit, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = hands._mi(hands, kit.to_mesh(), hands._gun_mat(), node_name)
	mi.visible = false
	return mi


func _build() -> void:
	if loader != null and is_instance_valid(loader):
		return
	var brass := Color(0.78, 0.6, 0.27, ModelKit.METAL)
	var kit := ModelKit.new()
	kit.cyl(Vector3(0, 0, 0.012), 2, 0.019, 0.012, Color(0.1, 0.1, 0.11, ModelKit.POLY), 12)
	kit.cyl(Vector3(0, 0, 0.024), 2, 0.008, 0.014, Color(0.55, 0.56, 0.58, ModelKit.METAL), 8)
	for k in 6:
		var a := TAU * k / 6.0
		var at := Vector3(cos(a) * 0.0145, sin(a) * 0.0145, 0.0)
		kit.cyl(at + Vector3(0, 0, -0.006), 2, 0.0047, 0.026, brass, 8)
		kit.cyl(at + Vector3(0, 0, -0.024), 2, 0.0028, 0.011, Color(0.45, 0.28, 0.2, ModelKit.METAL), 6, 0.0045)
	loader = _mesh(kit, "Schnelllader")
	kit = ModelKit.new()
	kit.cyl(Vector3(0, 0, 0.012), 2, 0.019, 0.012, Color(0.1, 0.1, 0.11, ModelKit.POLY), 12)
	kit.cyl(Vector3(0, 0, 0.024), 2, 0.008, 0.014, Color(0.55, 0.56, 0.58, ModelKit.METAL), 8)
	falling = _mesh(kit, "SchnellladerLeer")
	falling.top_level = true
	kit = ModelKit.new()
	kit.cyl(Vector3(0, 0, -0.008), 2, 0.0093, 0.044, Color(0.55, 0.07, 0.06, ModelKit.POLY), 10)
	kit.cyl(Vector3(0, 0, 0.02), 2, 0.0099, 0.014, brass, 10)
	shell = _mesh(kit, "Patrone")
	kit = ModelKit.new()
	kit.cyl(Vector3.ZERO, 2, 0.0196, 0.002, Color(0.16, 0.17, 0.19, ModelKit.METAL), 14)
	for k in 6:
		var a := TAU * k / 6.0
		kit.cyl(Vector3(cos(a) * 0.0145, sin(a) * 0.0145, 0.0011), 2, 0.0051, 0.0012, Color(0.01, 0.01, 0.012, ModelKit.POLY), 8)
	empty = _mesh(kit, "TrommelLeer")


func hide() -> void:
	for n in [loader, shell, empty]:
		if n != null and is_instance_valid(n):
			n.visible = false


# ---------------------------------------------------------------------------------------------------- Takt

func step(was: float, t: float, dt: float, kind: String) -> void:
	if t >= 0.0:
		_build()
	if kind == "cylinder":
		if was < CYL_OPEN and t >= CYL_OPEN:
			motion.push("kick_r", Vector3(20, 30, 60))
			ejected = false
		if was < EJECT and t >= EJECT and not ejected:
			ejected = true
			motion.push("kick_p", Vector3(0.0, -0.45, 0.1))
			motion.push("kick_r", Vector3(-60, 0, 0))
			for k in 6:
				hands.eject_shell(Vector3(-0.3, 0.0, 1.4))      # sie rutschen nach hinten heraus und fallen
		if was < LOAD_IN and t >= LOAD_IN:
			motion.push("kick_p", Vector3(0.0, -0.1, -0.35))
			motion.push("kick_r", Vector3(-70, 0, -30))
		if was < LOAD_OFF and t >= LOAD_OFF:
			_drop_loader()
		if was < CYL_SHUT and t >= CYL_SHUT:
			motion.push("kick_p", Vector3(0.45, 0.05, 0.0))
			motion.push("kick_r", Vector3(20, -50, -190))
	elif kind == "shells":
		if t >= 0.0 and (was < 0.0 or t < was - 0.5):
			in_a_row = 0 if was < 0.0 else in_a_row + 1
		if t >= SHELL_IN and (was < SHELL_IN or t < was - 0.5):
			motion.push("kick_p", Vector3(0.02, 0.3, -0.22))
			motion.push("kick_r", Vector3(48, 0, -26))
	if fall_age < 0.8 and falling != null and is_instance_valid(falling):
		fall_age += dt
		fall_v.y -= 9.8 * dt
		falling.global_position += fall_v * dt
		falling.rotate_object_local(Vector3.UP, 5.0 * dt)
		falling.visible = fall_age < 0.8
	if t < 0.0:
		hide()


## Hülse passend zur Waffe: Aus der Schrotflinte fliegt die rote Patrone, sonst Messing.
func dress(mi: MeshInstance3D, id: String) -> void:
	if id == "shotgun":
		_build()
		mi.mesh = shell.mesh
		mi.material_override = shell.material_override
		mi.set_meta("rot", true)
	elif mi.has_meta("rot"):
		mi.remove_meta("rot")
		hands._shell_look(mi)


func _drop_loader() -> void:
	if loader == null or not loader.is_inside_tree():
		return
	falling.global_transform = loader.global_transform
	falling.visible = true
	fall_age = 0.0
	fall_v = Vector3(0, -0.2, 0) + (loader.global_basis.z - loader.global_basis.x * 0.6).normalized() * 0.5
	var body = hands._player_body
	if body != null and is_instance_valid(body):
		fall_v += body.get("velocity") as Vector3


## Anteil 0..1, um den die Trommel offen steht.
func cylinder_open(t: float) -> float:
	if t < 0.0:
		return 0.0
	var shut := clampf((t - (CYL_SHUT - 0.045)) / 0.045, 0.0, 1.0)
	return smoothstep(CYL_OPEN - 0.045, CYL_OPEN + 0.01, t) * (1.0 - shut * shut)


# ---------------------------------------------------------------------------------------------------- Linke Hand

## Haltungen nacheinander, dazwischen weich: `list` = [[Zeit, Haltung], …]
static func chain(list: Array, t: float) -> Dictionary:
	var i := 0
	while i < list.size() - 2 and t > float(list[i + 1][0]):
		i += 1
	var a: Array = list[i]
	var b: Array = list[i + 1]
	var u := smoothstep(float(a[0]), float(b[0]), t)
	var pose := Hands._mix(a[1], b[1], u)
	pose["g"] = ((b[1] if u > 0.5 else a[1]) as Dictionary).get("g", "")
	if b.size() > 2:
		pose["p"] = (pose["p"] as Vector3) + (b[2] as Vector3) * sin(PI * u)      # Bogen außen herum
	return pose


func _low(pose: Dictionary, at := HandMotion.BELT) -> Dictionary:
	var out := pose.duplicate()
	out["p"] = Hands.from_cam(at)
	return out


func cylinder_left(w: Transform3D, idle: Dictionary, wp: Dictionary, t: float) -> Dictionary:
	var s := CYL_SWING * cylinder_open(t)
	var hold: Dictionary = hands._hand_at(w, String(wp["l_open"]), 0, s)
	var away: Dictionary = hands._hand_at(w, String(wp["l_eject"]), 0, CYL_SWING + Vector3(0, 0, -0.07))
	var push: Dictionary = hands._hand_at(w, String(wp["l_eject"]), 0, CYL_SWING + Vector3(0, 0, 0.012))
	var bring: Dictionary = hands._hand_at(w, String(wp["l_load"]), 0, CYL_SWING + Vector3(-0.03, -0.02, 0.05))
	var put: Dictionary = hands._hand_at(w, String(wp["l_load"]), 0, CYL_SWING)
	var flat: Dictionary = hands._hand_at(w, String(wp["l_open"]), 0, CYL_SWING + Vector3(-0.035, 0, 0))
	return chain([[0.0, idle], [CYL_OPEN - 0.045, hands._hand_at(w, String(wp["l_open"]), 0, Vector3.ZERO)], [CYL_OPEN + 0.02, hold], [EJECT - 0.05, away, Vector3(-0.04, 0, 0)], [EJECT, push],
		[EJECT + 0.025, push], [LOAD_SEEN, _low(bring)], [LOAD_NEAR, bring], [LOAD_IN, put], [LOAD_OFF, put], [CYL_SHUT - 0.05, flat, Vector3(-0.03, -0.02, 0)],
		[CYL_SHUT, hands._hand_at(w, String(wp["l_open"]), 0, Vector3.ZERO)], [CYL_SHUT + 0.025, hands._hand_at(w, String(wp["l_open"]), 0, Vector3.ZERO)], [0.95, idle, Vector3(-0.02, -0.02, 0)]], minf(t, 0.95))


func shells_left(w: Transform3D, idle: Dictionary, wp: Dictionary, t: float) -> Dictionary:
	var port: Dictionary = hands._hand_at(w, String(wp["l_shell"]), 0, SHELL_PORT + Vector3(0, 0.014, -0.02))
	var wait: Dictionary = hands._hand_at(w, String(wp["l_shell"]), 0, SHELL_PORT + Vector3(-0.004, -0.03, 0.02))
	var from := idle if in_a_row == 0 else port
	return chain([[0.0, from], [SHELL_SEEN, _low(wait, Vector3(-0.02, -0.5, -0.3)), Vector3(-0.05, 0, 0)], [SHELL_AT, wait], [SHELL_IN, port], [1.0, port]], t)


## Lage von Schnelllader und Patrone in der linken Hand (`left`: Hand im Raum der Hände).
func place(w: Transform3D, left: Transform3D, wp: Dictionary, t: float, kind: String) -> void:
	if loader == null or t < 0.0:
		return
	var s := float(wp["scale"])
	if kind == "cylinder":
		empty.visible = t >= EJECT and t < LOAD_IN
		empty.transform = w * Transform3D(Basis(Vector3.BACK, deg_to_rad(hands._cyl_angle)).scaled(Vector3.ONE * s), (Hands.CYL_HOME + CYL_SWING + Vector3(0, 0, 0.0262)) * s)
		loader.visible = t >= LOAD_SEEN - 0.02 and t < LOAD_OFF
		if t >= LOAD_IN:
			loader.transform = w * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), (LOADER_AT + CYL_SWING) * s)
		else:
			var x: Transform3D = left * hands._hand_in_item(String(wp["l_load"]), s).affine_inverse() * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), LOADER_AT * s)
			loader.transform = x
	elif kind == "shells":
		shell.visible = t >= SHELL_SEEN - 0.03 and t < SHELL_IN
		shell.transform = left * hands._hand_in_item(String(wp["l_shell"]), s).affine_inverse() * Transform3D(Basis(Vector3.RIGHT, 0.3).scaled(Vector3.ONE * s), Vector3(0, 0, -0.005) * s)

const LOADER_AT := Vector3(0.0, 0.0725, -0.05)      # Schnelllader hinter der (geschlossenen) Trommel
