# Läden (Auftrag 54, Teil „Läden“, Kurzname `shops`)

Echte Lage, erfundene Namen, betretbare Läden rund um den Chlodwigplatz. Recherche und Zuordnung:
`docs/recherche/laeden-chlodwigplatz.md` (im Hauptordner `docs/`, dort stehen auch die echten Namen; im Spiel keiner).

## Aufbau

```
tools/fetch_places.py        Overture Places holen → docs/recherche/laeden-chlodwigplatz.json (Recherche, wird nicht geladen)
tools/build_shop_targets.py  Soll-Liste nach Hausnummern → docs/recherche/laeden-soll.json, Aussehen je Front → data/shop_fronts.json
tools/build_world.py         Häuser; ruft shop_walls.py: welcher Laden an welcher Wand steht → placement.json "shop_slots" und "doors"
tools/build_shops.py         Namen prüfen, Öffnungszeiten, wer betretbar ist → data/shops.json (+ Tabelle im Recherche-Blatt),
                             ruft am Ende shop_city.py: die Fronten der Stadt → data/shop_fronts.bin
tools/check_shops.gd         Prüfung ohne Bild (Daten, Namen, Lage, Betreten, Kaufen, Verlassen, Speichern)
data/shop_kinds.json       Arten: Name, Schildfarben, Öffnungszeiten, Auslage, Overture-Kategorien, Waren, Namensmuster
data/shops.json            die Läden: Kennung, Art, Name, Tür (Daten-Koordinaten x Ost, y Nord), Blick, betretbar
scripts/shops/             shop_system.gd (System), shop_place.gd (Laden mit Tür), shop_kinds.gd (Daten laden, Zeiten),
                           shop_balance.gd (Stellwerte), clerk_talk.gd, room_door.gd, interiors/kit.gd + rooms.gd (Räume)
```

**Reihenfolge**, jeder Schritt deterministisch:
- Häuser, Straßen oder Bäume geändert: `build_world.py` (rund 5 bis 8 Minuten) → `build_shops.py` (1 bis 2 Minuten). Kein zweiter Weltbau mehr nötig.
- Läden oder Aussehen geändert: `build_shop_targets.py`, dann ebenso (nur Farben, Schilder, Auslagen: ohne Weltbau, `build_shops.py` reicht;
  neue, gestrichene oder andere Breiten brauchen den Weltbau, weil darunter die Fenster des Bausatzes wegfallen).
- Python-Pakete: `numpy`, `shapely`, `trimesh` wie der Weltbau, dazu `brotli`.

## Wer steht wo (`tools/shop_walls.py`, Auftrag 56)

Gerade Wandstücke eines Hauses an derselben Straße bilden eine Kette. Ein Laden kommt an das Haus, in dem sein Adresspunkt liegt, und dort an die Front zur
Straße seiner Adresse; Nähe ist nur der Rückfall (`REACH` 24 m, Zuschläge `WRONG_STREET`, `WRONG_HOUSE`). Hofwände sind keine Ketten, dort steht nie ein Laden.
Mehrere Läden teilen sich eine Kette in der Reihenfolge ihrer Adresspunkte. Am Chlodwigplatz füllen die Läden die Wand ganz (lückenlos bis auf die Praxis in Nr. 18
und das Tor). An Ecken läuft die Front auf die zweite Wand weiter (`side`), auch um ein abgeschrägtes Stück (`turn` 2). Wo die Daten offensichtlich danebenliegen,
hilft `HINT` (Ort), breite Läden stehen in `WIDE`. Bericht im Weltbau: 379 Läden, davon 352 im Haus und an der Straße ihrer Adresse, 35 ohne Front
(fast alle außerhalb der Karte).

Unter einer Ladenfront baut der Weltbau weder Schaufenster noch Türen des Fassadenbausatzes. Schaufenster ohne Laden bleiben leer.

## Ladenfronten nach Fotos (Auftrag 56)

```
tools/front_specs.py         wie jede Front aussieht: von Hand nach Fotos (PHOTO, PHOTO_HOUSES), sonst fest gewürfelt aus der Art
tools/shop_fronts.py         Geometrie je Front und Dateiform; schreibt für sich allein data/shop_fronts_demo.bin (Musterreihen)
tools/shop_city.py           alle Fronten der Stadt; lässt Tische, Schirme und Auslagen weg, wo der Gehweg zu schmal ist oder etwas steht
scripts/shops/shop_fronts.gd ShopFronts: open, follow, update, load_near, load_all, part (Knoten baut world_builder.gd, Gruppe "shop_fronts")
scripts/shops/shop_front.gd  Rollgitter oder Auslage je nach Öffnungszeit, Schild „Geschlossen“, Eingangslicht
shaders/shop_front.gdshader  ein Material für alles: Farbe, Normale, Leuchten und Spiegelung der Scheibe stecken in den Ecken
tools/shot_front.gd          Bilder ohne Stadt; tools/shoot.gd Bilder in der Stadt; tools/check_fronts.gd prüft Daten, Netze, Teile und Ladezeit
```

