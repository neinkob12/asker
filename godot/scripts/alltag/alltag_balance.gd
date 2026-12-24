class_name AlltagBalance
extends RefCounted
## Zahlen des Systems `alltag` (Auftrag 69 H, docs/alltag.md).

## Teile: Kurzname -> Datei und die schwächste Grafikstufe, auf der er noch läuft (1 hoch, 2 mittel, 3 niedrig)
const PARTS := {
	"carry": {"file": "res://scripts/alltag/carry.gd", "level": 3},          # Dinge in den Händen
	"drops": {"file": "res://scripts/alltag/drops.gd", "level": 3},          # Gefallenes, Krümel, Kleckse
	"doings": {"file": "res://scripts/alltag/doings.gd", "level": 3},        # Gründe, unterwegs zu sein
	"notice": {"file": "res://scripts/alltag/notice.gd", "level": 3},        # Reaktionen auf dich
	"places": {"file": "res://scripts/alltag/places.gd", "level": 3},        # Schach, Lager, Zeitung, Schlange
	"animals": {"file": "res://scripts/alltag/animals.gd", "level": 3},      # Hunde, Katzen, Ratten, Vögel
}

# --- Dinge in den Händen ---
const EQUIP_IN := 34.0                   # m: ab hier bekommt eine Figur ihre Dinge
const EQUIP_OUT := 42.0
const EQUIP_MAX := {1: 14, 2: 11, 3: 6}  # so viele Leute zugleich, je Grafikstufe
const EQUIP_TICK := 0.35                 # s zwischen zwei Rundblicken; höchstens zwei Figuren werden dabei ausgestattet
const FINGERS := 5.5                     # m: näher schließen sich die Finger wirklich
const ITEM_REACH := 32.0                 # m Sichtweite der Dinge
const SWING_K := 38.0                    # Pendel einer Tüte: Rückstellung (1/s²) und Dämpfung (1/s)
const SWING_D := 3.2
const SWING_MAX := 0.7

# --- Gefallenes ---
const DROP_MAX := {1: 40, 2: 26, 3: 14}
const DROP_LIFE := 90.0                  # s, danach räumt sich Gefallenes ab, sobald niemand hinsieht
const DROP_FAR := 45.0
const SPLAT_MAX := 14

# --- Handlungen ---
const DO_EVERY := [2.5, 6.0]             # s bis zur nächsten kleinen Handlung in der Nähe
const DO_RANGE := [3.0, 26.0]            # m vom Spieler
const DO_MAX := 6                        # so viele zugleich

# --- Rempeln ---
const BUMP_REACH := 0.82                 # m Mitte zu Mitte
const BUMP_SPEED := 2.4                  # m/s: langsamer ist es nur ein Streifen
const BUMP_HARD := 4.6                   # ab hier fällt alles
const BUMP_COOLDOWN := 4.0
const HELP_SECONDS := 9.0                # so lange lassen sie dich helfen, bevor sie allein weitersammeln

# --- Reaktionen ---
const NOTICE_TICK := 0.5
const DIRT_AVOID := 2.6                  # m: so weit weicht man jemandem aus, der dreckig oder blutig ist
