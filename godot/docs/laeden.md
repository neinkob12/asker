# Läden (Auftrag 54, Teil „Läden“, Kurzname `shops`)

Echte Lage, erfundene Namen, betretbare Läden rund um den Chlodwigplatz. Recherche und Zuordnung:
`docs/recherche/laeden-chlodwigplatz.md` (im Hauptordner `docs/`, dort stehen auch die echten Namen; im Spiel keiner).

## Aufbau

```
tools/fetch_places.py      Overture Places holen → docs/recherche/laeden-chlodwigplatz.json (Recherche, wird nicht geladen)
tools/build_world.py       legt in placement.json "shop_slots" ab (jede Haustür) und setzt Schilder und Auslage nach shops.json
tools/build_shops.py       echte Orte → Art → nächste Tür → erfundener Name → data/shops.json (+ Tabelle im Recherche-Blatt)
tools/compare_placement.py prüft, dass die festen Abschnitte von placement.json (Autos, Dinge, Bäume, Bahn …) gleich blieben
tools/check_shops.gd       Prüfung ohne Bild (Daten, Namen, Betreten, Kaufen, Verlassen, Speichern)
data/shop_kinds.json       Arten: Name, Schildfarben, Öffnungszeiten, Auslage, Overture-Kategorien, Waren, Namensmuster
data/shops.json            die Läden: Kennung, Art, Name, Tür (Daten-Koordinaten x Ost, y Nord), Blick, betretbar
scripts/shops/             shop_system.gd (System), shop_place.gd (Laden mit Tür), shop_kinds.gd (Daten laden, Zeiten),
                           shop_balance.gd (Stellwerte), clerk_talk.gd, room_door.gd, interiors/kit.gd + rooms.gd (Räume)
```

Reihenfolge nach Änderungen an Häusern oder Daten: `build_world.py` → `build_shops.py` → `build_world.py` (zweiter Lauf bringt die
Schilder). Der Weltbau ist deterministisch; `compare_placement.py` zeigt, dass Autos, Dinge, Bäume, Bahn, Bus, Haltestelle,
Platz, Startpunkt, Tor, Grundrisse, Türen, Grasbüschel und Büsche gleich blieben (eigener Zufallsstrom je Wand für die Auslage).

## Schilder und Auslage

- Ein Schild bekommt nur ein Haus mit echtem Laden (Eintrag in shops.json). An Schaufenster-Wänden sitzt es im Schildband
  (3,37 m), sonst zwischen Erdgeschoss und erstem Stock (3,0 m). Hinter der Schrift sitzt eine Tafel in der Farbe der Art
  (`world_builder.gd`, `_add_shop_labels`; Schriftfarbe und Tafelfarbe stehen je Art in `shop_kinds.json`: `sign`).
- Schaufenster ohne echten Laden stehen leer (keine Auslage, kein Ausleger-Schild).
- Was vor dem Laden steht, bestimmt `front` der Art (`FRONT_RULES` in `tools/shopfront.py`): Obstkisten, Bistrotische, Aufsteller …

## Eine Art ergänzen

1. Eintrag in `data/shop_kinds.json` (Vorlage: ein vorhandener): `id`, `label`, `front` (Schlüssel aus `FRONT_RULES`),
   `sign` {text, bg}, `hours` {mon_fri, sat, sun als [auf, zu] oder null, zu über 24 = nach Mitternacht}, `overture` (Kategorien
   aus Overture, bei Mehrdeutigem `hints` + `hint_categories` für Wörter im echten Namen), `templates` für die Namen,
   `generic` (Wörter, die kein prägendes Wort sind), `wares`, `interior` (leer = nur Schild).
2. `python3 godot/tools/build_shops.py`, dann `build_world.py`.
3. Namenswörter (`{ort}`, `{adj}`, `{sym}`, `{zum}` …) stehen in `name_words`. Das Werkzeug lehnt Namen ab, die echten gleichen,
   ein prägendes Wort mit echten Namen teilen oder auf der Sperrliste (`BLOCKLIST` in `build_shops.py`) stehen.

## Einen Innenraum ergänzen

In `scripts/shops/interiors/rooms.gd`: Funktion `room_<name>(root, title, rng, accent)` schreiben (Bausteine in `kit.gd`:
`box`, `cyl`, `counter`, `shelf`, `table`, `chair`, `stool`, `lamp`, `text`, `shell`), ein Dictionary mit `w`, `d`, `counter`, `clerk`
zurückgeben, den Namen in `ROOMS` und in `build` eintragen und `"interior": "<name>"` an die Art schreiben. Die Tür liegt immer
bei z = +Tiefe/2, der Verkäufer steht hinter der Theke (kleineres z) und schaut mit `clerk_yaw = PI` zur Tür.

