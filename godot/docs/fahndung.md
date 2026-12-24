# Fahndung: Zeugen, Sterne, Streifenwagen, Rettungsdienst (Auftrag 55, Strang „wanted“)

Fiktives Erwachsenen-Spiel, keine echten Marken, Behörden-Wappen oder Personen. Kein Nachtreten als Ziel, keine Kinderfiguren,
keine abgetrennten Körperteile. Blut kommt nur über `Gore.blood_on` aus dem System `crime`, dieses System fügt keines hinzu.

## Was das System macht

Bisher merkte nur die Streife (Aufmerksamkeit 0 bis 100, `Patrol`), wenn der Spieler etwas anstellte. Jetzt gilt:

1. **Zeugen.** Ein Verbrechen (Ereignis `crime`) zählt erst, wenn jemand es sieht: eine Streife oder ein Passant im Blickkegel
   (Reichweite 30 m, Kegel 110 Grad, in 3,5 m merkt es jeder). Der Zeuge zückt das Handy (`stand_still(true)`), ruft nach 3 bis 8
   Sekunden an und die Meldung kommt an. Wird der Zeuge vorher getroffen, flieht er weit weg oder stirbt, bricht der Anruf ab
   (Ereignis `witness_aborted`). Ohne Zeugen und ohne Streife bleibt eine Tat folgenlos (Gasse, Nacht).
2. **Fahndungsstufe 0 bis 5** (Sterne). Ein Wert (`heat`) steigt mit jedem Verbrechen (Punkte je Art in `WantedBalance.CRIMES`) und
   hebt bei hoher Aufmerksamkeit der Streife mindestens auf `Aufmerksamkeit * 0,9`. Er fällt, wenn dich niemand sieht
   (`DECAY` je Stufe, erst nach 4 s ohne Sicht). **Verstecken hilft**: im Laden fällt er 4-mal so schnell, weit vom letzten bekannten
   Ort 1,4-mal, nach einem Fahrzeugwechsel 2,5-mal (die Täterbeschreibung passt nicht mehr). Im neuen Fahrzeug erkennt dich die Streife erst
   nach 3 s Sicht wieder.
3. **Täterbeschreibung.** Eine Meldung nennt, ob du zu Fuß, im Auto oder auf dem Rad bist, und die Farbe (`signature()`,
   `color_name`). Sie ändert sich mit dem Fahrzeug.
4. **Reaktion.** Ab Stufe 1 geht die Streife zum letzten bekannten Ort und sucht 40 s (`Patrol.begin_search`). Ab der Lagestufe 2 (oben in
   1 Stern, siehe „Lagestufen“) fahren **Streifenwagen** als echte Fahrzeuge im Verkehr (`kind police`) mit Blaulicht und Sirene von einer Einfahrt am Kartenrand zum
   Ort, die Beamten steigen aus und gehören zur Streife (Gruppe `officers`). Ab Stufe 4 gibt es **Straßensperren** an den Ausfahrten
   (Wagen steht quer, Beamte bleiben dabei). Stufe 5: die Beamten schießen sofort (`hostile_left`).
5. **Sonderrecht im Verkehr.** Einsatzfahrzeuge (`police`, `ambulance`, `fire`) fahren schneller (Faktor 1,3), nehmen Kreuzungen
   mit Vorrang (andere warten, `yielded_to_emergency`), und der Verkehr davor **weicht aus**: Autos rücken nach rechts, kriechen oder
   halten, das Einsatzfahrzeug fährt links vorbei (`em_yield`, `em_pass` in `traffic_sim.gd`, `_em_prepass`). Wer ausweicht, bleibt
   rechts, bis das Einsatzfahrzeug ganz vorbei ist.
6. **Rettungsdienst.** Wer schwer verletzt am Boden liegt (`stay_down`, nicht tot), wird nach 6 bis 11 s von einem
   **Rettungswagen** versorgt. Den Einsatz selbst spielt seit Auftrag 66 `scripts/rescue/` aus (untersuchen, verbinden, wiederbeleben, Trage,
   einladen, Tote zudecken und abholen): **`rettung.md`**. Weit weg vom Spieler, auf Bahnsteigen und wo kein Platz ist, gilt der kurze Ablauf: hinlaufen,
   4,5 s behandeln, der Verletzte kommt mit halber Gesundheit wieder hoch (Ereignis `ped_revived`), Tote bekommen ein Tuch und verschwinden nach 22 s.
7. **Feuerwehr.** Ein brennendes Auto (Ereignis `vehicle_burning`) bekommt nach 9 s ein Löschfahrzeug. Schlauch, Strahlrohr, Feuerlöscher und Kegel
   stehen in **`rettung.md`**, der kurze Ablauf (löschen in 6 s) gilt nur noch weit weg.