- **Schild:** Einzelbuchstaben, bunte Buchstaben, Leuchtband, Schreibschrift, Tafel, dazu Ausleger und Fahne. Farben und Charakter folgen dem Foto,
  Namen und Schriftzüge sind erfunden; **keine Logos nachbauen**.
- **Rest der Front:** Markise (auch über Eck, Feld `corner`), Schirme, Tische, Sockel (Klinker, Granit, Holz, Bretter), Auslagen (Obst in Kisten,
  Blumenregale, Ständer, Kreidetafel, Hecke), Graffiti.
- **Rollgitter** (`shutter`: Bauart, Farbe, `night` oder `half`) und Auslage sind eigene Netze je Laden: `ShopFronts.part(key, "gate")` und
  `part(key, "goods")`. Das System `shops` zeigt sie für **alle** Läden in `FRONT_PART_RANGE` (45 m), höchstens ein neues Teil je Bild. Leer stehende Läden haben
  die Art `leer`.
- **Umfahren:** Schirme, Auslagen, Säcke und Kartons werden in der Nähe zu beweglichen Körpern und dabei aus dem Netz geschnitten (`kontakt.md`, „Vor den Läden“).
- **Zwei Stufen:** Zellen von 48 m. Die ferne Stufe (rund 25 Dreiecke je Laden: Wand, Scheiben, Schildband, Markise, Schirme) liegt immer im Speicher; die nahe kommt ab
  `FRONT_LOAD` (55 m bis zum Rand der Zelle) dazu und ersetzt sie. Ein Thread entpackt und legt das Netz an, das Bild danach hängt nur noch ein: höchstens ein Netz oder ein Körper je
  Bild, gemessen rund 0,1 ms (alle zwei Bilder ein Durchgang über die Zellen, rund 0,15 bis 0,3 ms). Am Platz kommen 70 bis 145 Draw Calls und 235.000 bis 360.000 Dreiecke dazu. Beim Start lädt `load_near` die Umgebung hinter dem Ladebild.
- **Einzelne Möbel** (greifbar, `ShopFronts.pieces`): Stühle und Tische stecken im Netz ihrer Zelle. Beim ersten Laden sucht der Thread ihre Ecken (rund 4 ms),
  `hide_piece` lässt sie zusammenfallen und schaltet den Kasten des Tischs ab. Den Körper macht `PhysProps` erst ab `Balance.FRONT_REACH` (2,8 m, im Auto weiter)
  mit dem gleichen Modell aus `front_models.gd`; unberührt wird er wieder Bild, verrückt bleibt er als Bild an der neuen Stelle liegen (bis zum Neustart).
  `guests` trägt `street_people.gd` ein: besetzt = fest. Setzt sich jemand, während das Möbel schon Körper ist, wird es am alten Platz wieder fest. „Im Auto weiter“ rechnet mit dem echten
  Tempo (`main.player_speed`): Ein Sprung (Respawn) weckt nichts. Am Platz hält der Tisch Passanten auf (Ebene 1), und ihre ruhenden
  Knochen schieben nichts weg (`PhysProps._front_mask`; nur solange irgendwo jemand als Ragdoll stürzt, stoßen Körper wieder an). Was in einem Mast oder Kasten steckt, bleibt immer Bild. Obstkisten (`crates_of`, `take_crate`)
  kommen einzeln aus der Auslage; ist sie neu aufgebaut, ist sie wieder voll. **Wer in `tools/shop_fronts.py` Maße oder Farben von `chair`, `table_set`,
  `goods_crates` oder `goods_fruit` ändert, zieht `front_models.gd` und die Farben in `shop_fronts.gd` nach** (`check_fronts` vergleicht beides).
- **Dateiform** (Kopf als JSON, dann Brotli je Netz): Lage 4 × uint16 im Kasten `box` (Godots gepacktes Format), 8 Byte für CUSTOM0 (Farbe, Lichtschein) und CUSTOM1 (Normale,
  Leuchten), zuerst Vierecke mit immer gleichen Indizes (stehen nicht in der Datei), dann der Rest mit uint16. Rund 6 MB für 442 Fronten. Wird sie zu groß: Lamellenabstand
  der Rollgitter in `shop_fronts.py` vergrößern.
