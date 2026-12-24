# Hausleben: Läden, Fenster und Häuser leben (Auftrag 69, Session E)

System `hausleben` (`scripts/hausleben/`), Schalter `-- --hausleben=0` oder einzelne Teile `-- --hausleben=markisen,gitter`. Werte in
`hausleben_balance.gd`, jeder Teil ist ein Knoten mit `setup`, `tick`, `clear`, `cheats`, `save`, `load_state` (alles freiwillig). Prüfung
`tools/check_hausleben.gd [--nur=<Teil>]`, Bilder ohne Stadt `tools/film_hausleben.gd --was=<Teil>`, Klänge `tools/build_hausleben_audio.py`.

## Markisen (`markisen.gd`, `markise.gd`)

Alle 104 Markisen der Karte fahren. Morgens gehen sie mit der Öffnung aus (jeder Laden etwas versetzt), abends vor Ladenschluss ein, dazu bei Regen
(Restaurants, Cafés und Imbisse lassen sie als Dach draußen), immer bei Sturm. Bei Wolken bleibt etwa die Hälfte drin.

- **Antrieb:** Rohrmotor (13 s) oder Kurbel (rund 19 s, ruckt mit jeder Umdrehung). Beim Halt klappern Rohr und Gelenkarme, das Tuch schwingt nach.
- **Tuch:** hängt durch, flattert im Wind (globaler Shaderwert `wind`), altert je Laden, lässt von unten Sonne durch.
- **Regen:** Unter dem Tuch fällt keiner (`rain_roofs`), Leute darunter klappen den Schirm zu, und auf nassem Pflaster bleibt ein trockener Streifen (`_tick_dry`, ein Decal). Wasser sammelt sich in der Mulde, tropft von der Kante und
  schwappt beim Einfahren herunter; wer dort steht, wird nass (`got_wet`, `person_splashed`).
- **Spieler:** E an der Kurbelstange kurbelt selbst, Weggehen lässt sie halb offen. Das bleibt drei Spielstunden so und steht im Spielstand.
- **Treffer:** Schüsse stanzen Löcher ins Tuch (höchstens vier, nach 20 Stunden geflickt). `markise_hit {pos, power}` stößt das Gestell an.

Die Stücke, Maße, Farben und Schriftzüge liest `tools/build_markisen.py` aus `data/shop_fronts.bin` nach `data/hausleben_markisen.bin`. **Nach jedem
`build_shops.py` neu laufen lassen**, sonst passt die Summe nicht und es bleiben die festen Markisen. Der eine Haken in den Ladenfronten ist
`ShopFronts.drop_awnings`: Er blendet die festen Ecken aus. Nah (58 m, höchstens 12) steht ein Netz je Markise, alle Fernen sind ein MultiMesh.

Bilder aus der Stadt (`tools/shot_markisen.gd`) in `docs/bilder/hausleben/`: `markise_platz_neue_front.jpg`, `markise_alte_front.jpg`, `markise_regen_trocken.jpg`,
`markise_vorzeigeplatz_an_aus_an.jpg`, `feierabend_tische.jpg`.

## Rollgitter (`rollgitter.gd`)

Gitter und Rollläden der Läden fahren hörbar hoch und runter, statt um- und auszuspringen: kurz vor Schluss auf halbe Höhe (der Laden räumt auf), nach
Schluss ganz. Eine Lichtschranke hält an, solange jemand darunter steht. Schüsse und Schläge lassen das Blech scheppern. Der Haken in `shop_front.gd` ist
`mover`: Ist er gesetzt, fragt die Front ihn, was zu sehen ist; ohne System schaltet sie wie früher. `gitter_hit {pos, power}` stößt von außen an.

## Mitarbeiter vor der Tür (`helfer.gd`, `helfer_hand.gd`, `helfer_ding.gd`)