## Eine Ware ergänzen

`wares` der Art in `shop_kinds.json`: `{ "name", "price" (Euro, Bargeld), "heal" (Gesundheit) }`; zwei bis vier je Art.

## Wie es zur Laufzeit läuft

- `ShopSystem.setup` baut für jeden betretbaren Laden einen `ShopPlace` (dünner Körper vor der Haustür, Ebene 1, Gruppe `shops`).
  Hinweis „E  <Name> betreten“ oder „Geschlossen, öffnet um 8 Uhr“ (Zeit aus `day_night.hour`, Wochentag aus `GameState.weekday`).
- Betreten: Schwarzblende, Innenraum bauen (bei x = 3000 m, Sichtebene 20, Sonne und Mond ausgenommen, eigene Lichter), zwei
  Physik-Schritte warten, Spieler versetzen, Sicherheitsnetz leeren und sein Rückfallziel in den Raum legen. Verlassen:
  Blende, Spieler 1,5 m vor die Tür mit Blick nach draußen, Raum freigeben. Nicht im Auto oder auf dem Rad und nicht in
  einer Blende (`busy_scene`) oder einem Fenster.
- Verkäufer: `Pedestrian` mit Rolle `dealer`, Gruppe `clerks` (nicht `pedestrians`), Meta `shop`; ansprechbar über Meta
  `interactable` (`ClerkTalk`). Das Kauf-Fenster ist `menus.open_custom("shop_buy", …)`; bezahlt wird mit `spend_dirty`, Wirkung
  `GameState.heal`. Ereignis `shop_bought {shop, ware, price}`.
- Spielstand-Abschnitt `shops`: `{ "inside": "<kennung>" }`. Wurde drinnen gespeichert, steht der Spieler nach dem Laden vor
  der Tür des Ladens (erkennt `|x|` oder `|z|` > 230 m bei `game_ready`).
- Wacht ein Raum nach Aufgeben oder Festnahme auf, obwohl der Spieler draußen ist (mehr als 80 m vom Raum), räumt `_process` auf
  und sendet `shop_left`.

## Schnittstelle für andere Systeme

Gruppe `shops` (je Laden: `shop_id`, `kind`, `title`, `door_pos`, `counter_pos`, `clerk`, `is_open()`), Gruppe `clerks`,
System `current_shop()`, `shop_by_id(id)`, `all_shops()`, Ereignisse `shop_entered`, `shop_left`, `shop_bought`, Marker
`shop:<id>` (Art `shop`). Startargument `--laden=<kennung>` (z. B. `--laden=kiosk-ab12c`; Kennungen in `data/shops.json`).
Bilder im Innenraum: `… -- --new --laden=<kennung> --shot=/pfad.png --frames=30 --hour=14` (`--yaw`, `--pitch` drehen den Blick).

## Stellwerte

`scripts/shops/shop_balance.gd` (Lage des Raums, Blenden, Abstand vor der Tür); `tools/build_shops.py` (`MAX_COST`,
`WRONG_WALL_PENALTY`, `ENTER_RADIUS`, `ENTER_MAX_PER_KIND`, Obergrenzen für Praxen und Studios über `max_count` in der Art).

## Bekannte Grenzen

- Die Zuordnung echter Orte zu Türen ist eine Annäherung (keine Hausnummern in den Kiezdaten); Overture weiß nicht, ob ein Ort
  im Erdgeschoss liegt. Nur eine Quelle, nichts ist nachgeprüft außer der Waschsalon-Stichprobe.
- Jedes zweite Haus hat Schaufenster (Zufall aus dem Weltbau): Läden an Häusern ohne Schaufenster haben nur Schild über der Tür.
- Die Räume sind aus Quadern gebaut und einfach; die Verkäufer sind „dealer“-Figuren (sehen aus wie Hein-Verwandte, rauchen
  oder lehnen sich gelegentlich), das Aussehen kommt aus `person_look.gd`.
- Ein Laden lässt sich nur zu Fuß betreten; Kunden und Streife gehen nicht hinein. Drinnen laufen Passanten und Streife der Straße
  weiter (an der Kartenkante); Sonne und Mond sind drinnen ausgeblendet, das Umgebungslicht bleibt (nachts dunkel).
- Öffnungszeiten stehen je Art, nicht je Laden.
