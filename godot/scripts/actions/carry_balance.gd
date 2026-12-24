class_name CarryBalance
extends RefCounted
## Stellwerte fürs Hochheben, Tragen und Werfen großer Dinge (Auftrag 56): Klassen nach Masse, Griffe je Art, Tempo, Kraft, Wirkung.
## Massen in kg, Strecken in m, Zeiten in s. Kleine Wurfdinge (Flasche, Dose, Stein, Ziegel) stehen in `ActionsBalance.THROW_KINDS`.

const ENABLED := true

# --- Klassen nach Masse ---
const LIGHT_MAX := 2.5                   # bis hier: leicht (rennen, weit werfen)
const MEDIUM_MAX := 16.0                 # bis hier: zwei Hände, kein Rennen, kürzerer Wurf
const HEAVY_MAX := 42.0                  # bis hier: schleppen und umkippen; darüber: zu schwer

# --- Greifen ---
const PICK_RANGE := 2.1                  # so weit vom Auge bis zum nächsten Punkt des Dings
const LIFT_BASE := 0.18                  # Hebezeit: Grundwert …
const LIFT_PER_KG := 0.045               # … und je kg dazu (Kasten 14 kg: 0,8 s)
const LIFT_SPEED := 0.3                  # Anteil des Gehtempos beim Hochheben
const GRAB_SHARE := 0.45                 # Anteil der Hebezeit, in dem die Hände zum Ding gehen
const TRY_TIME := 0.7                    # so lange zerrt man an einem zu schweren Ding
const TRY_STAMINA := 12.0
const TRY_COOLDOWN := 0.9

# --- Tragen ---
const SPEED_MIN := 0.62                  # Anteil des Gehtempos mit dem schwersten mittleren Ding (leichte: 1)
const DRAG_SPEED := 0.4                  # beim Schleppen
const LOOK_MIN := 0.55                   # Anteil der Mausbewegung beim schwersten mittleren Ding
const DRAG_LOOK := 0.4
const STAMINA_PER_KG := 0.42             # Ausdauer je Sekunde und kg beim Gehen mit einem mittleren Ding (Kasten: 5,9/s, reicht rund 17 s)
const STAMINA_IDLE := 0.3                # Anteil davon im Stehen
const STAMINA_DRAG := 9.0                # je Sekunde beim Schleppen
const FOLLOW_LIGHT := 20.0               # so straff folgt das Ding den Händen (1/s): leichte …
const FOLLOW_HEAVY := 9.0                # … schwere hinken nach
const FOLLOW_MAX := 7.0                  # schneller als das (m/s, über dem Tempo des Spielers) zieht man es nie
const PITCH_FOLLOW := 0.45               # Anteil des Blicks nach oben und unten, den das Getragene mitmacht
const PUSH_BACK_FROM := 0.07             # klemmt das Ding so weit (m) vor dem Bauch, weicht der Spieler zurück
const STUCK_DROP := 0.75                 # so weit (m) weg von den Händen: es rutscht aus den Fingern
const HOLD_MASK := 1 | 4 | 32            # woran das Getragene anstößt: Welt, Fahrzeuge, Gegenstände (nicht an Leuten, nicht am Spieler)

# --- Deckung ---
const BLOCK_PASSIVE := 0.45              # Anteil eines Schlags von vorn, den ein Ding in beiden Händen abfängt
const BLOCK_RAISED := 0.88               # … mit gehobenem Ding (rechte Maustaste)

# --- Werfen ---
const THROW_TOP := 17.0                  # m/s für ein Ding ohne Gewicht
const THROW_MASS := 4.2                  # bei dieser Masse nur noch die Hälfte
const THROW_MIN := 0.42                  # Anteil beim sofortigen Loslassen
const THROW_LIFT := 0.3                  # Anteil der Geschwindigkeit nach oben (Zweihandwurf)
const CHARGE_BASE := 0.55                # Ausholen für die volle Weite …
const CHARGE_PER_KG := 0.035             # … schwere Dinge brauchen länger
const THROW_STAMINA_PER_KG := 1.6
const TIP_SPEED := 1.9                   # m/s, mit denen ein schweres Ding umgestoßen wird
const TIP_STAMINA := 16.0
const ARC_STEPS := 14                    # Punkte der angedeuteten Flugbahn
const ARC_TIME := 0.075                  # Sekunden zwischen zwei Punkten

