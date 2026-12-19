class_name CarjackTypes
extends RefCounted
## Die fünf Fahrer-Typen (Auftrag 55): fest aus dem Samen des Fahrzeugs gewürfelt, damit derselbe Wagen immer denselben Fahrer hat
## (auch beim Bedrohen vor dem Klau und nach dem Klau). Anteile: `CarjackBalance.TYPE_SHARES`.

const ALL := ["scared", "angry", "fighter", "armed", "frozen"]


## Typ zu einem Samen (z. B. dem des Fahrzeugs).
static func of_seed(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value ^ CarjackBalance.TYPE_SALT)
	return pick(rng.randf())


## Typ zu einer Zahl 0..1 (nach den Anteilen).
static func pick(roll: float) -> String:
	var acc := 0.0
	for e in CarjackBalance.TYPE_SHARES:
		acc += float(e[1])
		if roll < acc:
			return String(e[0])
	return String(CarjackBalance.TYPE_SHARES[CarjackBalance.TYPE_SHARES.size() - 1][0])


static func label(type: String) -> String:
	return String(CarjackBalance.TYPE_NAMES.get(type, type))


## Greift er den Dieb an (zerren oder schlagen)?
static func attacks(type: String) -> bool:
	return type == "angry" or type == "fighter"


## Zerrt er am Auto (Ringkampf)? Der Bewaffnete schießt lieber, der Rest läuft weg oder steht still.
static func grabs(type: String) -> bool:
	return attacks(type)
