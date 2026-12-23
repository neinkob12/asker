class_name HandsUp
extends SkeletonModifier3D
## Zusatzhaltungen für bedrohte und bewaffnete Figuren (Auftrag 54): Hände hoch, Ducken mit den Händen über dem Kopf und
## Zielen mit gestreckten Armen (Polizei). Wie `ActLayers` arbeitet es im Skelettraum (Y oben, Figur schaut nach +Z, ihre
## rechte Seite liegt bei −X) und bringt die Hände mit `LimbIK` an Zielpunkte; das Gewicht läuft weich auf den Wunsch zu.
## Bedrohte ("up", "duck") bewegen sich nach echten Aufnahmen (`PanicPose`, zweite Runde Auftrag 66).
## Gewicht 0 = ohne Wirkung (der Aufrufer schaltet `active` dann aus).

const RATE := 4.0                       # 1/s: Gewicht (etwa 0,25 s bis voll)
const DUCK_DROP := 0.34                 # m: so tief geht die Hüfte beim Ducken

const PANIC := ["up", "duck"]
const PANIC_RATE := 7.0                 # 1/s: Schreck geht schneller

## Handziele je Haltung: anchor = Knochen, at = (außen, oben, vorn), pole = Knickrichtung des Ellbogens (gleiche Achsen)
const POSES := {
	"aim": {"anchor": "DEF-spine.002", "main": Vector3(0.025, 0.09, 0.62), "off": Vector3(-0.045, 0.07, 0.52), "pole": Vector3(0.5, -1.0, -0.2)},
}

## Hand an der Wunde (Auftrag 55, Strang „gore“): Wunsch `hold_<Teil>`; `hold_side` ist die verletzte Seite ("L"/"R", beim Rumpf die
## Haupthand). anchor = Knochen (`%s` = verletzte Seite), same = die Hand derselben Seite greift hin (sonst die gegenüberliegende),
## at = (zur verletzten Seite hin, oben, vorn) in m, pole = Knickrichtung des Ellbogens.
const HOLDS := {
	"chest": {"anchor": "DEF-spine.002", "same": true, "at": Vector3(0.035, 0.02, 0.15), "pole": Vector3(1.0, -0.4, -0.3)},
	"belly": {"anchor": "DEF-spine.001", "same": true, "at": Vector3(0.03, 0.02, 0.14), "pole": Vector3(1.0, -0.4, -0.3)},
	"arm": {"anchor": "DEF-upper_arm.%s", "same": false, "at": Vector3(-0.02, -0.12, 0.08), "pole": Vector3(0.6, -0.7, 0.2)},
	"leg": {"anchor": "DEF-thigh.%s", "same": true, "at": Vector3(0.09, -0.16, 0.05), "pole": Vector3(1.0, -0.2, -0.3)},
}

var mode := ""                          # "up", "duck", "aim", "hold_*" (die zuletzt gezeigte; bleibt beim Ausblenden stehen)
var hold_side := "R"
var want := ""                          # gewünschte Haltung ("" = keine)
var weight := 0.0
var main_right := true
var panic := PanicPose.new()
var seed_value := 0                      # steht je Person fest: welche Art Angst
var _ids := {}
var _cur := {"main": Vector3.ZERO, "off": Vector3.ZERO, "hold": Vector3.ZERO}
var _snap := true


func set_want(new_want: String) -> void:
	want = new_want
	if want != "" and want != mode:
		_snap = weight < 0.05
		mode = want
		if mode in PANIC:
			panic.start(mode, seed_value, _snap)