# --- Treffer (Wucht = Masse × Tempo, kg·m/s) ---
const HIT_MIN := 1.2                     # darunter spürt niemand etwas
const HIT_DAMAGE := 0.55                 # Schaden je Wucht
const HIT_DAMAGE_MAX := 60.0
const HIT_FALL := 33.0                   # ab dieser Wucht fällt der Getroffene um
const HIT_FALL_SPEED := 0.085            # m/s Stoß beim Fallen je Wucht
const HIT_CAR := 0.09                    # Schaden am Auto je Wucht
const HIT_CAR_MAX := 9.0
const HIT_GLASS := 9.0                   # ab dieser Wucht springt eine Scheibe
const SCARE_RADIUS := 7.0                # wer so nah am Einschlag eines schweren Dings steht, rennt
const SCARE_FROM := 14.0                 # ab dieser Wucht
const FLIGHT_TIME := 4.0                 # so lange zählt ein geworfenes Ding als Geschoss

# --- Fundstücke --- (eine Stelle je Eintrag, die Läden würfeln fest aus ihrer Kennung)
const FOUND := ["plank", "crowbar", "plank", "knuckles", "plank", "plank"]

## Je Art (Feld `kind` des Körpers): Name mit Artikel im Akkusativ („den Stuhl“), wie es in den Händen liegt.
## `hands` "one" / "two"; `p` = Ort der Mitte vor den Augen (rechts, hoch, vorn: −Z), `rot` = Drehung (Grad) gegenüber „steht vor
## mir“, `grip` = Punkt der rechten Hand am Ding (seine Maße, die linke spiegelbildlich), `over` = von oben um eine Stange, `span` "z" = Hände
## längs statt quer, `slope` = Gefälle der Stange, `shapes` = grobe Formen für den Griff-Rechner (sonst ein Quader aus dem Modell).
const KINDS := {
	"crate": {"name": "Kasten", "the": "den Kasten", "hands": "two", "p": Vector3(0, -0.44, -0.62), "rot": Vector3.ZERO, "grip": Vector3(0.2, 0.2, 0.02),
		"shapes": [["box", Vector3(0, 0.15, 0), Vector3(0.2, 0.15, 0.15)]]},
	"chair": {"name": "Stuhl", "the": "den Stuhl", "hands": "two", "p": Vector3(0, -0.5, -0.74), "rot": Vector3(-24, 0, 0), "grip": Vector3(0.2, 0.45, 0.04),
		"shapes": [["box", Vector3(0, 0.45, 0), Vector3(0.2, 0.0175, 0.2)]]},
	"table": {"name": "Tisch", "the": "den Tisch", "hands": "two", "p": Vector3(0, -0.72, -0.76), "rot": Vector3.ZERO, "grip": Vector3(0.31, 0.725, 0.08),
		"shapes": [["box", Vector3(0, 0.725, 0), Vector3(0.31, 0.015, 0.31)]]},
	"fruitcrate": {"name": "Obstkiste", "the": "die Obstkiste", "hands": "two", "p": Vector3(0, -0.42, -0.62), "rot": Vector3.ZERO, "grip": Vector3(0.29, 0.08, 0.02),
		"shapes": [["box", Vector3(0, 0.077, 0), Vector3(0.29, 0.077, 0.2)]]},
	"cone": {"name": "Hütchen", "the": "das Hütchen", "hands": "two", "p": Vector3(0, -0.5, -0.58), "rot": Vector3(-8, 0, 0), "grip": Vector3(0.085, 0.36, 0.0),
		"shapes": [["rod", Vector3(0, 0.04, 0), Vector3(0, 0.72, 0), 0.14, 0.03]]},
	"aframe": {"name": "Aufsteller", "the": "den Aufsteller", "hands": "two", "p": Vector3(0, -0.62, -0.68), "rot": Vector3.ZERO, "grip": Vector3(0.32, 0.56, 0.05),
		"shapes": [["box", Vector3(0, 0.45, 0), Vector3(0.32, 0.42, 0.09)]]},
	"veh_bike": {"name": "Fahrrad", "the": "das Fahrrad", "hands": "two", "p": Vector3(0, -0.72, -0.74), "rot": Vector3(0, 90, 0), "grip": Vector3(0.0, 0.768, 0.17), "span": "z", "slope": -0.2, "over": true,
		"shapes": [["rod", Vector3(0, 0.84, -0.36), Vector3(0, 0.72, 0.24), 0.02, 0.02]]},
	"bin240": {"name": "Mülltonne", "the": "die Mülltonne", "hands": "two", "p": Vector3(0, 0, -0.98), "rot": Vector3.ZERO, "grip": Vector3(0.24, 1.02, 0.3)},
	"litter": {"name": "Abfalleimer", "the": "den Abfalleimer", "hands": "two"},
	"litter_park": {"name": "Parkmülleimer", "the": "den Parkmülleimer", "hands": "two"},
	"planter": {"name": "Pflanzkübel", "the": "den Pflanzkübel", "hands": "two"},
	"planter2": {"name": "Pflanzkübel", "the": "den Pflanzkübel", "hands": "two"},
	"sack": {"name": "Müllsack", "the": "den Müllsack", "hands": "two"},
	"carton": {"name": "Karton", "the": "den Karton", "hands": "two"},
	"light": {"name": "Müll", "the": "den Müll", "hands": "one"},
	"can": {"name": "Dose", "the": "die Dose", "hands": "one"},
	"bottle": {"name": "Flasche", "the": "die Flasche", "hands": "one", "glass": true},
}

