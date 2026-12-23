# Auftrag 66, Session A: Überfall wie in GTA (Godot, Runde 4)

Bericht zum Thema „Ausrauben mit Animationen“. Der Plan der ganzen Runde liegt in `66-godot-feedback-runde-4.md`.

Wunsch des Spielers (gekürzt): Zielt man auf die Person im Laden, soll sie zitternd an die Kasse gehen, das Geld herausholen und auf den Tresen legen. Wer auf
der Straße ausgeraubt wird, soll sein Portemonnaie herausholen und einem das Geld daraus geben.

## Zweite Runde (Rückmeldung des Spielers: „noch nicht so realistisch“, mehr Panik)

**Laden:** Wer an der Kasse bedroht wird, gerät in Panik, geht einmal zur Kasse, holt alle Scheine auf einmal, wirft sie als Haufen auf die Theke und kauert sich weg. 3 bis 4 s statt 7 bis 9 s
(dazu der Fußweg). **Straße:** Geldbörse heraus und sofort hingestreckt, 1,9 s statt 3,4 s. **Aus dem Internet:** aufgenommene Angst (Emotional body motion data, CC BY 4.0), liegt über jedem Bedrohten.
Fertige freie Aufnahmen eines Kassenüberfalls gab es nicht, die Handgriffe bleiben gerechnet. **Prüfung geändert:** `check_robbery` kennt den neuen Ablauf (Zeiten der Abbrüche, 17 lose Scheine statt
4 Bündel); Grenzen für Hände und Füße unverändert. `check_clerks` meldet seine Figur jetzt als Mitarbeiter an, wie im Spiel. Der Abschnitt darunter beschreibt die erste Fassung.

## Erste Runde

**Laden:** Schreck, Hände hoch, Weg zur Kasse, Lade springt auf, Bündel für Bündel auf die Theke, Hände wieder hoch und ducken. Vier Charaktere, Wegsehen und
Warnschuss wirken. **Straße:** Geldbörse aus Hose, Jacke oder Umhängetasche, aufklappen, Scheine ziehen, hinhalten; manche reichen die ganze Börse, werfen sie hin oder
wehren sich. In beiden Fällen nimmt die eigene freie Hand das Geld. Aufbau und Werte: `godot/docs/ueberfaelle.md`, `godot/docs/aktionen.md`.

**Geändert an Werten:** Ausrauben dauert 3,4 statt 1,1 s, der Überfall 7 bis 9 s statt 7 s, Wegsehen ist 3 s statt 0,7 s erlaubt. Beute unverändert.

**Gemessen** (`check_robbery`): alle 115 Läden mit Kasse, vier Banken haben keine; drei Körpergrößen, 30, 45 und 60 Bilder je Sekunde, Abbrüche zu verschiedenen Zeiten.
**Gesehen:** Bildfolgen ohne Stadt aus Kiosk, Supermarkt, Pizzeria, Kneipe, Döner und auf leerer Straße, dazu ein ganzer Überfall im laufenden Spiel im Kiosk (`film_robbery_live.gd`).
**Offen:** Ausrauben auf der Straße nicht im laufenden Spiel gesehen, Klänge nicht gehört, keine Bildrate. Bewegungen sind gerechnet, keine Aufnahmen. An der Schulter blitzt beim Beugen kurz Haut durch. Im Kiosk leuchtet an einer Flasche im Regal
für ein Bild ein weißer Ball auf (kaputter Bildpunkt im Laden-Shader, nicht vom Überfall).

**Nebenbei behoben:** Flüchtende Kunden liefen durch den Spieler und schoben ihn über einen Meter weg. Ihr Weg macht jetzt einen Bogen um ihn (`ShopGrid.path`, `GRID_AROUND`).

**Zwei Fehler im Kern der Figuren behoben** (`pedestrian.gd`, gilt für alle Personen):

- In Häusern, die schräg zur Karte stehen, waren Verkäufer und Kunden um den Hauswinkel verdreht (im geprüften Kiosk 100°) und schauten am Spieler vorbei. `Pedestrian.face(yaw)` rechnet jetzt in der Welt,
  `check_shop_doors` prüft es.
- Unter 60 Bildern je Sekunde drehte das Modell weiter, während die Haltung stand, und zog die Füße mit. `_hold_model` hält jetzt auch die Drehung: Fußrutschen beim Gehen (`check_steps`) bei 30 Bildern
  vorher 14 %, jetzt unter der Grenze von 5 %.

**Prüfungen:** Eigene Grenze für Fußrutschen ist 16 cm je Überfall (zuerst 10 geplant); wer 5 m zur Kasse geht, darf mehr (gemessen bis 34 cm). `check_scenarios` ist bei „Reihe umfahren“ und „Bahn erfasst
Passanten“ rot, im alten Stand genauso. `check_steps` (13-mal „springt“) und `check_climb_people` sind mit 30 und 45 Bildern rot, mit 45 im alten Stand genauso; mit 60 ist `check_steps` grün.
`check_steps` meldet bei 45 Bildern außerdem einmal Rutschen bei der Flucht (17 %, Grenze 12 %).

**Fremde Dateien, klein:** `shops/shop_grid.gd`, `shop_customers.gd`, `shop_balance.gd` (Bogen um den Spieler), `pedestrian.gd` (Haken `holdup`, alte Geldbörse entfernt, `face`, `_hold_model`), `figures/ped_feet.gd` (`hurry`), `hands.gd` (`take_thing`), `shops/clerk_work.gd` (`finger_table`),
`shops/shop_system.gd` (Meta `till`, `grid`), `shops/interiors/rooms.gd` und `shop_models.gd` (`TillSpot`).
