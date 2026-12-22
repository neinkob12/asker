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

## Schritt 2: ganze Karte (vorbereitet, wartet auf die 3D-Modelle auf main)

In einer Arbeitskopie gebaut: 2326 Häuser, `check_facades` 254 359 Punkte ohne Fehler, die übrigen Prüfungen ebenso. Noch zu tun:

1. Den Stand der Sitzung „3D-Modelle“ einmischen, Welt in der Reihenfolge aus `CLAUDE.md` neu bauen.
2. `build_facades.py --alles`, importieren, `check_facades`, alle Prüfungen, `census` und `perf_stress` erneut.
3. Nach der Abnahme die alten Dateien und den Schalter entfernen.

## Offen und ehrlich

- Nur Standbilder und eine kurze Bildfolge gesehen, keine echte Bildrate (keine Grafikkarte).
- Nachbargrenzen zwischen neuen und alten Häusern sind bis Schritt 2 sichtbar.
- Alter Fehler, nicht von den Häusern: Auf Stufe „hoch“ leuchtet aus einer Lage über den Dächern (Blick `hof`) ein weißer Ball auf einem Dach.
  Er ist auch mit `--fassaden=alt` da und fehlt auf Stufe „mittel“, vermutlich ein Bildschirm-Effekt in halber Auflösung.
- Rückseiten und Brandwände sind schlichter als die Straßenseiten.
