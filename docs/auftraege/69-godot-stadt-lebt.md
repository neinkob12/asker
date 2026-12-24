# Auftrag 69 (Godot): Die Stadt lebt, fünf Sessions für Kleinigkeiten (24.12.2026)

*„Kleinigkeiten beim Spielerlebnis, die man einfach nicht berücksichtigt … dass man mehr das Gefühl hat, dass die Stadt wirklich lebt … was kann man werfen, was nicht, wo kann man
gegenfahren, wie reagiert das, Markisen werden ausgefahren, eingefahren … Detailgrad brauche ich ganz, ganz viel auf der gesamten Map.“* Maßstab ist GTA 6.

Gilt für die **ganze Karte**, nicht nur für den Platz. Läuft neben Auftrag 68 (Grafik am Platz).

## Der Leitgedanke

Eine Stadt lebt, wenn drei Dinge stimmen: Sie tut etwas **ohne** den Spieler (Abläufe über den Tag), sie **antwortet** auf ihn (jedes Ding hat eine Reaktion), und sie **merkt sich** etwas
(was kaputt ist, bleibt eine Weile kaputt, und jemand räumt es weg). Lieber zwanzig Dinge, die sich richtig verhalten, als hundert, die nur dastehen.

**Es gibt schon viel. Zuerst nachsehen, dann bauen, nie doppelt:** `docs/kleinleben.md`, `details.md`, `gefuehl.md`, `leben.md`, `hindernisse.md`, `kontakt.md`, `aktionen.md`, `verkehr.md`, `zusammenspiel.md`.
Fertig sind zum Beispiel brechende Scheiben, Hydranten-Fontäne, knickende Laternen und Schilder, Tauben, Regenschirme, Straßenmusiker, eine Tüte im Wind, Tragen und Werfen in vier Gewichtsklassen.

## Wem was gehört

Jede Session hat ein eigenes System, in `main.gd` schon eingetragen (fehlt die Datei, wird es übersprungen), einen Ordner `scripts/<system>/`, Dateien unter `assets/<system>/`, eine Beschreibung
`godot/docs/<system>.md` und eine Prüfung `tools/check_<system>.gd`. Abschalten: `-- --<system>=0`.

| Session | Zweig | System | Thema |
|---|---|---|---|
| E „Häuser und Läden“ | `claude/f69-hausleben` | `hausleben` | Fronten und Fenster haben einen Tag |
| F „Lose Dinge“ | `claude/f69-loses` | `loses` | Papier, Wind, Werfen, Treten, Rollen |
| G „Gegenfahren“ | `claude/f69-anprall` | `anprall` | Alles, was ein Fahrzeug treffen kann, antwortet |
| H „Leute und Tiere“ | `claude/f69-alltag` | `alltag` | Was Menschen und Tiere nebenbei tun |
| I „Stadtbetrieb“ | `claude/f69-betrieb` | `betrieb` | Technik, Dienste, Verkehrskleinkram, Himmel, Klang |

### E „Häuser und Läden“
Markisen fahren aus und ein (morgens mit der Öffnung, bei Sonne; ein bei Regen, Sturm und Ladenschluss), sichtbar gekurbelt oder elektrisch, der Stoff hängt und flattert; wer drunter steht, bleibt trocken.
Rollgitter und Rollläden gehen hoch und runter, Auslagen, Aufsteller, Stühle und Schirme werden morgens hinaus- und abends hineingetragen, Verkäufer drehen das Schild, putzen Scheiben, fegen vor der Tür.
Fenster: Licht nach Tageszeit und Zimmer, Fernsehflackern, jemand schaut heraus oder lüftet, Vorhang geht zu, Raucher und Wäsche auf Balkonen, Blumen werden gegossen, Rollläden abends. Klimageräte und Lüfter
drehen, Leuchtreklame flackert oder hat einen toten Buchstaben, Haustüren gehen auf, wenn jemand kommt. Reaktion: Schüsse und Krach löschen Licht oder holen Leute ans Fenster; Klopfen, Klingeln, Steine an Scheiben.

### F „Lose Dinge“
Flyer, Zeitungen, Kassenbons, Becher, Laub: vom Wind, vom Sog vorbeifahrender Autos und der Bahn, von Explosionen und Läufern bewegt; bleiben an Zäunen, Reifen und Scheiben hängen, werden nass schwer und kleben.
Flyerverteiler am Platz (nehmen, ablehnen, wegwerfen; Kunden werfen sie ein paar Meter weiter weg). Plakate abreißen, Laub- und Kartonhaufen durchlaufen und durchfahren. Dosen, Bälle und Flaschen treten: Sie rollen, klingen und
folgen dem Gefälle. **Werfen:** eine vollständige Liste, was man nehmen, werfen, nur schieben oder gar nicht bewegen kann, je Ding mit Masse, Klang je Untergrund, Bruch und Wirkung (Glas splittert, Farbe spritzt, Obst platzt,
Ei klebt, Müllsack reißt auf, Bier schäumt). Abpraller nach Material. Getroffene Leute, Autos, Scheiben und Tiere antworten. Was der Spieler liegen lässt, bleibt eine Weile liegen.

