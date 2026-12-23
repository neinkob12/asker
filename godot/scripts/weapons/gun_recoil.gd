class_name GunRecoil
extends RefCounted
## Rückstoß im Blick (Auftrag 65, docs/waffen.md, „Schussgefühl“): Jeder Schuss hebt die Kamera ein Stück und schiebt sie leicht zur Seite.
## Solange geschossen wird, bleibt der Weg stehen und wächst (das Zielen wandert mit), danach geht der Blick von selbst zurück. Wer mit
## der Maus dagegenhält, verbraucht den Weg: Der Blick sinkt danach nicht unter das Ziel.
## Gerechnet wird in kleinen festen Schritten, deshalb sieht es mit 30, 60 und 144 Bildern je Sekunde gleich aus.

const PATH := "user://rueckstoss.cfg"
const LEVELS := [0.5, 1.0, 1.4]          # Pausenmenü „Rückstoß“: sanft, normal, stark
const NAMES := ["sanft", "normal", "stark"]
const STEP := 1.0 / 240.0
const FOLLOW := 46.0                     # so schnell (1/s) geht der Blick auf den neuen Weg: der Ruck eines Schusses
const PUNCH_DECAY := 13.0                # so schnell (1/s) ist der Stoß im Bildwinkel vorbei

## Je Waffe, Grad: `up` je Schuss (der erste ist `first`-mal so stark), `top` weiter geht es kaum, `side` zufällig, `drift` Wandern im
## Dauerfeuer, `hold` so lange bleibt der Weg nach dem letzten Schuss (s), `back` Rückweg (1/s), `punch` Stoß im Bildwinkel.
## `punch` ist seit dem Umbau auf Echtheit aus: Das Auge zoomt beim Schuss nicht.
const DATA := {
	"smg": {"up": 0.42, "first": 1.3, "top": 3.0, "side": 0.12, "drift": 0.16, "hold": 0.1, "back": 4.5, "punch": 0.0},
	"pistol": {"up": 0.8, "first": 1.0, "top": 4.5, "side": 0.22, "drift": 0.05, "hold": 0.06, "back": 6.5, "punch": 0.0},
	"revolver": {"up": 2.0, "first": 1.0, "top": 7.0, "side": 0.4, "drift": 0.0, "hold": 0.07, "back": 5.0, "punch": 0.0},
	"shotgun": {"up": 3.0, "first": 1.0, "top": 7.0, "side": 0.45, "drift": 0.0, "hold": 0.08, "back": 4.5, "punch": 0.0},
}
const AIMED := 0.72                      # so viel davon bleibt mit der Waffe am Auge

static var level := 1

var pitch := 0.0                         # Grad nach oben, wie gerade zu sehen
var yaw := 0.0                           # Grad nach links
var punch := 0.0                         # Grad Bildwinkel dazu
var _goal := Vector2.ZERO
var _vel := Vector2.ZERO
var _left := 0.0                         # so lange (s) steht der Weg noch
var _back := 7.0
var _burst := 0
var _phase := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 6503


## Pausenmenü „Rückstoß“; die Wahl bleibt über das Spiel hinaus gemerkt. Prüfläufe lassen die Datei in Ruhe.
static func setup(main: Node) -> void:
	var tool_run := main.get_tree().get_script() != null
	var cfg := ConfigFile.new()
	if not tool_run and cfg.load(PATH) == OK:
		level = clampi(int(cfg.get_value("waffen", "rueckstoss", 1)), 0, LEVELS.size() - 1)
	main.menus.add_pause_toggle("Rückstoß", func() -> int: return level, func(v: int) -> void:
		level = clampi(v, 0, LEVELS.size() - 1)
		if not tool_run:
			cfg.set_value("waffen", "rueckstoss", level)
			cfg.save(PATH), NAMES)


static func strength() -> float:
	return LEVELS[clampi(level, 0, LEVELS.size() - 1)]


## Schuss der Waffe `id`. `share` macht ihn schwächer (Auto).
func fire(id: String, aiming := false, share := 1.0) -> void:
	var d: Dictionary = DATA.get(id, DATA["pistol"])
	if _left <= 0.0:
		_burst = 0
		_phase = _rng.randf_range(0.5, 1.4)              # nach rechts zuerst, jede Salve ein wenig anders
	var k := strength() * share * (AIMED if aiming else 1.0)
	var room := clampf(1.0 - _goal.x / (float(d["top"]) * maxf(k, 0.01)), 0.06, 1.0)
	var up := float(d["up"]) * (float(d["first"]) if _burst == 0 else 1.0) * _rng.randf_range(0.88, 1.12)
	var side := -sin(_phase + _burst * 0.38) * float(d["drift"]) + _rng.randf_range(-1.0, 1.0) * float(d["side"])
	_goal += Vector2(up * room, side) * k
	_left = float(d["hold"])
	_back = float(d["back"])
	punch = minf(punch + float(d["punch"]) * k * HandMotion.amount(), 6.0)
	_burst += 1


## Einfacher Sprung nach oben (Schläger, Messer)
func kick(degrees: float) -> void:
	_goal.x += degrees
	_left = maxf(_left, 0.02)
	_back = 7.0


## Mausweg in Grad (x hoch, y nach links): Was gegen den Rückstoß geht, verbraucht ihn. Gibt den Rest zurück, der den Blick wirklich dreht.
func counter(move: Vector2) -> Vector2:
	var out := move
	for i in 2:
		if move[i] * _goal[i] < 0.0:
			var used := minf(absf(move[i]), absf(_goal[i])) * signf(move[i])
			_goal[i] += used
			out[i] -= used
			if i == 0:
				pitch += used
			else:
				yaw += used
	return out


func step(dt: float) -> void:
	if _goal == Vector2.ZERO and _vel == Vector2.ZERO and pitch == 0.0 and yaw == 0.0 and punch == 0.0:
		return
	var n := maxi(ceili(dt / STEP - 0.001), 1)
	var h := dt / n
	var fall := exp(-_back * h)
	for i in n:
		if _left > 0.0:
			_left -= h
		else:
			_goal *= fall
		var d := Vector2(pitch, yaw) - _goal
		var e := exp(-FOLLOW * h)
		var t := (_vel + d * FOLLOW) * h
		_vel = (_vel - t * FOLLOW) * e
		d = _goal + (d + t) * e
		pitch = d.x
		yaw = d.y
	punch *= exp(-PUNCH_DECAY * dt)
	if _left <= 0.0 and _goal.length() < 0.004 and _vel.length() < 0.02 and punch < 0.004:
		clear()


func clear() -> void:
	pitch = 0.0
	yaw = 0.0
	punch = 0.0
	_goal = Vector2.ZERO
	_vel = Vector2.ZERO
	_left = 0.0
	_burst = 0
