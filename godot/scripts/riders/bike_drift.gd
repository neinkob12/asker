class_name BikeDrift
extends RefCounted
## Handbremse der Zweiräder (Leertaste, Auftrag 65): Das Hinterrad blockiert, das Heck bricht aus. Gerechnet wird der Winkel zwischen
## Blick- und Fahrtrichtung (`angle`, positiv = die Nase steht links vom Weg) als gedämpfte Feder: Der Lenker gibt das Ziel vor,
## Gegenlenken zieht das Heck zurück oder auf die andere Seite, ohne Handbremse richtet sich die Maschine weich wieder auf.
## Mit Gas dreht das Hinterrad durch und hält den Drift am Leben, im Stand wird daraus ein Burnout.
## Nennt keine Autoloads (auch Prüfskripte und der Verkehr laden `TwoWheeler`).

const ENABLED := true
## Je Art: `angle` = Winkel bei vollem Lenker (rad), `gas` = so viel kommt mit Gas dazu, `lock` = Verzögerung des blockierten Rades
## (m/s²), `keep` = so viel davon nimmt das Gas wieder weg, `turn` = Querbeschleunigung im Drift (m/s²), `burn` = Burnout (0 = keiner),
## `fall` = Winkel, ab dem man stürzt (0 = nie), `lean` = zusätzliche Schräglage, `smoke` = Rauch, `foot` = Fuß raus.
const KINDS := {
	"motorbike": {"angle": 0.78, "gas": 0.2, "lock": 4.2, "keep": 3.4, "turn": 8.5, "burn": 1.0, "fall": 1.33, "lean": 0.24, "smoke": 1.0, "foot": true},
	"moped": {"angle": 0.5, "gas": 0.08, "lock": 4.0, "keep": 1.8, "turn": 7.0, "burn": 0.45, "fall": 1.25, "lean": 0.16, "smoke": 0.5, "foot": true},
	"bike": {"angle": 0.34, "gas": 0.0, "lock": 5.2, "keep": 0.0, "turn": 5.0, "burn": 0.0, "fall": 0.0, "lean": 0.08, "smoke": 0.0, "foot": false},
	"scooter": {"angle": 0.0, "gas": 0.0, "lock": 6.5, "keep": 0.0, "turn": 0.0, "burn": 0.0, "fall": 0.0, "lean": 0.0, "smoke": 0.0, "foot": false},
}
const PULL := 0.1                    # s, bis das Rad blockiert
const RECOVER := 0.45                # s, bis es nach dem Loslassen wieder ganz greift
const OMEGA := 5.2                   # rad/s, Feder zum Ziel während des Drifts
const DAMP := 0.78                   # leicht unterdämpft: ein Schwung auf die andere Seite greift etwas über
const OMEGA_BACK := 5.6              # nach dem Loslassen: kritisch gedämpft, also ohne Pendeln
const OMEGA_POWER := 3.9             # nach dem Loslassen mit Gas: die Maschine zieht sich langsamer gerade
const FULL_SPEED := 7.0              # m/s, ab hier bricht das Heck ganz aus
const GREED_AFTER := 1.3             # s voller Lenker und Gas, danach wächst der Winkel weiter ...
const GREED_RATE := 0.42             # ... um so viel rad je s, bis zum Sturz
const FALL_SPEED := 5.0              # m/s, darunter stürzt niemand im Drift
const BURN_SPEED := 1.6              # m/s, darunter mit Gas und Handbremse: Burnout
const BURN_TURN := 2.1               # rad/s, so schnell dreht sich das Heck dabei im Kreis

var spec: Dictionary
var hold := 0.0                      # 0 .. 1, wie weit das Rad blockiert ist
var angle := 0.0
var rate := 0.0
var greed := 0.0                     # s, die man es schon übertreibt
var burning := false
var spin := 0.0                      # rad/s, durchdrehendes Hinterrad (nur mit Gas)


func _init(kind: String) -> void:
	spec = KINDS[kind]


func active() -> bool:
	return hold > 0.0 or absf(angle) > 0.002 or absf(rate) > 0.01


## Rutscht der Reifen so, dass man es sieht und hört? 0 .. 1.
func slip(speed: float) -> float:
	if burning:
		return float(spec["burn"])
	var k := clampf(speed / 3.0, 0.0, 1.0)
	return maxf(hold, smoothstep(0.12, 0.4, absf(angle))) * k


## Ein Schritt. Gibt die Drehung der Fahrtrichtung zurück (rad); `grip_turn` ist die Kurve, die das Rad mit Haftung fahren würde (rad/s).
func step(delta: float, on: bool, steer: float, throttle: float, speed: float, grip_turn: float) -> float:
	hold = move_toward(hold, 1.0 if on else 0.0, delta / (PULL if on else RECOVER))
	var gas := maxf(throttle, 0.0)
	burning = on and gas > 0.1 and speed < BURN_SPEED and float(spec["burn"]) > 0.0
	spin = move_toward(spin, (70.0 * gas) if on and float(spec["keep"]) > 0.0 else 0.0, delta * 220.0)
	if burning:
		# Im Stand: Der Lenker schwenkt das Heck herum, die Nase bleibt fast am Ort
		angle = move_toward(angle, 0.0, delta * 2.5)
		rate = 0.0
		greed = 0.0
		return steer * BURN_TURN * hold * float(spec["burn"]) * delta
	var fast := smoothstep(1.0, FULL_SPEED, speed)
	var full := on and absf(steer) > 0.9 and gas > 0.5 and speed > FALL_SPEED and absf(angle) > float(spec["angle"]) * 0.7 and steer * angle > 0.0
	greed = greed + delta if full else move_toward(greed, 0.0, delta * 3.0)
	var target := 0.0
	var omega := OMEGA
	var damp := DAMP
	if on:
		target = steer * (float(spec["angle"]) + float(spec["gas"]) * gas) * fast
		if float(spec["fall"]) > 0.0:
			target += signf(steer) * maxf(greed - GREED_AFTER, 0.0) * GREED_RATE
	else:
		omega = lerpf(OMEGA_BACK, OMEGA_POWER, gas * float(spec["burn"]) * smoothstep(3.0, 9.0, speed))
		damp = 1.0
	# in kleinen Schritten, damit es bei jeder Bildrate gleich schwingt
	var n := maxi(1, ceili(delta / 0.004))
	var h := delta / n
	for i in n:
		rate += ((target - angle) * omega * omega - rate * 2.0 * damp * omega) * h
		angle += rate * h
	# Der quer stehende Reifen schiebt den Weg in die Richtung der Nase; der Rest ist die normale Kurve
	var d := clampf(maxf(hold, absf(angle) * 2.5), 0.0, 1.0)
	var push := float(spec["turn"]) * sin(clampf(angle * 1.6, -PI * 0.5, PI * 0.5)) / maxf(speed, 3.5) * clampf(speed / 2.0, 0.0, 1.0)
	return lerpf(grip_turn, push, d) * delta


## Verzögerung durch das blockierte Rad und das Querstehen (m/s²).
func drag(throttle: float) -> float:
	var gas := maxf(throttle, 0.0)
	return hold * (float(spec["lock"]) - float(spec["keep"]) * gas) + sin(minf(absf(angle), 1.4)) * 2.2


func falls(speed: float) -> bool:
	return float(spec["fall"]) > 0.0 and absf(angle) > float(spec["fall"]) and speed > FALL_SPEED


func reset() -> void:
	hold = 0.0
	angle = 0.0
	rate = 0.0
	greed = 0.0
	spin = 0.0
	burning = false
