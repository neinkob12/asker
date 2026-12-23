class_name WeaponDefs
extends RefCounted
## Waffen als Daten (Auftrag 54 „Überfälle“, Auftrag 55 Strang „arms“). Eine weitere Waffe ist ein Eintrag in `DEFS` plus ein
## Platz in `ORDER` (Taste und Mausrad), ein Modell in `scripts/weapons/weapon_models.gd` (Strang „hands“, über `hands.set_weapon(id)`
## mit dem Feld `hold`) und, wenn sie anders klingen soll, ein Klang in `tools/build_crime_audio.py`. Alle Namen sind erfunden.
## Zahlen mit Erklärung stehen in `arms_balance.gd` (nur Schalter und Querwerte); die Werte je Waffe stehen hier.
##
## Felder einer Fernwaffe (`ranged`):
##   short           kurzer Name für die Auswahlleiste
##   damage          Schaden am Körper (je Strahl: bei Schrot je Kugel); `zones` Faktor je Trefferzone (head, torso, legs),
##                   fehlt er, gilt `CrimeBalance.ZONE_MULT`
##   mag             Schuss im Magazin; die Reserve gehört zur Munitionsart (`ammo_kind`, siehe `AMMO_KINDS`)
##   fire_interval   Sekunden zwischen zwei Schüssen; `auto` = Dauerfeuer, solange die Maustaste gedrückt ist
##   spread_deg      Streuung (Kegel, Halbwinkel) aus der Hüfte; `aim_spread_mult` beim Zielen; `move_spread` Aufschlag beim Rennen
##   spread_gain / spread_gain_max / spread_recover   Dauerfeuer: Streuung wächst je Schuss um `spread_gain` Grad bis
##                   `spread_gain_max` und klingt mit `spread_recover` Grad je Sekunde ab
##   pellets         Strahlen je Schuss (Schrot); `pellet_spread_deg` Halbwinkel des Streukegels um die Zielrichtung
##   falloff         {near, far, min}: bis `near` Meter volle Wirkung, bei `far` nur noch `min` (Anteil), dazwischen linear
##   recoil_pitch_deg  Kamerasprung nach oben je Schuss; `recoil_kick` Weg der Hand nach hinten in m
##   range           Reichweite des Strahls in m
##   loudness        so weit rennen Passanten weg (Panik); `crime` ist die Art des Verbrechens (`CrimeBalance.CRIMES`),
##                   `silent` = kein Schussalarm bei der Polizei und keine Panik in der Ferne
##   reload_time     Sekunden für das Nachladen (`reload_sound`: Klang); mit `reload_mode: "single"` je Patrone (Schrot lädt einzeln, Schießen bricht ab)
##   knockback       Stoß in m/s auf einen Getroffenen, der taumelt oder stirbt (ohne Angabe bleibt es beim Standard von 2,4);
##                   weit weg schwächer (`falloff`); nur Revolver und Schrot werfen Leute sichtbar zurück
##   aim_fov         Blickwinkel beim Zielen
##   vehicle_damage  Schaden an einem fahrbaren Auto; `prop_impulse` Wucht auf leichte Gegenstände
##   pump_time       Pumpen nach dem Schuss (Klang `pump`), `cock_time` Hahn spannen (Klang `hammer`): Zeit nach dem Schuss
##   price           Preis beim Waffenhändler (Schwarzgeld)
##   sound           Name der Klangfamilie in `CrimeAudio`; `hold` Haltung für `hands.set_weapon` ("pistol", "two_hand", "melee_swing", "knife")
## Felder einer Nahkampfwaffe: `melee` mit
##   reach           Reichweite in m; `arc_deg` Kegel vor der Kamera, in dem ein Ziel getroffen wird
##   windup          Sekunden vom Ausholen bis zum Treffer; `cooldown` bis zum nächsten Schlag
##   charge_max      Sekunden, die man die Maustaste halten darf (Ausholen: mehr Kraft); 0 = kein Ausholen
##   charge_mult     Kraftfaktor bei vollem Ausholen; `speed_mult` Zuschlag beim Rennen (Kraft vom Tempo)
##   impulse         Stoß in m/s auf den Getroffenen (Schwung des Schlags, Ragdoll)
##   stun            true = ein Treffer, der die Gesundheit auf 0 bringt, macht bewusstlos (K.O., nicht tot)
##   bleed_dps / bleed_time   Blutung nach einem Treffer (Schaden je Sekunde, Dauer), `bleed_kills` = darf töten
##   witness_radius  so weit sehen Passanten einen Treffer und rennen weg (Meter, 0 = niemand)
##   swing_kind      Name für `hands.swing(kind)`; `camera_kick` Kamerasprung nach dem Schlag (Grad, negativ = nach unten)
##   durability      Treffer, bis sie zerbricht (0 oder ohne Angabe: hält ewig); `Armory.wear` zählt, die Anzeige nennt den Zustand
## Faustwaffe (`fist`, Schlagring): Man schlägt mit den Fäusten weiter (alle Schläge aus `HandFight`), nur härter: `mult` Faktor auf
##   `Balance.PUNCH_DAMAGE`.
## Preis 0: Der Händler führt sie nicht, man findet sie auf der Straße oder macht sie selbst (Flasche in der Hand, R).
const FISTS := "fists"
const PISTOL := "pistol"
const REVOLVER := "revolver"
const SHOTGUN := "shotgun"
const SMG := "smg"
const BAT := "bat"
const KNIFE := "knife"
const CROWBAR := "crowbar"
const KNUCKLES := "knuckles"
const PLANK := "plank"
const BROKEN_BOTTLE := "broken_bottle"

