# Köln Tycoon 3D (Arbeitstitel) – Konzept

Stand: 13.12.2026, nach der Fragerunde mit 30 Fragen (Pop-ups in der Session) und dem gebauten Stil-Labor in drei
Runden (Welt und Figuren; dann bessere Bewegung, Gesichter bei Nacht, Hände und Anzeige in der Ego-Sicht; dann Details an
den Figuren aus dem Code). **Entschieden: Die Figuren kommen aus dem Code** (Auftrag des Spielers vom 12.12.2026, „Mach
Code Figuren und füge Details hinzu“). Vierte Runde nach den Antworten des Spielers vom 12.12.2026 (Rollen, Vorbild, Stimmung im Gesicht, Regen nur manchmal,
siehe „Vierte Runde“). **Entschieden (13.12.2026): kein Pixel-Look mehr.** Die Welt ist glatt und detailreich (feine
Texturen, mehr Geometrie, viel Kleinzeug auf der Straße, siehe „Fünfte Runde: Welt glatt und detailreich“). Offen ist
noch die Form der Figuren (kantig oder leicht abgeschrägt, Abschnitt „Ergebnis des Stil-Labors“ mit den Entscheidungen,
die jetzt anstehen). Es gibt noch kein Spiel, nur das Labor. Dieses Dokument ist die Referenz für den
3D-Ableger. Das 2D-Spiel bleibt, wie es ist, und steht weiter in [`docs/konzept.md`](../konzept.md). Wer eine
Entscheidung ändert, ändert sie hier.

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
| Figuren | Stilisierte Menschen mit normalen Proportionen, kantigen Flächen und einfachen Gesichtern. Frisur, Bart, Jacke und Kette kommen aus dem Look-System, damit Peter oder Toni aussehen wie auf ihrem Porträt. Dazu Körperbau (schmal bis kräftig), Zubehör (Rucksack, Kopfhörer, Schal, Tüte, Uhr) und Dienstkleidung für Polizei und Zoll. |
| Modelle und Bewegungen | **Entschieden (12.12.2026): Figuren aus dem Code** (`people/figure.ts`), die Bewegung von Hand gerechnet (`people/motion.ts`). Die freien Fertig-Figuren (Quaternius, CC0) bleiben nur als Reserve für Passanten im Hintergrund. |
| Stimmen | Wichtige Figuren (Lieferanten, Stammkunden, Polizei, Gangs) sprechen mit der vorhandenen Sprachausgabe, dazu Untertitel. Passanten bekommen kurze Sprechblasen. |
| Straßenleben | Belebt, aber übersichtlich: 20 bis 30 Leute in Sichtweite, fahrende und parkende Autos, die KVB. Nachts weniger. |
| Look | „Nachtschicht“ als stilisierter Realismus: düster und stimmungsvoll, nasser Asphalt, Laternen in Bernstein, Neon von Büdchen und Dönerläden, Nebel in der Ferne. Tagsüber grau und gedeckt. Viele Details, „nicht GTA 6, aber viel los“. |
| Oberflächen | **Entschieden (13.12.2026): alles glatt und detailreich, kein Pixel-Look.** Feine Texturen im Code (32 oder 64 Pixel pro Meter, linear gefiltert, mit Normalen- und Rauheitskarten), Fassaden mit Tiefe, Straßenmöbel aus glatten Grundformen. |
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
| 25 | Grundstimmung | Nachtschicht (anfangs in Low Poly, seit 13.12.2026 stilisierter Realismus) |
| 26 | Oberflächen | Pixel-Texturen; **geändert am 13.12.2026: glatt und detailreich, kein Pixel-Look** |
| 27 | Was man von sich selbst sieht | Hände, wenn du etwas tust |
| 28 | Mit Freunden spielen | Erst allein, Koop offen halten |
| 29 | Zielrechner | Gaming-PC |
| 30 | Nächster Schritt | Stil-Labor bauen |

## Fragerunde vom 13.12.2026 (Optik der Ego-Sicht)

Auftrag: Figuren viel echter, nicht eckig, Gefühle, die stimmen, viel mehr Details und Leben. Erst Chlodwigplatz und
Südstadt, bis es richtig gut aussieht.