8. **Anzeige.** Fünf Sterne oben rechts, „GESUCHT“ steht kurz daneben (`wanted_hud.gd`, Aussehen in `hud.md`); ab Stufe 3 ein Pfeil am Rand zur nächsten Streife
   (reine Funktion `arrow_for` und getestet). Bei Festnahme steht „Festnahme“.
9. **Spielstand.** Abschnitt `wanted` (Wert, letzter bekannter Ort, Beschreibung, Zähler). Stufe und Wert bleiben beim Laden.

## Dateien

| Datei | Aufgabe |
| --- | --- |
| `scripts/wanted/wanted_balance.gd` (`WantedBalance`) | alle Zahlen, Schalter `ENABLED`, `WITNESSES_ENABLED`, `CARS_ENABLED`, `EMS_ENABLED`, `FIRE_ENABLED`, `HUD_ENABLED` |
| `scripts/wanted/wanted_system.gd` | das System (Eintrag `wanted` in `SYSTEMS` von `main.gd`): Zeugen, Stufen, Einheiten, Rettung, Feuerwehr, Spielstand, Testmenü |
| `scripts/wanted/wanted_hud.gd` (`WantedHud`) | Sterne, Schild „GESUCHT“, Richtungspfeil |
| `scripts/life/traffic/traffic_emergency.gd` (`TrafficEmergency`) | Dachbalken, Streifen und Schriftzug, ein Licht, Sirene (erzeugter Klang) am Karosseriekörper |
| `scripts/life/traffic/traffic_sim.gd` | `spawn_emergency`, `release_emergency`, `block_here`, `_em_prepass`, Sonderrecht in `_drive`, `_move`, `_try_grant` |
| `scripts/life/traffic/traffic_system.gd` | Schnittstelle: `emergency_dispatch(kind, ziel, opts)`, `emergency_release`, `emergency_block`, `emergency_vehicles` |
| `scripts/patrol.gd` | `begin_search`, `add_officer_at`, Beamte an Sperren (Meta `block`), `keep_fn` |
| `tools/check_wanted.gd` | die Prüfung |

Das System kennt andere Systeme nur über `Events`, Gruppen und `game.systems.get("traffic")` (mit Null-Prüfung). Fehlt der Verkehr, laufen
Zeugen, Stufen und Beamte zu Fuß trotzdem (Teil `lonely`); fehlt `crime`, gibt es keine Verbrechen, das System bleibt ruhig.

`figure_reserve.gd` (Auftrag 56): Vorrat fertig gebauter Beamter, Sanitäter und Feuerwehrleute, damit eine ankommende Streife nicht ruckelt.
`Patrol.add_officer_at` und die Verstärkung holen sich ihre Beamten dort, Heimkehrer gehen zurück. Zahlen: `OFFICER_RESERVE`, `EMS_RESERVE`,
`FIRE_RESERVE`; Beschreibung in `leistung.md`, Teil D.

## Ereignisse

Gesendet: `wanted_level` {level, old}, `wanted_reported` {pos, points}, `wanted_description` {description}, `witness_calling`
{ped}, `witness_aborted` {ped}, `emergency_dispatched` {kind, pos}, `emergency_arrived` {kind, pos}, `ped_revived` {ped}.
Gehört: `crime` {kind: shot/kill/run_over/robbery/car_theft/assault/explosion, pos}, `carjack_police_called`, `vehicle_burning`,
`shop_entered`, `shop_left`, `cheats_collect`, Signale `arrested`, `gave_up` von `GameState`.
Marker: der Streifenwagen meldet sich mit `marker_add` (kind `police`) an, die Karte zeigt ihn.

## Stellwerte (alle in `wanted_balance.gd`, mit Kommentar)

