# Nacharbeiten zu Auftrag 55 (Strang `fixes`)

Die fünf Prüffehler des Hauptzweigs und drei offene Punkte. Prüfung der Punkte 6 bis 8: `tools/check_fixes.gd` (19 Prüfungen).

| Prüfung | Ursache | Behoben |
|---|---|---|
| `check_wanted` (HUD, Pfeil) | Die Lage kam nur in `_process` an die Anzeige, die Prüfung wartet aber nur Physik-Schritte ab (unter Last laufen mehrere je Bild). Dazu rechnete `arrow_for` mit der Größe der Zeichenfläche statt des Fensters der Kamera (headless 64 x 64); „Streife im Bild: kein Pfeil“ bestand nur, weil die Anzeige noch auf Stufe 0 stand | `WantedSystem._sync_hud` bei jedem Stufenwechsel und Physik-Schritt; `set_state` merkt sich die Lage; `arrow_for` rechnet auf `view_size` um; 5 neue Prüfungen (73/0, dreimal, einmal mit `check_game` nebenher) |
| `check_life` (Knoten nach Wechseln) | Kein Leck des Wetters: Passanten bauen Zigarette, Telefon, Tüte einmalig beim ersten Bedarf, der Verkehr setzt je nach Lage einen Wagen mehr (rund 29 Knoten) | Gezählt wird die Welt ohne das Innere von Passanten und Verkehr; Schirme zählen eigens (0 übrig) |
| `check_riders` (Rad gerutscht) | `TwoWheeler._physics_process` halbierte das Tempo bei jedem Bild an einer Wand: ein Rad, das nur an einer Kante schrammte, stand nach drei Bildern | Tempo nach `move_and_slide`, Verlust je Sekunde (`SKID_WALL_LOSS`); freie Strecke 4,9 m wie gerechnet |
| `check_life` (Café-Gäste sitzen, einmal im Lauf unter Last) | Die Spieluhr läuft mit der echten Zeit der Bilder; unter Last war es bis zur Prüfung nach 22 Uhr und die Gäste (bis 22 Uhr draußen) standen auf | Uhr festhalten (`hold_hour`) im Teil „Menschen am Platz“ |
| `check_stream` (Laterne am Tag) | Der Tagesplan des Wetters (`life`) stellt um 13 Uhr bei Gewitterhimmel `night_floor` ein, das schaltet Lampen absichtlich an (12 bis 18 brannten) | Prüfung legt `weather=clear` fest; neu: bei Gewitter am Tag höchstens `budget` Laternen, danach wieder 0 |
| `check_tram` (keine Zusammenfassung) | Headless läuft mit 60 Bildern je Sekunde Echtzeit; die Prüfung brauchte rund 12 000 Bilder (216 s) und lief unter Last in die Zeitgrenze | Warten endet, sobald das Ziel erreicht ist; 133 s, Zeit je Teil in der Ausgabe |

## Schirme (Punkt 6)

`life` besitzt sie (Gruppe `umbrella_owner`, gesetzt von `Umbrellas.setup`); `PersonLife._tick_props` baut und zeigt keinen eigenen
Schirm, solange es diese Gruppe gibt. Ohne `life` sind die Schirme der Figuren der Ersatz (`rain_changed`). Geprüft: höchstens ein
Schirm je Figur bei beiden Quellen zugleich.

## Figuren im Spiel (Punkt 7)

Gemessen mit allen Systemen: 53 Figuren, 41 Passanten, Obergrenze 90: keine harte Grenze nötig. Anzeige F3: `Figuren 53/90`.

## Faust (Punkt 8)

Siehe `docs/haende.md`, Abschnitt „Weißer Schleier um die Faust“. Stellwert `HAND_SUN_CAP`.