| Nr. | Frage | Antwort |
| --- | --- | --- |
| 31 | Wie entstehen die Figuren | Weich aus dem Code (runde Körper, Look-System, Gang und Gesten bleiben) |
| 32 | Pixel-Look | Alles glatt und detailreich (auch die Welt) |
| 33 | Gefühle im Gesicht | Bewegliches Gesicht: Brauen, Lider, Mundwinkel, Kiefer und Augen, Stimmungen gleiten, der Körper spielt mit |
| 34 | Leben auf der Straße | Leute unterwegs, Szenen und Grüppchen, Verkehr und KVB, Details in der Straße (alle vier) |
| 35 | Leistung | Detail zuerst, 60 fps (rund 3 Mio. Dreiecke, 600 Draw Calls, ferne Figuren einfacher) |

Damit sind Frage 21 („stilisierte Menschen“) und 26 („Pixel-Texturen“) neu beantwortet. Umsetzung der Figuren:
`src/game3d/README.md`, Abschnitt "Figuren" (`people/soft/`).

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
Screenshots darauf aufbauen. Die Welt ist seit dem 13.12.2026 glatt und detailreich (stilisierter Realismus); die
Stimmung kommt weiter aus Licht, Nebel und Farbe, dazu aus vielen kleinen Dingen auf der Straße.

| Posten | Budget im Bild |
| --- | --- |
| Bilder pro Sekunde | 60 in Full HD, auf starken Karten auch in höherer Auflösung |
| Dreiecke | bis etwa 3 Mio. (seit 13.12.2026, vorher 1,5 Mio.) |
| Draw Calls | bis etwa 600 (seit 13.12.2026, vorher 400) |
| Sichtweite | 250 bis 400 m, dahinter Nebel und Silhouetten |
| Menschen | 20 bis 30 animiert in Sichtweite, weiter weg vereinfacht |
| Echte Lichter | Sonne oder Mond mit Schatten, dazu 8 bis 12 Lampen in der Nähe; alle anderen Lichter sind leuchtende Flächen mit Schein |
| Texturen | ein gemeinsamer Fassaden-Atlas (32 oder 64 Pixel pro Meter, Farbe, Leuchten, Normalen, Rauheit) und Bodentexturen zum Wiederholen, im Code gemalt, nichts wird geladen |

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

Das Design wird am **Stil-Labor** festgelegt ([Auftrag 53](../auftraege/53-3d-stil-labor.md), gebaut): eine Ecke am
Chlodwigplatz aus echten Grundrissen, mit Severinstorburg, Büdchen und den Häusern drumherum, bei Nacht, in der
Dämmerung und am Tag. Dazu Figuren zum Vergleich: im Code gebaut und aus einem freien Paket. Man kann durchlaufen
(`npm run dev`, dann `/3d/`), und es gibt Bilder in `docs/3d/stil/`.

Am Stil-Labor wird entschieden:

1. Stimmung und Licht bei Nacht und am Tag.
2. Größe der Pixel (16 oder 32 Pixel pro Meter) und wie viel echte Form die Fassaden bekommen. *Entschieden am 13.12.2026:
   kein Pixel-Look, glatt und detailreich.*
3. Figuren: im Code gebaut oder aus einem Paket, und wie einfach die Gesichter sind.
4. Was man in der Ego-Sicht sieht (Hände, Anzeige).

Erst danach beginnt das Spiel.

## Ergebnis des Stil-Labors (zur Entscheidung)

Das Labor steht (`src/game3d/`, Beschreibung in [`src/game3d/README.md`](../../src/game3d/README.md)). Die Bilder in
[`docs/3d/stil/`](stil/) sind ohne Grafikkarte gerechnet (`npm run screenshot:3d`); **Bilder pro Sekunde sagen sie nicht**,
die zeigt das Bedienfeld im Browser auf dem eigenen Rechner. Gemessen sind Draw Calls und Dreiecke: je Ansicht
150 bis 200 Draw Calls und 275 bis 342 Tausend Dreiecke, mit Läden, Laternen, Autos und sieben Figuren, dazu die Hände mit
11 bis 42 Draw Calls und unter 600 Dreiecken (höchstens 226 Draw Calls zusammen). Das Budget (400 und 1,5 Millionen)
bleibt also mehrfach frei.