## Reihenfolge der Auswahl: Tasten 1 bis 9 und 0, dazu das Mausrad. Ein Eintrag hier ohne Eintrag in `DEFS` wird ignoriert.
const ORDER := ["pistol", "revolver", "shotgun", "smg", "bat", "knife", "crowbar", "knuckles", "plank", "broken_bottle"]

## Munitionsarten: Die Reserve gehört der Art, nicht der Waffe (Pistole und Maschinenpistole teilen sich 9 mm).
## `pack` Schuss je Packung, `price` Preis einer Packung beim Händler, `reserve_max` so viel trägt man.
const AMMO_KINDS := {
	"9mm": {"name": "9 mm", "pack": 12, "price": 45.0, "reserve_max": 150},
	"revolver": {"name": "Revolver-Patronen", "pack": 6, "price": 60.0, "reserve_max": 48},
	"shot": {"name": "Schrot", "pack": 8, "price": 70.0, "reserve_max": 40},
}
const AMMO_ORDER := ["9mm", "revolver", "shot"]

const DEFS := {
	"fists": {"name": "Fäuste", "ranged": false},
	"pistol": {
		"short": "Pistole", "name": "Pistole", "ranged": true, "hold": "pistol", "ammo_kind": "9mm",
		"blurb": "Handlich, treffsicher, leise genug für die Seitenstraße.",
		"damage": 28.0, "zones": {"head": 2.6, "torso": 1.0, "legs": 0.6},
		"mag": 12,
		"fire_interval": 0.28,
		"spread_deg": 1.2, "aim_spread_mult": 0.35, "move_spread": 1.8,
		"spread_gain": 0.8, "spread_gain_max": 3.0, "spread_recover": 5.0,
		"recoil_pitch_deg": 1.7, "recoil_kick": 0.055,
		"range": 80.0, "loudness": 70.0, "crime": "shot",
		"reload_time": 1.6, "aim_fov": 62.0,
		"vehicle_damage": 9.0, "prop_impulse": 3.2,
		"price": 650.0,
		"sound": "pistol",
	},
	"revolver": {
		"short": "Revolver", "name": "Revolver", "ranged": true, "hold": "pistol", "ammo_kind": "revolver",
		"blurb": "Sechs Schuss, jeder ein Wort. Langsam, laut, schwer zu überhören.",
		"damage": 62.0, "zones": {"head": 2.4, "torso": 1.0, "legs": 0.65},
		"mag": 6,
		"fire_interval": 0.62, "cock_time": 0.32,
		"spread_deg": 0.9, "aim_spread_mult": 0.3, "move_spread": 2.2,
		"spread_gain": 2.0, "spread_gain_max": 3.0, "spread_recover": 3.6,
		"recoil_pitch_deg": 4.6, "recoil_kick": 0.095,
		"range": 100.0, "loudness": 95.0, "crime": "shot_loud",
		"reload_time": 3.1, "reload_sound": "reload_revolver", "aim_fov": 56.0,
		"vehicle_damage": 16.0, "prop_impulse": 6.0,
		"price": 1450.0, "knockback": 4.4,
		"sound": "revolver",
	},
	"shotgun": {
		"short": "Schrot", "name": "Schrotflinte", "ranged": true, "hold": "two_hand", "ammo_kind": "shot",
		"blurb": "Pumpe, sechs Patronen. Vorn eine Wand aus Blei, auf Entfernung nur Lärm.",
		"damage": 12.0, "zones": {"head": 2.0, "torso": 1.0, "legs": 0.7},
		"mag": 6,
		"fire_interval": 0.95, "pump_time": 0.4,
		"spread_deg": 0.6, "aim_spread_mult": 0.6, "move_spread": 1.2,
		"pellets": 9, "pellet_spread_deg": 4.2,
		"falloff": {"near": 7.0, "far": 38.0, "min": 0.18},
		"recoil_pitch_deg": 7.0, "recoil_kick": 0.12,
		"range": 60.0, "loudness": 115.0, "crime": "shot_loud",
		"reload_time": 0.55, "reload_mode": "single", "reload_sound": "shell", "aim_fov": 64.0,
		"vehicle_damage": 14.0, "prop_impulse": 7.0,
		"price": 1900.0, "knockback": 6.8,
		"sound": "shotgun",
	},
	"smg": {
		"short": "MP", "name": "Maschinenpistole", "ranged": true, "hold": "two_hand", "ammo_kind": "9mm", "auto": true,
		"blurb": "Dauerfeuer. Wer draufhält, trifft irgendwann; wer den Finger lässt, trifft öfter.",
		"damage": 16.0, "zones": {"head": 2.2, "torso": 1.0, "legs": 0.6},
		"mag": 30,
		"fire_interval": 0.075,
		"spread_deg": 2.0, "aim_spread_mult": 0.55, "move_spread": 1.6,
		"spread_gain": 0.42, "spread_gain_max": 5.5, "spread_recover": 7.5,
		"falloff": {"near": 14.0, "far": 60.0, "min": 0.5},
		"recoil_pitch_deg": 1.3, "recoil_kick": 0.032,
		"range": 70.0, "loudness": 85.0, "crime": "shot",
		"reload_time": 2.1, "reload_sound": "reload_smg", "aim_fov": 66.0,
		"vehicle_damage": 6.0, "prop_impulse": 2.4,
		"price": 2600.0,
		"sound": "smg",
	},
	"bat": {
		"short": "Schläger", "name": "Schläger", "ranged": false, "hold": "melee_swing", "silent": true,
		"blurb": "Holz. Je weiter ausgeholt und je schneller gerannt, desto tiefer der Schlaf.",
		"damage": 46.0, "zones": {"head": 1.6, "torso": 1.0, "legs": 0.7},
		"melee": {
			"reach": 2.2, "arc_deg": 36.0, "windup": 0.24, "cooldown": 0.7,
			"charge_max": 0.55, "charge_mult": 1.55, "speed_mult": 0.4,
			"impulse": 5.5, "stun": true, "bleed_dps": 0.0, "bleed_time": 0.0, "bleed_kills": false,
			"swing_kind": "bat", "camera_kick": -1.1, "witness_radius": 14.0,
		},
		"loudness": 9.0, "crime": "assault",
		"vehicle_damage": 4.0, "prop_impulse": 6.5,
		"price": 180.0,
		"sound": "bat",
	},
	"knife": {
		"short": "Messer", "name": "Messer", "ranged": false, "hold": "knife", "silent": true,
		"blurb": "Kurz, leise, schnell. Aus der Nähe ein Stich, aus der Ferne ein Wurf. Wer gestochen wird, blutet noch beim Weglaufen.",
		"aim_fov": 64.0,
		"damage": 22.0, "zones": {"head": 2.2, "torso": 1.0, "legs": 0.5},
		"melee": {
			"reach": 1.6, "arc_deg": 30.0, "windup": 0.1, "cooldown": 0.38,
			"charge_max": 0.0, "charge_mult": 1.0, "speed_mult": 0.25,
			"impulse": 1.2, "stun": false, "bleed_dps": 3.6, "bleed_time": 7.0, "bleed_kills": true,
			"swing_kind": "knife", "camera_kick": 0.5, "witness_radius": 9.0,
		},
		"loudness": 5.0, "crime": "assault",
		"vehicle_damage": 1.5, "prop_impulse": 1.0,
		"price": 90.0,
		"sound": "knife",
	},
	"crowbar": {
		"short": "Eisen", "name": "Brechstange", "ranged": false, "hold": "melee_one", "silent": true,
		"blurb": "Ein halber Meter Stahl mit Haken. Schneller als Holz, und Blech mag sie gar nicht.",
		"damage": 38.0, "zones": {"head": 1.8, "torso": 1.0, "legs": 0.75},
		"melee": {
			"reach": 1.9, "arc_deg": 32.0, "windup": 0.2, "cooldown": 0.56,
			"charge_max": 0.4, "charge_mult": 1.45, "speed_mult": 0.3,
			"impulse": 4.0, "stun": true, "bleed_dps": 0.0, "bleed_time": 0.0, "bleed_kills": false,
			"swing_kind": "crowbar", "camera_kick": -1.0, "witness_radius": 13.0,
		},
		"loudness": 9.0, "crime": "assault",
		"vehicle_damage": 9.0, "prop_impulse": 6.0,
		"price": 140.0,
		"sound": "bat",
	},
	"knuckles": {
		"short": "Ring", "name": "Schlagring", "ranged": false, "hold": "", "silent": true,
		"blurb": "Passt in jede Tasche. Aus einem Schlag wird ein Argument.",
		"damage": 22.0, "zones": {"head": 1.0, "torso": 1.0, "legs": 1.0},
		"fist": {"mult": 1.8},
		"loudness": 6.0, "crime": "assault",
		"vehicle_damage": 0.0, "prop_impulse": 1.0,
		"price": 110.0,
		"sound": "bat",
	},
	"plank": {
		"short": "Latte", "name": "Holzlatte", "ranged": false, "hold": "melee_swing", "silent": true,
		"blurb": "Vom Sperrmüll. Hält ein gutes Dutzend Treffer, dann ist es Brennholz.",
		"damage": 40.0, "zones": {"head": 1.7, "torso": 1.0, "legs": 0.7}, "durability": 14,
		"melee": {
			"reach": 2.3, "arc_deg": 28.0, "windup": 0.3, "cooldown": 0.84,
			"charge_max": 0.6, "charge_mult": 1.6, "speed_mult": 0.4,
			"impulse": 5.0, "stun": true, "bleed_dps": 0.0, "bleed_time": 0.0, "bleed_kills": false,
			"swing_kind": "plank", "camera_kick": -1.6, "witness_radius": 14.0,
		},
		"loudness": 9.0, "crime": "assault",
		"vehicle_damage": 2.5, "prop_impulse": 5.5,
		"price": 0.0,
		"sound": "bat",
	},
	"broken_bottle": {
		"short": "Scherbe", "name": "Abgebrochene Flasche", "ranged": false, "hold": "melee_one", "silent": true,
		"blurb": "Eine Flasche, ein Schlag auf die Kante. Hält nicht lange.",
		"damage": 18.0, "zones": {"head": 2.0, "torso": 1.0, "legs": 0.6}, "durability": 8,
		"melee": {
			"reach": 1.5, "arc_deg": 28.0, "windup": 0.13, "cooldown": 0.46,
			"charge_max": 0.0, "charge_mult": 1.0, "speed_mult": 0.3,
			"impulse": 1.0, "stun": false, "bleed_dps": 3.0, "bleed_time": 6.0, "bleed_kills": false,
			"swing_kind": "broken_bottle", "camera_kick": 0.4, "witness_radius": 10.0,
		},
		"loudness": 5.0, "crime": "assault",
		"vehicle_damage": 0.8, "prop_impulse": 0.8,
		"price": 0.0,
		"sound": "knife",
	},
}