### G „Gegenfahren“
Zuerst eine **Bestandsaufnahme als Tabelle** (`docs/anprall.md`): jedes Ding der Welt gegen zu Fuß, Rad, Auto langsam, Auto schnell, Bus und Bahn, Schuss, Explosion. Eine Prüfung, die rot wird, sobald ein Ding keine Zeile hat.
Dann die Lücken: Zäune, Hecken, Mauern (Putz bröckelt, Loch in Ziegeln als Bild), Poller, die sich biegen, Bänke, Fahrradbügel, Wartehäuschen aus Glas, Schaltkasten (Straßenzug wird dunkel), Glascontainer, Parkautomat (Münzen),
Fahrkartenautomat, Bauzaun, Garagentor, Rollgitter, Markisengestänge, Ladenfront mit Regalen dahinter, Baum (Laub und Äste fallen, dünne Stämme brechen), Schirme, Stromkästen, Mülltonnenhäuschen, Straßenbahnmast. Echtes Festes bleibt fest,
aber mit Spuren: Kratzer, Lack, Staub, Funken, Klang. Danach räumt jemand auf: Absperrband, Hütchen, Arbeiter, am nächsten Tag geflickt. Parkende Autos: Alarmanlage, Warnblinker, Besitzer kommt gelaufen.

### H „Leute und Tiere“
Leute haben Dinge und Gründe: Einkaufstüten, Kaffee, Hund an der Leine, Rollkoffer, Rucksack, Blumen, Schlüssel suchen, Schuh binden, auf die Uhr sehen, der Bahn hinterherlaufen, am Automaten stehen, Fotos vom Tor, Streit und Umarmung, Anstehen
am Büdchen, Dönerpapier wegwerfen, Eis, Kopfhörer und wippen, niesen. Rempeln: Einkauf fällt herunter, Orangen rollen, Handy zerbricht, manche schimpfen, manche helfen aufheben. Wetter, Dreck, Blut am Spieler, Waffe, Hupen und Krach
haben je eine Reaktion. Zeitungsleser, Schachspieler, Jogger, Obdachlose mit Würde, Betrunkene am Karneval. Tiere: Hunde (schnüffeln, bellen, Bein heben), Katzen auf Mauern, Ratten nachts am Müll, Spatzen am Café, Möwen am Rhein.
Tiere fliehen und werden nicht gequält. **Keine Kinder als Figuren** (Waffen im Spiel). Aussehen der Leute gehört Auftrag 68 B: hier nur Dinge in den Händen, Verhalten und Bewegung.

### I „Stadtbetrieb“
Müllabfuhr (Tonnen stehen am Morgen draußen, Wagen kommt, Männer laden), Kehrmaschine, Paketbote in zweiter Reihe, Lieferwagen mit Hebebühne, Politesse mit Knöllchen, Abschleppwagen, Baustelle mit Bagger und Baulampen, Laternen gehen
nacheinander an, eine flackert. Autos: einparken, ausparken, Türen und Kofferraum, Blinker, Lichthupe, Musik hinter Scheiben, Falschparker, stotternder Motor, Taxi mit Licht. Bahn: Funken an der Oberleitung nachts und bei Nässe, Vibrieren am Gleis,
Tauben fliegen auf. Dampf aus Gullys und Küchenlüftern, Kellerfenster mit Licht, Pfützen nach dem Regen trocknen ab. Himmel: Flugzeuge mit Kondensstreifen, Vogelschwärme, ferner Hubschrauber, Schiffshörner. Klang: Hall in Durchfahrten, dumpfe Musik vor
Kneipen, Glocken, ferne Sirenen, Stimmen aus Fenstern, Schritte je Untergrund und Nässe. Feste und Zeiten: Sonntag ist leer, Freitagabend voll, Spieltag mit Schals (erfundene Farben), Karneval nur als Datenzeile vorbereiten.

## Regeln für alle fünf

- **Zuerst lesen:** `CLAUDE.md` (Godot-Teile), `docs/leistung.md`, die Beschreibungen des eigenen Themas, dieser Plan. Danach selbst weiterdenken: **mindestens zehn eigene Ideen**, die hier nicht stehen, und die besten bauen.
- **Tiefe vor Menge:** Jedes Ding hat Bewegung, Klang, Reaktion und ein Danach. Als Daten bauen (eine Zeile je Ding), damit später Neues leicht dazukommt.
- **Grenze zu Auftrag 68** (läuft gleichzeitig): nicht ändern `person_model.gd`, `person.gdshader`, `greenery.gd`, `car_models.gd`, `day_night.gd`, `graphics_level.gd`, `mats.gd`, Shader von Boden, Fassade, Front, Lack und Glas, `scripts/platz/`.
  Braucht E bewegliche Teile an Ladenfronten, stehen sie als eigene Knoten daneben, das feste Teil wird über **einen** kleinen Haken ausgeblendet. Untereinander nur über `Events` reden, neue Ereignisse in der eigenen Beschreibung nennen.