## Lage der kleinen Dinge in der rechten Hand (wie `HandsBalance.PROPS`: Ort des Fußpunkts, wohin +Y und −Z des Dings zeigen).
const HELD := {
	"bottle": {"p": Vector3(0.21, -0.32, -0.48), "d": Vector3(-0.12, 0.95, -0.25), "e": Vector3(-0.35, -0.2, -0.9)},
	"can": {"p": Vector3(0.21, -0.26, -0.48), "d": Vector3(-0.12, 0.95, -0.25), "e": Vector3(-0.35, -0.2, -0.9)},
	"stone": {"p": Vector3(0.21, -0.24, -0.48), "d": Vector3(-0.1, 0.96, -0.2), "e": Vector3(-0.35, -0.1, -0.9)},
	"brick": {"p": Vector3(0.19, -0.23, -0.49), "d": Vector3(0.85, 0.5, 0.1), "e": Vector3(-0.2, 0.2, -0.95)},
	# Auftrag 69: Ei, Topf, Ball und Papierflieger; alle anderen Dinge aus `ThrowList` nehmen einen dieser Griffe
	"egg": {"p": Vector3(0.2, -0.22, -0.47), "d": Vector3(-0.1, 0.96, -0.2), "e": Vector3(-0.35, -0.1, -0.9)},
	"pot": {"p": Vector3(0.22, -0.28, -0.5), "d": Vector3(-0.12, 0.95, -0.25), "e": Vector3(-0.35, -0.2, -0.9)},
	"ball": {"p": Vector3(0.23, -0.33, -0.56), "d": Vector3(-0.1, 0.96, -0.2), "e": Vector3(-0.35, -0.1, -0.9)},
	"plane": {"p": Vector3(0.2, -0.17, -0.5), "d": Vector3(-0.08, 0.97, 0.12), "e": Vector3(-0.12, 0.12, -0.98)},
}
## Griffe dazu (wie `HandsBalance.GRIPS`; `real_palm` ist `palm` für die echte Hand, gesucht mit `tools/tune_grips.gd`)
const GRIPS := {
	"bottle": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 12.0, "palm": Vector3(-0.055, -0.062, -0.08), "real_palm": Vector3(-0.0128, -0.078, -0.1), "at": Vector3(0, 0.105, 0), "thumb": {"base": Vector3(0, -20, 0), "tip": Vector3(0, 0.1, 0.036), "yaw": Vector2.ZERO, "on_fingers": false}},
	"can": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 12.0, "palm": Vector3(-0.055, -0.059, -0.08), "real_palm": Vector3(0.001, -0.055, -0.094), "at": Vector3(0, 0.06, 0)},
	"stone": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 6.0, "palm": Vector3(-0.045, -0.078, -0.08), "real_palm": Vector3(-0.002, -0.068, -0.074), "at": Vector3(0, 0.05, 0)},
	"egg": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 6.0, "palm": Vector3(-0.045, -0.055, -0.08), "real_palm": Vector3(-0.0045, -0.0570, -0.0944), "at": Vector3(0, 0.024, 0)},
	"pot": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 12.0, "palm": Vector3(-0.055, -0.08, -0.075), "real_palm": Vector3(-0.0055, -0.0820, -0.0885), "at": Vector3(0, 0.07, 0)},
	"ball": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 6.0, "palm": Vector3(-0.045, -0.135, -0.07), "real_palm": Vector3(-0.0045, -0.1370, -0.0826), "at": Vector3(0, 0.09, 0)},
	"plane": {"axis": Vector3(0, -1, 0), "side": Vector3(1, 0, 0), "lean": 0.0, "palm": Vector3(-0.045, -0.035, -0.09), "real_palm": Vector3(-0.0203, -0.0370, -0.0945), "at": Vector3(0, 0.005, 0.0)},
	"brick": {"x": Vector3(1, 0, 0), "z": Vector3(0, 0.1, 1), "palm": Vector3(0.0, -0.028, -0.075), "at": Vector3(0, 0.065, 0.01)},
}
const SHAPES := {
	"bottle": [["rod", Vector3(0, 0.0, 0), Vector3(0, 0.155, 0), 0.036, 0.036], ["rod", Vector3(0, 0.155, 0), Vector3(0, 0.21, 0), 0.034, 0.014], ["rod", Vector3(0, 0.21, 0), Vector3(0, 0.26, 0), 0.013, 0.013]],
	"can": [["rod", Vector3(0, 0, 0), Vector3(0, 0.12, 0), 0.033, 0.033]],
	"stone": [["rod", Vector3(0, 0.045, 0), Vector3(0, 0.055, 0), 0.048, 0.048]],
	"brick": [["box", Vector3(0, 0.0325, 0), Vector3(0.105, 0.0325, 0.05)]],
}