static func get_def(id: String) -> Dictionary:
	return DEFS.get(id, DEFS["fists"])


static func exists(id: String) -> bool:
	return DEFS.has(id) and id != FISTS


## Waffen aus dem Startargument `--waffe=revolver,bat` oder `--waffe=all` (Entwicklungshilfe): nur bekannte, erlaubte, in der Reihenfolge der Angabe.
static func parse_arg(want: String) -> Array:
	var out: Array = []
	var ids: Array = Array(ORDER) if want == "all" else Array(want.split(",", false))
	for id in ids:
		var w := String(id).strip_edges()
		if exists(w) and allowed(w) and w != FISTS and not out.has(w):
			out.append(w)
	return out


## Darf die Waffe im Spiel vorkommen? Mit `ArmsBalance.ENABLED = false` gibt es nur die Pistole, mit `MELEE_ENABLED = false`
## keine Nahkampfwaffen.
static func allowed(id: String) -> bool:
	if not exists(id):
		return false
	if not ArmsBalance.ENABLED:
		return id == PISTOL
	if (is_melee(id) or is_fist(id)) and not ArmsBalance.MELEE_ENABLED:
		return false
	return true


static func is_ranged(id: String) -> bool:
	return bool(get_def(id).get("ranged", false))


static func is_melee(id: String) -> bool:
	return get_def(id).get("melee") is Dictionary