- Eine Front steht 0,24 m vor der Wand und bringt Fenster, Tür und Schild mit. Im Mittel rund 1750 Dreiecke, größte etwa 5300.
- Aussehen ändern: Eintrag in `PHOTO`, dann ansehen (`shot_front.gd -- --serie=laden:tag:zu:abstand:seite:datei`, mehrere mit `;`).

## Eine Art ergänzen

1. Eintrag in `data/shop_kinds.json` (Vorlage: ein vorhandener): `id`, `label`, `front` (Schlüssel aus `FRONT_RULES`),
   `sign` {text, bg}, `hours` {mon_fri, sat, sun als [auf, zu] oder null, zu über 24 = nach Mitternacht}, `overture` (Kategorien
   aus Overture, bei Mehrdeutigem `hints` + `hint_categories` für Wörter im echten Namen), `templates` für die Namen,
   `generic` (Wörter, die kein prägendes Wort sind), `wares`, `interior` (leer = nur Schild).
2. `build_shop_targets.py` → `build_world.py` → `build_shops.py` (aus `godot/tools/`).
3. Namenswörter (`{ort}`, `{adj}`, `{sym}`, `{zum}` …) stehen in `name_words`. Das Werkzeug lehnt Namen ab, die echten gleichen,
   ein prägendes Wort mit echten Namen teilen oder auf der Sperrliste (`BLOCKLIST` in `build_shops.py`) stehen.

## Einen Innenraum ergänzen

Jeder Raum ist eine Datei in `scripts/shops/interiors/kinds/<art>.gd` (Klasse `Room<Art>`, Funktion `build(root, title, rng, accent)`),
eingetragen in `ROOMS` und `_build` in `rooms.gd`; `"interior": "<art>"` steht an der Art. Die Funktion gibt ein Dictionary mit
`w`, `d`, `counter`, `clerk`, `clerk_yaw` zurück. Die Tür liegt bei z = +Tiefe/2, der Verkäufer steht hinter der Theke (kleineres z)
und schaut mit `clerk_yaw = PI` zur Tür.

**Baukasten**
- `RoomKit` (`kit.gd`): `shell` baut Boden, Decke, Wände, Leisten, Tür und Fenster; Flächen mit Muster über `surface` und den
  Shader `shaders/room_surface.gdshader` (Fliesen, Dielen, Linoleum, Deckenplatten, Tapete, Vertäfelung). `lamp` ist die einzige
  Lichtquelle (rechnet `LIGHT_SCALE` und die Tageszeit ein). `RoomKit.daylight` (0 Nacht, 1 Tag) setzt `ShopSystem._build_room`
  vor dem Bauen; die Schaufensterscheibe (`room_window.gdshader`) zeigt dann Himmel, Häuser und Straße, nachts mit Laternenschimmer.
- `RoomBatch` (`batch.gd`): Kleinteile (Boxen, Zylinder, Kugeln, Keile) mit Farbe je Ecke werden zu **einem** Netz gebündelt
  (`commit`), samt Kollision (`solid`, `solid_cyl`). So bleibt ein Raum bei etwa 10 Netzen.
- `RoomProps` (`props.gd`): fertige Dinge (Stühle, Tische, Theke mit Kasse, Regale mit Waren, Kühlschrank, Truhe, Flaschen, Dosen,
  Pflanze, Bild, Uhr, Preisschienen, Spielautomat, Tafeln …).

**Abwechslung** je Laden: Der Würfel `rng` stammt aus der Kennung des Ladens. Er wählt eine von zwei bis drei Farbwelten und lässt
zwei bis drei Dinge den Platz oder die Sorte wechseln. Ansehen mit `tools/shot_room.gd -- --art=<art> --samen=<n>`
(`--blick=tuer|theke|oben|fenster|links|rechts`, `--tag=1` für Tag).

**Freihalten (wird von `check_shops.gd` geprüft)**: Am Erscheinungspunkt (0, 0,12, d/2 − 1,4) und auf dem L-Weg bis vor die
Theke (1,2 m breit) steht nichts Festes. Von Augenhöhe und von 3 m vor dem Verkäufer geht eine Sichtlinie zur Brust des
Verkäufers ohne Körper der Kollisionsebene 1. Höchstens 450 Netze je Raum, Bauzeit unter 80 ms, alle Teile auf `RoomKit.LAYER`
ohne Schatten.

Seit Auftrag 56 gibt es dazu `drogerie`, `haushalt` (auch Sonderposten) und `baeckerei_cafe`. Ein einzelner Laden kann einen anderen Raum bekommen
als seine Art: Feld `interior` am Laden in `shops.json` (`ShopKinds.interior`).

