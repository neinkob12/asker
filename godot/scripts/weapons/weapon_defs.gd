class_name WeaponDefs
extends RefCounted
## Waffen als Daten (Auftrag 54, Teil „Überfälle“). Eine weitere Waffe ist ein Eintrag hier plus ein Modell in `Hands`
## (`GUN_MODELS`) und, wenn sie anders klingen soll, ein Klang in `tools/build_crime_audio.py`.
##
## Felder (alle außer `name` und `ranged` nur für Fernwaffen):
##   damage          Schaden am Körper; `zones` Faktor je Trefferzone (head, torso, legs), fehlt er, gilt `CrimeBalance.ZONE_MULT`
##   mag             Schuss im Magazin; `reserve_max` so viele Schuss trägt man zusätzlich
##   fire_interval   Sekunden zwischen zwei Schüssen (halbautomatisch: ein Klick, ein Schuss)
##   spread_deg      Streuung (Kegel, Halbwinkel) aus der Hüfte; `aim_spread_mult` beim Zielen; `move_spread` Aufschlag beim Rennen
##   recoil_pitch_deg  Kamerasprung nach oben je Schuss; `recoil_kick` Weg der Hand nach hinten in m
##   range           Reichweite des Strahls in m; `loudness` so weit rennen Passanten weg und hört die Polizei
##   reload_time     Sekunden für das Nachladen; `aim_fov` Blickwinkel beim Zielen
##   vehicle_damage  Schaden an einem fahrbaren Auto; `prop_impulse` Wucht auf leichte Gegenstände
##   price / ammo_price / ammo_pack  Preis der Waffe, Preis einer Packung Munition und Schuss je Packung beim Waffenhändler
##   sound           Name der Klangfamilie in `CrimeAudio`
const FISTS := "fists"
const PISTOL := "pistol"

const DEFS := {
	"fists": {"name": "Fäuste", "ranged": false},
	"pistol": {
		"name": "Pistole", "ranged": true,
		"damage": 28.0, "zones": {"head": 2.6, "torso": 1.0, "legs": 0.6},
		"mag": 12, "reserve_max": 96,
		"fire_interval": 0.28,
		"spread_deg": 1.2, "aim_spread_mult": 0.35, "move_spread": 1.8,
		"recoil_pitch_deg": 1.7, "recoil_kick": 0.055,
		"range": 80.0, "loudness": 70.0,
		"reload_time": 1.6, "aim_fov": 62.0,
		"vehicle_damage": 9.0, "prop_impulse": 3.2,
		"price": 650.0, "ammo_price": 45.0, "ammo_pack": 12,
		"sound": "pistol",
	},
}


static func get_def(id: String) -> Dictionary:
	return DEFS.get(id, DEFS["fists"])


static func is_ranged(id: String) -> bool:
	return bool(get_def(id).get("ranged", false))


## Alle Waffen, die der Waffenhändler verkauft (Fernwaffen mit Preis).
static func for_sale() -> Array:
	var out: Array = []
	for id in DEFS:
		if is_ranged(id) and float(DEFS[id].get("price", 0.0)) > 0.0:
			out.append(id)
	return out
