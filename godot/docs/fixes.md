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

## Nachprüfung (Prüfer, 19.12.2026)

* **Faust:** `HAND_SUN_CAP` war ein Faktor auf jedes Licht der Haut (Laterne, Mond, Taschenlampe mit), nicht die Obergrenze, die Name
  und Doku versprachen. Jetzt begrenzt `direct_cap` das Licht **einer** Lichtquelle im hellsten Farbkanal (0,25, Farbton bleibt);
  schwächere Lichter bleiben wie zuvor, Sonne und das Handlicht (OmniLight an den Händen, 1,3) werden je auf 0,25 gedeckelt (hellste Haut 1,08 gegen Schwelle 1,1; der Implementierer hatte das Handlicht in der Rechnung vergessen, mit ihm lag der Wert bei 1,13 und ohne Grenze bei 2,68).
  Der Shader ist mit einem Bild unter Lavapipe gerade noch einmal übersetzt und gezeichnet worden (Haltung „gun“, kein Fehler); ob der
  Schleier bei Sonne im Spiel weg ist, bleibt ungesehen.
* **Fahndungsanzeige:** `arrow_for` bleibt leer, wenn die Kamera nicht im Baum liegt, kein Viewport hat oder das Ziel keine Zahl ist
  (`get_viewport()` ist sonst `null`, und `NaN` ergäbe einen Pfeil mit `NaN`-Lage).
* **Prüfung `check_fixes`** hat jetzt auch die Randfälle: Anzeige allein (Wechsel der Stufe, gleiche Lage doppelt, Stufe 5 nach 2,
  negative Stufe, Kamera fehlt, Ziel `NaN`/`INF`), Speichern und Laden mit Fahndung und Regen, Neues Spiel (F9) mittendrin, `--systems=none`.
  Die Prüfung „bei Regen tragen Passanten Schirme“ zählt den Höchststand während des Laufs statt den Stand am Ende (der Wert hängt
  davon ab, wer gerade geht).
* **Geschwindigkeit der Prüfläufe:** Godot hat `--fixed-fps <n>`, das die Echtzeit-Bindung aufhebt; nicht eingeführt, weil die
  Zeitprüfungen („unter 1,5 ms“) dann andere Werte messen würden.

## Scheiben nach dem Unfall und Passanten gegen Autos (19.12.2026, vierter Anlauf)

* **Scheiben:** `CarDamage.set_glass_state` machte Stufe 1 milchig-weiß (Alpha 0,78) und Stufe 2 durchsichtig (Alpha 0). Jetzt immer `TRANSPARENCY_DISABLED`; Stufe 1 und 2
  legen eine Rissstruktur (`_crack_texture`) auf das dunkle Glas (Stufe 2 dichter und dunkler), Stufe 0 stellt das Ursprungsglas wieder her.
* **Passanten schieben Autos:** `Vehicle.collision_mask` enthält nicht mehr die Passanten-Ebene 8 (`1 | 4 | 16`). `impact` rechnet Treffer, Schubsen und Überfahren aus Tempo und
  Masse; es braucht dafür keinen Körperkontakt.