## Eine Ware ergänzen

`wares` der Art in `shop_kinds.json`: `{ "id", "name", "price" (Euro), "heal" (Gesundheit), "kind", "stock" }` (zwei bis fünf je Art).
`kind` ist eine von essen, trinken, medizin, pflaster, zubehoer, kleidung, tasche, blumen, buch, dienst (Text in
`ShopWare.KIND_TEXT`); `stock` ist die Höchstzahl im Regal (ab 50 unbegrenzt, etwa Haarschnitt). Dazu optional `joints` (Joints dazu),
`attention` (Polizei-Aufmerksamkeit, negativ = unauffälliger, etwa Kapuzenpulli, Mütze, Sonnenbrille, Haarschnitt) und `bag`
(Tasche: mehr Platz im Korb). Pflaster senden zusätzlich das Ereignis `bandage_used {shop, ware}` (Wunden versorgt).

## Auftrag 55: mehr Läden, Leben, Einkaufen, Klauen, Überfall-Varianten, Ladenschluss

Alles hat einen Schalter in `ShopBalance` (`SHELVES_ENABLED`, `CUSTOMERS_ENABLED`, `THEFT_ENABLED`, `ROBBERY_VARIANTS_ENABLED`,
`CLOSING_ENABLED`, `FRONT_LIGHTS_ENABLED`); auf `false` läuft der Laden wie vorher. Alle Zahlen stehen kommentiert in
`shop_balance.gd`.

**Mehr Läden und Arten.** 67 betretbare Läden in 21 Arten (vorher 24 in 7). Neue Räume (eine Datei je Art in
`interiors/kinds/`): Apotheke, Friseur, Späti, Elektro/Handy, Kleidung/Mode, Blumen, Bücher, Fahrrad, Optiker, Bank, Döner (neu
gebaut). Sie bauen mit `RoomProps2` (Regale mit Warenfach, Kleiderstange, Friseurstuhl, Spiegel, Fahrrad, Blumeneimer, Geldautomat …)
und melden ihre **Warenfächer** (`stations`) und **Standplätze für Kunden** (`spots`) im Ergebnis des Raums. Neue Läden entstehen
über `tools/build_shops.py` (`ENTER_TOTAL`, `ENTER_RADIUS_FAR`), `placement.json` bleibt gleich (`compare_placement.py`).

**Einkaufen am Regal.** Ein Fach (`ShelfSpot`, Ebene 1, 2 cm vor dem Möbel) zeigt „E  <Ware> nehmen (<Preis>)“ oder „ausverkauft“;
E legt die Ware in den **Korb** (`BASKET_MAX`, jede Tasche gibt `BASKET_BAG_BONUS` dazu; Anzeige oben links). Am Tresen sagt der
Verkäufer „E  Bezahlen (<Summe>)“: das Fenster zeigt den Korb mit „Bezahlen“ und „Alles zurücklegen“, darunter weiter die
Schnellkauf-Waren. Bezahlt wird **erst mit Schwarzgeld, dann mit sauberem Geld** (`ShopWare.pay`), jede Ware wirkt
(`ShopWare.apply`). Die Läden der alten Räume (Kiosk, Supermarkt …) haben noch keine Regalfächer; dort gilt nur der Schnellkauf.

**Bestand.** Jede Ware hat `stock` (siehe oben). Genommen heißt Bestand minus eins, zurückgelegt plus eins. Über Spielstunden füllt
es sich nach (`STOCK_RESTOCK_HOURS`), über Nacht ist je Ware fest gewürfelt (`STOCK_DAILY_SOLD_MAX`) etwas „verkauft“ (Tagesgeschäft).
Der Bestand steht im Spielstand (Abschnitt `shops`: `stock`, `bag`).

**Kunden im Laden** (`ShopCustomers`). 0 bis 3 je Laden, fest gewürfelt aus Laden, Tag und Stunde (Mittag und früher Abend voll,
nachts leer, Kneipen und Späti abends) mit der Obergrenze je Art (`CUSTOMER_DENSITY`). `Pedestrian`-Figuren mit festem Aussehen aus der
Ladenkennung, Gruppe `shoppers` (nicht `pedestrians`, darum keine Weltpanik von `crime/panic.gd`), Kinder des Raums. Sie schlendern
zwischen Standplätzen der Art oder stehen in der Schlange an der Kasse (`QUEUE_KINDS`). Zieht der Spieler die Waffe (liest die
Eigenschaft `armory` des Systems `crime`, falls es läuft) oder fällt ein Schuss (`weapon_fired`), heben sie die Hände, rennen dann
auf eigenem Weg zur Tür und sind weg (Ereignis `shop_panic {shop, ped}`).