| Wert | Standard | Wirkung |
| --- | --- | --- |
| `WITNESS_RANGE`, `WITNESS_FOV_DEG`, `WITNESS_NEAR` | 30 m, 110 Grad, 3,5 m | wer etwas sieht |
| `WITNESS_CALL_MIN/MAX` | 3 bis 8 s | Dauer bis zur Meldung |
| `WITNESS_MAX`, `WITNESS_PER_CRIME` | 4, 2 | wie viele rufen an |
| `STAR_AT` | 24, 46, 68, 92, 118 | ab diesem Wert gilt Stufe 1 bis 5 |
| `DECAY` | 0,95 / 0,72 / 0,55 / 0,5 / 0,55 je s | wie schnell der Wert ungesehen fällt (Stufe 1 bis 5) |
| `SHOP_DECAY`, `SWAP_DECAY`, `HIDDEN_DECAY` | 4, 2,5, 1,4 | Verstecken (Laden, Fahrzeugwechsel, weit weg) |
| `RECOGNIZE_TIME` | 3 s | Wiedererkennen im neuen Fahrzeug |
| `STAGES` | 15 Zeilen (0 bis 14) | Lagestufen: Obergrenze der Wagen, Sperren, Mannschaftswagen, Beamte, Abstand, Atempause (Abschnitt „Lagestufen“) |
| `CARS_BY_LEVEL`, `CARS_MAX` | 0,1,2,3,4,7 / 9 | nur noch Größtwerte je Stern für Prüfungen, gesteuert wird über `STAGES` |
| `BLOCKS_BY_LEVEL` | 0,0,0,1,2,4 | Größtwerte der Straßensperren je Stern |
| `FIRST_CAR_DELAY`, `CAR_INTERVAL` | 3,5 s, 6 s | Takt der Wagen |
| `OFFICERS_PER_CAR`, `OFFICERS_MAX` | 2, 8 | Beamte (nie mehr als 8 auf der Karte) |
| `CAR_STAY`, `BLOCK_STAY` | 70 s, 180 s | wie lange Wagen und Sperren bleiben |
| `EMS_DELAY_MIN/MAX`, `EMS_MAX`, `EMS_TREAT_TIME` | 6 bis 11 s, 2, 4,5 s | Rettungsdienst |
| `EMS_REMOVE_AFTER` | 22 s | zugedeckte Tote verschwinden |
| `FIRE_DELAY`, `FIRE_TREAT_TIME` | 9 s, 6 s | Feuerwehr |
| `TrafficBalance.EM_SPEED_FACTOR`, `EM_YIELD_AHEAD`, `EM_PULL_LAT` | 1,3, 38 m, 1,25 m | Tempo und Ausweichen im Verkehr |

Ausschalten: `WantedBalance.ENABLED := false` (nichts läuft, die Streife bleibt wie in Auftrag 54), oder einzeln `CARS_ENABLED`,
`EMS_ENABLED`, `FIRE_ENABLED`, `WITNESSES_ENABLED`, `HUD_ENABLED`; auch per `-- --systems=…` ohne `wanted`.

## Bedienen und Testen

Testmenü (Pausenmenü, Gruppe „Fahndung“): Fahndung 0, 1, 3, 5, Streifenwagen rufen, Rettungswagen rufen (macht einen Passanten in der
Nähe schwer verletzt und schickt den Wagen). Prüfung: `godot --headless --path godot --script tools/check_wanted.gd` (Zahlen, kein Bild);
Teile mit `-- --only=lonely|witness|level|cars|ems`. Zusammen mit den anderen: `check_game`, `check_systems`, `check_together`,
`tools/load_all.gd -d`.

## Bekannte Grenzen

- Der Rettungsdienst belebt nur „stay_down“-Passanten, Tote kommen nicht zurück (sie werden zugedeckt und abgeholt, `rettung.md`).
- (Auftrag 65 erledigt: Gefallene Beamte heben die Lage über das Signal `Patrol.officer_down`.)
- Sperren stehen nur an Ausfahrten des Spurnetzes (am Kartenrand), nicht mitten in der Stadt.
- Hubschrauber, Verhör und Gefängnis gibt es hier nicht (Festnahme bleibt im Kern, `GameState.arrest`).

## Strang `police2` (19.12.2026): Polizei stärker, Blaulicht und Sirene am Wagen

**Blaulicht.** `TrafficEmergency.roof_of(model)` misst Dachhöhe, flache Dachfläche (z von vorn nach hinten, halbe Breite), Haubenkante
und Front aus den Eckpunkten des Modells (je Modell einmal, kein geratenes Maß). Der Lichtbalken sitzt mittig auf der flachen Dachfläche
(Kastenwagen im vorderen Drittel), sein Fuß steckt `BAR_SINK` im Dach, die Breite folgt der Dachfläche. Zwei Gehäuse (links blau, rechts
rot bei Polizei, sonst blau), bei Polizei und Rettung zusätzlich zwei **Frontblitzer** im Grill (Höhe aus der Haubenkante). Muster
`FLASH_PATTERN` in Schritten von `FLASH_STEP` (Doppelblitz links, Doppelblitz rechts); ein Licht je Wagen (OmniLight3D, Reichweite
11 m, ohne Schatten) wechselt mit. Ein Wrack blinkt und heult nicht mehr.

