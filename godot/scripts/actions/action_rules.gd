class_name ActionRules
extends RefCounted
## Reine Rechnungen für „Aktionen“ (ohne Knoten, ohne Zustand; prüfbar mit Zahlen): Beute, Gegenwehr, Erfolg des Taschendiebstahls,
## Wurfkraft, Schlagkraft. Alle Würfe kommen fest aus einem Schlüssel (Samen der Figur + Zweck), nie aus `randf()`: Derselbe
## Passant hat immer dasselbe Glück, und die Würfelfolgen anderer Systeme verschiebt nichts.


## Fester Wurf 0..1 aus Samen und Zweck.
static func keyed(seed_value: int, purpose: String, attempt := 0) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%s|%d" % [seed_value, purpose, attempt])
	return r.randf()


## Seed einer Figur (der Samen, mit dem sie gebaut wurde); ohne Figur 0.
static func seed_of(ped: Object) -> int:
	if ped == null or not is_instance_valid(ped):
		return 0
	var r: Variant = ped.get("rng")
	if r is RandomNumberGenerator:
		return int((r as RandomNumberGenerator).seed)
	return hash(ped.get_instance_id())


## Die Figur, zu der ein getroffener Körper gehört (der Körper selbst oder ein Ragdoll-Knochen), sonst null.
static func ped_of(node: Node) -> Pedestrian:
	var n := node
	for i in 8:
		if n == null:
			return null
		if n is Pedestrian:
			return n as Pedestrian
		n = n.get_parent()
	return null


# --- Ausrauben ---

## Beute in € (ganzzahlig, `ROB_MIN` bis `ROB_MAX`, schief verteilt).
static func rob_loot(seed_value: int, attempt := 0) -> int:
	var u := keyed(seed_value, "rob_loot", attempt)
	return int(roundf(ActionsBalance.ROB_MIN + (ActionsBalance.ROB_MAX - ActionsBalance.ROB_MIN) * pow(u, ActionsBalance.ROB_SKEW)))


## Wehrt sich das Opfer? `fighter`: Charakter „fight“ (ein Viertel der Passanten).
static func rob_resists(seed_value: int, fighter: bool, attempt := 0) -> bool:
	var share := ActionsBalance.ROB_RESIST_BASE + (ActionsBalance.ROB_RESIST_FIGHT_BONUS if fighter else 0.0)
	return keyed(seed_value, "rob_resist", attempt) < share


# --- Taschendiebstahl ---

## Glück einer Figur: −1 bis +1 (fest aus dem Samen); positiv = merkt wenig.
static func pick_luck(seed_value: int) -> float:
	return keyed(seed_value, "pick_luck") * 2.0 - 1.0


## Erfolgschance 0..1 für diese Figur: Grundwert plus Glück, Abzug fürs Gehen der Figur und fürs Rennen des Spielers.
static func pick_chance(seed_value: int, ped_speed: float, player_speed: float) -> float:
	var c := ActionsBalance.PICK_BASE_CHANCE + pick_luck(seed_value) * ActionsBalance.PICK_LUCK_SPREAD
	if ped_speed > 0.3:
		c -= ActionsBalance.PICK_MOVE_PENALTY
	if player_speed > 4.6:
		c -= ActionsBalance.PICK_SPRINT_PENALTY
	elif player_speed > 2.0:
		c -= ActionsBalance.PICK_SPRINT_PENALTY * 0.35
	return clampf(c, 0.02, 0.97)


## Gelingt der Versuch Nummer `attempt` an dieser Figur?
static func pick_succeeds(seed_value: int, ped_speed: float, player_speed: float, attempt := 0) -> bool:
	return keyed(seed_value, "pick_roll", attempt) < pick_chance(seed_value, ped_speed, player_speed)


static func pick_loot(seed_value: int, attempt := 0) -> int:
	var u := keyed(seed_value, "pick_loot", attempt)
	return int(roundf(ActionsBalance.PICK_MIN + (ActionsBalance.PICK_MAX - ActionsBalance.PICK_MIN) * u))


## Steht der Spieler im Rücken der Figur? `ped_yaw`: Blickrichtung der Figur (Yaw wie `Pedestrian.look_yaw`: vorwärts ist
## (sin yaw, cos yaw)), `from_ped_to_player`: Vektor von der Figur zum Spieler. Der Winkel zum Rücken ist höchstens `max_deg`.
static func is_behind(ped_yaw: float, from_ped_to_player: Vector3, max_deg: float) -> bool:
	var flat := Vector3(from_ped_to_player.x, 0.0, from_ped_to_player.z)
	if flat.length() < 0.01:
		return true
	var fwd := Vector3(sin(ped_yaw), 0.0, cos(ped_yaw))
	var ang := rad_to_deg(fwd.angle_to(flat.normalized()))      # 180° = genau im Rücken
	return ang >= 180.0 - max_deg


# --- Werfen ---

## Wurfgeschwindigkeit nach `held` Sekunden Halten.
static func throw_speed(held: float) -> float:
	var f := clampf(held / ActionsBalance.THROW_CHARGE, 0.0, 1.0)
	return lerpf(ActionsBalance.THROW_SPEED_MIN, ActionsBalance.THROW_SPEED_MAX, f)


## Schaden eines Wurfs an einer Figur: Geschwindigkeit, Art des Dings.
static func throw_damage(kind: String, speed: float) -> float:
	var spec: Dictionary = ActionsBalance.THROW_KINDS.get(kind, ActionsBalance.THROW_KINDS["bottle"])
	return ActionsBalance.THROW_DAMAGE * float(spec["damage"]) * clampf(speed / ActionsBalance.THROW_SPEED_MAX, 0.2, 1.1)


# --- Schlagkraft ---

## Kraft 0..1 eines gehaltenen Schlags nach `held` Sekunden (unter `HEAVY_MIN_HOLD` ist es ein normaler Schlag = 0).
static func heavy_power(held: float) -> float:
	if held < ActionsBalance.HEAVY_MIN_HOLD:
		return 0.0
	return clampf((held - ActionsBalance.HEAVY_MIN_HOLD) / (ActionsBalance.HEAVY_MAX_HOLD - ActionsBalance.HEAVY_MIN_HOLD), 0.0, 1.0) * 0.8 + 0.2


## Schaden eines Schlags: Grundschaden mal Kraft (schwer) oder mal Combo.
static func punch_damage(base: float, power: float, third: bool) -> float:
	var d := base
	if power > 0.0:
		d *= lerpf(1.0, ActionsBalance.HEAVY_DAMAGE_MULT, power)
	if third:
		d *= ActionsBalance.COMBO_THIRD_MULT
	return d