**Ladendiebstahl** (`ShopTheft`). Ware im Korb und hinaus ohne Bezahlen = geklaut. Der Verkäufer dreht sich ab und zu weg
(Regal einräumen, `CLERK_TURN_*`); sein Sichtkegel ist 100° mit freier Sichtlinie (`ShopCustomers.clerk_sees`). Siehst du ihn nahe
der Tür mit Ware, ruft er, läuft hinter dir her und packt zu (Ware zurück ins Regal, Schubser, selten der Schläger), die Tür ist
dann kurz zu. Wer draußen ist: kleiner Alarmton am Ausgang, Ereignis `crime {kind: "theft", severity}` (unbemerkt klein, bemerkt
größer), bei bemerktem Diebstahl mit Warenwert ab `THEFT_ALARM_VALUE` auch `alarm`. Ereignis `shop_theft {shop, value, seen}`.

**Überfall-Varianten** (`ShopRobberyExt`, ohne `crime/robbery.gd` zu ändern; erst ab Spieltag `VARIANTS_FROM_DAY`, nur in Läden dieses
Systems, die ersten Überfälle bleiben einfach). Je Überfall fest gewürfelt: Tresor mit Zeitschloss
(dauert länger, am Ende mehr Beute), Verkäufer mit Waffe unterm Tresen (schießt, wenn du wegschaust), stiller Alarm (früher
`alarm`, der laute des Verkäufers entfällt dann), Kamera (nach `CAMERA_DELAY` ein `crime {kind: "camera"}`). Gelesen und gesetzt werden nur `robbery.active`, `t`, `clerk`,
`shop` über `game.systems.get("crime")`. Banken sind nicht überfallbar (`CrimeBalance.NOT_ROBBABLE`).

**Ladenschluss, Feiertage, Außenansicht.** Jeder `HOLIDAY_PERIOD`-te Tag ab `HOLIDAY_OFFSET` ist Feiertag: nur Läden mit
`open_on_holiday` haben auf (Hinweis „Geschlossen, Feiertag“). Zu hat ein Laden von außen mit **Rollgitter** und Schild (`ShopFront`,
nur in `SHUTTER_RANGE` gebaut), am Abend leuchtet bei offenen Läden ein **Eingangslicht** (höchstens `FRONT_LIGHT_MAX` gleichzeitig).
Schließt der Laden, während du drin bist, mahnt der Verkäufer und schickt dich nach `CLOSING_GRACE` Sekunden hinaus (die Ware im
Korb kommt zurück, kein Diebstahl); bei Überfall oder Verfolgung wartet er.

**Testmenü** (Ereignis `cheats_collect`): „Zu <Laden>“-Orte für jede Art, „Ladenzeit: Mitternacht/Mittag“, „Läden auffüllen“.
**Prüfung:** `tools/check_shops.gd` (Räume, Daten, Ablauf) und `tools/check_shops2.gd` (Kunden, Regal, Korb, Bestand, Klauen, Schüsse,
Feiertag, Ladenschluss, Bank). `tools/check_shops_edge.gd` prüft Randfälle: Verkäufer fällt aus, während er dich festhält (die Tür
bleibt nicht zu), niedergeschlagener Verkäufer, Neues Spiel im Laden (auch in der Blende), kaputter Bestand im Spielstand,
getroffene Kunden und fertige Kunden im Friseurstuhl gehen zur Tür, liegengebliebene Überfall-Varianten.

**Kunden gehen hinaus** (`ShopCustomers`): Wer getroffen wird (Zustand FLEE der Figur, die dafür das Navigationsnetz der Stadt nähme),
rennt auf dem Raster des Raums zur Tür; wer vom Friseurstuhl aufsteht oder sonst wieder auf den Beinen ist, geht ruhig (`LEAVE_SPEED`).
Nahe der Tür (`FLEE_EXIT_DIST`) gilt er als hinaus; hängt er an einer Möbelkante fest (`FLEE_STUCK_TIME`), verschwindet er nach kurzer Zeit.

## Wie es zur Laufzeit läuft

- `ShopSystem.setup` baut für jeden betretbaren Laden einen `ShopPlace` (dünner Körper vor der Haustür, Ebene 1, Gruppe `shops`).
  Hinweis „E  <Name> betreten“ oder „Geschlossen, öffnet um 8 Uhr“ (Zeit aus `day_night.hour`, Wochentag aus `GameState.weekday`).