**Sirene.** Ein Ton pro Sekunde (440/587 Hz, härtere Oberwellen), als `AudioStreamPlayer3D` am Balken: `SIREN_UNIT` 30 m (bei 100 m rund
-10 dB), `SIREN_RANGE` 170 m, Doppler (`DOPPLER_TRACKING_IDLE_STEP`). Sitzt der Spieler in einem Fahrzeug (`Player.active == false`), ist sie
um `SIREN_DB_CABIN` leiser und auf `SIREN_CUTOFF_CABIN` Hz gedämpft. Sie läuft nur bei `veh.siren` (Einsatzfahrt), ein Start je Einsatz.

**Polizei stärker** (alle Werte mit Kommentar in `wanted_balance.gd` und `crime_balance.gd`):
Streifenwagen je Stufe `[0,0,1,3,4,6]`, Sperren `[0,0,0,1,3,5]`, erster Wagen nach 2 s, danach alle 3,5 s (Wellen), 3 Beamte je Wagen
(höchstens 14), Wagen bleiben 110 s, die Fahndung klingt langsamer ab, ab Stufe 4 schießen sie ohne Warnung. **Umzingeln:** ab Stufe 3
bekommt jeder Wagen reihum einen Zielpunkt im Kreis `SURROUND_RADIUS` um den letzten bekannten Ort (`_surround_target`, feste Reihenfolge,
kein Zufall). **Schutzweste:** `CrimeBalance.OFFICER_HEALTH_FACTOR` 1,8. Treffer: `COP_HIT_NEAR` 0,74, `COP_HIT_FAR` 0,17, Feuerpause 0,85 s,
Reichweite 38 m, Warnzeit 0,9 s, Schaden 13; Verstärkung bis 10 Beamte, 3 pro Welle, nach 3,5 s. Alles zurück auf „wie vorher“ geht über
die alten Zahlen (Git-Verlauf dieser beiden Dateien); `OFFICER_HEALTH_FACTOR := 1.0` und `SURROUND_RADIUS := 0.0` schalten Weste und Umzingeln einzeln ab.

Prüfung: `tools/check_police2.gd` (41 Zahlen: Lampen und Frontblitzer je Modell über Dach bzw. Haubenkante, Blitzmuster, Sirene, Balance).
Nicht gebaut: Rammen und PIT-Manöver, Deckung hinter Autos, Abstand zu Gleisen, Hubschrauber, zivile Verfolger, Sperren an Brücken, neue
Zurufe (es gibt weiter „Waffe runter! Stehen bleiben!“ aus `patrol.gd`).

## Strang `police3` (19.12.2026): Sichtprüfung, Rammen, Deckung, Funkruf

**Sichtprüfung.** `tools/shot_police.gd` (ohne die Stadt, nur Karosserie, Balken und Frontblitzer auf dunklem Boden; `--seiten=vorn,hinten`,
`--modell=`, `--art=`) hat gezeigt: Balken und Frontblitzer sitzen richtig, aber die Seitenstreifen waren mit `hl * 1,7` viel zu lang und
standen an den verjüngten Enden frei in der Luft (Breite aus `DIMS`, nicht aus dem Modell). Jetzt misst `roof_of` die Flanke auf Türhöhe
(`side_x`), der Streifen ist `STRIPE_LENGTH` (1,25) mal halbe Länge lang und sitzt an der Flanke; der Balken ist nicht breiter als der Wagen.
Gesehen sind nur Limousine von vorn und hinten (vor der Korrektur) und von vorn (danach); Kombi und Kastenwagen nur über die Zahlen.

**Sirene.** Im Code geprüft: ein `AudioStreamPlayer3D` je Einsatzwagen als Kind seines Körpers (er fährt mit und verschwindet mit ihm),
Start nur bei Wechsel auf `veh.siren`, Stopp bei Wrack und bei Ende; der Klang ist schon ein Zweiklang (440/587 Hz im Sekundenwechsel),
kein Dauerton. Nie gehört, Lautstärke nur nach den Zahlen (`SIREN_UNIT`, `SIREN_DB`).

**Stärker** (Schalter in `wanted_balance.gd`, je Teil `…_ENABLED`):
- Rammen: ab Stufe `RAM_FROM_LEVEL` (3) gibt ein Streifenwagen, der näher als `RAM_RANGE` am fahrenden Spielerauto ist, ihm einen
  seitlichen Schubs am Heck (`RAM_IMPULSE`) und Schaden über `Vehicle.take_hit(RAM_IMPACT)`; Abklingzeit `RAM_COOLDOWN` je Wagen,
  Ereignis `police_ram`. Kein Zufall.
- Deckung: ab Stufe 3 gehen ausgestiegene Beamte hinter ihren Wagen (`cover_point`, von der Fahndungsstelle abgewandt, Abstand
  `COVER_RAIL_CLEAR` zu den Gleisen der Bahn) und bleiben `COVER_HOLD` Sekunden, dann rücken sie vor. Nur der eigene Wagen dient als
  Deckung.
