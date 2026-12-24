class_name AnprallBalance
extends RefCounted
## „Gegenfahren“ (Auftrag 69, docs/anprall.md): Teile des Systems und alle Werte. Was an welchem Ding passiert, steht als Tabelle in `anprall_table.gd`;
## Tempi, ab denen Masten und Möbel nachgeben, in `ObstaclesBalance.BREAK`.

const PARTS := {
	"walls": "res://scripts/anprall/walls.gd",
	"trees": "res://scripts/anprall/trees.gd",
	"bushes": "res://scripts/anprall/bushes.gd",
	"alarm": "res://scripts/anprall/car_alarm.gd",
	"shelter": "res://scripts/anprall/shelter_glass.gd",
	"street": "res://scripts/anprall/street_hits.gd",
	"crew": "res://scripts/anprall/repair_crew.gd",
}

# Wände (m/s senkrecht zur Wand)
const WALL_MARK := 3.5                   # ab hier bleibt eine Spur
const WALL_HOLE := 11.0                  # ab hier liegen die Ziegel frei
const WALL_CASE := 7.0                   # ab hier kommt der Bautrupp
const SLIDE_MIN := 2.5                   # so schnell muss man an der Wand entlang schrammen
const SLIDE_LONG := 4.5                  # m: dann beginnt der nächste Streifen
const MARKS_MAX := 48                    # Bilder an Wänden zugleich
const MARK_SEEN := 70.0

# Bäume
const TREE_THIN := 6.8                   # m Höhe: darunter bricht der Stamm
const TREE_BREAK := 8.5                  # m/s
const TREE_KEEP := 0.6                   # so viel Tempo behält das Auto
const TREE_SHAKE := 1.5
const TREE_BRANCH := 6.0                 # ab hier fallen Äste
const TREE_BARK := 4.0
const FALLEN_MAX := 3
const SHAKES_MAX := 4

# Hecken und Büsche
const BUSH_REACH := 0.9
const BUSH_LOW := 0.42                   # Resthöhe unter dem Auto
const BUSH_BACK := 0.8                   # so weit richtet sie sich wieder auf
const BUSH_RISE := 14.0                  # s
const BUSH_DRAG := 1.6                   # 1/s: so stark bremst Gestrüpp

# Parkende Autos
const ALARM_SHARE := 0.7                 # so viele haben eine Alarmanlage
const ALARM_HIT := 2.5
const ALARM_TIME := 26.0
const ALARMS_MAX := 5
const ALARM_BLAST := 45.0                # m: eine Explosion weckt alle Autos im Umkreis
const SHOVE_FROM := 7.5                  # ab hier rutscht das geparkte Auto wirklich weg
const SHOVE_MAX := 4                     # so viele umgeschobene Autos bleiben stehen
const OWNER_CHANCE := 0.55
const OWNER_DOOR := 55.0                 # m: so weit weg darf seine Haustür sein
const OWNER_AFTER := 5.0                 # s
const OWNER_GIVE_UP := 45.0
const LINES := ["Mein Wagen! Das gibt’s doch nicht!", "Hey! Stehen bleiben! Das zahlst du!", "Den hab ich erst letzte Woche abgeholt …", "Ich hab alles gesehen! Alles!",
	"Wer war das? Wer war das?!", "Na super. Schon wieder.", "Die Selbstbeteiligung, ich fass es nicht."]

# Explosionen
const BLAST_NEAR := 4.5                  # m je Wucht 1: hier reißt sie ab
const BLAST_FAR := 9.0                   # hier verbiegt sie

# Aufräumen
const SITE_AFTER := 40.0                 # s, bis abgesperrt ist
const SITE_FAR := 28.0                   # m: näher am Spieler entsteht nichts vor seinen Augen
const SITE_SEEN := 95.0                  # näher stehen Arbeiter da
const SITES_MAX := 4
const CASES_MAX := 24
const WORK_FROM := 7.0
const WORK_TO := 19.0
const FIXED_HOUR := 7.0                  # am nächsten Morgen um diese Zeit ist es geflickt
const WORK_LINES := ["Junge, siehst du die Hütchen nicht?", "Das war gestern noch ganz.", "Hier ist abgesperrt. Hier!", "Zweimal die Woche. Zweimal!", "Erst Kaffee, dann der Rest."]


## Aufprall senkrecht zur Wand → Bild, Größe in m
static func mark_of(surface: String, speed: float, i: int) -> Array:
	match surface:
		"metal":
			return ["delle", clampf(speed * 0.13, 0.6, 1.5)]
		"wood":
			return ["kratzer", 0.8]
		"glass":
			return ["", 0.0]
	if speed >= WALL_HOLE:
		return ["ziegel", clampf(1.1 + (speed - WALL_HOLE) * 0.05, 1.1, 1.45)]
	return ["putz%d" % (i % 2), clampf(0.55 + speed * 0.08, 0.8, 1.35)]
