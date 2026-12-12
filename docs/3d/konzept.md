# Köln Tycoon 3D (Arbeitstitel) – Konzept

Stand: 12.12.2026, nach der Fragerunde mit 30 Fragen (Pop-ups in der Session). Es gibt noch kein Spiel, nur das
Stil-Labor (Abschnitt „Design-Phase“). Dieses Dokument ist die Referenz für den 3D-Ableger. Das 2D-Spiel bleibt, wie es
ist, und steht weiter in [`docs/konzept.md`](../konzept.md). Wer eine Entscheidung ändert, ändert sie hier.

## Die Idee

Wunsch des Spielers vom 12.12.2026 (sinngemäß):

> Das Spiel als 3D-Spiel in Ego-Sicht. Man organisiert nicht mehr nur, sondern läuft wie eine echte Person herum, macht
> seine Abchecks selbst und sieht die Leute wirklich. Alles im Low-Poly-Stil, gut aussehend, aber so, dass es nicht
> laggt und machbar bleibt. Optimiert für den PC im Browser, nicht für iPad oder Handy. Vor der Umsetzung klären wir
> das Design und schauen uns an, wie es in Low Poly gut aussehen kann.

## Eckpfeiler

| Thema | Entscheidung |
| --- | --- |
| Verhältnis zum 2D-Spiel | Eigenes Spiel im selben Repo mit eigenem Einstieg, eigenen Regeln und eigenen Spielständen. Es übernimmt die Welt: Figuren, Veedel, Spots, Waren, Texte, Stimmen. |
| Schwerpunkt | Straße zuerst, Boss später. Am Anfang macht man alles selbst, später kommen Leute und mehr Organisation übers Handy dazu. Selbst rausgehen kann man immer. |
| Erste Fassung | Ein Kiez, richtig dicht: rund 600 × 600 m mit zwei bis drei Spots, eigener Bude, Büdchen und Lieferant. |
| Bogen | Köln, Kiez für Kiez, bis zum Boss von Köln. Andere Städte erst, wenn Köln in 3D richtig gut ist. |
| Köln | Echte Straßen und Gebäude-Grundrisse aus Kartendaten, die Häuser baut ein Low-Poly-Baukasten. Man erkennt die Ecke wieder, nicht jedes Haus muss stimmen. |
| Start-Kiez | Chlodwigplatz und Südstadt (Severinstorburg, Severinstraße, Bonner Straße, Merowingerstraße, Ringe). |
| Fortbewegung | Zu Fuß mit Sprint. Fahrzeuge kauft man sich nach und nach beim Händler: erst Fahrrad oder E-Roller, dann Moped, dann ein richtiges Auto. Sportwagen gibt es, sie sind extrem teuer wie im echten Leben. |
| Innenräume | Eigene Bude (Versteck, Waage, Bett), Büdchen, Kneipe oder Club, Lager und Hinterhof. |
| Der Abcheck | Treffen, reden, übergeben: Der Kunde schreibt, man geht zum Treffpunkt, spricht ihn an, kurzer Wortwechsel (Menge, Preis, vielleicht feilschen), dann die Übergabe von Hand zu Hand. Ort und Zeitpunkt entscheiden über das Risiko. |
| Kunden | Handy-Anfragen mit Treffpunkt, feste Spots, an denen Kunden sichtbar kommen, Passanten ansprechen (kann abblitzen), Stammkunden mit Namen. |
| Ware | Kurze Handgriffe in der Bude: abwiegen und eintüten, ein paar Sekunden pro Portion. Später übernimmt das jemand. |
| Lieferant | Bestellen per Handy, die Übergabe ist echt: Treffpunkt oder Versteck zum Abholen. Größere Mengen später per Lieferung ins Lager. |
| Polizei | Streifen zu Fuß und im Wagen, die einen sehen. Wer bei einer Übergabe gesehen wird, wird kontrolliert, durchsucht oder haut ab. Keine Zivis. |
| Gangs und Gewalt | Gangs mit sichtbaren Revieren und Leuten an ihren Ecken. Gekämpft wird nur mit Fäusten (Schlägereien), keine Waffen. |
| Scheitern | Verlust statt Game Over: Erwischt heißt Ware und Bargeld weg und eine Nacht auf der Wache; verprügelt heißt mit leeren Taschen aufwachen. Es geht immer weiter. |
| Handy | Das Spiel-Handy aus dem 2D-Spiel, in 3D in der Hand. Die Welt läuft weiter, während man draufschaut. |
| Aufstieg | Läufer, die man sieht: Sie stehen wirklich an den Spots, man bringt Ware vorbei und holt Geld ab. Leutnants und mehr später wie im 2D-Spiel. |
| Zeit | Ein Spieltag dauert 24 Minuten (eine Spielminute pro Sekunde). Schlafen spult vor. Voller Lauf aus Tag, Dämmerung, Nacht und Wetter. |
| Figuren | Stilisierte Menschen mit normalen Proportionen, kantigen Flächen und einfachen Gesichtern. Frisur, Bart, Jacke und Kette kommen aus dem Look-System, damit Peter oder Toni aussehen wie auf ihrem Porträt. |
| Modelle und Bewegungen | Noch offen: Im Stil-Labor stehen eine im Code gebaute Figur und eine freie Fertig-Figur nebeneinander, entschieden wird nach Augenschein. |
| Stimmen | Wichtige Figuren (Lieferanten, Stammkunden, Polizei, Gangs) sprechen mit der vorhandenen Sprachausgabe, dazu Untertitel. Passanten bekommen kurze Sprechblasen. |
| Straßenleben | Belebt, aber übersichtlich: 20 bis 30 Leute in Sichtweite, fahrende und parkende Autos, die KVB. Nachts weniger. |
| Look | „Nachtschicht in Low Poly“: düster und stimmungsvoll, nasser Asphalt, Laternen in Bernstein, Neon von Büdchen und Dönerläden, Nebel in der Ferne. Tagsüber grau und gedeckt. |
| Oberflächen | Pixel-Texturen: kleine, grobe Texturen für Klinker, Putz und Asphalt, im Code erzeugt. |
| Ego-Sicht | Hände nur, wenn man etwas tut (Handy, Tütchen, Geld, Tür, Fäuste). Sonst ist das Bild frei. |
| Mitspieler | Erst Einzelspieler. Gebaut wird so, dass später zwei bis vier Freunde im selben Kiez spielen könnten. |
| Zielrechner | Gaming-PC im Browser. Kein iPad, kein Handy. |