- Funkruf: ein Schuss oder Tod, den ein Beamter innerhalb `RADIO_RANGE` mitbekommt, startet die nächste Welle nach `RADIO_DELAY` und
  schickt `RADIO_EXTRA_CARS` Wagen mehr, `RADIO_STAY` Sekunden lang.
Nicht belegt: Ob das Rammen im Spiel gut anfühlt (Zahlen sind geschätzt), ob Beamte in Deckung auch zielen (das entscheidet `patrol.gd`).

## Einsatzfahrzeuge (Strang police4, 19.12.2026)

- **Klauen:** Streifenwagen, Rettungswagen und Feuerwehr im Verkehr haben jetzt wie Autos einen Körper zum Übernehmen
  (`traffic_system.gd`, `_make_body` und `hold_vehicle` lassen Einsatzarten zu). Der Schalter `EMERGENCY_THEFT_ENABLED` in
  `wanted_balance.gd` schaltet nur die Folge ab; ein geklauter Einsatzwagen bringt `EMERGENCY_THEFT_POINTS` Fahndungswert
  und eine Meldung (Ereignis `vehicle_entered`, `info.kind`). Im geklauten Wagen gibt es kein Blaulicht (das Spielerauto
  hat keinen Einsatz-Knoten); das ist gewollt, Sirene bleibt aus.
- **Aussteigen:** Die Beamten sitzen beim Halten im Wagen (Mitte) und steigen nacheinander aus (`EXIT_FIRST`, `EXIT_STAGGER`,
  `EXIT_WALK`, `_tick_exits` in `wanted_system.gd`). Der erste ist der Fahrer (Fahrerseite), die nächsten auf der
  Beifahrerseite (`_door_pos`, gerade Nummer links, ungerade rechts). `EXIT_STAGGERED := false` setzt das alte Verhalten
  (alle sofort am Schlag). Das ist nur die Bewegung: eine Tür, die aufschwingt, gibt es noch nicht.
- **Feuerwehr:** Dachleiter als Grundformen (`traffic_emergency.gd`, `_add_ladder`). Das Modell ist weiter der Kastenwagen.
- Prüfung: `tools/check_wanted.gd` wartet, bis alle Beamten draußen sind (`exit_frames`).

## Strang `police5` (19.12.2026): Beamte zu Fuß verhalten sich sinnvoller

Messlauf (ein Durchlauf je Stufe 2 und 4, je 40 s, Abstand/Zustand/Tempo/Sicht/Zielen alle 2 s) und Lesen des Codes.
Behoben, jeweils mit eigenem Schalter in `wanted_balance.gd`:

- **Gleicher Punkt für alle drei Beamten eines Wagens:** `cover_point` nahm nur den globalen `_serial` für den seitlichen
  Versatz, alle drei Beamten landeten auf demselben Deckungspunkt, und das Vorrücken nach der Deckung schickte alle auf
  `last_known`. Jetzt bekommt jeder Beamte den Index `k` (`SPREAD_ENABLED`, `SPREAD_STEP` = 2,2 m, `_advance_point(i)`).
- **Feindliche Beamte laufen auf die Füße des Spielers:** Ohne Sichtlinie gingen sie direkt zum Spieler. Jetzt halten sie
  `KEEP_DISTANCE` (8 m) Abstand und zielen dort, wo sie Sicht haben (`KEEP_DISTANCE_ENABLED`, `patrol.gd` `_keep_point`).
- Prüfpunkt: `tools/check_wanted.gd`, Teil `spread` (läuft bei allen Teilen mit).

Offen (im Messlauf gesehen, nicht behoben): Verstärkung („Wache“) stand bei 212 m vom Ort, ohne sich zu bewegen,
während die Stufe 4 lief; Ursache unklar (vermutlich Navigation am Kartenrand). Aussteigen mit Bild nicht geprüft.

## Strang `verfolgung` (Auftrag 56): Stau, geklaute Einsatzwagen, Mannschaftswagen, Sirenen

**Warum alles stand.** An der Haltelinie wartete die Streife, bis der kreuzende Bogen frei war; der Querverkehr hielt ihn mit dem Heck noch
besetzt und wartete seinerseits auf die Streife (Vorrang für Blaulicht). Beide standen für immer (gemessen mit `check_wanted`: `conflict 132`
gegen `emergency 77`, über 40 s). Dazu hielten Autos und Busse mitten auf der Spur an, statt Platz zu machen. Heute: Eine Streife fährt nach
`EM_PATIENCE` an Stehenden in der Kreuzung vorbei (die Standfläche wird beim Fahren geprüft), und auf eine Streife, die länger als `EM_DEFER_STILL`
steht, wartet niemand mehr. Rettungsgasse, Gegenspur, Gleise, Zurücksetzen und neue Wege: `docs/verkehr.md`, letzter Abschnitt.

