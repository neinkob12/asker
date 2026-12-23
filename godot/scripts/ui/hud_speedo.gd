class_name HudSpeedo
extends Control
## Tacho unten rechts (Auftrag 56, Strang hud), nur im Fahrzeug: große Zahl, darunter ein schmaler Balken aus schrägen Strichen in den
## Farben des Verlaufs, daneben der Gang (Fahrrad). Motor-Zeichen gelb und rot nach Schaden, Flamme bei Brand.

const TICKS := 30
const TOP_KMH := 150.0

var kmh := 0
var gear := ""                       # „3/5“ (Fahrrad)
var battery := -1.0                  # Akku 0 bis 1 (E-Roller), unter 0 = keiner
var damage := 0.0                    # 0 bis 1
var burning := false
var top := TOP_KMH
var _key := ""
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(228, 92)


func _process(delta: float) -> void:
	_t += delta
	var blink := int(_t * 5.0) % 2 if (burning or damage > 0.75) else 0
	var key := "%d %s %.2f %.2f %s %d" % [kmh, gear, battery, damage, burning, blink]
	if key != _key:
		_key = key
		queue_redraw()


func _draw() -> void:
	var right := size.x
	var blink := int(_t * 5.0) % 2 == 0
	UiStyle.draw_text(self, Vector2(right, 66), "KM/H", 17, UiStyle.DIM, UiStyle.F.NUM_MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT)
	UiStyle.draw_text(self, Vector2(right - 42, 66), str(kmh), 74, UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if gear != "":
		UiStyle.draw_text(self, Vector2(right, 44), gear, 22, UiStyle.STAMINA, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if battery >= 0.0:
		_draw_battery()
	var w := right / TICKS
	var lit := clampf(kmh / top, 0.0, 1.0) * TICKS
	for i in TICKS:
		var r := Rect2(i * w, 78, w - 3.0, 10)
		var c := UiStyle.ramp(float(i) / (TICKS - 1)) if i < lit else UiStyle.TRACK
		draw_colored_polygon(UiStyle.slab(r, 3.0), c)
	var x := 14.0
	if damage > 0.3 or burning:
		var c := UiStyle.DIRTY if damage <= 0.75 and not burning else UiStyle.DANGER
		if damage <= 0.75 or blink or burning:
			HudIcons.draw(self, "engine", Vector2(x, 54), 28.0, c)
		x += 36.0
	if burning and blink:
		HudIcons.draw(self, "fire", Vector2(x, 52), 28.0, UiStyle.FIRE)


## Akku links neben der Zahl: Umriss mit Füllung, darunter die Prozente. Fast leer wird er rot.
func _draw_battery() -> void:
	var c := UiStyle.DANGER if battery <= TwoWheeler.BATTERY_WEAK else UiStyle.CLEAN
	draw_rect(Rect2(2, 26, 40, 18), UiStyle.WHITE, false, 2.0)
	draw_rect(Rect2(43, 31, 4, 8), UiStyle.WHITE)
	draw_rect(Rect2(5, 29, 34.0 * clampf(battery, 0.0, 1.0), 12), c)
	UiStyle.draw_text(self, Vector2(2, 66), "%d %%" % roundi(battery * 100.0), 20, c if battery <= TwoWheeler.BATTERY_WEAK else UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_LEFT)
