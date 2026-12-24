class_name SeatedPerson
extends Node3D
## Ein Mensch in einem Fahrzeug (Auftrag 67): Fahrgast, Fahrer. Er hat eine gezeichnete Figur mit Skelett, aber keinen eigenen Körper in
## der Physik. Dieser Knoten hängt an der Figur und macht sie treffbar: `BodyHit.cast` findet ihn über die Gruppe `seated_people`, Schuss,
## Stich, Schlag und Wurf kommen alle über `take_shot` bzw. `take_punch` an. Wer stirbt, sackt zusammen (`BodyStage`) und bleibt liegen.
## Ohne `Player` und `Pedestrian` im Text: Das Skript liegt in Fahrzeugen, Prüfskripte laden es ohne Autoloads.
##
## `state` gehört dem Fahrzeug und überlebt, wenn die Figur in der Ferne verschwindet: {health, dead, pose}.

signal struck(info: Dictionary)          # {killed, damage, zone, shooter, dir, quiet}

const HEALTH := 55.0                     # wie `Balance.PED_HEALTH`
const PUNCH_NEEDS := 0.6                 # ein Faustschlag tut Sitzenden so viel wie Stehenden, mal diesem Anteil

var fig: Node3D
var skeleton: Skeleton3D
var look := {}
var host: Node                           # das begehbare Fahrzeug (`transit_vehicle.gd`)
var state := {}
var stage: BodyStage


## Macht die Figur `figure` treffbar.
static func attach(figure: Node3D, vehicle: Node, data: Dictionary) -> SeatedPerson:
	var p := SeatedPerson.new()
	p.name = "Treffbar"
	p.fig = figure
	p.skeleton = figure.find_child("Skeleton3D", true, false) as Skeleton3D
	p.look = BodyHit.look_of(figure)
	p.host = vehicle
	p.state = data
	if not data.has("health"):
		data["health"] = HEALTH
		data["dead"] = false
	figure.add_child(p)
	p.add_to_group(BodyHit.SEATED)
	p.set_meta("contact_kind", "person")
	if bool(data["dead"]):
		p._still()
		if data.has("pose"):
			BodyStage.apply_pose(p.skeleton, data["pose"])
	return p


func dead() -> bool:
	return bool(state["dead"])


## Gehört der Körper `node` (Wagenkasten) zu dem Fahrzeug, in dem er sitzt?
func host_is(node: Node) -> bool:
	return node != null and host != null and is_instance_valid(host) and host.has_method("is_shell") and host.is_shell(node)


func body_ray(from: Vector3, to: Vector3, grow := 0.0) -> Dictionary:
	if skeleton == null or not is_visible_in_tree():
		return {}
	return BodyHit.ray(skeleton, look, from, to, null, grow)


func part_at(at: Vector3) -> Dictionary:
	return BodyHit.nearest(skeleton, look, at)


## Ein Treffer mit Kugel oder Klinge. Rückgabe wie bei den Fahrern auf Zweirädern (`Shot.apply`).
func take_shot(dir: Vector3, damage: float, shooter: Vector3, at: Vector3, zones := {}) -> Dictionary:
	var site := part_at(at)
	var zone := String(site.get("zone", "torso"))
	var out := {"rider_hit": true, "ped": self, "zone": zone, "damage": 0.0, "killed": false, "site": site}
	if dead():
		return out
	var dealt := damage * float(zones.get(zone, CrimeBalance.ZONE_MULT[zone]))
	if String(site.get("part", "")) == "arm" and not BodyHit.torso_behind(skeleton, look, at, dir):
		dealt *= CrimeBalance.ARM_MULT
	out["damage"] = dealt
	out["killed"] = _lose(dealt, dir, String(site.get("bone", "DEF-spine.002")), at)
	struck.emit({"killed": out["killed"], "damage": dealt, "zone": zone, "shooter": shooter, "dir": dir})
	return out


## Schlag, Tritt, geworfenes Ding.
func take_punch(dir: Vector3, damage: float, from: Vector3) -> Dictionary:
	if dead():
		return {"killed": false, "damage": 0.0}
	var dealt := damage * PUNCH_NEEDS
	var killed := _lose(dealt, dir, "DEF-spine.002", global_position + Vector3(0, 1.0, 0))
	struck.emit({"killed": killed, "damage": dealt, "zone": "torso", "shooter": from, "dir": dir})
	return {"killed": killed, "damage": dealt}


func _lose(damage: float, dir: Vector3, bone: String, at: Vector3) -> bool:
	state["health"] = float(state["health"]) - damage
	if float(state["health"]) > 0.0:
		return false
	state["dead"] = true
	collapse(dir, bone, at)
	return true


## Sackt zusammen. Ohne Bühne (fern, Prüfung) bleibt er sitzen, wie er ist.
func collapse(dir: Vector3, bone: String, at: Vector3) -> void:
	if stage != null or host == null or not host.has_method("stage_boxes") or not is_inside_tree():
		_still()
		return
	stage = BodyStage.play(self, dir, bone, at)
	_still()


## Den Toten aus dem Sitz ziehen: Er liegt danach bei `lp` (Gang des Fahrzeugs) am Boden.
func lay_down(lp: Vector3) -> void:
	if stage != null:
		stage.finish()
		stage = null
	state["lp"] = lp
	host.seat_figure(fig, lp)
	stage = BodyStage.play(self, Vector3(0, -1, 0), "DEF-spine.002", chest())


func _still() -> void:
	var ap := fig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		ap.active = false


## Blut im Wagen: am Körper, dahinter an Sitz und Scheibe, unter ihm am Boden. `Gore` prüft die Stufe selbst.
func bleed(gore: Node, at: Vector3, dir: Vector3, normal: Vector3, damage: float, killed: bool, site: Dictionary) -> void:
	gore.spurt_in(at, dir * 0.6 + normal * 0.4 + Vector3(0, 0.25, 0))
	gore.add_wound(self, site, clampf(damage / HEALTH, 0.2, 1.0))
	if host == null or not host.has_method("inner_surface"):
		return
	for s: Dictionary in host.inner_surface(at, dir):
		gore.stain_on(s["node"], s["pos"], s["normal"], 0.34 + minf(damage / 200.0, 0.2))
	if killed:
		var id := get_instance_id()
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			var me := instance_from_id(id) as SeatedPerson
			if me != null and me.is_inside_tree() and is_instance_valid(gore) and me.host != null and is_instance_valid(me.host):
				for s: Dictionary in me.host.inner_surface(me.chest(), Vector3.DOWN):
					gore.stain_on(s["node"], s["pos"], s["normal"], 0.75))


func chest() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("DEF-spine.002")).origin