| `check_chase` (6 Orte, Sterne 1, 2, 3, 5, je 180 s) | vorher | nachher |
|---|---|---|
| Streifen stehen (Anteil der Fahrzeit) | 68,5 % | 24,1 % |
| längstes Stehen einer Streife | 154 s | 50 s |
| angekommen / losgeschickt | 39 / 119 | 76 / 111 |
| mittlere Zeit bis zur Ankunft | 41 s | 31 s |
| Zivilverkehr steht | 33,4 % | 18,7 % |
| Fahrzeuge herausgenommen, nah / fern | 31 / 186 | 15 / 87 |

- **Einsteigen und hinterher:** Entkommt der Gesuchte (`RESUME_DISTANCE`), laufen die Beamten zum Wagen zurück und fahren weiter; Wagen
  unterwegs bekommen neue Ziele (`RETARGET_*`). Ohne Beamte bleibt der Wagen leer stehen und lässt sich nehmen.
- **Klauen (`traffic_stolen.gd`):** Der Wagen bleibt, was er ist (Lack, Balken, Schrift, Modell). **L** Blaulicht, **K** Sirene, Anzeige über dem
  Tacho; mit Blaulicht macht der Verkehr Platz. Die Besatzung steigt in Dienstkleidung aus (Ereignis `traffic_crew_out`, `claimed`): Beamte
  ziehen, schießen und rufen Verstärkung, mindestens Stufe `POLICE_THEFT_LEVEL`; Feuerwehrleute gehen auf den Dieb los, Sanitäter weichen zurück.
  Bedrohen und Rammen lösen dasselbe aus. Ein geklauter Einsatzwagen steht mit Blaulicht im Spielstand (`docs/spielstaende.md`).
- **Mannschaftswagen (`tools/build_teamvan.py`, Modell `mannschaftswagen`):** ab Stufe 4 (`TEAMS_BY_LEVEL`), fünf Leute mit Helm und Weste, jeder
  zweite mit Schild (`team_kit.gd`), einer nach dem anderen aus der Schiebetür, dann `TEAM_LINE_TIME` lang eine Linie zum Täter hin. Der Vorrat
  `einsatzzug` reicht für einen Zug; ein zweiter bleibt im Wagen, solange der erste draußen ist (kein Neubau im Spiel). Höchstens `TEAM_LIMIT` Beamte.
- **Sirenen (`traffic_sirens.gd`):** drei Stimmen, zusammen gestartet und nie einzeln neu, also ein Takt; zu hören sind die nächsten (0, −8, −13 dB).
  Am Einsatzort nach 2,5 s nur noch Blaulicht, im Stand kurze Töne. Der Klang ist weicher (Energie über 1,2 kHz 1,9 % statt 9,7 %).
- **Sterne** stehen fest oben rechts (`HUD_TOP`); das Geld rückt darunter, Hinweise stehen oben links (`hud.md`).
- **Testmenü:** „Mannschaftswagen rufen“, „Streifenwagen zum Fahren“, „Mannschaftswagen zum Fahren“.
- **Prüfen:** `check_chase` (Dauerlauf und Kreuzungen), `check_emergency` (Sirenen, Klauen, Einsatzzug, Einsteigen, Anzeige); Bilder `shot_chase.gd`.

Grenzen: In engen Straßen mit Gegenverkehr und auf der Bonner Straße stehen Streifen weiter oft (um 50 % bei Stern 3 und 5); sperrt das Auto des
Spielers eine schmale Straße, ist sie wirklich zu. Wie die Sirenen klingen, hat niemand gehört, nur gemessen.

## Lagestufen (Auftrag 65, Themen 6 bis 8)

Der Spieler sieht 1 bis 5 Sterne, dahinter liegen 14 Lagestufen (`WantedBalance.STAGES`, `stage`, `stage_for`). Aus der Stufe folgt alles:

| Sterne | Einsatzwagen höchstens (mit Sperren, Mannschaftswagen und Rettung) | davon Sperren | davon Mannschaftswagen |
|---|---|---|---|
| 1 | 0 bis 1 | 0 | 0 |
| 2 | 1 bis 2 | 0 | 0 |
| 3 | 3 bis 4 | 0 bis 1 | 0 |
| 4 | 5 bis 6 | 2 | 1 |
| 5 | 7 bis 9 | 2 bis 4 | 2 bis 3 |

