# Bahn und Bus am Chlodwigplatz (Recherche für den 3D-Ableger)

Stand: Dezember 2026. **Das Netz war nicht abrufbar** (Zugriff auf Wikipedia und die Fahrplanseiten wurde vom Proxy abgelehnt,
403). Alles hier stammt aus allgemeinem Wissen und ist **nicht nachgeprüft**. Das Spiel braucht keine echten Fahrpläne; es
zeigt nur, wie die Haltestelle wirkt. Marke und Logo kommen nie ins Spiel: keine Buchstaben des Verkehrsunternehmens, kein
Wappen, kein Logo auf Fahrzeug oder Schild. Farben, Formen, Liniennummern und Ziele sind frei.

## Was im Spiel steht

| Angabe | Spiel | Stand |
|---|---|---|
| Haltestelle Chlodwigplatz an der Straßenbahn auf dem Ubierring/Karolingerring (oberirdisch) | Ja, zwei Gleise auf dem Mittelstreifen, Bahnsteige außen | nicht nachgeprüft (Gleislage kommt aus den Kartendaten und stimmt) |
| Linien 15 und 16 halten dort | Ja, im Wechsel | nicht nachgeprüft |
| Ziele: 15 Ubierring / Chorweiler, 16 Bonn-Bad Godesberg / Niehl | Ja | Ubierring und Bad Godesberg als Ziele wahrscheinlich, Chorweiler und Niehl nur geraten |
| Linie 17 (Nord-Süd-Stadtbahn, unterirdisch) | Nicht dargestellt | nicht nachgeprüft |
| Takt Linie 15 und 16 rund 5 bis 10 Minuten | Spiel dichter: 105 s tags, 270 s nachts je Richtung | grobe Schätzung; im Spiel bewusst dichter, damit man etwas sieht |
| Fahrzeug: Stadtbahnwagen K4500, rund 28,5 m je Wagen, 2,65 m breit, dreiteilig, zwei Wagen gekuppelt | je Wagen Kopfteil 9,4 + Mittelteil 8,6 + Kopfteil 9,4 m mit Faltenbalg (0,55 m), sechs Teile je Zug | Typ, Länge und Breite aus Suchtreffern belegt, der Rest siehe unten |
| Farben: weißer Wagenkasten, rote Schürze und Türen, rote Front unten, dunkles Fensterband | Ja | aus der Erinnerung, Rot und Weiß ziemlich sicher, Verteilung nicht belegt |
| Hochflur- oder Niederflurbahnsteig an dieser Haltestelle | Niedriger Bahnsteig (0,22 m), Einstieg ohne Stufe | unsicher |
| Busse: 106 (Marienburg), 132 (Meschenich), 133 (Neumarkt), 142 (Ubierring/Nippes) | Ja, als Gelenk- oder Solobus mit eigener Strecke | nicht nachgeprüft; Linienführung hier frei auf den vorhandenen Straßen |
| Fahrzeug Bus: Niederflur, weiß mit rotem Band, Zielanzeige orange auf Schwarz | Ja, Solo 12 m (drei Türen) und Gelenkbus 18,1 m (vier Türen) | aus der Erinnerung, nicht belegt |

## Wie man es prüfen kann

1. Fahrplan der Linien 15 und 16 und der Buslinien an der Haltestelle (aktueller Liniennetzplan des Verkehrsbetriebs).
2. Fahrzeuglängen und Türanordnung aus dem Datenblatt des Wagentyps.
3. Wenn es genauer sein soll: Zielanzeigen in der echten Reihenfolge (Fahrtziel groß, Linie links) abgleichen.

Bis dahin gilt: Die Haltestelle ist glaubwürdig, aber **nicht verbürgt**. Neue Angaben bitte hier eintragen und die Daten in
`src/game3d/life/transit.ts` und `world/data/transitStops.ts` anpassen.

## Fahrzeuge: Form und Farben

Stand Dezember 2026. Auftrag: Die Bahn „sieht noch nicht wirklich aus wie eine KVB“, die Busse sollen wie Kölner Busse
aussehen. Die Modelle stehen in `src/game3d/tools/build-transit.py` (Ausgabe `world/data/transit.json`).

**Was sich prüfen ließ.** Fast alle Hosts sind hier gesperrt (Wikipedia, Wikimedia, tramtravels.com, stadtwerkekoeln.de,
trampicturebook.de, de.wikipedia.org: Proxy 403 bzw. Host unbekannt), Bilder waren deshalb nicht zu bekommen. Eine einzige
Suche lieferte Treffer, aus denen sich folgendes **belegen** lässt:

- Bauart K4500 (Nummern 4501 bis 4569), Hersteller des Fahrzeugteils Vossloh Kiepe (Datenblatt): 6-achsiger
  **Niederflur-Gelenktriebwagen** für Zweirichtungsbetrieb, Höchstgeschwindigkeit 80 km/h.
