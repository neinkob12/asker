extends "res://tools/koerper_lab.gd"
## Prüfstand für Rettungsdienst und Feuerwehr (Auftrag 66): ebene Platte, ein Wagen, eine Mannschaft, ein Verletzter. Benutzt von `film_rescue.gd` (Bilder)
## und `check_rescue.gd` (Zahlen). Ohne Stadt, deshalb schnell.

const TeamKit := preload("res://scripts/wanted/team_kit.gd")
const PAINT := {"rettungswagen": Color(0.95, 0.95, 0.92), "firetruck": Color(0.72, 0.1, 0.08)}
var Job
var jobs: Array = []


func setup(t: SceneTree, with_gore := false) -> void:
	await super.setup(t, with_gore)
	Job = load("res://scripts/rescue/rescue_job.gd")


## Stehender Wagen als fester Körper (Ebene 4 wie im Verkehr), vorn nach `yaw`
func truck(model: String, at: Vector3, yaw := 0.0) -> Dictionary:
	var dims: Array = load("res://scripts/life/traffic/traffic_balance.gd").DIMS[model]
	var b := StaticBody3D.new()
	b.collision_layer = 4
	b.collision_mask = 0
	_box(b, Vector3(dims[1] * 2.0, 2.4, dims[0] * 2.0), Vector3(0, 1.5, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = CarModels.merged(model)
	var mat := Mats.paint(PAINT[model])
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(s) is ShaderMaterial:
			mi.set_surface_override_material(s, mat)
	b.add_child(mi)
	game.add_child(b)
	b.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return {"node": b, "model": model, "hl": dims[0], "hw": dims[1]}


func crew(role: String, at: Array) -> Array:
	var out: Array = []
	for p: Vector3 in at:
		serial += 1
		var c = PedC.new()
		game.peds.add_child(c)
		c.setup(70000 + serial, {}, role)
		c.global_position = p + Vector3(0, 0.02, 0)
		c.stand_still(false)
		c.curious = false
		TeamKit.dress_crew(c, role == "crew_ems")
		out.append(c)
	return out


## Jemand liegt am Boden (über den echten Sturz). `how`: "hurt" oder "dead".
func fallen(at: Vector3, yaw := 0.0, how := "hurt", seed_value := -1):
	var p = ped(at, yaw, seed_value)
	await tree.physics_frame
	p.stay_down = true
	p.wounded = true
	p.health = 20.0
	if how == "dead":
		p.dead = true
	p.start_ragdoll(Vector3(sin(yaw), 0.3, cos(yaw)) * 1.5)
	for i in 600:
		await tree.physics_frame
		if p.state in [p.State.KO, p.State.DEAD] and p.state_time > 0.4:
			break
	return p


func start(car: Dictionary, people: Array, plan: String, patient = null, more := {}):
	var j = Job.new()
	var node: Node3D = car["node"]
	var o := {"kind": "ems", "world": game, "car_xf": func() -> Transform3D: return node.global_transform, "car_node": func() -> Node3D: return node,
			"model": car["model"], "hl": car["hl"], "hw": car["hw"], "plan": plan, "crew": people, "patient": patient}
	o.merge(more, true)
	j.happened.connect(_happened)
	j.setup(o)
	jobs.append(j)
	return j


## Was sonst das System `wanted` tut
func _happened(what: String, j) -> void:
	if what == "revived":
		var p = j.patient.ped
		p.stay_down = false
		p.wounded = false
		p._begin_getup()
	elif what == "loaded":
		j.patient.ped.visible = false


func tick(delta: float) -> void:
	for j in jobs:
		j.tick(delta)