**Was gebaut ist:** 440 × 440 m Chlodwigplatz aus Overture Maps (798 Häuser, 176 Straßen und Wege, Grün, 104 Bäume),
Severinstorburg von Hand, ein Büdchen als fester Laden am Platz, Pixel-Texturen aus dem Code (Putz, Klinker, Schaufenster, Rollläden mit Graffiti,
Schilder in Pixelschrift, 32 erfundene Läden), Nacht, Dämmerung und Tag mit Regen und nassem Boden, sieben Figuren in
einer Reihe (vier aus dem Code, drei aus dem Paket, stehend und gehend, dazu Gesten), zwei Passanten auf der Straße,
Durchlaufen in Ego-Sicht mit Kollision, Hände mit Handy, Übergabe und Fäusten und eine ruhige Anzeige. In der dritten
Runde kamen Details an den Figuren aus dem Code dazu (Gesicht, Körperbau, Zubehör, Dienstkleidung) und die
Vielfalt-Ansicht mit 20 Figuren. Eine Gruppe von fünf Figuren samt Welt kostet 88 bis 101 Draw Calls und rund 260
Tausend Dreiecke; auf eine Figur entfallen davon ein Draw Call und rund 390 Dreiecke.

### 1. Stimmung und Licht

Vorschlag: **Nacht und Dämmerung sind der Hauptlook**, der Tag bleibt grau und gedeckt. Die Nacht trägt das Bild:
Laternen in Bernstein, warm erleuchtete Schaufenster, Neon der Spielhalle, Regen, Nebel, ein dunkelvioletter Himmel mit
Sternen. In der Dämmerung steht die Severinstorburg als Silhouette gegen den Himmel, das ist das stärkste Bild des
Labors. Am Tag liest man Fassaden, Schilder und Gesichter am besten.

| Bild | |
| --- | --- |
| [Platz bei Nacht](stil/01-platz-nacht.jpg), [ohne Regen](stil/02-platz-nacht-trocken.jpg) | Nasser Boden und Regen machen die Nacht dichter; trocken wirkt sie leerer, aber lesbarer. |
| [Platz in der Dämmerung](stil/03-platz-daemmerung.jpg), [am Tag](stil/04-platz-tag.jpg) | Dieselbe Stelle in drei Stimmungen. |
| [Torburg bei Nacht](stil/05-torburg-nacht.jpg), [Gasse bei Nacht](stil/06-gasse-nacht.jpg), [Gasse am Tag](stil/07-gasse-tag.jpg) | Die Ecke am Platz und eine Wohnstraße. |
| [Ring in der Dämmerung](stil/09-ring-daemmerung.jpg), [Überblick Dämmerung](stil/10-ueberblick-daemmerung.jpg), [Überblick Nacht](stil/11-ueberblick-nacht.jpg) | Von oben sieht man, dass die Laternen die Straßen zeichnen. |

**Gesichter bei Nacht** sind in der zweiten Runde gelöst: Das Gesicht liegt in der Leucht-Schicht der Figur und wird nachts
um einen festen Betrag angehoben (`setNightLift`), das Licht der Welt bleibt, wie es ist. Vorher-nachher:
[Gesichter bei Nacht](stil/24-nacht-gesichter.jpg). Man liest Augen, Brauen und Mund jetzt auch dort, wo keine Laterne steht.

Offen: Soll es **immer regnen** (Look) oder nur manchmal (Wetter aus dem 2D-Spiel)? Wie dunkel darf es werden, solange
man Gesichter liest? (Mit dem Gesichtslicht geht es dunkler als vorher.)

### 2. Größe der Pixel

*Überholt am 13.12.2026: Es gibt keinen Pixel-Look mehr (siehe „Fünfte Runde“).*

[Vergleich](stil/08-pixelgroesse-vergleich.jpg): **16 Pixel pro Meter** wirkt eindeutig als Pixelkunst (grobe Schrift auf
den Schildern, deutliche Körnung im Asphalt), **32 Pixel pro Meter** ist feiner und wirkt eher wie gewöhnliches Low Poly
mit etwas Körnung. Draw Calls und Dreiecke sind gleich, nur der Atlas wird größer. Vorschlag: **16 als Standard**, weil
das der Stil ist, den du gewählt hast, 32 bleibt als Einstellung. (Fensterläden und Graffiti sehen bei den beiden Größen
verschieden aus, weil der Zufall je Größe anders läuft; das ist kein Unterschied des Stils.)

### 3. Figuren

