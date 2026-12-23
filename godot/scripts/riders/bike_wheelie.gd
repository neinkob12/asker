class_name BikeWheelie
extends RefCounted
## Auf dem Hinterrad fahren (Strg halten, Auftrag 66). Gerechnet wird wie ein Pendel, das auf dem Hinterrad steht: Unter dem
## Gleichgewicht (`balance`) zieht die Schwerkraft das Vorderrad zurück, darüber kippt die Maschine nach hinten. Strg und Gas ziehen hoch,
## loslassen und bremsen holen herunter. Dazu kippelt sie zur Seite (`tip`), gehalten wird mit A und D. Wer es übertreibt, stürzt:
## `failed` ist dann "loop" (nach hinten), "left", "right" oder "nose" (übers Vorderrad). Strg und S bei Tempo hebt das Hinterrad (Stoppie),
## ein kurzer Tipp auf Strg lässt das Fahrrad hüpfen. Nennt keine Autoloads (auch Prüfskripte und der Verkehr laden `TwoWheeler`).

const ENABLED := true
## `balance` und `fall` in rad; `grav` Rückstellung der Schwerkraft (rad/s²), `pull` Zug am Lenker, `gas` Zug des Antriebs, `drop` Gewicht
## nach vorn beim Loslassen, `need` Mindesttempo (m/s), `unst` und `shake` Kippeln zur Seite, `hold_turn` so viel Lenkung bleibt,
## `soft` Federweg beim Aufsetzen (rad), `nose` Stoppie (Zug nach vorn je voller Bremse, 0 = kann es nicht), `hop` Hüpfer (m/s).
const KINDS := {
	# Das Fahrrad steigt nur mit Tritt und etwas Schwung, bleibt oben aber gutmütig
	"bike": {"balance": 0.84, "fall": 1.2, "grav": 7.0, "pull": 2.2, "gas": 4.9, "drop": 2.6, "brake": 13.0, "need": 1.2, "unst": 2.2, "shake": 0.5, "hold_turn": 0.35, "soft": 0.02, "nose": 8.0, "hop": 3.5},
	# Der E-Roller ist kurz und kippelig: steigt leicht, fällt schnell in jede Richtung
	"scooter": {"balance": 0.6, "fall": 0.92, "grav": 9.0, "pull": 4.6, "gas": 2.3, "drop": 3.2, "brake": 12.0, "need": 1.0, "unst": 4.4, "shake": 1.0, "hold_turn": 0.45, "soft": 0.012, "nose": 7.6, "hop": 0.0},
	"moped": {"balance": 0.74, "fall": 1.08, "grav": 7.6, "pull": 2.0, "gas": 4.9, "drop": 2.4, "brake": 11.0, "need": 1.2, "unst": 2.6, "shake": 0.55, "hold_turn": 0.4, "soft": 0.05, "nose": 7.2, "hop": 0.0},
	# Das Motorrad steigt allein mit dem Gas, schwer und träge
	"motorbike": {"balance": 0.8, "fall": 1.15, "grav": 6.4, "pull": 1.0, "gas": 5.4, "drop": 1.8, "brake": 10.0, "need": 0.8, "unst": 1.7, "shake": 0.4, "hold_turn": 0.3, "soft": 0.07, "nose": 7.6, "hop": 0.0},
}
const DAMP := 3.0                    # Dämpfung des Nickens (1/s)
const STEP := 0.004                  # feste kleine Schritte: bei jeder Bildrate gleich
const UP := 0.05                     # ab diesem Winkel ist das Vorderrad in der Luft (rad)
const COUNTS := 0.17                 # ab hier zählen Zeit und Strecke
const TIP_AUTH := 4.6                # so stark hält A oder D dagegen (rad/s²)
const TIP_DAMP := 1.7
const TIP_FALL := 0.62               # so schräg rutscht es seitlich weg (rad)
const TIP_TURN := 0.9                # die Schräglage zieht eine Kurve (rad/s je rad)
const LAND_SOFT := 1.5               # so schnell darf das Vorderrad aufsetzen (rad/s), darüber wackelt es
const LAND_HARD := 3.2
const NOSE_BALANCE := 0.72
const NOSE_FALL := 0.95
const NOSE_FROM := 4.5               # m/s, darunter hebt sich das Hinterrad nicht
const TAP := 0.2                     # s, kürzer gedrückt = Hüpfer (nur Fahrrad)

var spec: Dictionary
var angle := 0.0                     # Nickwinkel (rad): > 0 Vorderrad oben, < 0 Hinterrad oben
var rate := 0.0
var tip := 0.0                       # Schräglage auf dem Hinterrad, positiv = links
var tip_rate := 0.0
var dip := 0.0                       # Federn der Gabel nach dem Aufsetzen (rad)
var dip_rate := 0.0
var wobble := 0.0                    # 0 .. 1, wie sehr es nach hartem Aufsetzen noch schlingert
var time := 0.0                      # dieser Wheelie: Dauer (s) und Strecke (m)
var dist := 0.0
var landed := 0.0                    # nur in dem Schritt > 0, in dem ein Rad aufsetzt (rad/s)
var ended := Vector2.ZERO            # nur in diesem Schritt: Zeit und Strecke des gerade beendeten
var failed := ""
var hop := 0.0                       # nur in diesem Schritt: Absprung (m/s)
var _held := 0.0
var _phase := 0.0
var _t := 0.0


func _init(kind: String) -> void:
	spec = KINDS[kind]


func up() -> bool:
	return angle > UP


func active() -> bool:
	return angle != 0.0 or rate != 0.0 or dip != 0.0 or wobble > 0.0


## Wie weit ist er oben? 0 .. 1 im Gleichgewicht (Kamera, Lenkung).
func share() -> float:
	return clampf(angle / float(spec["balance"]), 0.0, 1.0)


