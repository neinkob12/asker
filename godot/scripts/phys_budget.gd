class_name PhysBudget
extends RefCounted
## Zählt alle aktiven Zusatzkörper der Physik (Auftrag 55): Gegenstände der Welt, abgefallene Autoteile, Ragdoll-Figuren.
## Obergrenze `PhysicsBalance.PHYS_BUDGET`; wer neue Körper erzeugt, fragt `over_budget()` und lässt es sonst bleiben.
## `PerfMonitor` zeigt die Zahl (F3).

static var props := 0            # aktive Gegenstände (setzt `PhysProps`)
static var ragdolls := 0         # laufende Ragdoll-Simulationen (setzt `Ragdoll`)


static func parts() -> int:
	return CarFx.part_count()


static func total() -> int:
	return props + CarFx.part_count() + ragdolls * 11


static func limit() -> int:
	return PhysicsBalance.PHYS_BUDGET


static func over_budget() -> bool:
	return total() > PhysicsBalance.PHYS_BUDGET


static func text() -> String:
	return "Physik %d/%d (Dinge %d · Teile %d · Ragdolls %d)" % [total(), limit(), props, CarFx.part_count(), ragdolls]