Bilder: [Reihe am Tag](stil/12-figuren-tag.jpg), [bei Nacht](stil/13-figuren-nacht.jpg),
[gehend](stil/14-figuren-gehen.jpg), [Seitenansicht Code](stil/15-gang-code.jpg) und
[Paket](stil/16-gang-paket.jpg), [Nahaufnahme Code | Paket | Code](stil/17-nah-code-paket-code.jpg) sowie
[Murat](stil/18-nah-murat.jpg), [Jana](stil/19-nah-jana.jpg), [Hein](stil/20-nah-hein.jpg), [Kerim](stil/21-nah-kerim.jpg).
Zweite Runde: [Gang in Phasen](stil/22-gang-phasen.jpg) (ein Schritt in acht Phasen, Seitenansicht) und
[Gesten](stil/23-gesten.jpg) (Winken, Handy, Übergabe, Reden). Dritte Runde (Details, siehe unten):
[Dienst und Straße](stil/32-vielfalt-dienst.jpg), [Alltag](stil/33-vielfalt-alltag.jpg),
[Szene](stil/34-vielfalt-szene.jpg), [Körperbau und Alter](stil/35-vielfalt-koerper.jpg),
[alle von hinten](stil/36-vielfalt-von-hinten.jpg), [bei Nacht und Regen](stil/37-vielfalt-nacht.jpg),
[vier Gesichter ganz nah](stil/38-gesichter-nah.jpg) und [Köpfe vorher und nachher](stil/39-koepfe-vorher-nachher.jpg).

| | Aus dem Code (`people/figure.ts`) | Aus dem Paket (Quaternius, CC0) |
| --- | --- | --- |
| Stil | Kantig mit Pixel-Gesicht, passt zur Welt | Glatt und ruhig, wirkt wie aus einem anderen Spiel |
| Look-System | Alles kommt mit: Frisur, Bart, Brille, Kopfbedeckung, Oberteil, Kette, Narbe, Veilchen, Tattoo, Goldzahn, Ohrringe, Maske, Zigarette mit Glut | Nur Haut, Haar und Oberteil lassen sich umfärben, das Gesicht nicht |
| Porträt = Figur | Ja, dieselbe Beschreibung wie im Handy | Nein |
| Gesicht | Nase und Ohren als eigene Quader, Augen in vier Bildern (offen, zu, halb, weit) für Blinzeln und Reden, der Kopf folgt einem Ziel | Festes Gesicht |
| Körper und Zubehör | Körperbau schmal bis kräftig, Bauch und Haltung nach Alter, Kragen, Gürtel, Taschen, Schuhkappen, Uhr; Rucksack, Bauchtasche, Kopfhörer, Schal, Tüte; Dienstkleidung für Polizei und Zoll | Nur das Oberteil in anderer Farbe |
| Bewegung | Von Hand gerechnet: Gang mit Knie und abrollendem Fuß, Becken und Schultern drehen gegeneinander, Gewicht wandert über das Standbein, Atmen und Umsehen im Stand, vier Gesten (Winken, Handy, Übergabe, Reden). Seit der zweiten Runde weich genug für Kulisse und Gegenüber | Fertige Clips (Idle, Walk, Run, Wave …), wirkt natürlicher |
| Kosten | 1 Draw Call, im Mittel rund 390 Dreiecke (höchstens 564), 13 Knochen (das Handy nur, solange die Geste „Handy“ läuft) | rund 6.200 Dreiecke, 62 Knochen, Material je Figur |
| Lizenz | eigen | CC0, belegt in `public/game3d/models/LIZENZ.md`; nur Pakete mit klarer Lizenz |

**Entschieden (12.12.2026): auf den Figuren aus dem Code aufbauen.** Nur sie tragen das Look-System, und 20 bis 30 Leute
in Sichtweite sind damit billig (rund 390 Dreiecke und 1 Draw Call je Figur, das Paket braucht das Sechzehnfache). Die
Bewegung war ihre Schwäche; die zweite Runde hat sie verbessert (Füße als eigene Knochen, ein Schritt mit Abrollen und
Gewichtsverlagerung, Gesten über dem Gang, alles als reine Mathematik in `people/motion.ts` mit Tests), die dritte hat
Gesicht, Körper und Kleidung nachgelegt. Die Geste „Handy“ trägt ein Handy als Requisite (Tütchen und Geld halten die
Ego-Hände). Was bleibt: Es ist kein Ersatz für aufgenommene Bewegungen, Rennen, Ducken und Stürzen fehlen, und der
Gesichtsausdruck wechselt erst seit der vierten Runde mit der Stimmung (froh, wütend, ängstlich, traurig); er wird
noch nicht aus dem Spiel gesteuert. Das Paket bleibt nur als Reserve für Passanten im Hintergrund.

#### Dritte Runde: Details an den Figuren aus dem Code

