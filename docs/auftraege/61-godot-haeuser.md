# Auftrag 61: Häuser, die wie Häuser aussehen (Godot)

Rückmeldung des Spielers: „Die haben zwar so eine Textur, als ob die einen kleinen Bruch hätten, aber keine hervorstehenden Fensterdinger.
Die Häuser sehen von außen noch nicht richtig aus wie Häuser.“

Technik und Messwerte: `godot/docs/haeuser.md`.

## Schritt 1: Probe (22.12.2026, fertig, Ja des Spielers am selben Tag)

Severinstraße ab der Torburg und Elsaßstraße, 56 Häuser:

- Fenster 13 bis 26 cm tief in der Wand, mit Laibung, Rahmen, Bank und Schatten; dahinter Gardinen, Rollos, Pflanzen oder ein Zimmer.
- Haustypen Gründerzeit, Nachkrieg, Backstein, Naturstein, Altbau; verschiedene Höhen, Erker, Balkone, Zwerchhäuser, Gauben.
- Haustüren in Nischen mit Oberlicht und Stufe, Klingeln, Briefkästen; Fallrohre, Satellitenschüsseln, Blumenkästen.
- Putzrisse und Löcher im Backstein zurückgenommen.
- Schalter „Neue Häuser“ im Pausenmenü, `-- --fassaden=alt|neu`.

## Schritt 2: ganze Karte (22.12.2026, fertig)

Alle 2326 Häuser, gebaut auf dem Stand mit den neuen 3D-Modellen (Auftrag 59), Welt in der Reihenfolge aus `CLAUDE.md` neu gebaut.

- Geprüft, alles ohne Fehler: `check_facades` (254 359 Punkte), `check_world`, `check_fronts`, `check_shops`, `check_shops2`, `check_home`,
  `check_graphics`, `check_items`, `check_stream`, `check_stream_edge`, `check_together`, `check_traffic`, `check_holes.py`, `check_placement.py` (Kopie).
- Löcher für die Türen aller 110 betretbaren Läden sind möglich (gerechnet), der Umbau der Läden selbst ist Auftrag 62.
- Danach: die alten Dateien und den Schalter entfernen, sobald der Spieler die ganze Karte abgenommen hat.

## Offen und ehrlich

- Nur Standbilder und eine kurze Bildfolge gesehen, keine echte Bildrate (keine Grafikkarte).
- Alter Fehler, nicht von den Häusern: Auf Stufe „hoch“ leuchtet aus einer Lage über den Dächern (Blick `hof`) ein weißer Ball auf einem Dach.
  Er ist auch mit `--fassaden=alt` da und fehlt auf Stufe „mittel“, vermutlich ein Bildschirm-Effekt in halber Auflösung.
- Rückseiten und Brandwände sind schlichter als die Straßenseiten.
