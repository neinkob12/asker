# Gegenfahren: Wo kann man gegenfahren, wo nicht, und wie reagiert das?

Auftrag 69, System `anprall` (`scripts/anprall/`). Alles, was in der Stadt steht, antwortet auf einen Stoß, und nichts davon bleibt danach einfach liegen: Ein Trupp
sperrt ab, am nächsten Morgen ist es geflickt. Die Tabelle entsteht aus den Daten (`anprall_table.gd`); `check_anprall` wird rot, sobald irgendein Ding der Welt keine Zeile
hat oder die Tabelle veraltet ist.

## Tabelle

<!-- Tabelle Anfang, aus check_anprall -- --schreiben -->
| Ding | zu Fuß | Rad, Roller | Auto langsam | Auto schnell | Bus, Bahn | Schuss | Explosion |
|---|---|---|---|---|---|---|---|
| Laterne | fest | Sturz | Delle, neigt sich | knickt ab 23, reißt ab 50 km/h | wie Auto, Licht geht aus | Lampe lässt sich ausschießen | verbiegt, nah reißt er ab |
| Schild eckig, Schild rund, Schild dreieckig, Straßenschild | fest | Sturz | Delle, neigt sich | knickt ab 6, reißt ab 54 km/h | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Briefkasten | fest | Sturz | Delle, neigt sich | knickt ab 18, reißt ab 43 km/h, Briefe fliegen | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Hydrant | fest | Sturz | Delle, neigt sich | reißt ab 27 km/h ab, Fontäne | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Poller | fest | Sturz | Delle, neigt sich | legt sich um ab 25, reißt ab 54 km/h; die Reihe vor dem Tor hält immer | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Fahrradbügel | fest | Sturz | Delle, neigt sich | legt sich um ab 16, reißt ab 47 km/h | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Bank, Gitterbank, Gitterbank rot | hinsetzen | Sturz | Schramme | reißt ab 22 km/h aus dem Boden und fliegt mit | wie Auto | Loch | nah reißt es ab |
| Parkautomat | fest | Sturz | Delle, neigt sich | knickt ab 20, reißt ab 40 km/h, Münzen rollen | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Schaltkasten | fest | Sturz | Schramme | reißt ab 29 km/h ab, die Straße wird dunkel | wie Auto | Loch | nah reißt es ab |
| Pflanzkasten | fest | Sturz | Schramme | kippt ab 13 km/h und rutscht mit, Erde und Grün fliegen | wie Auto | Loch | nah reißt es ab |
| Glascontainer | fest | Sturz | Schramme | kippt ab 22 km/h, Scherben und Flaschen | wie Auto | Loch | nah reißt es ab |
| Litfaßsäule, Hauswand, Mauer, Sockel, Torturm | fest | Sturz | Kratzer und Lack | Putz platzt ab, ab 40 km/h liegen Ziegel frei | Bus wie Auto | Loch, Staub | bleibt |
| Kanaldeckel | darüber | darüber | darüber | darüber, klappert | darüber | Loch | bleibt |
| Mülltonne, Stuhl, Tisch, Kübel, Kübel groß, Hütchen, Aufsteller, Getränkekiste | lässt sich schieben | wird umgestoßen | wird weggeschoben | fliegt weg, geht kaputt | wird überrollt | Stoß, Loch | fliegt weg |
| Mülleimer | fest | Sturz | Delle, neigt sich | knickt ab 6, reißt ab 40 km/h | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Mülleimer im Park | fest | Sturz | Delle, neigt sich | knickt ab 8, reißt ab 36 km/h | wie Auto | Loch, Funken | verbiegt, nah reißt er ab |
| Obstkiste, Klapptafel, Kleiderständer, Sockenständer, Zeitungsständer, Blumenstand, Wühltisch, Kartonstapel, Obststand, Kistenstapel, Sonnenschirm, Müllsäcke, Kartons, Bistrotisch, Zeitungskasten, Obstkisten, Getränkekisten | wird angestoßen | fällt um | wird überrollt | zersplittert, Ware rollt | wird überrollt | Loch | fliegt weg |
| Flasche | lässt sich schieben | wird umgestoßen | wird weggeschoben | zerbricht | wird überrollt | zerspringt | fliegt weg |
| Fahrrad am Bügel, Fahrrad, E-Roller, E-Bike, Moped, Motorrad, Fahrrad schwarz, Fahrrad blau, Fahrrad grün, Fahrrad ocker, Mietrad, E-Roller am Straßenrand | aufheben, aufsteigen | Sturz, fällt um | fällt um | wird Schrott und überrollt | wird überrollt | Loch, Reifen platt | brennt oder fliegt |
| Rollgitter, Garagentor, Bauzaun am Kartenrand, Lampe am Bahnsteig, Wartehäuschen, Gestell | fest | Sturz | Kratzer und Lack | Delle | Bus wie Auto | Loch, Funken | bleibt |
| Schaufenster | fest, einschlagen geht | Sturz | bleibt ganz | zerspringt, Ware fliegt heraus | zerspringt | bricht | zerspringt |
| Hausfenster | fest, einschlagen geht | Sturz | bleibt ganz | zerspringt | zerspringt | bricht | zerspringt |
| Bahnsteig | Stufen und Rampen | Sturz | Kratzer und Lack | Putz platzt ab, ab 40 km/h liegen Ziegel frei | Bus wie Auto | Loch, Staub | bleibt |
| Bordstein | Stufe | holpert | holpert | Stoß in die Federn | fährt nicht darüber | Loch | bleibt |
| Rhein | Geländer hält, man kann hinüberklettern und schwimmen | Geländer hält | Geländer hält | bricht ab 14 km/h durchs Geländer, treibt und versinkt | Bus wie Auto | spritzt | nichts |
| Oberleitungsmast | fest | Sturz | Kratzer und Lack | hält, Delle im Auto, Funken | Bus wie Auto | Loch, Funken | bleibt |
| Wartehäuschen, Scheibe | fest, einschlagen geht | Sturz | zerspringt | zerspringt, Krümel bleiben liegen | zerspringt | bricht | zerspringt |
| Baum | fest | Sturz | Krone schwankt, Laub fällt | Äste brechen, Rinde ist ab | wie Auto | Loch im Holz | schwankt, Laub fällt |
| Junger Baum (unter 6,8 m) | fest | Sturz | Krone schwankt, Laub fällt | Stamm bricht ab 31 km/h und fällt um | wie Auto | Loch im Holz | schwankt, Laub fällt |
| Busch, Hecke | hindurch, raschelt | hindurch | wird plattgedrückt, bremst weich | Blätter fliegen, bleibt niedriger | nicht erreichbar | nichts | nichts |
| Efeu | die Wand dahinter hält | die Wand dahinter hält | die Wand dahinter hält | die Wand dahinter hält | nicht erreichbar | Loch in der Wand | nichts |
| Parkendes Auto | einsteigen | Sturz | Alarm, Warnblinker, der Besitzer kommt | rutscht weg, Delle, Alarm | Bus wie Auto | Loch, Scheiben brechen, Alarm | Alarm in der ganzen Straße |
| Auto im Verkehr | wird umgefahren | Sturz | Delle, Hupen | Totalschaden | Schaden | Loch, Fahrer flieht | brennt |
| Stadtbahn | wird umgefahren | Sturz | Schaden, Bahn hält | Schaden, Bahn hält | hält an | Scheibe bricht | Scheiben brechen |
| Mensch | Rempeln | Sturz | stolpert, fällt | wird weggeschleudert | wird weggeschleudert | Treffer | wird weggeschleudert |
| Papiercontainer, Müllcontainer, Container grün, Container voll, Tonne zu, Tonne voll, Stuhlstapel, Schirm zu, Absperrung, Sofa, Matratze, Regal, Einkaufswagen, Tafel | fest | Sturz | kippt um | fliegt weg, Inhalt fällt heraus | wird überrollt | Loch | fliegt weg |
| Stromkasten | fest | Sturz | kippt um | reißt ab, Funken | wird überrollt | Loch | fliegt weg |
| mat, bell, number_a, number_b, number_c, cellar, vent, poster_a, poster_b, poster_c, sign_a, sign_b, sign_c, wallbox | nur Bild an der Wand | die Wand dahinter hält | die Wand dahinter hält | die Wand dahinter hält | nicht erreichbar | Loch | bleibt |
<!-- Tabelle Ende -->