- Betreten: Schwarzblende, Innenraum bauen (bei x = 3000 m, Sichtebene 20, Sonne und Mond ausgenommen, eigene Lichter), zwei
  Physik-Schritte warten, Spieler versetzen, Sicherheitsnetz leeren und sein Rückfallziel in den Raum legen. Verlassen:
  Blende, Spieler 1,5 m vor die Tür mit Blick nach draußen, Raum freigeben. Nicht im Auto oder auf dem Rad und nicht in
  einer Blende (`busy_scene`) oder einem Fenster.
- Verkäufer: `Pedestrian` mit Rolle `dealer`, Gruppe `clerks` (nicht `pedestrians`), Meta `shop`; ansprechbar über Meta
  `interactable` (`ClerkTalk`). Das Kauf-Fenster ist `menus.open_custom("shop_buy", …)`; bezahlt wird mit `ShopWare.pay` (erst
  Schwarzgeld, dann sauberes Geld), Wirkung `ShopWare.apply` (Heilung, Joints, Pflaster, Taschen …). Ereignis
  `shop_bought {shop, ware, price}`.
- Spielstand-Abschnitt `shops`: `{ "inside": "<kennung>" }`. Wurde drinnen gespeichert, steht der Spieler nach dem Laden vor
  der Tür des Ladens (erkennt `|x|` oder `|z|` > `OUTSIDE_LIMIT` bei `game_ready`).
- Wacht ein Raum nach Aufgeben oder Festnahme auf, obwohl der Spieler draußen ist (mehr als 80 m vom Raum), räumt `_process` auf
  und sendet `shop_left`.

## Läden ohne Ladebild (Auftrag 62, Teil B)

Bei diesen Läden steht der Raum wirklich im Haus, hinter der eigenen Front: Man läuft durch die Tür, ohne Taste und ohne Schwarzbild, sieht
durchs Fenster den echten Raum und von innen die Straße. Das gilt für **114 von 119 betretbaren Läden** rund um den Platz, bis 100 m für alle.
Fünf bleiben bei E, weil ihr Haus zu klein oder zu schmal ist: `chlodwigplatz-5-blumen`, `chlodwigplatz-2-kiosk`, `severinstr-28-kneipe`,
`severinstr-28-pizzeria`, `annostr-1-kneipe`. `-- --laeden=alt` bringt überall die alte Art zurück; mit den alten Häusern gilt sie auch.

**Jeder Raum richtet sich nach seinem Haus.** `build_shop_rooms.py` sucht je Laden Breite, Tiefe und Türseite, die ins Haus passen und dem Muster der
Art (`KINDS`) am nächsten kommen. Liegt die Tür auf der falschen Seite (`DOOR_BEST`), wird der Raum gespiegelt gebaut (`flip`): Möbel tauschen die
Seite, Schrift und Modelle bleiben richtig herum. Ein Fenster ist entweder ganz offen oder behält seine gemalte Auslage, dann steht die Wand dahinter.
In den Räumen heißt das: Maße immer über `RoomKit.width/depth/from_back` holen, nie fest eintragen. Was in der Laufgasse von der Tür zur Theke oder in
der Wand stünde, fällt von selbst weg, samt Warenfach und Kundenplatz (`RoomKit.fits`, `tidy`). Grundrisse ansehen: `tools/plan_shops.gd`, dann `plan_shops.py`.

Bis 100 m sind neun Läden dazugekommen, deren Art keinen eigenen Raum hat (`NEAR_ROOMS` in `build_shops.py`): fünf Restaurants, Eisdiele, Feinkost,
Reformhaus, Kosmetikstudio. Nicht betretbar bleiben dort zwei Metzger (keine Fleischtheke), zwei Reisebüros (keine Schreibtische) und die Bühne (Saal).

| Datei | Aufgabe |
|---|---|
| `tools/build_shop_rooms.py` | rechnet je Laden Maße, Türseite, Fenster und Spiegelung aus der Hausform (`--liste`, `--bis=<m>`), schreibt `data/shop_rooms.json` und `data/fassaden_loecher.json` |
| `scripts/shops/room_plan.gd` | liest die Pläne: Lage, Umriss, Tür, Laufweg; nennt absichtlich weder `Fassaden` noch Autoloads |
| `scripts/shops/shop_room.gd` | ein Raum: Aufbau in Schritten, Tür, Licht der Figuren, Passanten als Besucher |
| `scripts/shops/shop_system.gd` | wann welcher Raum entsteht, Schwelle (`_come_in`, `_leave_house`), Wege, Ladenschluss, Kunden auf der Straße |
| `tools/check_shop_doors.gd` | Prüfung, in Teilen mit `--nur=laufen,handel,strasse,polizei,stand,vorbei`, `--nur=alt --laeden=alt` und `--nur=alle --teil=1/3` (jeder Laden: hinein, Theke, Regale, Beamte, hinaus) |
| `tools/plan_shops.gd`, `.py` | Grundrisse aller Räume als JSON und Bild; `--eintragen` misst den freien Querweg (`lane_x`) und schreibt ihn in die Pläne |

