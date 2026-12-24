extends RefCounted
## Wie Zweiräder brennen (Auftrag 67, docs/details-autos.md). Eine neue Art ist eine Zeile in `KINDS`; Maße im Raum des Modells (m, vorn = −z).
##   size     Größe der Flammen          burn    so lange brennt es (s)              catch    so lange muss ein Feuer daneben stehen, bis es fängt (s)
##   spots    Brandherde [Mitte, halbe Maße, Größe, nach s]                          source   hier frisst sich das Feuer in den Lack
##   tank     [Mitte, Radius], health = Treffer in Schaden (`carfire_balance.WEAPON`), die er aushält; kein Tank = lässt sich nicht anschießen
##   fuse     so lange nach dem Zünden verpufft er (s), blast = Größe der Druckwelle (Auto = 1), boom = Größe des Feuerballs
##   droop    so weit sacken geschmolzene Teile (m)
const KINDS := {
	"bike": {"size": 0.34, "burn": 21.0, "catch": 3.2, "source": Vector3(0, 0.8, 0.3), "droop": 0.05,
			"spots": [[Vector3(0, 0.84, 0.28), Vector3(0.07, 0.03, 0.12), 1.0, 0.0], [Vector3(0, 0.55, 0.53), Vector3(0.05, 0.1, 0.22), 0.9, 2.5], [Vector3(0, 0.55, -0.53), Vector3(0.05, 0.1, 0.22), 0.9, 4.0]]},
	"scooter": {"size": 0.36, "burn": 24.0, "catch": 3.0, "source": Vector3(0, 0.12, 0.0), "droop": 0.07,        # der Akku im Trittbrett
			"spots": [[Vector3(0, 0.16, 0.05), Vector3(0.08, 0.02, 0.3), 1.25, 0.0], [Vector3(0, 0.5, -0.4), Vector3(0.05, 0.2, 0.04), 0.8, 3.0]]},
	"moped": {"size": 0.5, "burn": 30.0, "catch": 2.4, "source": Vector3(0, 0.6, 0.25), "droop": 0.12,
			"tank": [Vector3(0, 0.62, 0.22), 0.34], "health": 11.0, "fuse": 7.5, "blast": 0.34, "boom": 0.42,
			"spots": [[Vector3(0, 0.66, 0.25), Vector3(0.12, 0.05, 0.22), 1.15, 0.0], [Vector3(0, 0.35, 0.45), Vector3(0.14, 0.08, 0.2), 0.9, 2.5], [Vector3(0, 0.7, -0.38), Vector3(0.12, 0.2, 0.05), 0.8, 5.0]]},
	"motorbike": {"size": 0.55, "burn": 32.0, "catch": 2.4, "source": Vector3(0, 0.85, -0.1), "droop": 0.1,
			"tank": [Vector3(0, 0.8, -0.08), 0.32], "health": 15.0, "fuse": 8.0, "blast": 0.4, "boom": 0.5,
			"spots": [[Vector3(0, 0.88, -0.05), Vector3(0.12, 0.05, 0.24), 1.2, 0.0], [Vector3(0, 0.45, 0.05), Vector3(0.14, 0.1, 0.25), 1.0, 2.0], [Vector3(0, 0.75, 0.5), Vector3(0.08, 0.05, 0.2), 0.8, 4.5]]},
}

const MAX_BURNING := 5                   # mehr Zweiräder brennen nie gleichzeitig
const SPREAD_TICK := 0.5                 # s, so oft wird nach Rädern neben einem Feuer gesucht
const SPREAD_FAR := 60.0                 # nur Feuer so nah am Spieler greifen über (m)
const SPREAD_GAP := 0.9                  # so nah am Rand der Flammen fängt es (m)
const BLAST_CATCH := 2.6                 # so nah an einer Explosion fängt es sofort (m ab der Karosserie, Größe 1)
const EAT := 0.55                        # Anteil der Brennzeit, bis der Lack ganz verbrannt ist
const MELT_AT := 0.42                    # Anteil, bei dem Reifen weg und Kunststoff herabgetropft ist (oder beim Knall)
const FEAR_REACH := 14.0
const RIDER_CATCH := 0.45                # Aussicht, dass der Fahrer beim Abspringen selbst brennt, wenn der Tank unter ihm hochgeht
const CRIME_SEVERITY := 45               # angezündet vom Spieler