func reset() -> void:
	angle = 0.0
	rate = 0.0
	tip = 0.0
	tip_rate = 0.0
	dip = 0.0
	dip_rate = 0.0
	wobble = 0.0
	time = 0.0
	dist = 0.0
	landed = 0.0
	ended = Vector2.ZERO
	failed = ""
	hop = 0.0
	_held = 0.0


## Ein Schritt: `on` Strg, `steer` positiv = links, `throttle` −1 .. 1, `top` Höchsttempo.
func step(delta: float, on: bool, steer: float, throttle: float, speed: float, top: float, on_floor: bool) -> void:
	landed = 0.0
	ended = Vector2.ZERO
	failed = ""
	hop = 0.0
	if on:
		_held += delta
	else:
		if _held > 0.0 and _held < TAP and float(spec["hop"]) > 0.0 and on_floor and speed > 1.0 and angle < 0.3:
			hop = float(spec["hop"])
			rate = maxf(rate, 0.0) * 0.4
		_held = 0.0
	if not on and not active():
		return
	var n := maxi(1, ceili(delta / STEP))
	var h := delta / n
	var gas := clampf(throttle, 0.0, 1.0)
	var brake := clampf(-throttle, 0.0, 1.0)
	# Der Antrieb zieht oben nicht mehr so kräftig, und ohne Schwung hebt sich nichts
	var drive := gas * clampf(1.25 - 0.75 * pow(speed / maxf(top, 1.0), 2.0), 0.3, 1.0)
	var go := smoothstep(float(spec["need"]) * 0.4, float(spec["need"]) + 0.6, speed) if on_floor else 0.0
	for i in n:
		if angle < 0.0 or (angle == 0.0 and on and brake > 0.5 and speed > NOSE_FROM and on_floor):
			_nose(h, on, brake, speed)
		else:
			_rear(h, on, drive, brake, go, steer, speed)
		_spring(h)
		if failed != "":
			return
	if angle > COUNTS:
		time += delta
		dist += speed * delta
	elif time > 0.0 and angle <= UP:
		ended = Vector2(time, dist)
		time = 0.0
		dist = 0.0
	wobble = move_toward(wobble, 0.0, delta / 0.9)


func _rear(h: float, on: bool, drive: float, brake: float, go: float, steer: float, speed: float) -> void:
	var b: float = spec["balance"]
	var acc := -float(spec["grav"]) * sin(b - angle)
	if on:
		acc += (float(spec["pull"]) + float(spec["gas"]) * drive) * go * clampf(1.15 - 0.5 * angle / b, 0.0, 1.0)
	else:
		acc += float(spec["gas"]) * 0.25 * drive * smoothstep(0.1, 0.4, angle) - float(spec["drop"])
	acc -= float(spec["brake"]) * brake
	if angle <= 0.0 and acc <= 0.0 and rate <= 0.0:
		rate = 0.0
		tip = move_toward(tip, 0.0, h * 2.0)
		tip_rate = 0.0
		return
	rate += (acc - rate * DAMP) * h
	angle += rate * h
	if angle > float(spec["fall"]):
		failed = "loop"
		return
	if angle <= 0.0:
		_land(-rate)
		return
	# Zur Seite: je höher, desto wackliger; Tempo beruhigt etwas (Kreiselkräfte)
	var k := smoothstep(0.08, 0.5, angle)
	if _t == 0.0:
		_phase = randf() * TAU
	_t += h
	var calm := 1.0 / (1.0 + speed * 0.035)
	var noise := (sin(_t * 2.1 + _phase) + 0.6 * sin(_t * 3.7 + _phase * 2.3)) * float(spec["shake"])
	tip_rate += ((tip * float(spec["unst"]) * calm + noise * calm + steer * TIP_AUTH) * k - tip_rate * TIP_DAMP - tip * 9.0 * (1.0 - k)) * h
	tip += tip_rate * h
	if absf(tip) > TIP_FALL:
		failed = "left" if tip > 0.0 else "right"


## Stoppie: Die Vorderradbremse hebt das Heck; langsam geworden oder losgelassen fällt es zurück.
func _nose(h: float, on: bool, brake: float, speed: float) -> void:
	var a := -angle
	var acc := -8.5 * sin(NOSE_BALANCE - a)
	if on:
		acc += float(spec["nose"]) * brake * smoothstep(1.0, NOSE_FROM, speed)
	var r := -rate
	if a <= 0.0 and acc <= 0.0 and r <= 0.0:
		angle = 0.0
		rate = 0.0
		return
	r += (acc - r * DAMP) * h
	a += r * h
	tip = move_toward(tip, 0.0, h * 2.0)
	if a > NOSE_FALL:
		failed = "nose"
	if a <= 0.0:
		_land(-r)
		return
	angle = -a
	rate = -r


func _land(hit: float) -> void:
	landed = maxf(hit, 0.01)
	angle = 0.0
	rate = 0.0
	_t = 0.0
	tip_rate = 0.0
	dip_rate -= hit * 9.0 * float(spec["soft"])
	if hit > LAND_SOFT:
		wobble = maxf(wobble, clampf((hit - LAND_SOFT) / (LAND_HARD - LAND_SOFT), 0.15, 1.0))


func _spring(h: float) -> void:
	if dip == 0.0 and dip_rate == 0.0:
		return
	dip_rate += (-dip * 190.0 - dip_rate * 13.0) * h
	dip = clampf(dip + dip_rate * h, -float(spec["soft"]), float(spec["soft"]) * 0.4)
	if absf(dip) < 0.0004 and absf(dip_rate) < 0.01:
		dip = 0.0
		dip_rate = 0.0