**Bauen:** `build_shops.py`, `build_shop_rooms.py`, `plan_shops.gd -- --aus=/tmp/plaene.json --eintragen` (sonst fehlt `lane_x`), `shop_city.py`, `build_facades.py --alles`, `build_occluders.py`, `--import`.

**Welche Räume da sind** (`ShopSystem._pick_rooms`, viermal je Sekunde; Werte `HOUSE_*`):

| Abstand zur Tür | Was da ist |
|---|---|
| über 26 m | die gemalte Auslage der Front (Teil `inner`) |
| unter 26 m, Front von hier zu sehen | Raum zum Hineinschauen: Möbel, Licht, Türblätter; höchstens sechs (`HOUSE_MAX`), weg ab 36 m |
| unter 15 m | dazu Körper, Verkäufer, Regale, Kunden; höchstens drei Läden (`HOUSE_LIVE_MAX`), wieder weg ab 30 m |

Wer schneller als 9 m/s vorbeifährt, sieht nur gemalte Auslagen: Es entsteht nichts Neues. Läden hinter dem Rücken kommen zuletzt. Den Raum baut ein
Thread, danach kommt höchstens **ein** Schritt je Bild (Netze, Tür, Körper, Verkäufer, Regale, Leben), für alle Räume zusammen. Weiter weg als 13 m leuchtet nur
eine Lampe je Raum. Solange man nicht hindurch kann, steckt ein unsichtbarer Stopfen in der Öffnung.

Regeln, die Zeit gekostet haben:
- **Im Thread nie `load` eines Shaders.** Er wartet dort auf den Hauptthread; wartet der seinerseits auf den Thread, steht das Spiel. Headless
  fällt das nicht auf, nur mit echtem Bild. Shader der Räume deshalb mit `preload`.
- Der Stopfen muss weg sein, bevor Leute in den Raum kommen, sonst drückt ihn die Physik durch die Rückwand.
- Das Pflaster des Gehwegs läuft unter den Häusern weiter: Der Boden ist 3 cm höher gezeichnet, als man auf ihm geht.
- Sonne, Mond und Laternen lassen die Ebene der Räume (20) aus, die Lampen der Räume die Straße. Figuren wechseln die Ebene an der Tür.
- Wege: Der Laufweg im Raum hat nur `NAV_STREET`. Wer ein Ziel hat (Polizei, Flucht), kommt hinein, wer schlendert, bleibt draußen.
- Für die Fahndung ist so ein Laden kein Versteck, und von der Straße aus gezielt beginnt kein Überfall.
- Regen: Der Shader lässt Tropfen in den sechs nächsten Räumen weg (`room_a`, `room_b`).

Gemessen (headless, nur Rechenzeit des Hauptfadens, keine Bildrate): `perf_stress --lagen=bummel,vorbei` führt an den Läden am Platz entlang.

| ms je Bild | alte Art | mit Räumen |
|---|---|---|
| `bummel`, 5 m/s, vier Läufe: Mittel | 5,8 / 5,9 / 5,2 / 5,3 | 8,0 / 7,9 / 5,7 / 5,6 |
| `bummel`: größter Wert | 24 bis 30 | 26 bis 37 |
| `vorbei`, 15 m/s, ein Lauf: Mittel, größter Wert | 6,8 und 25,8 | 6,5 und 25,0 |

Langsam vorbeigehen kostet also etwas mehr, meist rund 0,4 ms, in zwei Läufen rund 2 ms (Ursache der Streuung nicht untersucht).

`census` am Punkt „Laeden am Platz“: 26 statt 8 Lichter an, 0,92 statt 0,77 Mio. Dreiecke im Bild, 224 Knoten mehr, Zeichenaufrufe gleich. Der längste
Bauschritt ist der Verkäufer (6 bis 9 ms). Was das eine Grafikkarte kostet, hat niemand gemessen.

- `check_shops`, `check_shops2`, `check_shops_edge` und `check_stream2` prüfen die alte Art (`RoomPlan.old_way = true`), sie gilt für fünf Läden und als Rückfall.
- Wer im Laden „vor dem Verkäufer“ rechnet, dreht mit dem Raum (`shops.rooms[id].global_basis`), nie entlang der Weltachsen.
- Innen darf kein Zentimeter Hauswand in den Raum ragen, er steht als heller Streifen da (`CLEAR` in `build_shop_rooms.py`).