**Was vorher schieflief (gemessen):** Wagen einer höheren Stufe fuhren erst ab, wenn die neue Stufe gar keine Wagen mehr kannte. Fiel die Lage
von 5 auf 2 Sterne, standen weiter 11 Polizeiwagen da, sogar bei 0 Sternen. Dazu hob die Aufmerksamkeit der Streife jeden gesehenen Schuss sofort auf
3 Sterne, und Sperren, Funkruf und Heimkehrer kamen oben drauf. Umgekehrt belegten tote Beamte die Plätze der Verstärkung und Wagen ohne lebende
Besatzung zählten weiter: Der Nachschub hörte im langen Kampf auf (14 ausgestiegene Beamte in fünf Minuten).

**Wie es jetzt geht**
- **Eine Obergrenze** (`police_budget`): Rettung und Feuerwehr in der Nähe zählen mit, Sperren bekommen höchstens `BLOCK_SHARE` der Plätze. Bis
  4 Sterne kommt nur ein Rettungswagen auf einmal.
- **Sinkt die Lage**, fahren überzählige Wagen einer nach dem anderen ab (`_send_home_surplus`); wer außer Sicht heimfährt, verschwindet (`_vanish_home`).
- **Ersatz in Wellen** (`_tick_waves`): Fehlen Wagen, kommt nach der Atempause der Stufe (`pause`) eine neue Welle, aber nur, wenn sie dich in den letzten
  `WAVE_SEEN` Sekunden gesehen haben. Leere und zerstörte Wagen zählen nicht. Wer entkommt, bekommt keine Welle.
- **Schlimmer wird es** durch Taten (`points`, dazu `floor`: danach mindestens dieser Wert), durch gefallene Beamte (`COP_DOWN_*`), zerstörte Wagen und
  langsam durch die Dauer (`DURATION_RISE`, nie über den eigenen Stern hinaus). Zwei Zeugen derselben Tat machen daraus nicht zwei Taten; wer schon
  anruft und dann den Toten sieht, meldet den Toten.
- **Anfahrt:** Der nächste Wagen nimmt bis zu `DIRECTION_COST` Meter Umweg in Kauf, um nicht aus derselben Richtung zu kommen (`avoid` in `spawn_emergency`).
- **Aufräumen:** höchstens 8 Gefallene und 3 leere Wagen bleiben liegen, die ältesten verschwinden zuerst, nur weit weg und außer Sicht.
- **Karten:** Gefallene Beamte (tot, bewusstlos, niedergeschossen), leere und zerstörte Wagen sind sofort von Minikarte und großer Karte weg, ebenso die
  Marker toter Kunden und Kontakte (`Minimap.shown_officers`, `MapMarkers._is_dead`).
- **Spielstände:** Gespeichert wird weiter nur der Wert, Sterne und Lagestufe folgen daraus. Alte Stände laden mit denselben Sternen.

**Vorher und nachher** (`tools/measure_wanted.gd`, fester Seed, Einsatzwagen bis 120 m mit Rettung):

| Verlauf | vorher | nachher |
|---|---|---|
| Ladendiebstahl | 0 Sterne, 0 Wagen | 1 Stern, 0 Wagen, die Fußstreife sucht |
| ein gesehener Schuss | 3 Sterne, 5 Polizeiwagen | 2 Sterne, 1 bis 2 Polizeiwagen, kurz 3 mit Rettung |
| ein Toter | 5 Sterne, 17 | 3 Sterne, kurz 5 (Polizei 4) |
| ein toter Beamter | 5 Sterne, 16 | 4 Sterne, kurz 7 (Polizei 5) |
| fünf Minuten Kampf | 5 Sterne, 20; 14 Beamte steigen aus | 5 Sterne, 9, für Sekunden 10; 59 steigen aus, 8 Wellen |
| Flucht vor 5 Sternen | 13 | 9, für Sekunden 10; nach gut drei Minuten vorbei |
| Lage sinkt auf 2 Sterne | 13 | 2, kurz 3 mit Rettung |

Prüfung: `check_wanted_stages` (rund eine Minute, mit `--fixed-fps 60`). Bilder: `tools/film_wanted.gd`.
**Grenzen:** Kommt ein Rettungswagen dazu, ist für einige Sekunden ein Wagen mehr da, als die Stufe erlaubt, bis der Überzählige abfährt. In engen Straßen
stehen Streifen weiter lange im Stau (`check_chase` fällt an drei von sechs Orten durch, an denselben auch vor Auftrag 65). Spielgefühl und Klang hat niemand im
laufenden Spiel erlebt.

## Im Bus und in der Bahn (Auftrag 63, Thema 6)