- Rund **28,5 m lang, 2,65 m breit**, rund 39 t (Angabe einer Fanseite zum Wagen 4560, daher mit Vorsicht).
- Die KVB hat 2002 eine Option über 69 niederflurige Wagen des Typs K4500 gezogen; sie sollen ab etwa 2030
  ausgemustert werden (Pressetext der Stadt Köln zur Darlehensfrage für neue Niederflur-Züge).

**Aus dem Gedächtnis, nicht belegt:** dass die K4500 auf den Linien 15 und 16 fahren (die 15 am Ring ist laut Erinnerung
Niederflur), dass der Wagen aus **drei Teilen mit zwei Gelenken** besteht (aus „6-achsig“ abgeleitet, üblich bei 28 m), die
Türzahl (vier Doppeltüren je Seite angenommen: eine je Kopfteil, zwei im Mittelteil), die Form der Front (flache, nach hinten
geneigte Platte mit großer Scheibe, abgerundeten Kanten, Zielanzeige darüber, Scheinwerfer und Schlusslichter unten in der
Schürze, Kupplung mittig), die Lage des Stromabnehmers (hier auf dem Mittelteil) und die Farbverteilung. Farben: Verkehrsrot
(RAL 3020, im Spiel `0xD6171F`) und Verkehrsweiß; weiße Fläche über dem dunklen Fensterband, rote Schürze und Türen,
rote Front unten, Dach hellgrau mit Dachgeräten. Maße im Modell: Boden 0,46 m, Dach 3,21 m (mit Dachgeräten 3,46),
Fahrdraht 5,5 m. Schiene: Spurweite 1,435 m, Räder mit Unterkante auf Schienenoberkante.

**Gewählte Baureihe:** K4500 (Niederflur, dreiteilig), weil sie zu den belegten Maßen passt und die Linien 15 und 16 am
Ring (so die Erinnerung) mit Niederflurwagen fahren. Die älteren Hochflurwagen (K4000, Stadtbahnwagen B) kommen nicht vor.

**Busse (unbelegt):** Niederflur-Linienbus nach Art der üblichen Stadtbusse, Solo 12 m mit drei Türen, Gelenkbus 18,1 m mit
vier Türen (Türen nur rechts), 2,55 m breit, Boden 0,38 m, große Frontscheibe, Zielanzeige oben hinter der Scheibe und
seitlich vorn (orange Leuchtpunkte auf Schwarz), weiß mit rotem Band unter den Fenstern, dunkle Schürze. Alles aus
dem Gedächtnis; Türzahl und Türlage sind frei gewählt.

**Regel HEIKEL.** Auf den Modellen steht **kein Logo, kein Schriftzug „KVB“, kein Stadtwappen, kein Herstellername**;
Zielanzeigen und Schilder tragen nur Liniennummern und Orte.

**Zum Prüfen:** Fotos der K4500 von vorn und von der Seite (Front, Verteilung von Rot und Weiß, Türen, Zahl der Fenster);
Datenblatt (Türzahl, Fußbodenhöhe, Drehgestelle); Fotos der Stadtbusse (Rot oder Weiß vorherrschend, Türen).

## Zwei Bahn-Typen (Dezember 2026)

Nach drei Fotobeschreibungen des Spielers gibt es zwei Typen im Spiel: Niederflur (rundes rotes Gesicht, große Scheibe mit
Zielanzeige, Scheinwerfer in dunklen schrägen Taschen, weiße Mittelteile mit dunklen Fensterrahmen, Boden rund 0,46 m) und
Hochflur (roter Kopf mit schräger Kante, weißer Kasten mit großen Einzelfenstern in schwarzem Rahmen, hellgraue Schürze,
Boden 1 m, Gelenk mit dunklem Balg, innen rote Sitze, dunkelgrauer Boden, weiße Wände). Der dritte Typ (neue eckige
Niederflurbahn mit schwarzer Maske) ist **nicht** gebaut.

**Zuordnung zu den Linien ist erfunden und nicht geprüft:** Linie 15 (Ring, oberirdisch) fährt im Spiel Niederflur, Linie 16
Hochflur, damit man beide am Chlodwigplatz sieht. Welche Wagen wirklich auf welcher Linie fahren, ist nicht nachgeschlagen
(Hinweis aus der Erinnerung: auf Ring und Nord-Süd-Strecke fahren je nach Tag beide Bauarten). Ebenso unbelegt sind die Maße
des Hochflurwagens (hier 13,975 m je Einheit, zwei gekuppelt), Türzahl und Sitzteilung. Kein Logo, kein Betreiberschriftzug,
kein Wappen, keine Herstellernamen, keine echten Wagennummern; Linienummer und Ziel stehen nur auf der Anzeige.