Grenzen: Eisdiele und zwei Restaurants nutzen den Raum des Cafés, drei Restaurants die Kneipe, das Kosmetikstudio den Friseur (samt Barbierstange): eigene Räume gibt es
dafür noch nicht. Scheiben halten Kugeln und Blicke auf. Die Tür klingt wie die Wohnungstür (`assets/audio/home/door_0.wav`).

## Schnittstelle für andere Systeme

Gruppe `shops` (je Laden: `shop_id`, `kind`, `title`, `door_pos`, `counter_pos`, `clerk`, `is_open()`), Gruppe `clerks`,
System `current_shop()`, `shop_by_id(id)`, `all_shops()`, Ereignisse `shop_entered`, `shop_left`, `shop_bought`, Marker
`shop:<id>` (Art `shop`). Startargument `--laden=<kennung>` (z. B. `--laden=kiosk-ab12c`; Kennungen in `data/shops.json`).
Auftrag 55, weitere Ereignisse: `shop_taken {shop, ware}` (Ware in den Korb), `shop_theft {shop, value, seen}` (draußen mit Ware),
`shop_theft_noticed` und `shop_theft_stopped {shop, bat}` (Verkäufer bemerkt und packt zu), `shop_panic {shop, ped}` (Kunde erschrickt),
`bandage_used {shop, ware}` (Pflaster bezahlt oder geklaut), dazu `crime {kind: "theft" | "camera"}` und `alarm` (mit `silent: true`
beim stillen Alarm). Abfragen am System: `stock_of(laden, ware)`, `basket_count()`, `basket_total()`, `basket_max()`, `is_holiday(tag)`.
Bilder im Innenraum: `… -- --new --laden=<kennung> --shot=/pfad.png --frames=30 --hour=14` (`--yaw`, `--pitch` drehen den Blick).

## Stellwerte

`scripts/shops/shop_balance.gd` (Lage des Raums, Blenden, Abstand vor der Tür, Korb, Bestand, Kunden, Klauen, Überfall-Varianten, Ladenschluss,
`BAG_MAX` für Taschen, `LEAVE_SPEED`/`FLEE_*` für gehende Kunden); `FRONT_*` für die Ladenfronten); `tools/build_shops.py`
(`ENTER_RADIUS`, `ENTER_MAX_PER_KIND`, `ENTER_TOTAL`, `INTERIOR`: wer betretbar ist und mit welchem Raum), `tools/shop_walls.py` (Zuordnung).

## Bekannte Grenzen

- Overture weiß nicht, ob ein Ort im Erdgeschoss liegt; am Platz und an der Severinstraße sind die Läden mit Fotos abgeglichen (Stand 2022 bis 2024), in den
  Nebenstraßen gibt es nur eine Quelle. Reihenfolge und Breite mehrerer Läden im selben Haus sind dort geschätzt.
- Nur gut 100 der 379 Läden sind betretbar (alle am Platz, deren Art einen Raum hat, dann die nächsten); die übrigen haben nur eine Front.
- Außerhalb der vollen Fronten (ab etwa 55 bis 100 m) steht die ferne Stufe ohne Schrift; beim Wechsel springt das sichtbar um.
- Die Räume sind aus Quadern gebaut und einfach; die Verkäufer sind „dealer“-Figuren (sehen aus wie Hein-Verwandte, rauchen
  oder lehnen sich gelegentlich), das Aussehen kommt aus `person_look.gd`.
- Ein Laden lässt sich nur zu Fuß betreten; Passanten der Straße und die Streife gehen nicht hinein (die Kunden drinnen gehören dem
  Laden). Drinnen laufen Passanten und Streife der Straße weiter (an der Kartenkante); Sonne und Mond sind drinnen ausgeblendet, das
  Umgebungslicht bleibt (nachts dunkel).
- Eigene Öffnungszeiten (`hours` in shops.json) haben nur Läden, zu denen die Recherche welche kennt, sonst gelten die der Art. Die alten Räume (Kiosk, Supermarkt, Imbiss, Café, Kneipe, Waschsalon, Bäckerei,
  Nudelhaus) haben noch keine Warenfächer am Regal, nur den Schnellkauf.
- Kunden und Verkäufer reagieren auf die gezogene Waffe über die Eigenschaft `armory` des Systems `crime` (kein fester Import); läuft
  `crime` nicht, reagieren sie nur auf Schüsse.
