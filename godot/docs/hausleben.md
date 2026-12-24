# Hausleben: Läden, Fenster und Häuser leben (Auftrag 69, Session E)

System `hausleben` (`scripts/hausleben/`), Schalter `-- --hausleben=0` oder einzelne Teile `-- --hausleben=markisen,gitter`. Werte in
`hausleben_balance.gd`, jeder Teil ist ein Knoten mit `setup`, `tick`, `clear`, `cheats`, `save`, `load_state` (alles freiwillig). Prüfung
`tools/check_hausleben.gd [--nur=<Teil>]`, Bilder ohne Stadt `tools/film_hausleben.gd --was=<Teil>`, Klänge `tools/build_hausleben_audio.py`.

## Markisen (`markisen.gd`, `markise.gd`)

Alle 104 Markisen der Karte fahren. Morgens gehen sie mit der Öffnung aus (jeder Laden etwas versetzt), abends vor Ladenschluss ein, dazu bei Regen
(Restaurants, Cafés und Imbisse lassen sie als Dach draußen), immer bei Sturm. Bei Wolken bleibt etwa die Hälfte drin.

- **Antrieb:** Rohrmotor (13 s) oder Kurbel (rund 19 s, ruckt mit jeder Umdrehung). Beim Halt klappern Rohr und Gelenkarme, das Tuch schwingt nach.
- **Tuch:** hängt durch, flattert im Wind (globaler Shaderwert `wind`), altert je Laden, lässt von unten Sonne durch.
- **Regen:** Unter dem Tuch fällt keiner (`rain_roofs`), Leute darunter klappen den Schirm zu. Wasser sammelt sich in der Mulde, tropft von der Kante und
  schwappt beim Einfahren herunter; wer dort steht, wird nass (`got_wet`, `person_splashed`).
- **Spieler:** E an der Kurbelstange kurbelt selbst, Weggehen lässt sie halb offen. Das bleibt drei Spielstunden so und steht im Spielstand.
- **Treffer:** Schüsse stanzen Löcher ins Tuch (höchstens vier, nach 20 Stunden geflickt). `markise_hit {pos, power}` stößt das Gestell an.

Die Stücke, Maße, Farben und Schriftzüge liest `tools/build_markisen.py` aus `data/shop_fronts.bin` nach `data/hausleben_markisen.bin`. **Nach jedem
`build_shops.py` neu laufen lassen**, sonst passt die Summe nicht und es bleiben die festen Markisen. Der eine Haken in den Ladenfronten ist
`ShopFronts.drop_awnings`: Er blendet die festen Ecken aus. Nah (58 m, höchstens 12) steht ein Netz je Markise, alle Fernen sind ein MultiMesh.

## Ereignisse

| Ereignis | Richtung | Inhalt |
|---|---|---|
| `markise_moved` | sendet | `{key, shop, pos, out}`, Bewegung fertig |
| `rain_roofs` | sendet | `{roofs: [{xf, half, back, front, top, dist}]}`, hört das System `life` |
| `markise_hit` | hört | `{pos, power}`, etwas stößt ans Gestell |