## "light", "medium", "heavy" oder "too_heavy".
static func class_of(mass: float) -> String:
	if mass <= LIGHT_MAX:
		return "light"
	if mass <= MEDIUM_MAX:
		return "medium"
	return "heavy" if mass <= HEAVY_MAX else "too_heavy"


## 0 (leicht) bis 1 (schwerstes mittleres Ding).
static func burden(mass: float) -> float:
	return clampf((mass - LIGHT_MAX) / (MEDIUM_MAX - LIGHT_MAX), 0.0, 1.0)


static func lift_time(mass: float) -> float:
	return LIFT_BASE + LIFT_PER_KG * minf(mass, MEDIUM_MAX + 4.0)


static func speed_factor(mass: float) -> float:
	return DRAG_SPEED if class_of(mass) == "heavy" else lerpf(1.0, SPEED_MIN, burden(mass))


static func look_factor(mass: float) -> float:
	return DRAG_LOOK if class_of(mass) == "heavy" else lerpf(1.0, LOOK_MIN, burden(mass))


static func charge_time(mass: float) -> float:
	return CHARGE_BASE + CHARGE_PER_KG * minf(mass, MEDIUM_MAX)


## Wurftempo nach `held` Sekunden Ausholen: je schwerer, desto langsamer.
static func throw_speed(mass: float, held: float) -> float:
	var f := clampf(held / charge_time(mass), 0.0, 1.0)
	return THROW_TOP / (1.0 + mass / THROW_MASS) * lerpf(THROW_MIN, 1.0, f)


static func hit_damage(momentum: float) -> float:
	return 0.0 if momentum < HIT_MIN else minf(momentum * HIT_DAMAGE, HIT_DAMAGE_MAX)


static func name_of(kind: String) -> String:
	if not KINDS.has(kind) and ThrowList.has(kind):
		return ThrowList.name_of(kind)
	return String((KINDS.get(kind, {}) as Dictionary).get("name", "Ding"))


static func the(kind: String) -> String:
	return String((KINDS.get(kind, {}) as Dictionary).get("the", "das Ding"))


## Formen aus den Daten in die Rohform des Griff-Rechners (`ModelKit.shapes`).
static func raw_shapes(list: Array) -> Array:
	var out: Array = []
	for s in list:
		if String(s[0]) == "box":
			out.append({"k": "box", "xf": Transform3D(Basis.IDENTITY, s[1]), "h": s[2]})
		else:
			out.append({"k": "rod", "a": s[1], "b": s[2], "ra": s[3], "rb": s[4]})
	return out