Höchstens `HELP_MAX` Leute zugleich, aus dem Vorrat `FigureReserve`. Sie kommen durch die Ladentür, tun etwas und gehen wieder hinein: kurbeln, fegen, Scheibe
putzen (der Schmierfilm verschwindet dort, wo gewischt wird), Blumen gießen, rauchen, in den Regen schauen, das Schild drehen, Ware tragen, schimpfen. Wer
in den **Kehrhaufen** tritt, bekommt es gesagt, und es wird neu gefegt. Andere Teile fragen mit `ask(aufgabe, laden, info)`; Antwort false heißt: Niemand
hat Zeit, der Teil macht es allein. Hände greifen per IK (`HelferHand`, Haltungen in `ACTS`), `hand.err` misst den Abstand zum Griff in Metern.

## Auslagen (`auslagen.gd`) und Türschilder (`schilder.gd`)

Kisten, Ständer und Aufsteller vor den Läden werden morgens einzeln hinaus- und abends hineingetragen oder gerollt. Ist der Spieler weit weg oder springt die
Uhr, stehen sie gleich richtig. Hat jemand etwas umgeworfen oder herausgenommen, bleibt es beim Umschalten. Am Vorzeige-Platz wird die neue Form getragen (`_dress`). Die Türschilder „Offen“ und „Geschlossen“ dreht
der Laden oder der Spieler (E); wer einen offenen Laden zudreht, hört davon.

## Tische, Stühle, Schirme (`tische.gd`)

222 Stücke vor 48 Lokalen. Kurz vor Ladenschluss trägt sie jemand einzeln hinein (das Rollgitter wartet darauf), zur Öffnung wieder hinaus (Schritte aus `auslagen._steps`, je Runde vier Stücke). Wo noch
jemand sitzt, wartet der Tisch. Verrücktes und Umgeworfenes bleibt liegen. Sonnenschirme klappen zu und bleiben als Körper (`Parasol`, `fold`) stehen, den man umfahren kann.
Was drinnen ist, gilt bei `PhysProps` als `gone` (zusätzlich `drin`) und bei `ShopFronts` als versteckt; Gäste und `WalkBlocks` wissen es dadurch von selbst.

## Fenster (`hausteile.gd`, `fenster.gd`, `hausleben_fenster.gdshader`)

`hausteile.gd` liest die Bauteile der neuen Häuser aus `fassaden.bin` (im Hintergrund): `near(art, ort, umkreis)`, Arten `win`, `balkon`, `tuer`, `klima`,
`kasten`. Fenster gehen auf und zu, bei 30 % der schlichten kommt abends der Rollladen, andere ziehen den Vorhang zu, morgens wird gelüftet, bei Regen nicht. Alles
folgt aus Uhr, Wetter und einem festen Wurf (`plan`), gemerkt wird nichts. Ein Rechteck je Fenster liegt 14 mm vor der gemalten Wand, alle zusammen sind
ein Zeichenaufruf. Eingriffe mit `hold(fenster, "open"|"shut"|"curt"|"light", wert, sekunden)`. Bei den alten Häusern (`--fassaden=alt`) ist der Teil aus.

## Bewohner (`bewohner.gd`)

Bis zu fünf Leute in Fenstern und auf Balkonen: herauslehnen, rauchen (die Kippe fliegt auf die Straße), telefonieren, Kaffee, Decke ausschlagen, Blumen gießen.
Eine Beschäftigung ist eine Zeile in `BEW_ACTS` und eine Haltung in `HelferHand`. Reaktionen:

- Schuss oder Explosion: alle weg vom Fenster, nachts gehen ringsum Lichter aus (ein paar an).
- Hupen: tags nach viermal, nachts nach zweimal schimpft jemand; wer nachts sechsmal hupt, bekommt einen Eimer Wasser ab (`got_wet`).
- Klingeln, Klopfen, kaputte Scheibe: Oben geht ein Fenster auf, jemand fragt oder schimpft.
- Ansehen: Wer länger zu jemandem hochschaut, wird gegrüßt.
- Treffer: Sie sind treffbar (`SeatedPerson`). Wer stirbt, hängt über der Bank, bis man weit weg ist.