Auftrag vom 12.12.2026: „Mach Code Figuren und füge Details hinzu.“ Jede Figur bleibt ein einziges Netz mit einem Bogen
von 256 × 256 Pixeln, nichts wird geladen, alles hängt weiter am Look-System und an einem festen Schlüssel
(`keyedRandom`): Dieselbe Person sieht immer gleich aus. Zubehör und kleine Unterschiede würfeln aus einem eigenen Strom
(`…:details`), damit ein neues Stück die Gesichter und Frisuren bestehender Figuren nicht verschiebt.

| | Was dazugekommen ist |
| --- | --- |
| Gesicht | Nase und Ohren sind eigene Quader (Profil, Nasenlöcher, Ohrstecker und Creolen). Die Augen gibt es in vier Bildern: Blinzeln alle 2 bis 7 Sekunden (manchmal doppelt), der Mund bewegt sich beim Reden, und der Kopf folgt einem Ziel (`Figure.lookAt`, Rechnung in `people/gaze.ts` mit Grenzen für Drehen und Nicken; im Labor sehen Figuren in 7 m Nähe den Spieler an, `&blick=0` schaltet das ab). Brille (rund, eckig, Sonnenbrille), Bart, Brauen, Narbe, Veilchen, Tattoo, Goldzahn, Maske und Sturmhaube sind eigene Zeichnungen |
| Körper | Körperbau schmal, normal oder kräftig, dazu Bauch und gebeugte Haltung nach Alter. Kragen, Gürtel mit Schnalle, Taschen an der Jeans, Kapuze mit Schnüren, Reißverschluss und Nähte, Schuhkappen und -kragen, Uhr |
| Zubehör | Rucksack, Bauchtasche, Kopfhörer, Schal und Tüte in der Hand. Ihre Farbe setzt sich von der Jacke ab (`contrasting`), sonst verschwindet ein roter Schal im roten Mantel |
| Dienst | Polizei und Zoll tragen Dienstmütze, Abzeichen, Schulterklappen, Gürtel mit Schnalle, Taschen und Funkgerät; dunkelblaue (Polizei) oder dunkelgrüne Hose (Zoll) und schwarze Schuhe. **Ohne Waffen** (Frage 16: gekämpft wird nur mit Fäusten, auch Schlagstock und Spray fehlen) |
| Dunkle Kleidung | Sehr dunkle Farben werden leicht aufgehellt (`liftDark`) und bekommen helle Kanten (`edge`), damit eine schwarze Jacke nicht als Loch im Bild steht, vor allem bei Nacht |
| Kosten | Im Mittel 390 Dreiecke und 33 Quader je Figur (höchstens 564 und 47), 1 Draw Call. Der Bogen ist im Schnitt zu 25 % belegt (höchstens 34 %); ein Packer (MaxRects) legt die Flächen, Tests halten 400 zufällige Looks und die vollgepackten mit jedem Zubehör unter der Grenze |

**Die Vielfalt-Ansicht** (Ansicht „Vielfalt“ im Bedienfeld, `?ansicht=vielfalt`) zeigt 20 erfundene Figuren in vier
Gruppen zu je fünf (`lab/gallery.ts`: Dienst und Straße, Alltag, Szene, Körperbau und Alter), umschaltbar mit
`&gruppe=1..5` und von hinten mit `&rueck=1`. Jede trägt ein Schild mit dem, was an ihr auffallen soll. Ein Test sorgt
dafür, dass die Ansicht wirklich Vielfalt zeigt: jedes Zubehör, schmal und kräftig, jung und alt, beide Dienstkleidungen,
beide Geschlechter, mindestens fünf Hauttöne. Alle Namen sind erfunden (Regel HEIKEL).

Was jetzt fehlte, hat der Spieler in der vierten Runde beantwortet (siehe unten).

#### Vierte Runde: Rollen, Vorbild, Stimmung im Gesicht, Regen nur manchmal

Antworten des Spielers (12.12.2026): **Zuerst kommen Kunden, Dealer und Läufer.** Vorbild ist *Schedule 1* („ganz gut,
aber ein bisschen mehr“): nicht pixeliger, sondern ein anderer, dunklerer Touch, mehr Kölner Street, Regenwetter, dunkler
Abend, Gasse. **Gesichter sollen Stimmung zeigen.** **Es soll nur manchmal regnen, nicht immer.**