## Wie es gebaut ist

`AnprallSystem` lädt die Teile aus `AnprallBalance.PARTS`; jeder darf fehlen (`-- --anprall=0` alles aus, `-- --anprall=walls,trees` nur diese). Zeit je Teil steht in `cost` und `peak`.

| Teil | Datei | Was |
|---|---|---|
| walls | `walls.gd` | liest die Berührungen, die die Physik für jedes `Vehicle` meldet; Bilder an der Wand, Lack in Autofarbe, Staub, Funken, Schleifton |
| trees | `trees.gd` | Krone schwankt (Lage im MultiMesh), Laub, Äste, Rinde; Stämme unter 6,8 m brechen ab 31 km/h und fallen, wer darunter steht, geht zu Boden |
| bushes | `bushes.gd` | Hecken und Büsche liegen platt und richten sich in 14 s wieder auf 80 % auf |
| alarm | `car_alarm.gd` | Alarm (drei Klänge), Warnblinker, Besitzer aus der nächsten Haustür, umgeschobene Autos |
| shelter | `shelter_glass.gd` | jede Scheibe der Wartehäuschen einzeln, zu Fuß fest |
| street | `street_hits.gd` | Münzen, Stromausfall, Bankplätze, Scherben, Erde; Explosionen auf alles im Umkreis; Ware aus der Ladenfront |
| crew | `repair_crew.gd` | Hütchen, Flatterband, Arbeiter, Reparatur am nächsten Morgen um sieben |

