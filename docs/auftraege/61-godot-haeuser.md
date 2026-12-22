# Auftrag 61: Häuser, die wie Häuser aussehen (Godot)

Rückmeldung des Spielers: „Die haben zwar so eine Textur, als ob die einen kleinen Bruch hätten, aber keine hervorstehenden Fensterdinger.
Die Häuser sehen von außen noch nicht richtig aus wie Häuser.“

Technik und Messwerte: `godot/docs/haeuser.md`.

## Schritt 1: Probe (22.12.2026, fertig, wartet auf das Ja)

Severinstraße ab der Torburg und Elsaßstraße, 56 Häuser:

- Fenster 13 bis 26 cm tief in der Wand, mit Laibung, Rahmen, Bank und Schatten; dahinter Gardinen, Rollos, Pflanzen oder ein Zimmer.
- Haustypen Gründerzeit, Nachkrieg, Backstein, Naturstein, Altbau; verschiedene Höhen, Erker, Balkone, Zwerchhäuser, Gauben.
- Haustüren in Nischen mit Oberlicht und Stufe, Klingeln, Briefkästen; Fallrohre, Satellitenschüsseln, Blumenkästen.
- Putzrisse und Löcher im Backstein zurückgenommen.
- Schalter „Neue Häuser“ im Pausenmenü, `-- --fassaden=alt|neu`.

## Schritt 2: ganze Karte (erst nach dem Ja des Spielers)

1. Den Stand der Sitzung „3D-Modelle“ einmischen, Welt in der Reihenfolge aus `CLAUDE.md` neu bauen.
2. `build_facades.py --alles`, importieren, `check_facades`, alle Prüfungen, `census` und `perf_stress` erneut.
3. Nach der Abnahme die alten Dateien und den Schalter entfernen.

## Offen und ehrlich

- Nur Standbilder und eine kurze Bildfolge gesehen, keine echte Bildrate (keine Grafikkarte).
- Nachbargrenzen zwischen neuen und alten Häusern sind bis Schritt 2 sichtbar.
- Rückseiten und Brandwände sind schlichter als die Straßenseiten.