- **Stimmung im Gesicht.** Fünf Ausdrücke (`Mood` in `people/paintFace.ts`: ruhig, froh, wütend, ängstlich, traurig),
  je vier Bilder (Ruhe, Blinzeln, Mund halb und ganz offen), also 20 Bilder im Bogen statt vier. Gezeigt wird die Stimmung
  an Brauen, Augen, Mund und ein paar Pixeln der Wangen; `Figure.setMood(mood)` tauscht sie zur Laufzeit, Blinzeln und
  Reden laufen darüber weiter. Das ruhige Gesicht ist pixelgleich zu vorher. Messen: pro Figur kommen rund 3 % des
  Bogens dazu.
- **Rollen.** Gruppe 5 der Vielfalt (`&gruppe=5`): Kunde Dieter (verzweifelt), Kundin Jule (froh), Dealer Ali (ruhig,
  Kette, Goldzahn), Dealer Boris (wütend), Läufer Mo (nervös, Kapuze, Bauchtasche). Alle Namen sind erfunden.
- **Regen.** Das Labor regnet im Standard „Mal so, mal so“ (`&regen=auto`, `world/weather.ts`): trocken 150 bis 330
  Sekunden, dann 45 bis 120 Sekunden Regen, fest aus einem Schlüssel gewürfelt. `&regen=1` regnet dauernd (die Bilder),
  `&regen=0` nie. Der Wechsel ist noch ein harter Schnitt (Nebel, Himmel und Licht springen).
- **Vorbild.** Schedule 1 zeigt eher leicht abgerundete, weichere Figuren: Das hängt an der Frage „kantig oder leicht
  abgeschrägt“, die noch offen ist.

Bilder: [Fünf Stimmungen](stil/40-stimmungen.jpg), [Rollen](stil/41-rollen-kunden-dealer-laeufer.jpg),
[von hinten](stil/42-rollen-von-hinten.jpg), [bei Nacht und Regen](stil/43-rollen-nacht-regen.jpg),
[Gasse bei Nacht im Regen](stil/44-gasse-nacht-regen.jpg).

### 4. Hände und Anzeige in der Ego-Sicht

Gebaut in der zweiten Runde (`src/game3d/ego/`). Im Labor: **Tab** zieht das Handy, **G** streckt die Hände zur
Übergabe aus, **F** ballt die Fäuste (Linksklick schlägt zu); dieselbe Taste noch einmal legt die Hände weg. Nach
Antwort 27 sind Hände nur zu sehen, wenn man etwas tut; sonst ist das Bild frei.

| Bild | |
| --- | --- |
| [Handy bei Nacht](stil/25-haende-handy-nacht.jpg), [am Tag](stil/26-haende-handy-tag.jpg) | Die rechte Hand hält das Handy mit Uhr, Nachricht und Dock; der Bildschirm wirft nachts einen bläulichen Schein auf die Hand. |
| [Übergabe](stil/27-haende-uebergabe-nacht.jpg) | Zwei offene Hände mit Tütchen und Geld vor dem Gegenüber, die Hände ragen nicht in die Figur. |
| [Fäuste](stil/28-haende-faeuste-nacht.jpg), [Schlag](stil/29-haende-schlag-nacht.jpg) | Gekämpft wird nur mit Fäusten (Frage 16): zwei Fäuste in Deckung, ein Linksklick schlägt mit der rechten Hand aus. |
| [Anzeige bei Nacht](stil/30-anzeige-nacht.jpg), [am Tag](stil/31-anzeige-tag.jpg) | Uhr mit Wochentag und Wetter, darunter der nächste Termin; unten links sauberes Geld und Schwarzgeld; unten rechts Ort und „Aufmerksamkeit“; in der Mitte ein Punkt, der bei einem Ziel zum Ring wird und die Taste nennt. |

Wie es gebaut ist: Die Arme sind zwei Quader-Knochen, die ein Zwei-Knochen-Rechner (`ego/arm.ts`) aus Schulter und
Handposition beugt; die Haltungen stehen als Daten in `ego/poses.ts` und werden weich überblendet, dazu Gehen, Atmen
und Nachschwingen mit der Maus. Haut und Ärmel kommen aus dem Look des Spielers, das Handy zeigt einen eigenen
Pixel-Bildschirm. Die Hände haben eine **zweite Ebene** (eigene Kamera, eigenes Licht, nach der Welt gezeichnet, Tiefe
gelöscht): So ragen sie nie in Wände, der Bloom erfasst sie trotzdem. Die Anzeige ist HTML im Look „Glas“ des 2D-Spiels
und kostet keinen Draw Call. Die Hände sind aus einzelnen Quadern und kosten 11 (Handy), 28 (Fäuste) bis 42 (Übergabe)
Draw Calls, aber nur 120 bis 500 Dreiecke; wird es eng, lassen sie sich zu einem Netz zusammenfassen.