## Fragerunde vom 12.12.2026

| Nr. | Frage | Antwort |
| --- | --- | --- |
| 1 | Verhältnis zum jetzigen Köln Tycoon | Eigenes Spiel, gleiche Welt |
| 2 | Straße oder organisieren | Straße zuerst, Boss später |
| 3 | Größe der ersten Fassung | Ein Kiez, richtig dicht |
| 4 | Wie weit am Ende | Köln, Kiez für Kiez |
| 5 | Wie echt ist Köln | Echte Straßen, eigene Häuser |
| 6 | Start-Kiez | Chlodwigplatz und Südstadt (eigene Antwort) |
| 7 | Fortbewegung | Auch Auto fahren |
| 8 | Innenräume | Eigene Bude, Büdchen, Kneipe oder Club, Lager und Hinterhof (alle vier) |
| 9 | Ablauf eines Abchecks | Treffen, reden, übergeben |
| 10 | Woher die Kunden kommen | Handy-Anfragen, feste Spots, Leute ansprechen, Stammkunden mit Namen (alle vier) |
| 11 | Handarbeit bei der Ware | Kurze Handgriffe |
| 12 | Polizei | Streifen, die dich sehen (ohne Zivis) |
| 13 | Rolle des Handys | Das Spiel-Handy in der Hand |
| 14 | Weg zur Ware | Treffen und Verstecke |
| 15 | Aufstieg mit eigenen Leuten | Läufer, die man sieht |
| 16 | Gewalt und Gangs | Kämpfen geht nur mit Fäusten, also Schlägereien (eigene Antwort) |
| 17 | Erwischt oder überfallen | Verlust statt Game Over |
| 18 | Länge eines Spieltags | 24 Minuten |
| 19 | Tageszeiten | Voller Tag-Nacht-Lauf |
| 20 | Auto: ab wann und wofür | Eher später. Man muss zum Autohändler und genug Geld haben. Erst E-Roller oder Fahrrad, später ein Moped, dann ein richtiges Auto. Sportwagen gibt es, aber extrem teuer wie im echten Leben (eigene Antwort) |
| 21 | Aussehen der Menschen | Stilisierte Menschen |
| 22 | Herkunft von Modellen und Bewegungen | Im Stil-Labor vergleichen |
| 23 | Sprechen die Figuren | Stimme für wichtige Figuren |
| 24 | Leben auf der Straße | Belebt, aber übersichtlich |
| 25 | Grundstimmung | Nachtschicht in Low Poly |
| 26 | Oberflächen | Pixel-Texturen |
| 27 | Was man von sich selbst sieht | Hände, wenn du etwas tust |
| 28 | Mit Freunden spielen | Erst allein, Koop offen halten |
| 29 | Zielrechner | Gaming-PC |
| 30 | Nächster Schritt | Stil-Labor bauen |

## Was aus dem 2D-Spiel kommt