func step(delta: float) -> void:
	if weight <= 0.0 and want in PANIC:                 # neu bedroht: der Schreck beginnt von vorn
		panic.start(want, seed_value, true)
	weight = move_toward(weight, 1.0 if want != "" else 0.0, delta * (PANIC_RATE if want in PANIC else RATE))


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _process_modification_with_delta(delta: float) -> void:
	if weight <= 0.002 or not (POSES.has(mode) or mode in PANIC or mode.begins_with("hold_")):
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var w := PoseLib.smooth01(weight)
	if mode.begins_with("hold_"):
		_hold(sk, w)
		return
	if mode in PANIC:
		panic.apply(sk, w, delta, _crouch)
		return
	var spec: Dictionary = POSES[mode]
	var anchor := sk.get_bone_global_pose(_bone(sk, spec["anchor"])).origin
	var pl: Vector3 = spec["pole"]
	for which in ["main", "off"]:
		var right: bool = (which == "main") == main_right
		var side: String = "R" if right else "L"
		var sgn: float = -1.0 if right else 1.0
		var at: Vector3 = spec[which]
		var goal := anchor + Vector3(at.x * sgn, at.y, at.z)
		if _snap:
			_cur[which] = goal
		else:
			_cur[which] = (_cur[which] as Vector3).lerp(goal, clampf(get_process_delta_time() * 9.0, 0.0, 1.0))
		LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + side), _bone(sk, "DEF-forearm." + side), _bone(sk, "DEF-hand." + side),
				_cur[which], Vector3(pl.x * sgn, pl.y, pl.z), w)
	_snap = false


## Hüfte nach unten, die Füße bleiben stehen (Beine neu gerechnet), der Oberkörper nickt leicht.
func _crouch(sk: Skeleton3D, w: float) -> void:
	var i_hips := _bone(sk, "DEF-hips")
	var feet := {}
	for side in ["L", "R"]:
		feet[side] = sk.get_bone_global_pose(_bone(sk, "DEF-foot." + side))
	var hips := sk.get_bone_global_pose(i_hips)
	hips.origin.y -= DUCK_DROP * w
	hips.origin.z += 0.05 * w
	sk.set_bone_global_pose(i_hips, hips)
	for side in ["L", "R"]:
		var foot: Transform3D = feet[side]
		var pole := Vector3(0.15 if side == "L" else -0.15, 0.0, 1.0)
		var p := LimbIK.reach(sk, _bone(sk, "DEF-thigh." + side), _bone(sk, "DEF-shin." + side), _bone(sk, "DEF-foot." + side),
				foot.origin, pole, 1.0)
		sk.set_bone_global_pose(_bone(sk, "DEF-foot." + side), Transform3D(foot.basis, p))


## Eine Hand an die Wunde: Brust, Bauch (Haupthand), Oberarm (die andere Hand greift hin), Oberschenkel (Hand derselben Seite).
func _hold(sk: Skeleton3D, w: float) -> void:
	var key := mode.substr(5)
	if not HOLDS.has(key):
		return
	var spec: Dictionary = HOLDS[key]
	var wound := hold_side
	var same: bool = bool(spec["same"])
	var hand_side := wound if same else ("L" if wound == "R" else "R")
	var anchor_name := String(spec["anchor"])
	if anchor_name.contains("%s"):
		anchor_name = anchor_name % wound
	var ai := _bone(sk, anchor_name)
	if ai < 0:
		return
	var anchor := sk.get_bone_global_pose(ai).origin
	var sgn_w := -1.0 if wound == "R" else 1.0            # die rechte Seite liegt bei −X
	var at: Vector3 = spec["at"]
	var goal := anchor + Vector3(at.x * sgn_w, at.y, at.z)
	var sgn_h := -1.0 if hand_side == "R" else 1.0
	var pl: Vector3 = spec["pole"]
	if _snap:
		_cur["hold"] = goal
	else:
		_cur["hold"] = (_cur["hold"] as Vector3).lerp(goal, clampf(get_process_delta_time() * 9.0, 0.0, 1.0))
	LimbIK.reach(sk, _bone(sk, "DEF-upper_arm." + hand_side), _bone(sk, "DEF-forearm." + hand_side), _bone(sk, "DEF-hand." + hand_side),
			_cur["hold"], Vector3(pl.x * sgn_h, pl.y, pl.z), w)
	_snap = false