Vorschlag: **Hände nur im Handeln** (Handy ziehen, Übergabe, Kampf), dazu die schlichte Anzeige. Die Anzeige bleibt auf
vier Dinge begrenzt (Uhr, Geld, Ort mit Aufmerksamkeit, Fadenkreuz mit Hinweis); alles andere steckt im Handy, wie im
2D-Spiel. Offen: Wie viel vom Handy man in der Hand bedient (nur ansehen oder auch antippen), ob der Spieler seinen Hautton
selbst wählt und ob die Fäuste Griff-Animationen mit mehr Gewicht bekommen (Rückstoß, Treffer-Wackeln).

### Fünfte Runde: Welt glatt und detailreich (13.12.2026)

Entscheidung des Spielers: **Pixel-Look ganz aufgeben**, feinere Texturen, mehr Geometrie, nichts klobig. Vorbild bleibt
die „Nachtschicht“, jetzt als stilisierter Realismus mit vielen Details („nicht GTA 6, aber viel los“). Umgesetzt im Labor
(nur die Welt; die Figuren baut eine eigene Runde um, Passanten, Verkehr und Straßenbahn eine weitere):

| Bild | Was zu sehen ist |
| --- | --- |
| [Vorher und nachher](stil/45-welt-vorher-nachher.jpg) | Derselbe Blick über den Platz bei Nacht und Regen, links mit Pixel-Texturen, rechts glatt. |
| [Platz bei Nacht](stil/01-platz-nacht.jpg), [am Tag](stil/04-platz-tag.jpg), [Gasse](stil/06-gasse-nacht.jpg), [Ring in der Dämmerung](stil/09-ring-daemmerung.jpg) | Die Ansichten der ersten Runde, neu aufgenommen. |
| [Vor den Läden](stil/46-strasse-nah-nacht.jpg), [Parkende Autos](stil/47-autos-nacht.jpg) | Nah dran: Außengastro, Laternen mit Hof im Dunst, Rinne und Bordstein, Autos mit Klarlack. |
| [Texturqualität](stil/48-texturqualitaet-vergleich.jpg) | Links mittel (32 Pixel pro Meter), rechts hoch (64, Standard). Draw Calls und Dreiecke sind gleich, nur der Atlas wird größer. |

- **Texturen:** im Code gemalt wie bisher, aber glatt (Verläufe, Rauschen, Fugen, Schmutz, echte Schrift), 32 oder 64
  Pixel pro Meter (Einstellung „Texturqualität“, Standard hoch), lineare Filter mit Mipmaps und Anisotropie, dazu
  Normalen- und Rauheitskarten. Böden wiederholen sich als eigene Texturen mit Pfützen und Nässe im Shader.
- **Fassaden mit Tiefe:** Fenster und Türen zurückgesetzt mit Laibung, Fensterbank und Sturz, Gardinen, Jalousien,
  Rollläden halb unten, Licht in jedem Fenster etwas anders warm, Fernseher flackern bläulich; Gesimse, Dachrinnen,
  Fallrohre, Klingelschilder, Hausnummern, Satellitenschüsseln, Klimageräte, Blumenkästen, Plakate und Tags im
  Erdgeschoss (alles erfunden).
- **Straße:** Mülltonnen an den Haustüren, Papierkörbe, Altglas, Fahrräder an Laternen, Bügeln und Hauswänden, E-Roller
  (auch umgefallen), Poller, Litfaßsäulen mit erfundenen Plakaten, Außengastro mit Schirmen, Lichterketten und Tafeln,
  Kisten und Zeitungen vor den Büdchen, Bänke, Wartehäuschen an den Gleisen mit Werbevitrine, Verkehrsschilder,
  Ampelmasten (Lichter dunkel; ihre Lage steht für das Spiel bereit), Gullys, Kanaldeckel, Laub und Müll am Boden.
- **Bäume und Autos:** echte Low-Poly-Bäume aus Blender (Rückmeldung vom 13.12.: die Blätterkarten wirkten „gemalt“;
  jetzt fünf Arten mit verzweigtem Stamm und facettierter Krone, eine Farbe je Fläche, Wind); fünf Automodelle aus
  einem Seitenprofil mit Radkästen, runden Kanten, Scheiben, Säulen, Spiegeln und Klarlack.