| Baustein | Wo | Nutzen in 3D |
| --- | --- | --- |
| three.js und der 3D-Baukasten | `src/modules/minigames/ui/kit/` (`stage3d.ts`, `scene3d.ts`, `indoor3d.ts`) | Renderer, Größe, Aufräumen, Partikel und Taschenlampe sind erprobt. Die Verfolgungsjagd baut schon eine Nachtstraße mit Läden und Laternen aus wenigen Draw Calls (`chase/city3d.ts`), die Bude einen Raum in Ego-Sicht (`search/room3d.ts`). |
| Echtes Straßennetz | `src/modules/roads/` (Overture Maps, ODbL) | Dieselbe Quelle liefert auch Gebäude-Grundrisse mit Höhen. Das Werkzeug `src/game3d/tools/build-kiez.py` holt beides für einen Kiez. |
| Veedel, Spots, Waren, Kundentypen, Lieferanten, Gangs | `veedel/data.ts`, `spots/config.ts`, `goods`, `customers`, `suppliers`, `gangs/data.ts` | Die Welt ist dieselbe: Der Spot „Chlodwigplatz“, Dauerkiffer, Studenten und Partygänger, Toni und die anderen Lieferanten, die Gangs mit ihren Stimmen. |
| Look-System | `src/core/looks.ts` (`personLook`) | Jede Figur hat fest aus ihrem Namen Frisur, Bart, Kopfbedeckung, Oberteil, Kette. Daraus wird die 3D-Figur, sodass Handy-Porträt und Figur zusammenpassen. |
| Stimmen | `src/audio/piper/` (Sprachmodelle „Thorsten“ und „Kerstin“ im Browser) | Wichtige Figuren sprechen ihre Zeilen, in 3D mit Richtung und Entfernung. |
| Texte mit Varianten | `texts.pick`, `gangs/texts*.ts` | Sätze im Ton der Figur, ohne direkte Wiederholung. |
| Spiel-Handy | `src/ui/phone/`, Apps der Module | Wird in 3D zum Handy in der Hand. Welche Apps mitkommen, klärt die Etappe „Handy“. |
| Kern | `src/core/` (Zustand, Befehle, Ereignisse, Zufall, Speichern, Spielschleife) | Deterministisch und ohne DOM. `GameLoop` nimmt das Tempo schon als Option (`minutesPerSecond`), Spielstände liegen in IndexedDB. |
| Klang der Städte, Wetter, Tageslauf | `src/audio/`, `weather`, `clock` | Musik und Geräusche je Stadt, Regen, dieselbe Kurve für Dämmerung und Nacht. |

## Was neu gedacht werden muss

- **Zeit.** Im 2D-Spiel dauert ein Spieltag 6 Minuten (4 Spielminuten pro Sekunde), in 3D 24 Minuten. Alles, was pro
  Spielstunde passiert (Kunden, Kontrollen, Lieferzeiten), muss für das neue Tempo neu eingestellt werden.
- **Regeln.** Die Module des 2D-Spiels rechnen für einen Boss, der von oben schaut (Kunden als Zahlen, Verkauf von
  selbst). In 3D steht jede Person an einem Ort und jede Übergabe ist eine Handlung. Vorschlag: Der Kern (`src/core`)
  trägt auch das 3D-Spiel, die Regeln entstehen neu unter `src/game3d/`, die Daten kommen aus den Modulen. Entschieden
  wird das nach der Design-Phase.
- **Augenhöhe.** Von oben reicht ein Klotz als Haus. Auf der Straße zählen Erdgeschosse: Läden, Hauseingänge,
  Rollläden, Schilder, Mülltonnen, Fahrräder. Der Baukasten für Fassaden ist die meiste Arbeit an der Kulisse.
- **Menschen.** Figuren brauchen Körper, Gang und Gesten. Das ist der Teil, an dem man „billig“ am schnellsten sieht.
  Deshalb der Vergleich im Stil-Labor.
- **Steuerung.** Maus und Tastatur (WASD, Maus schaut, E handelt, Tab holt das Handy), Kollision mit Häusern und
  Leuten, Wege für Passanten und Autos.

## Machbarkeit: gut aussehen und flüssig laufen

Zielrechner ist ein Gaming-PC im Browser (Antwort 29). three.js mit WebGL bleibt, weil der Baukasten, die Tests und die
Screenshots darauf aufbauen. Low Poly mit Pixel-Texturen ist dafür ein dankbarer Stil: wenige Dreiecke, kleine
Texturen, die Stimmung kommt aus Licht, Nebel und Farbe.

