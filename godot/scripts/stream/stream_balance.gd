class_name StreamBalance
extends RefCounted
## Stellwerte für das Laden nach Bedarf (Auftrag 55, Strang `stream`): Zellen der Welt, Sichtweiten, Lichter, Aufwärmen.
## Einheiten: Meter, Sekunden. Beschreibung und Messwerte: godot/docs/leistung.md. Aus mit dem Startargument `-- --stream=0`.

## Hauptschalter. Aus: Alles bleibt sichtbar, alle Lichter brennen, alle Kollisionen sind an (Stand vor Auftrag 55).
const ENABLED := true

# --- Zellen ---
const CELL := 64.0                       # Kantenlänge einer Zelle (Karte 1320 × 770 m, also etwa 21 × 13 Zellen)
const FORCE_RING := 1                    # die Zelle des Betrachters und so viele Ringe Nachbarn sind immer an
const TICK := 0.2                        # so oft wird neu geplant (Sekunden); dazwischen läuft nur die Warteschlange
const REPLAN_DIST := 16.0                # so weit seit dem letzten Plan: sofort neu planen, auch vor Ablauf von `TICK` (sehr schnelle Fahrt)
const VIS_PER_FRAME := 6                 # so viele Zellen schalten ihre Anzeige je Bild höchstens um (gleichmäßig, kein Ruckeln)
const COL_PER_FRAME := 2                 # so viele Zellen schalten ihre Kollision je Bild höchstens um
const LAZY_BUDGET_MS := 1.5              # so lange baut jedes Bild höchstens an neuen Zellen (Auftrag 56: Fassaden, Möbel, Bäume entstehen erst in der Nähe)
const LAZY_NOW := 60.0                   # nach einem Sprung: bis zu diesem Abstand steht sofort alles, der Rest folgt in den nächsten Bildern
const TELEPORT_DIST := 30.0              # springt der Betrachter weiter als das (Testmenü, Tod, Laden, Tür), gilt die Warteschlange sofort

# --- Anzeige: bis wohin die Zellen sichtbar sind ---
const VIS_RADIUS := 175.0                # Abstand zum Zellenrand, bis zu dem eine Zelle angeschaltet wird
const VIS_RADIUS_NIGHT := 0.85           # nachts kürzer (Faktor, Dunst und Dunkelheit verschlucken die Ferne)
const VIS_HYSTERESIS := 18.0             # eine angeschaltete Zelle bleibt so viel länger an (kein Flackern an der Grenze)


## Die kürzeste Sicht der Zellen (nachts): bis hierhin müssen alle Teile ihre Sichtweite samt Überblenden schon hinter sich haben.
static func night_radius() -> float:
	return VIS_RADIUS * VIS_RADIUS_NIGHT

# --- Kollision: statische Körper (Häuser, Möbel, Baumstämme, geparkte Autos) nur in der Nähe ---
## Boden, Fahrbahn und Rand bleiben immer an: Verkehr, Passanten und Ragdolls laufen überall auf der Karte darauf.
const COLLISION_STREAMING := true
const COL_RADIUS := 105.0                # Kollision von Häusern und Möbeln ab diesem Abstand aus (Schüsse treffen dahinter nichts mehr)
const COL_HYSTERESIS := 20.0
const COL_MARGIN := 24.0                 # Zuschlag für breite Formen: die Zelle zählt nach ihrem Mittelpunkt, die Form reicht darüber hinaus

# --- Sichtweiten der Weltteile (visibility_range_end, mit Überblenden) ---
## Regel (geprüft von tools/check_stream.gd): Sichtweite + Überblendstreifen jedes Teils liegt unter `night_radius()`. Dann sind Teile
## längst ausgeblendet, wenn ihre Zelle ausgeht: Es poppt nie eine Zelle im Blickfeld, die Sichtweite macht den sichtbaren Schnitt.
const FADE_MARGIN := 10.0                # am Ende der Sichtweite löst sich das Teil in so einem Streifen auf (Dither)
const PROP_RANGE := 120.0                # Straßenmöbel allgemein
const PROP_RANGE_SMALL := 70.0           # Kleinteile (Hydrant, Poller, Briefkasten, Gully, Abfalleimer)
const PROP_RANGE_LANTERN := 135.0        # Laternen sieht man weit
const FACADE_PART_RANGE := 130.0         # Balkone, Schornsteine, Fallrohre
const FACADE_PIPE_RANGE := 70.0          # Fallrohre sind dünn: früher aus
const STREET_SIGN_RANGE := 75.0           # Straßennamen an den Ecken
const TREE_RANGE := 135.0
const TUFTS_RANGE := 48.0                 # einzelne Blätter der Bäume (Auftrag 59), darunter liegt die runde Krone
const TUFT_RANGE := 55.0                 # Grasbüschel
const BUSH_RANGE := 95.0
const PIT_RANGE := 85.0                  # Baumscheiben
const CAR_NEAR_RANGE := 38.0             # geparkte Autos: grobe und feine Stufe (wie vorher)
const CAR_FAR_RANGE := 125.0             # plus 20 m Überblenden (in `world_builder.gd`)
const CAR_CELL := 32.0                   # kleine Zellen (teilt CELL ohne Rest: ein Auto-MultiMesh liegt nie in zwei Zellen): ein bis drei Autos in feiner Stufe

# --- Lichter ---
const LAMP_BUDGET := 12                  # so viele Laternenlichter brennen echt, der Rest nur als Lichtschein (Sprite)
const LAMP_BUDGET_NIGHT := 12
const LAMP_ENERGY := 3.0                 # Helligkeit eines Laternenlichts bei vollem Nachtwert
const LAMP_FADE_TIME := 0.7              # so lange blendet ein Licht aus und ein (Sekunden): kein Flackern beim Wechsel
const LAMP_SWAP_BONUS := 6.0             # ein brennendes Licht gilt so viel Meter näher, bevor ein anderes es ablöst
const LAMP_TICK := 0.25                  # Auswahl so oft neu (Sekunden)
const HEADLIGHT_FADE_BEGIN := 38.0       # Scheinwerfer (SpotLight3D) fremder Fahrzeuge: ab hier ausblenden, weit weg aus
const HEADLIGHT_FADE_LENGTH := 14.0

# --- Aufwärmen ---
const WARMUP_ENABLED := true             # Materialien versteckter Dinge beim Start einmal zeichnen (kein Ruckeln beim ersten Schuss)
const WARMUP_FRAMES := 3

# --- Akteure (Passanten): Knochenkörper und Sichtweite ---
## Jeder Passant trägt ein Ragdoll aus PhysicalBone3D (ruhend: Körper folgen der Animation). Ihre Formen kosten Paare und Zeit im
## Physikschritt, auch wenn niemand hinsieht. Weit vom Betrachter und ohne Sturz sind sie aus; Treffer und Stürze schalten sie
## im nächsten Physikschritt wieder an (`ActorStream`).
const ACTORS_ENABLED := true
const BONE_RADIUS := 55.0                # Knochenformen von Passanten nur näher als so viel (Schusszonen brauchen sie, ferne Schüsse treffen den Körper)
const BONE_HYSTERESIS := 12.0
const ACTOR_TICK := 0.25
const PED_RANGE := 150.0                 # Passantenfiguren sind ab so weit nicht mehr gezeichnet (Überblenden am Rand, Skinning entfällt)