- **Licht:** weicher Himmel mit Lichtglocke, weiche Schatten, Hof um jede Laterne im Dunst (stärker bei Regen),
  Farbkorrektur mit Teiltönung (Schatten kühl, Lichter Bernstein), Vignette und feinem Korn.
- **Kosten:** etwa 270 bis 400 Draw Calls und 1,8 bis 3 Millionen Dreiecke je Ansicht (gezählt mit dem Schattenbild);
  das Budget steigt dafür auf etwa 600 Draw Calls und 3 Millionen Dreiecke. Gespart wird, indem jedes Möbel einmal als
  Vorlage gebaut und dann je Material und 90-Meter-Kachel zu einem Netz verschmolzen wird, Bäume sind instanziert.

### Was Daten und Labor gezeigt haben

- **Gebäudehöhen fehlen.** Nur 6 der 798 Häuser haben in Overture eine Höhe, 73 % weder Höhe noch Geschosse. Die Häuser
  bekommen Geschosse, Stil und Dach fest aus einem Schlüssel (`keyedRandom`), die Torburg und St. Severin sind von
  Hand. Wer einen bestimmten Block genauer haben will, trägt ihn als Ausnahme ein.
- **Durchgänge, Plätze und Straßenmöbel fehlen** in den Daten. Das Tor der Severinstorburg ist von Hand; Laternen,
  Bäume, parkende Autos und seit dem 13.12.2026 auch Straßenmöbel (Tonnen, Fahrräder, Bänke, Poller, Schilder …) setzt
  das Labor nach Regeln aus festen Schlüsseln.
- **Namen.** Nur Wahrzeichen (Severinstorburg, St. Severin) behalten ihren Namen aus den Daten, alle Läden, Kneipen
  und Personen sind erfunden (Regel HEIKEL). Ein Test hält das fest (`world/data/chlodwigplatz.test.ts`).
- **Licht.** Das Labor kommt mit zwölf echten Lichtern aus: Die nächsten Laternen und Schaufenster bekommen sie (neu
  verteilt alle 0,2 Sekunden), alles andere leuchtet über die Leucht-Schicht und die Lichtflecken am Boden.

### Entscheidungen, die jetzt anstehen

| Frage | Vorschlag |
| --- | --- |
| Stimmung | Nacht und Dämmerung als Hauptlook, Tag grau, dunkler Kölner Straßen-Touch (Gasse, Abend); **Regen nur manchmal** (Entschieden 12.12.2026) |
| Pixelgröße | **Entfällt (13.12.2026):** kein Pixel-Look; Texturqualität mittel (32) oder hoch (64 Pixel pro Meter, Standard) |
| Figuren | **Entschieden (12.12.2026): aus dem Code**, mit Details (Gesicht, Körperbau, Zubehör, Dienstkleidung) und Stimmung im Gesicht; Paket nur als Reserve; zuerst Kunden, Dealer und Läufer |
| Ego-Sicht | Hände nur im Handeln, Anzeige mit vier Dingen (Uhr, Geld, Ort mit Aufmerksamkeit, Fadenkreuz) |
| Nächste Runde im Labor | Nur, falls Stimmung oder Welt noch Bilder brauchen oder die Figuren eine Rolle mehr brauchen (siehe „Offene Punkte“); sonst beginnt der Fahrplan |
| Danach | Fahrplan unten, Schritt 1 „Kiez begehbar“ |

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
8. **Figuren: Rollen zuerst.** *Beantwortet (12.12.2026): Kunden, Dealer und Läufer zuerst.* Danach Gang-Leute, Polizei,
   Zoll und Sicherheit, Wirte und Verkäufer (Schritt 4 braucht die Polizei).
9. **Figuren: Vorbilder und Form.** *Vorbild beantwortet: Schedule 1, aber dunkler, mehr Kölner Street, Regen nur
   manchmal, nicht pixeliger.* **Noch offen:** Bleiben die Figuren so kantig wie jetzt, oder dürfen Köpfe und Schultern
   leicht abgeschrägt werden (etwas mehr Dreiecke, weicheres Bild)? Seit dem 13.12.2026 ist die Welt glatt (kein
   Pixel-Look); die Figuren baut eine eigene Runde passend dazu um. Schedule 1
   spricht für leicht abgeschrägt; ein Vergleichsbild wäre der nächste Schritt.
10. **Gesichtsausdruck.** *Beantwortet (12.12.2026): Gesichter zeigen Stimmung* (vierte Runde, fünf Ausdrücke).