Vorher liefen die Beamten auf den Wagen zu, stellten sich mit Abstand davor und zielten; der Bus stand in der Prüfung 87 s vor 14 Beamten. Kamen sie nah
genug, gab es eine Festnahme durch die Wagenwand. Jetzt führt `scripts/wanted/ride_stop.gd` (Knoten „Fahrgast“, `patrol.cabin`) die Beamten, solange der
Spieler an Bord ist:

- **Sie wissen es**, wenn dich in den letzten 3 s vor dem Einsteigen jemand gesehen hat, wenn ein Beamter dich aus höchstens 8 m durch die Scheibe erkennt
  (1,2 s freier Blick) oder wenn der Wagen vor einer Straßensperre steht. Eine Meldung sagt dir das. Der Bus hält an der nächsten geraden Stelle, die Bahn am
  nächsten Bahnsteig, aber erst, wenn Beamte in der Nähe sind. Die Türen gehen auf, zwei Beamte steigen durch eine Tür ein, die übrigen warten neben den
  Türen. Greifen sie zu, hast du noch gut eine Sekunde; dann führen sie dich hinaus und nehmen dich fest. Durch eine andere Tür kannst du fliehen.
- **Sie wissen es nicht:** Sie suchen dort, wo du zuletzt gesehen wurdest. Wer im Fahrschlauch steht (30 m vor dem Wagen), geht auf den Gehweg. Ein
  Einsatzwagen im Weg sammelt nach 4 s Stillstand seine Leute ein und fährt spätestens nach 12 s weg.
- **Nie endlos:** Steigt 13 s lang niemand ein, fährt der Wagen weiter (nächster Versuch frühestens nach 25 s), höchstens 45 s Halt insgesamt. Ohne Beamte in
  der Nähe haben sie den Wagen nach 60 s verloren.

Durch die Wagenwand gibt es keine Festnahme und keine Schüsse mehr. Beamte im Wagen sind dieselben Figuren; ihre Physik ruht so lange, `ride_stop` setzt sie in
den Koordinaten des Gangs und nimmt sie aus der Gruppe `pedestrians` (sonst bremst der Bus vor den Leuten, die in ihm stehen). Werte: `RIDE_*` in
`wanted_balance.gd`, `RIDE_STOP_ENABLED := false` stellt den alten Stand her. Im Verkehr gibt es dafür `TrafficVeh.stop_order` und `extra_stop` (Halt außer der
Reihe, zählt nicht als Haltestelle). Prüfung: `tools/check_police_bus.gd` (`--nur=unwissend,imweg,sperre,bus,flucht,bahn,bahnflucht,allein`), Bilder
`tools/film_police_bus.gd`.

**Linie des Einsatzzugs:** Sie stand manchmal krumm (`check_emergency` schwankte). Ursachen: ein Passant auf dem Platz oder Auslagen vor einem Laden, die nicht im
Wegenetz stehen; der Beamte wartete daneben. Jetzt weicht die Linie versperrten Stellen aus (`TEAM_LINE_FREE`), der Erste geht auf den hintersten Platz, Passanten
werden weggeschickt, und wer trotzdem hängt, bleibt dort stehen. `tools/measure_line.gd` misst das an 200 Orten der Karte.

## Linie des Einsatzzugs: wie sie sich aufstellt (24.12.2026)

- Von der Schiebetür geht es um Heck oder Bug des Wagens herum (`_around_van`, Marke `line_via`), nicht mehr mitten hindurch.
- Die Platzwahl (`_free_line`) nimmt am liebsten eine Lage, zu der jeder von der Tür aus gerade hinkommt, also nicht zwischen Kaffeehaustischen.
- Endet die Verfolgung (sie sehen ihn nicht mehr), stellt sich die Linie trotzdem fertig auf und hält ihre Plätze (`_tick_line`, `Patrol.hold_line`).
- `check_emergency` lädt auch `obstacles`: Ohne dieses System kennen die Leute keine Mülleimer und bleiben daran hängen, im Spiel ist es immer an.

## Wieder einsteigen: wer an der Tür steht, ist drin (24.12.2026)

Parkt der Wagen am Bordstein, liegt der nächste begehbare Punkt vor der Tür manchmal etwas weiter weg als `BOARD_REACH`. Ein Beamter, der dort schon
stand, galt nie als eingestiegen, und alle warteten `BOARD_TIME` lang auf ihn. Jetzt zählt auch, wer bis auf `BOARD_AT_DOOR` an diesem Punkt steht
(`_tick_boarding`). `check_emergency` misst die Dauer (gewöhnlich 3 bis 8 s, vorher oft 17 s).
