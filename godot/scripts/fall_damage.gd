class_name FallDamage
extends RefCounted
## Sturzschaden des Spielers (Auftrag 55): Aus der Aufprallgeschwindigkeit wird die Fallhöhe, ab `FALL_SAFE_HEIGHT` kostet jeder
## Meter Gesundheit. Treppen und Sprünge (unter 1 m) bleiben folgenlos, ein Dach (6 m) tut weh, 12 m sind tödlich.
## `Player` ruft `landed` beim Aufsetzen. Zahlen in `physics_balance.gd`.


## Fallhöhe (m) aus Aufprallgeschwindigkeit (m/s, positiv) und Schwerkraft (m/s²).
static func height_of(fall_speed: float, gravity: float) -> float:
	return fall_speed * fall_speed / (2.0 * maxf(gravity, 0.1))


## Gesundheitsverlust für eine Fallhöhe (0 bis 100).
static func damage_for_height(height: float) -> float:
	if not PhysicsBalance.FALL_ENABLED or height <= PhysicsBalance.FALL_SAFE_HEIGHT:
		return 0.0
	return minf((height - PhysicsBalance.FALL_SAFE_HEIGHT) * PhysicsBalance.FALL_DAMAGE_PER_M, 100.0)


## Beim Aufsetzen: `fall_speed` ist die (negative) senkrechte Geschwindigkeit. Gibt den Schaden zurück.
static func landed(player: Node, fall_speed: float) -> float:
	if player == null or not is_instance_valid(player) or not is_finite(fall_speed):
		return 0.0
	var g := float(player.get("gravity")) if player.get("gravity") != null else 22.0
	var h := height_of(absf(fall_speed), g)
	var dmg := damage_for_height(h)
	if dmg <= 0.0:
		return 0.0
	GameState.hurt(dmg)
	player.set("damage_shake", 1.0)
	Sfx.play("hit", -2.0)
	Sfx.play("thud", 0.0)
	if h >= PhysicsBalance.FALL_DIZZY_FROM and not GameState.down:
		GameState.dizzy_left = maxf(GameState.dizzy_left, PhysicsBalance.FALL_DIZZY_TIME)
	Events.send("player_fell", {"height": h, "damage": dmg})
	return dmg
