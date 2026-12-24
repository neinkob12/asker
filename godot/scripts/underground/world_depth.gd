class_name WorldDepth
extends RefCounted
## „Unten“ als Ort: Hier fragt jedes System, ob ein Punkt in einer U-Bahn-Station liegt. Gerechnet wird mit Grundrissen (von oben gesehen)
## und der Höhe; ohne Station (`--systems=none`) ist überall oben. Angemeldet wird von `UndergroundSystem`.

const BELOW := -1.2                       # tiefer als das und im Grundriss: unten (die Straße liegt auf 0 bis 0,14)
const FALL := -3.0                        # so tief darf man überall sonst höchstens geraten (SafetyNet)
const FALL_BELOW := -17.5                 # in einer Station (Gleiswanne auf −15,8)

static var _zones: Array[PackedVector2Array] = []
static var _rect := Rect2()
const FALL_WATER := -12.0                 # über dem Fluss: Wer hineinfällt, schwimmt (Auftrag 67, `WaterArea`)
static var water := PackedVector2Array()  # Umriss des Flusses (x, z), leer = dort steht die Wand am Ufer


const WAY := 25.0                         # so weit gelten Straße und Station auseinander, auch wenn einer genau über dem anderen steht


static func register(zones: Array[PackedVector2Array]) -> void:
	_zones.append_array(zones)
	var first := true
	for z in _zones:
		for p in z:
			_rect = Rect2(p, Vector2.ZERO) if first else _rect.expand(p)
			first = false


static func clear() -> void:
	_zones.clear()
	_rect = Rect2()


## Liegt der Punkt, von oben gesehen, über oder in einer Station?
static func over_station(p: Vector3) -> bool:
	if _zones.is_empty() or not _rect.has_point(Vector2(p.x, p.z)):
		return false
	for z in _zones:
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), z):
			return true
	return false


static func is_below(p: Vector3) -> bool:
	return p.y < BELOW and over_station(p)


## Unter dieser Höhe gilt jemand als durch den Boden gefallen.
static func fall_limit(p: Vector3) -> float:
	if p.y < BELOW and over_station(p):
		return FALL_BELOW
	return FALL_WATER if over_water(p) else FALL


static func over_water(p: Vector3) -> bool:
	return not water.is_empty() and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), water)


## Auf verschiedenen Ebenen (oben und unten)?
static func apart(a: Vector3, b: Vector3) -> bool:
	return is_below(a) != is_below(b)