Was im Boden steckt (Poller, Bügel, Bank, Automat, Kasten, Glascontainer, Pflanzkasten), sind Zeilen in `ObstaclesBalance.BREAK` und laufen über `ObstaclePoles`. Neu dort:
`posts` (mehrere Füße), `whole` (geht als Ganzes mit), `lean` und `give` (wie schief, wie leicht), `tone` (Klang) und `hold` je Mast (die Pollerreihe vor dem Tor hält immer).
Bilder und Klänge kommen aus `tools/build_anprall.py` (selbst gerechnet), danach `--import`.

**Ein neues Ding:** Zeile in `ROWS` (oder `STANDS`, `TWO`), wenn es nachgibt dazu in `BREAK`, dann `check_anprall -- --nur=tabelle --schreiben`.

## Ereignisse für andere Systeme

- `anprall {kind, pos, dir, speed, by}`: etwas ist getroffen worden (`wall`, `tree`, `tree_thin`, `bush`, `parked_car`, `shelter_glass` oder die Art des Mastes). Bewegliche
  Markisen (System `hausleben`) hören darauf und reagieren selbst.
- `stromausfall {pos, radius}`: ein Schaltkasten ist weg. Wer Licht in Fenstern oder Reklame steuert, kann es im Umkreis ausschalten.
- Ein eigener Schaden, den der Trupp flicken soll: `game.systems.get("anprall").report(art, ort, callable)`.

## Eigene Ideen (nicht im Plan)

Gebaut: 1. Lackspur in der Farbe des Autos. 2. Frischer, hellerer Putzfleck am nächsten Tag. 3. Junger Baum an drei Pfählen, wo einer umgefahren wurde. 4. Nach einer Explosion heulen die
Alarmanlagen der ganzen Straße. 5. Der Besitzer kommt angerannt, schaltet mit zweimal Piep ab und zeigt dich an, wenn du noch danebenstehst. 6. Rund 13 € Kleingeld rollen aus dem
Parkautomaten. 7. Flatterband reißt, wenn man durchläuft, und die Arbeiter schimpfen. 8. Der fallende Baum wirft Leute um, die darunter stehen. 9. Vögel fliegen auf. 10. Hart getroffene
Parker rutschen wirklich weg und sind danach fahrbare Autos. 11. Auf eine abgerissene Bank setzt sich niemand mehr. 12. Hecken bremsen weich statt gar nicht.

Offen: Rammschutz aus Beton vor Läden, die zweimal getroffen wurden; ein Zettel vom Besitzer unter dem Wischer; ein Schild „Vorsicht, frisch gestrichen“; Nachbarn am Fenster (gehört zu `hausleben`).

## Ausprobieren

Testmenü, Gruppe „Gegenfahren“: Baum fällen, Alarm auslösen, Explosion, absperren, alles flicken. Prüfung `check_anprall` (`--nur=wand,baum,auto,strasse,scheibe,trupp`), Bilder `shot_anprall.gd`.
Schäden stehen nicht im Spielstand: Nach dem Laden ist die Stadt heil. Nur weggeschobene Autos bleiben, wo sie sind, sie sind ja echte Fahrzeuge.

## Offen und ehrlich

- Rollgitter, Garagentor, Bauzaun, Oberleitungsmast und das Gestell der Wartehäuschen bekommen nur Spuren, sie verbiegen sich nicht. Gartenzäune und ein eigenes Markisengestänge gibt es als Ding nicht.
- Der umkippende Glascontainer ist gemessen, aber nicht als Bild gesehen (vor ihm steht eine Pollerreihe). Der fallende Baum und die Arbeiter sind nur als Standbild gesehen, nicht in Bewegung.
- Ware, die beim Anprall aus der Ladenfront fliegt, Vögel, Schimpfen der Arbeiter und Leute unter dem fallenden Baum haben keine eigene Prüfung.
- Klänge hat niemand gehört, eine Bildrate auf einer echten Grafikkarte hat niemand gemessen.
