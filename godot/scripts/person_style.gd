class_name PersonStyle
extends RefCounted
## Persönliche Haltung und Gangart einer Figur, fest aus dem Aussehen (Seed, Alter, Körperbau, Rolle) gewürfelt, ohne den
## Zufallsgenerator der Figur zu berühren (eigener Generator aus dem Seed: kein Spielstand und keine Prüfung verschiebt sich).
## Ergebnis ist ein Dictionary mit den Werten, die `PersonPose` (Knochen), `Pedestrian` (Tempo, Schrittlänge) und `PersonLife`
## (Atmung, Blink) brauchen. Stellwerte: scripts/figures/figures_balance.gd.

## Gangarten: Anteile an Tempo, Schrittlänge, Schultern, Becken, Kopf, Rücken (Faktoren auf die Grenzwerte in FiguresBalance)
## speed/stride = Faktor, die übrigen = Anteil von 0 bis 1 am jeweiligen Höchstwert
const GAITS := {
	"normal": {"speed": 1.0, "stride": 1.0, "shoulder": 0.35, "hip": 0.35, "head": 0.25, "slouch": 0.2, "hunch": 0.1},
	"swagger": {"speed": 0.95, "stride": 1.08, "shoulder": 0.95, "hip": 0.8, "head": 0.3, "slouch": 0.15, "hunch": 0.0},
	"brisk": {"speed": 1.1, "stride": 0.92, "shoulder": 0.2, "hip": 0.25, "head": 0.4, "slouch": 0.1, "hunch": 0.2},
	"stroll": {"speed": 0.86, "stride": 1.06, "shoulder": 0.45, "hip": 0.6, "head": 0.1, "slouch": 0.25, "hunch": 0.0},
	"shuffle": {"speed": 0.8, "stride": 0.9, "shoulder": 0.15, "hip": 0.2, "head": 0.85, "slouch": 0.85, "hunch": 0.5},
	"stiff": {"speed": 0.94, "stride": 1.0, "shoulder": 0.05, "hip": 0.1, "head": 0.0, "slouch": 0.0, "hunch": 0.0},
	"hunched": {"speed": 1.0, "stride": 0.95, "shoulder": 0.2, "hip": 0.25, "head": 0.65, "slouch": 0.6, "hunch": 0.85},
}
## Gewichte der Gangarten je Altersstufe (jung, mittel, alt) in der Reihenfolge von GAIT_ORDER
const GAIT_ORDER := ["normal", "swagger", "brisk", "stroll", "shuffle", "stiff", "hunched"]
const GAIT_WEIGHTS := [
	[0.30, 0.28, 0.16, 0.16, 0.0, 0.0, 0.10],
	[0.38, 0.10, 0.22, 0.16, 0.0, 0.04, 0.10],
	[0.28, 0.0, 0.05, 0.17, 0.35, 0.0, 0.15],
]
## Rollen mit fester Gangart
const ROLE_GAIT := {"officer": "stiff", "driver": "normal", "clerk": "normal"}


## Haltung einer Person aus dem Aussehen. Immer dasselbe für dasselbe Aussehen.
static func of(look: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(look.get("seed", 1)) * 104729 + 7
	var age := int(look.get("age", 1))
	var gait: String = ROLE_GAIT.get(String(look.get("outfit", "civil")), "")
	if gait == "":
		gait = GAIT_ORDER[_weighted(rng, GAIT_WEIGHTS[clampi(age, 0, 2)])]
	var g: Dictionary = GAITS[gait]
	var heavy := String(look.get("build", "")).ends_with("heavy")
	var out := {"gait": gait}
	var jitter := func(base: float, spread: float) -> float: return base * rng.randf_range(1.0 - spread, 1.0 + spread)
	var sp: float = jitter.call(float(g["speed"]), 0.06) * (0.93 if heavy else 1.0) * (0.92 if age == 2 else 1.0) * (1.04 if age == 0 else 1.0)
	out["speed"] = clampf(sp, FiguresBalance.GAIT_SPEED_MIN, FiguresBalance.GAIT_SPEED_MAX)
	out["stride"] = clampf(jitter.call(float(g["stride"]), 0.05), FiguresBalance.GAIT_STRIDE_MIN, FiguresBalance.GAIT_STRIDE_MAX)
	out["shoulder_roll"] = FiguresBalance.SHOULDER_ROLL_MAX * clampf(jitter.call(float(g["shoulder"]), 0.25), 0.0, 1.0)
	out["hip_sway"] = FiguresBalance.HIP_SWAY_MAX * clampf(jitter.call(float(g["hip"]) * (1.2 if heavy else 1.0), 0.25), 0.0, 1.0)
	out["head_pitch"] = FiguresBalance.HEAD_PITCH_MAX * clampf(jitter.call(float(g["head"]) + (0.25 if age == 2 else 0.0), 0.3), 0.0, 1.0)
	out["slouch"] = FiguresBalance.SLOUCH_MAX * clampf(jitter.call(float(g["slouch"]) + (0.2 if age == 2 else 0.0), 0.3), 0.0, 1.0)
	out["hunch"] = FiguresBalance.SHOULDER_HUNCH_MAX * clampf(jitter.call(float(g["hunch"]), 0.3), 0.0, 1.0)
	out["breath_rate"] = FiguresBalance.BREATH_RATE * rng.randf_range(0.85, 1.2) * (1.15 if heavy else 1.0)
	out["breath_amount"] = FiguresBalance.BREATH_AMOUNT * rng.randf_range(0.8, 1.2) * (1.3 if heavy else 1.0)
	out["phase"] = rng.randf() * TAU
	out["blink_first"] = rng.randf_range(0.5, FiguresBalance.BLINK_MAX)
	out["lean_side"] = -1.0 if rng.randf() < 0.5 else 1.0        # auf welchem Bein die Figur lieber steht
	return out


static func _weighted(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := rng.randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1