| Posten | Budget im Bild |
| --- | --- |
| Bilder pro Sekunde | 60 in Full HD, auf starken Karten auch in höherer Auflösung |
| Dreiecke | bis etwa 1,5 Mio. |
| Draw Calls | bis etwa 400 |
| Sichtweite | 250 bis 400 m, dahinter Nebel und Silhouetten |
| Menschen | 20 bis 30 animiert in Sichtweite, weiter weg vereinfacht |
| Echte Lichter | Sonne oder Mond mit Schatten, dazu 8 bis 12 Lampen in der Nähe; alle anderen Lichter sind leuchtende Flächen mit Schein |
| Texturen | ein gemeinsamer Atlas aus Pixel-Kacheln (16 oder 32 Pixel pro Meter), im Code erzeugt, nichts wird geladen |

Regeln, damit es dabei bleibt:

- Die Welt eines Kiezes entsteht einmal beim Laden aus den Kartendaten und wird zu wenigen großen Geometrien
  zusammengeführt (eine pro Material und Kachel von etwa 100 m). Wiederholtes (Laternen, Bäume, Poller, Fahrräder,
  parkende Autos) läuft als `InstancedMesh`.
- Nachts leuchten Fenster und Schilder über eine Leucht-Textur im selben Atlas, kein Licht pro Fenster.
- Nebel begrenzt die Sichtweite und gehört zum Look. Was hinter dem Nebel liegt, wird nicht gezeichnet.
- Innenräume sind eigene kleine Szenen. Wer drin ist, zeichnet die Straße nicht.
- Kollision rechnet in 2D gegen die Grundrisse, ohne Physik-Bibliothek.
- Das Stil-Labor zeigt Bilder pro Sekunde, Draw Calls und Dreiecke an. Jede Etappe misst damit.

## Design-Phase (vor jeder Umsetzung)

Das Design wird am **Stil-Labor** festgelegt ([Auftrag 53](../auftraege/53-3d-stil-labor.md)): eine kleine Ecke am
Chlodwigplatz aus echten Grundrissen, mit Severinstorburg, Büdchen und ein paar Häusern, bei Nacht, in der Dämmerung
und am Tag. Dazu zwei Figuren zum Vergleich: eine im Code gebaut, eine aus einem freien Paket. Man kann durchlaufen,
und es gibt Bilder in `docs/3d/stil/`.

Am Stil-Labor wird entschieden:

1. Stimmung und Licht bei Nacht und am Tag.
2. Größe der Pixel (16 oder 32 Pixel pro Meter) und wie viel echte Form die Fassaden bekommen.
3. Figuren: im Code gebaut oder aus einem Paket, und wie einfach die Gesichter sind.
4. Was man in der Ego-Sicht sieht (Hände, Anzeige).

Erst danach beginnt das Spiel.

## Fahrplan (Vorschlag für nach der Design-Phase)

1. Kiez begehbar: Chlodwigplatz in voller Größe, Laufen, Kollision, Tag und Nacht, Leute und Verkehr als Kulisse.
2. Der erste Abcheck: Handy-Anfrage, Treffpunkt, ansprechen, Wortwechsel, Übergabe; die Bude mit Versteck.
3. Ware: Lieferant mit Treffpunkt und Versteck, abwiegen und eintüten.
4. Polizei: Streifen, die einen sehen, Kontrolle, Flucht zu Fuß.
5. Spots, Laufkundschaft, Stammkunden, Passanten ansprechen.
6. Läufer, die man sieht; Geld abholen, Ware bringen.
7. Gangs mit Revieren, Schlägereien mit Fäusten.
8. Fahrzeuge: Händler, Fahrrad, E-Roller, Moped, Auto.
9. Innenräume Büdchen, Kneipe, Lager; danach der nächste Kiez.

## Offene Punkte

1. **Name.** „Köln Tycoon 3D“ ist nur ein Arbeitstitel.
2. **Geld.** Bleibt die Trennung in Schwarzgeld und sauberes Geld? Dann bräuchte ein Auto vom Händler sauberes Geld,
   und die Geldwäsche hätte von Anfang an einen Zweck.
3. **Ziel im Kiez.** Was genau heißt „der Kiez gehört dir“ (Einfluss wie im 2D-Spiel, Spots, Ruf)?
4. **Welche Regeln aus den Modulen** übernommen und welche neu geschrieben werden (siehe „Was neu gedacht werden muss“).
5. **Steuerung.** Nur Maus und Tastatur oder auch Gamepad.
6. **Ton.** Schritte, Stadt, Musik im Kiez (aus Kneipen und Autos statt als Hintergrund?).
7. **Echte Namen.** Straßennamen und Wahrzeichen sind echt. Läden, Kneipen und Personen bleiben erfunden (Regel HEIKEL
   aus `docs/recherche/README.md`).
