class_name VehicleState
extends RefCounted
## Ein fahrbares Auto als Daten und zurück (Auftrag 56): Modell, Lack, Lage, Schaden, Scheiben, fehlende Teile, platte Reifen und der
## Aufbau eines geklauten Einsatzwagens. Beulen stehen nicht Punkt für Punkt im Stand: Sie entstehen neu aus dem Schaden vorn und hinten.

const SIREN_KINDS := ["police", "ambulance", "fire"]


static func capture(v: Vehicle, game: Node) -> Dictionary:
	var p := v.global_position
	var f := -v.global_transform.basis.z
	var out := {
		"model": v.model_name, "paint": v.paint_color.to_html(false), "pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		"yaw": snappedf(atan2(-f.x, -f.z), 0.001), "damage": snappedf(v.damage, 0.1), "front": snappedf(v.damage_front, 0.1),
		"rear": snappedf(v.damage_rear, 0.1), "pull": snappedf(v.pull, 0.01), "glass": v.glass_level, "wrecked": v.wrecked, "burnt": v.has_exploded,
		"lost": v.lost_parts.keys(), "loose": loose_parts(v), "flat": flat_wheels(v), "from": String(v.get_meta("stolen_from", "own")),
	}
	if v.glass_level > 0:
		out["panes"] = v.car_damage.glass.capture()
	if v.has_meta("emergency_kind"):
		out["siren_kind"] = String(v.get_meta("emergency_kind"))
		var u := _stolen_unit(game, v)
		out["light"] = not u.is_empty() and bool(u["veh"].siren)
	if v.model_name == "bus_solo":
		out["doors"] = bool(v.get("doors_open"))             # Linienbus (Auftrag 67); wer darin lag, ist nach dem Laden weg
	if v.has_meta("hail"):
		out["hail"] = String(v.get_meta("hail"))             # Fahrdienst (Auftrag 66)
	if v.has_meta("dirt"):
		out["dirt"] = snappedf(float(v.get_meta("dirt")), 0.01)      # Schmutz (Auftrag 67, car_weather.gd)
	return out


## Türen und Klappen, die lose am Scharnier hängen (Auftrag 67).
static func loose_parts(v: Vehicle) -> Array:
	var rig := PanelRig.of(v, false)
	return rig.loose_kinds() if rig != null else []


static func flat_wheels(v: Vehicle) -> Array:
	var out: Array = []
	for i in v.wheel_flat.size():
		if v.wheel_flat[i]:
			out.append(i)
	return out


## Stellt das Auto auf und macht es so kaputt, wie es war. null, wenn es das Modell nicht gibt.
static func restore(e: Dictionary, game: Node) -> Vehicle:
	var model := String(e.get("model", ""))
	if not CarModels.SPECS.has(model):
		return null
	var a: Array = e.get("pos", []) if e.get("pos") is Array else []
	if a.size() < 3:
		return null
	var p := Vector3(float(a[0]), float(a[1]), float(a[2]))
	var v: Vehicle = game.spawn_vehicle(model, Color.from_string(String(e.get("paint", "888888")), Color.GRAY), Transform3D(Basis(Vector3.UP, float(e.get("yaw", 0.0))), p))
	var home: Node = game.systems.get("home")
	CarSpot.settle(v, home.call("yard_spots", v) if home != null and home.has_method("yard_spots") else ([] as Array[Transform3D]))
	v.set_meta("stolen_from", String(e.get("from", "own")))
	HailBrand.apply_to(v, String(e.get("hail", "")))
	if e.has("dirt"):
		v.set_meta("dirt", clampf(float(e["dirt"]), 0.0, 1.0))
	if model == "bus_solo":
		v.set("doors_open", bool(e.get("doors", false)))
	v.damage = clampf(float(e.get("damage", 0.0)), 0.0, 100.0)
	v.damage_front = clampf(float(e.get("front", v.damage)), 0.0, 100.0)
	v.damage_rear = clampf(float(e.get("rear", 0.0)), 0.0, 100.0)
	v.pull = clampf(float(e.get("pull", 0.0)), -1.0, 1.0)
	_dents(v)
	v.glass_level = clampi(int(e.get("glass", 0)), 0, 2)
	if v.glass_level > 0:
		if e.get("panes") is Dictionary:
			v.car_damage.glass.restore(e["panes"])
			v.car_damage.rebuild()
		else:
			v.car_damage.set_glass_state(v.glass_level)            # alte Stände kennen nur die Stufe
	for kind: Variant in (e["lost"] if e.get("lost") is Array else []):
		if String(str(kind)) in ["bumper_f", "bumper_r", "door_l", "door_r", "door_rl", "door_rr", "hood", "trunk", "back_l", "back_r"]:
			v.lost_parts[String(kind)] = true
			v.car_damage.lose_part(String(kind))
	var rig := PanelRig.of(v, not v.lost_parts.is_empty() or e.get("loose") is Array)
	if rig != null:
		rig._show_bays()
		for kind: Variant in (e["loose"] if e.get("loose") is Array else []):
			rig.spring(String(str(kind)), 0.5)
	v.show_body()
	for i: Variant in (e["flat"] if e.get("flat") is Array else []):
		var w := int(i)
		if w >= 0 and w < v.wheels.size():
			v.set_flat(w)
	if bool(e.get("wrecked", false)):
		v.wrecked = true                                 # Totalschaden, aber er brennt nicht noch einmal
		v._doused = true
		if bool(e.get("burnt", false)):                 # ausgebrannt (Auftrag 66): nur noch das Gerippe
			v.has_exploded = true
			CarFx.char_car(v)
			CarWreck.burnt_out(v)
	var kind := String(e.get("siren_kind", ""))
	var box := _stolen_box(game)
	if SIREN_KINDS.has(kind) and box != null:
		box.call("attach", v, kind, bool(e.get("light", false)))
	return v


## Beulen passend zum Schaden: vorn und hinten je zwei, auf die Seite, zu der das Auto zieht.
static func _dents(v: Vehicle) -> void:
	if v.damage_front < 1.0 and v.damage_rear < 1.0:
		return
	var half := v.size.z * 0.5
	var y := v.car_damage.base_y + v.size.y * 0.35
	var side := v.pull if absf(v.pull) > 0.05 else 0.3
	for e: Array in [[v.damage_front, -half], [v.damage_rear, half]]:
		var left: float = e[0]
		var x := v.size.x * 0.42 * side
		while left > 1.0:
			var part := minf(left, 45.0)
			var at := Vector3(clampf(x, -v.size.x * 0.45, v.size.x * 0.45), y, float(e[1]))
			v.car_damage.dent(at, Vector3(-at.x * 0.3, 0.0, -at.z), part, false)
			left -= part
			x -= v.size.x * 0.4 * signf(side)
	v.car_damage.set_bend(smoothstep(Balance.CAR_HOOD_FROM, 100.0, v.damage_front), smoothstep(Balance.CAR_HOOD_FROM, 100.0, v.damage_rear), side)


static func _stolen_box(game: Node) -> Node:
	var traffic: Node = game.systems.get("traffic")
	return traffic.get_node_or_null("Geklaut") if traffic != null else null


static func _stolen_unit(game: Node, v: Node) -> Dictionary:
	var box := _stolen_box(game)
	return box.call("unit_of", v) if box != null else {}