Die Wand ist undurchsichtig, deshalb steht die Figur mit dem Oberkörper in der Wandebene und die Beine sind ausgeblendet (`cut`).

## Haustüren (`tueren.gd`) und Technik (`technik.gd`)

Haustüren gehen nach innen auf, im Flur springt das Licht an. Leute kommen heraus und gehen ihrer Wege (`shops.adopt_stroller`) oder kommen mit dem Schlüssel
nach Hause. Farbe und Höhe des Türblatts stehen in `data/hausleben_tueren.bin`: **nach jedem `build_facades.py` einmal `tools/build_haustueren.py` laufen lassen**,
sonst passt das offene Blatt nicht zur gemalten Tür. An jede Haustür kann man klopfen (E). Lüfter in Klimageräten drehen sich und brummen; an einem Teil der Lokale hängt abends ein Ausleger mit
Leuchtbuchstaben (nur Gattungen wie „BAR“), der beim Einschalten zuckt, summt und manchmal einen toten Buchstaben hat.

## Rechenzeit

- **Niemand kommt zusätzlich** (`HauslebenSystem.trade`): Tritt jemand aus einem Laden oder Haus, pausiert dafür ein Passant, den gerade niemand sieht. Ist die Figur
  wieder weg, läuft er außer Sicht weiter.
- `pace()` je Teil: Wer nichts bewegt, rechnet nur jedes siebte oder achte Bild. Bewohner und Helfer rechnen ihre Haltung in der Ferne seltener (`_advance`, `_thin`).
- Fällt die Grafikstufe, räumt der abgeschaltete Teil auf (`rest` oder `clear`), sonst bliebe jemand eingefroren am Fenster stehen.
- Messen mit `tools/measure_hausleben.gd`: schaltet im selben Lauf um, damit Passanten und Wetter nichts verfälschen.

## Grenzen

Loggien und Erker haben keine Bewohner.
Ohne Mitarbeiter in Sicht (zu weit, Uhr gesprungen) wechselt alles still in den richtigen Stand.

## Ereignisse

| Ereignis | Richtung | Inhalt |
|---|---|---|
| `markise_moved` | sendet | `{key, shop, pos, out}`, Bewegung fertig |
| `rain_roofs` | sendet | `{roofs: [{xf, half, back, front, top, dist}]}`, hört das System `life` |
| `anprall` | hört | vom System `anprall`: Gitter scheppern, Markisen wackeln |
| `stromausfall` | hört | `{pos, radius}`: Fenster und Leuchtreklame im Umkreis bleiben 90 s dunkel |
| `markise_hit` | hört | `{pos, power}`, etwas stößt ans Gestell |
| `gitter_moved` | sendet | `{key, shop, pos, open}` |
| `gitter_hit` | hört | `{pos, power}` |
| `auslage_geraeumt` | sendet | `{key, shop, out, pos, boxes: [[Lage, Größe]]}`, getragen oder still umgestellt; `out` sagt, ob sie jetzt draußen steht |
| `tische_geraeumt` | sendet | `{shop, out, pos}`, wenn vor einem Lokal alles umgeräumt ist |
| `laden_offen` | sendet | `{shop, open, pos, jumped}`, beim Auf- und Zuschließen, nach Laden und Zeitsprung für alle Läden |
| `kehrhaufen_zertreten` | sendet | `{pos, shop}` |
| `tuerschild_gedreht` | sendet | `{shop, open, pos}`, vom Spieler |
| `tuer_geklopft` | sendet | `{pos}` |

Dazu hört das System `weapon_fired`, `vehicle_blast`, `horn`, `glass_hit`, `feel_used` (Klingel).