## Faustwaffe: Man schlägt mit den Fäusten weiter, nur härter (Schlagring).
static func is_fist(id: String) -> bool:
	return get_def(id).get("fist") is Dictionary


static func fist_mult(id: String) -> float:
	return float((get_def(id)["fist"] as Dictionary).get("mult", 1.0)) if is_fist(id) else 1.0


## Treffer, die sie aushält (0 = hält ewig).
static func durability(id: String) -> int:
	return int(get_def(id).get("durability", 0))


static func is_auto(id: String) -> bool:
	return bool(get_def(id).get("auto", false))


static func is_silent(id: String) -> bool:
	return bool(get_def(id).get("silent", false))


## Die Munitionsart einer Fernwaffe, sonst "".
static func ammo_kind_of(id: String) -> String:
	return String(get_def(id).get("ammo_kind", ""))


static func kind_info(kind: String) -> Dictionary:
	return AMMO_KINDS.get(kind, {})


static func kind_name(kind: String) -> String:
	return String(kind_info(kind).get("name", kind))


## Taste der Waffe (1 bis ORDER.size()), 0 = nicht auswählbar.
static func slot_of(id: String) -> int:
	return ORDER.find(id) + 1


## Alle Waffen, die der Waffenhändler führt (mit Preis), in der Reihenfolge der Auswahl.
static func for_sale() -> Array:
	var out: Array = []
	for id in ORDER:
		if allowed(String(id)) and float(DEFS[id].get("price", 0.0)) > 0.0:
			out.append(id)
	return out


## Wirkung auf Entfernung (Anteil 0..1): Schrot verliert schnell, Maschinenpistole langsam, Pistole nichts.
static func falloff_scale(def: Dictionary, dist: float) -> float:
	var f: Variant = def.get("falloff")
	if not (f is Dictionary):
		return 1.0
	var near := float(f["near"])
	var far := float(f["far"])
	if dist <= near:
		return 1.0
	if dist >= far:
		return float(f["min"])
	return lerpf(1.0, float(f["min"]), (dist - near) / maxf(far - near, 0.01))