- **Modelle** echt statt kantig (Oberfläche mit Textur, runde Kanten), sie stehen neben dem neuen Platz. Nur CC0 oder CC BY, Quelle in `assets/LIZENZ.md` und `credits.gd`. Namen und Marken erfunden, keine echten Personen, Vereine oder Logos.
- **Leistung:** je System höchstens 0,4 ms Rechenzeit je Bild im Mittel und keine Spitze über 2 ms, 60 Zeichenaufrufe und 150.000 Dreiecke im Blick, 60 MB neue Dateien. Nur in der Nähe des Spielers leben lassen, ferne Dinge nach Uhrzeit ausrechnen statt mitlaufen
  zu lassen. Obergrenzen für alles, was entsteht. `perf_stress.gd` vorher und nachher. Laden im Hintergrund nur mit `PoolWait.add`. Die Welt (`placement.json`, `assets/world/`) baut niemand neu.
- **Physik:** Jolt, Ebenen aus `kontakt.md`; leichte Dinge halten nie ein Auto auf. Neues auf dem Gehweg bei `WalkBlocks` anmelden, sonst laufen Leute hinein.
- **Neues Spiel, Laden, Spielstand:** alles räumt sich ab, nur Wichtiges wird gespeichert. Neues ins Testmenü (`cheats_collect`), damit der Spieler es sofort ansehen kann. Tasten nur über `Controls.add_key`.
- **Ansehen:** Godot 4.8 von GitHub, einmal `--import`, Bilder mit Software-Vulkan (Kopf von `tools/shot_grafik.gd`; `GALLIVM_PERF=nopt` hilft), Bewegung als Bildfolge ohne Stadt. Immer nur **ein** Bildlauf zugleich, lange im Hintergrund.
- **Prüfungen:** `load_all -d`, die eigene, `check_systems`, `check_together`, `check_contacts`, `check_scenarios.sh`. Höchstens zwei Subagents.
- **Sichern:** nach jedem fertigen Stück committen und pushen. Ein halbes Thema ist besser fertig als ein ganzes angefangen.
- **Fertig:** Draft-PR gegen `claude/dazzling-clarke-irk87b`, **nicht selbst mergen**, `CLAUDE.md` und diesen Plan nicht ändern. Meldung an die Hauptsession: die Liste „Das kann man jetzt erleben, und so findet man es“, was offen ist, was nur im Bild oder gar nicht gesehen wurde.

## Stand (24.12.2026)

Alle fünf Systeme samt Nacharbeiten sind im Sammelzweig zusammengeführt. Die Tabelle unten stammt von vor den Nacharbeiten (`betrieb` und `hausleben` kosten seitdem weniger).

Rechenzeit des Hauptfadens (`perf_stress.gd`, ohne Grafik, langsamer Cloud-Rechner, Mittel aus zwei Paaren; `aus` = alle fünf Systeme mit `=0`):

| Lage | aus | an | mehr |
|---|---|---|---|
| ruhig am Platz | 18,3 ms | 22,2 ms | 3,9 ms (21 %) |
| Severinstraße unter Leuten | 26,2 ms | 29,5 ms | 3,3 ms (13 %) |
| Unfall in der Menge | 24,4 ms | 27,1 ms | 2,7 ms (11 %) |

Die Läufe streuen um rund 2 ms. Die Summe ist größer als die Einzelwerte der Systeme (zusammen rund 1,2 ms): Es sind auch mehr Leute unterwegs. Eine Bildrate auf echter Hardware hat niemand gemessen.

Schlussprüfung auf dem gemeinsamen Stand: `load_all`, `check_systems`, `check_together`, `check_betrieb`, `check_scenarios`, `check_loses`, `check_anprall`, `check_hausleben`, `check_platz`, `check_contacts`, `check_rescue`,
`check_crossing`, `check_driving`, `check_figures` ohne Fehler. `check_alltag` 54 von 55.

Offen:
- `check_alltag`, „er läuft auf dem Boden“ (Hund): einmal 0,67 m Höhenunterschied zum Menschen im vollen Lauf, einzeln dreimal grün. Vermutung: Bahnsteigkante, nicht nachgewiesen.
- `check_traffic`: 1,7 statt 1,5 ms je Bild, schon vor diesem Auftrag über der Grenze.
- `check_scenarios` blieb bei Session I einmal hängen (Autoraub), danach neun Läufe und die Schlussprüfung ohne Hänger, Ursache unbekannt.
- `hausleben` an belebten Ladenstraßen bis 1,6 ms. Regler: `BEW_BY_HOUR`, `HELP_EVERY`, `DOOR_EVERY`. Erst nach einer Messung auf echter Hardware entscheiden.
- Bildrate, Bewegung und Klang hat niemand geprüft.
