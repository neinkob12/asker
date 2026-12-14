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
| Fahrzeug: Stadtbahnwagen (Typ K4000/K4500), rund 28 bis 29 m je Wagen, 2,65 m breit, zwei Wagen gekuppelt | Wagenteile à 14,4 m, vier je Zug | nicht nachgeprüft |
| Farben: weißer Wagenkasten, rotes Band, rote Front, dunkles Fensterband | Ja | aus der Erinnerung, ziemlich sicher |
| Hochflur- oder Niederflurbahnsteig an dieser Haltestelle | Niedriger Bahnsteig (0,22 m), Einstieg ohne Stufe | unsicher |
| Busse: 106 (Marienburg), 132 (Meschenich), 133 (Neumarkt), 142 (Ubierring/Nippes) | Ja, als Gelenk- oder Solobus mit eigener Strecke | nicht nachgeprüft; Linienführung hier frei auf den vorhandenen Straßen |
| Fahrzeug Bus: weiß mit rotem Band, Zielanzeige orange auf Schwarz | Ja | aus der Erinnerung |

## Wie man es prüfen kann

1. Fahrplan der Linien 15 und 16 und der Buslinien an der Haltestelle (aktueller Liniennetzplan des Verkehrsbetriebs).
2. Fahrzeuglängen und Türanordnung aus dem Datenblatt des Wagentyps.
3. Wenn es genauer sein soll: Zielanzeigen in der echten Reihenfolge (Fahrtziel groß, Linie links) abgleichen.

Bis dahin gilt: Die Haltestelle ist glaubwürdig, aber **nicht verbürgt**. Neue Angaben bitte hier eintragen und die Daten in
`src/game3d/life/transit.ts` und `world/data/transitStops.ts` anpassen.
