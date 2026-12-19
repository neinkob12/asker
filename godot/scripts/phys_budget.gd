class_name PhysBudget
extends RefCounted
## Zählt alle aktiven Zusatzkörper der Physik (Auftrag 55): Gegenstände der Welt, abgefallene Autoteile, Ragdoll-Figuren.
## Obergrenze `PhysicsBalance.PHYS_BUDGET`; wer neue Körper erzeugt, fragt `over_budget()` und lässt es sonst bleiben.
## `PerfMonitor` zeigt die Zahl (F3).

static var props := 0            # aktive Gegenstände (setzt `PhysProps`)
static var ragdolls := 0         # laufende Ragdoll-Simulationen (setzt `Ragdoll`)


## Abgefallene Autoteile: über die Gruppe `car_parts` gezählt und nicht über `CarFx`. `Ragdoll` und `PhysProps` hängen an dieser Klasse, und
## `CarFx` braucht Autoloads (`Sfx`); mit dieser Abhängigkeit ließe sich `Ragdoll` in Prüfskripten (`--script`) nicht mehr übersetzen.
static func parts() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_node_count_in_group("car_parts") if tree != null else 0


static func total() -> int:
	return props + parts() + ragdolls * 11


static func limit() -> int:
	return PhysicsBalance.PHYS_BUDGET


static func over_budget() -> bool:
	return total() > PhysicsBalance.PHYS_BUDGET


static func text() -> String:
	return "Physik %d/%d (Dinge %d · Teile %d · Ragdolls %d)" % [total(), limit(), props, parts(), ragdolls]
