# Auftrag 66: Überfall wie in GTA (Godot, Runde 4, Session A)

Wunsch des Spielers (gekürzt): Zielt man auf die Person im Laden, soll sie zitternd an die Kasse gehen, das Geld herausholen und auf den Tresen legen. Wer auf
der Straße ausgeraubt wird, soll sein Portemonnaie herausholen und einem das Geld daraus geben.

**Laden:** Schreck, Hände hoch, Weg zur Kasse, Lade springt auf, Bündel für Bündel auf die Theke, Hände wieder hoch und ducken. Vier Charaktere, Wegsehen und
Warnschuss wirken. **Straße:** Geldbörse aus Hose, Jacke oder Umhängetasche, aufklappen, Scheine ziehen, hinhalten; manche reichen die ganze Börse, werfen sie hin oder
wehren sich. In beiden Fällen nimmt die eigene freie Hand das Geld. Aufbau und Werte: `godot/docs/ueberfaelle.md`, `godot/docs/aktionen.md`.

**Geändert an Werten:** Ausrauben dauert 3,4 statt 1,1 s, der Überfall 7 bis 9 s statt 7 s, Wegsehen ist 3 s statt 0,7 s erlaubt. Beute unverändert.

**Gemessen** (`check_robbery`): alle 115 Läden mit Kasse, vier Banken haben keine; drei Körpergrößen, 30, 45 und 60 Bilder je Sekunde, Abbrüche zu verschiedenen Zeiten.
**Gesehen:** Bildfolgen ohne Stadt aus Kiosk, Supermarkt, Pizzeria, Kneipe, Döner und auf leerer Straße.
**Offen:** nicht im laufenden Spiel gesehen, Klänge nicht gehört, keine Bildrate. Bewegungen sind gerechnet, keine Aufnahmen. An der Schulter blitzt beim Beugen kurz Haut durch.

**Fremde Dateien, klein:** `pedestrian.gd` (Haken `holdup`, alte Geldbörse entfernt), `figures/ped_feet.gd` (`hurry`), `hands.gd` (`take_thing`), `shops/clerk_work.gd` (`finger_table`),
`shops/shop_system.gd` (Meta `till`, `grid`), `shops/interiors/rooms.gd` und `shop_models.gd` (`TillSpot`).
