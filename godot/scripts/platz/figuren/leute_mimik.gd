class_name LeuteMimik
extends RefCounted
## Vorzeige-Platz, Leute: das Gesicht lebt. Eine Miene sind vier Zahlen (Mund offen, froh, wütend, ängstlich) und wie weit die Lider zu sind;
## die Verformung steckt im Netz (`miene` in leute.gdshaderinc). `PersonLife` ruft `tick` für nahe Figuren, solange sie die neuen Köpfe haben.
## Welche Stimmung gilt, liest `mood_of` aus dem Zustand des Fußgängers; Neues ist nur eine Zeile in `MOODS`.

## Stimmung -> [offen, froh, wütend, ängstlich, Lider zu]
const MOODS := {
	"ruhig": [0.0, 0.0, 0.0, 0.0, 0.03],
	"muede": [0.0, -0.10, 0.05, 0.05, 0.15],
	"ernst": [0.0, -0.12, 0.28, 0.0, 0.05],
	"freundlich": [0.0, 0.40, 0.0, 0.12, 0.0],
	"froh": [0.05, 0.80, 0.0, 0.22, 0.0],
	"wuetend": [0.10, -0.25, 1.0, 0.0, 0.10],
	"angst": [0.30, -0.25, 0.0, 1.0, 0.0],
	"schreck": [0.55, 0.0, 0.0, 1.1, 0.0],
	"schmerz": [0.38, -0.45, 0.85, 0.45, 0.62],
	"ohnmacht": [0.22, -0.10, 0.0, 0.0, 0.93],
	"tot": [0.26, -0.10, 0.0, 0.0, 0.55],
}
const HURT := 33.0                 # darunter hat er sichtbar Schmerzen
const RESTING := ["ruhig", "ruhig", "muede", "ernst", "freundlich"]     # Grundstimmung, fest je Figur

var now := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.1])
var rest := "ruhig"
var talk := 0.0
var _t := 0.0
var _wander := Vector2.ZERO           # kleine Regung: froh oder ernst, Brauen
var _wander_goal := Vector2.ZERO
var _wander_t := 0.0
var _syl := 0.0
var _syl_goal := 0.0
var _syl_t := 0.0
var _set := Vector4(9, 9, 9, 9)
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_rng.seed = seed_value * 6271 + 17
	rest = RESTING[_rng.randi() % RESTING.size()]
	_t = _rng.randf() * 20.0


## Stimmung eines Fußgängers. `s` sind seine Zustände (`Pedestrian.State`, nicht beim Namen genannt: Bildwerkzeuge laufen ohne Autoloads),
## `startle` 0..1 = erschrickt gerade.
static func mood_of(ped: Node, s: Dictionary, startle: float) -> String:
	var st: int = ped.state
	if ped.dead or st == s.DEAD:
		return "tot"
	if st == s.KO:
		return "ohnmacht"
	if st == s.RAGDOLL or st == s.STAGGER or st == s.GETUP:
		return "schmerz"
	if startle > 0.45:
		return "schreck"
	if st == s.FLEE or st == s.THREAT:
		return "angst"
	if st == s.FIGHT:
		return "wuetend"
	if st == s.AIM:
		return "ernst"
	if ped.health < HURT:
		return "schmerz"
	if ped.figure_life != null and ped.figure_life.greet_left > 0.0:
		return "froh"
	return ""


## Redet die Figur? Wer jemanden sprechen lässt, setzt die Marke `redet_bis` (Sekunden der Spieluhr, `Time.get_ticks_msec`).
static func speaking(ped: Node, s: Dictionary) -> bool:
	if float(ped.get_meta(&"redet_bis", 0.0)) > Time.get_ticks_msec() / 1000.0:
		return true
	return ped.act == "call" or (ped.idle_var_target > 0.5 and ped.state == s.STAND)


## Rechnet einen Schritt und gibt zurück, wie weit die Lider zusätzlich zum Lidschlag zu sind.
func tick(ped: Node, s: Dictionary, eyes: GeometryInstance3D, delta: float, startle: float) -> float:
	var m := mood_of(ped, s, startle)
	return step(eyes, delta, rest if m == "" else m, m == "" or m == "froh", speaking(ped, s) and m != "tot" and m != "ohnmacht")


func step(eyes: GeometryInstance3D, delta: float, mood: String, calm: bool, speaks: bool) -> float:
	_t += delta
	var goal: Array = MOODS[mood]
	_wander_t -= delta
	if _wander_t <= 0.0:                    # ab und zu zuckt ein Mundwinkel, hebt sich eine Braue
		_wander_t = _rng.randf_range(1.2, 5.0)
		_wander_goal = Vector2(_rng.randf_range(-0.12, 0.22), _rng.randf_range(-0.10, 0.22)) if _rng.randf() < 0.6 else Vector2.ZERO
	_wander = _wander.lerp(_wander_goal, 1.0 - exp(-delta * 4.0))
	talk = move_toward(talk, 1.0 if speaks else 0.0, delta * 6.0)
	_syl_t -= delta
	if _syl_t <= 0.0:                       # Silben: etwa fünf je Sekunde, dazwischen kurze Pausen
		_syl_t = _rng.randf_range(0.10, 0.24) if _rng.randf() < 0.88 else _rng.randf_range(0.3, 0.6)
		_syl_goal = _rng.randf_range(0.10, 0.62) if _syl_goal < 0.2 else _rng.randf_range(0.0, 0.18)
	_syl = lerpf(_syl, _syl_goal, 1.0 - exp(-delta * 22.0))
	var quick := 1.0 - exp(-delta * (14.0 if mood in ["schreck", "schmerz"] else 5.0))
	for i in 5:
		now[i] = lerpf(now[i], goal[i], quick)
	var k := 1.0 if calm else 0.25
	var v := Vector4(maxf(now[0], _syl * talk), now[1] + _wander.x * k + 0.10 * sin(_t * 3.1) * talk, now[2] + maxf(-_wander.y, 0.0) * k, now[3] + maxf(_wander.y, 0.0) * k + 0.15 * _syl * talk)
	if (v - _set).length() > 0.012:
		_set = v
		LeuteModell.set_face(eyes, &"miene", v)
	return clampf(now[4], 0.0, 1.0)


func clear(eyes: GeometryInstance3D) -> void:
	_set = Vector4(9, 9, 9, 9)
	LeuteModell.set_face(eyes, &"miene", Vector4.ZERO)
