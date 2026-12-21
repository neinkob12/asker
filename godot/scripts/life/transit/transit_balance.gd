extends RefCounted
## Stellwerte für das Mitfahren in Bahn und Bus (Auftrag 56). Einheiten: Meter, Sekunden, m/s. Beschrieben in docs/bahn.md.

# --- Bild
const NEAR_LOD := 48.0                 # bis hierher Innenraum, Glas und einzelne Türen, dahinter die grobe Stufe
const LIGHT_RANGE := 14.0              # Innenlicht (eine Lampe je Fahrzeug) nur so nah
const DRIVER_RANGE := 26.0             # Person am Steuer nur so nah
const SIGN_RANGE := 45.0               # Zielanzeigen lesbar bis hierher
const SIGN_COLOR := Color(0.86, 0.95, 0.22)   # gelbgrüne Punktschrift (Fotos)
const JOINT_BLEND := 0.6               # am Gelenk so weit davor und dahinter zwischen zwei Teilen überblenden
const LEAF_OUT := 0.075                # so weit schwenkt ein Türblatt heraus, bevor es zur Seite gleitet
const WRAP_EVERY := 6                  # jeder sechste Zug trägt Vollwerbung (0 = nie)
const WRAP_TEXTS := ["Büdchen Köbes · bis spät offen", "Südtor-Kiosk · Kaffee für unterwegs", "Rheinblick Röstkaffee"]   # erfunden
