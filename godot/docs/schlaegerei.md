# Schlägerei: Leute schlagen zurück (Auftrag 63, Thema 11)

Rückmeldung des Spielers: „Wenn man Personen schlägt, greifen die eigentlich nie zurück an.“ Vorher waren die Kämpfer nach drei Schlägen bewusstlos,
bevor sie selbst zum Schlagen kamen, und jede gezogene Waffe, auch ein Baseballschläger, ließ alle weglaufen.

## Was passiert

- **Etwa jeder Dritte wehrt sich** (`TEMPER_FIGHT` 0,34, fest je Figur). Er kommt heran, hebt die Fäuste, holt sichtbar aus (0,27 s Schulter zurück,
  dann 0,32 s bis zum Treffer) und nimmt Leben. Er hält mehr aus als andere (`FIGHTER_TOUGH`), sonst wäre es nach drei Schlägen vorbei.
- **Blocken und Ausweichen** wie bisher: Die Vorwarnung von rund 0,6 s reicht dafür. Ein Treffer von dir unterbricht sein Ausholen, aber höchstens
  einmal in 2,2 s. Zwei Leute treffen nie im selben Augenblick (`FIGHT_TURNS`).
- **Wer verliert, gibt auf** (Hände hoch) oder läuft weg, jeder Vierte macht bis zum Umfallen weiter.
- **Waffen:** Vor einer Schusswaffe fliehen fast alle (95 %), vor Messer, Schläger und Flasche etwas mehr als die Hälfte der Kampflustigen.
- **Umstehende** (System `brawl`): Freunde und manche Fremde mischen sich ein, die anderen machen Platz. Nie mehr als drei zugleich. Mal ist man
  allein, mal kommt einer dazu; nach zwei Schlägereien ohne Hilfe kommt sicher jemand.
- **Streit suchen:** Alle paar Minuten zu Fuß rempelt dich jemand an und pöbelt. Bleibst du stehen, schlägt gut die Hälfte zu; gehst du weiter, lässt
  er es. Diese Schlägerei hast nicht du angefangen, Zeugen melden dich deshalb nicht dafür.

## Dateien und Werte

| Datei | Inhalt |
|---|---|
| `scripts/pedestrian.gd` | Kampf der einzelnen Figur (`_do_fight`, `_fight_pose`) |
| `scripts/balance.gd` | alle Zahlen dazu (`FIGHT_*`, `TEMPER_FIGHT`) |
| `scripts/brawl/brawl_system.gd` | Umstehende, Streit suchen, Sprüche |
| `scripts/brawl/brawl_balance.gd` | Häufigkeit, Abstände, Sätze; `JOIN_ENABLED` und `TROUBLE_ENABLED` schalten die beiden Teile ab |
| `scripts/figures/ped_box.gd` | Auswahl und Start der Schläge aus Aufnahmen |
| `scripts/idle_acts.gd` | Armhaltungen `guard_main`, `guard_off`, `windup` |

## Schläge aus Aufnahmen (Auftrag 67, `PedBox`, wartet mit „Neue Schläge“ auf das Ja des Spielers)

Vorher kippte der Oberkörper nach vorn, der Blick ging zum Boden und die offene Hand traf auf Bauchhöhe. Mit `-- --schlag=neu` schlagen die Leute wie die Boxer, von denen auch deine Fäuste kommen.

- `tools/build_brawl.py` → `assets/characters/people/kampf.res`: neun Schläge (links drei Jabs und ein Haken, rechts drei Geraden und zwei Haken) für den Oberkörper; die Beine gehören weiter dem Gehen. Jeder Clip enthält Ausholen, Treffer
  und Rückweg, **der Treffer liegt fest bei 0,59 s. Wer `FIGHT_WINDUP` oder `FIGHT_IMPACT` ändert, ändert `HIT` mit und baut neu.**
- Die Boxer schlagen Serien. `alone` lässt nur einen Schlag übrig, davor, danach und an der anderen Hand steht die Deckung.
- Die Faust trifft auf Gesichtshöhe (`FACE`), das Ausholen ist um `LOAD` deutlicher als in der Aufnahme. Im Schlag macht er einen Schritt auf dich zu und danach zurück (`_punch_step`).
- Bild alt/neu: `bilder/schlaege-gegner-alt-neu.jpg`.
- Finger: eigene Faust (`fist`), weil die der Bibliothek bei unseren Händen offen aussieht. Dieselbe Faust hält auch die Deckung (`box_main`, `box_off` in `idle_acts.gd`).
- `PedBox.prepare` meldet die Clips beim Beginn des Kampfs an; erst im Schlag wäre es ein Bild zu spät und der erste Schlag unsichtbar.

## Gemessen (`tools/check_brawl.gd --n=100`)

| Fall | wehrt sich | flieht | bleibt stehen | liegt |
|---|---|---|---|---|
| ein Faustschlag | 36 | 36 | 27 | 1 |
| drei Faustschläge | 36 | 0 | 0 | 64 |
| gezogene Schusswaffe | höchstens 3 bis 6 | 94 bis 97 | | |

Ein Zweikampf von 12 s kostet ohne Deckung rund 80 von 100 Lebenspunkten, mit Block rund ein Viertel davon, mit Ausweichen nichts.

## Prüfen

`tools/check_brawl.gd` in vier Teilen (`--nur=eins|drei|waffe|umfeld`), dazu `check_game` und `check_melee_game`. Kontaktbogen: `tools/film_brawl.gd`.
Offen: Bewegung und Treffergefühl sind nur an Standbildern und Zahlen beurteilt, nicht im laufenden Spiel.
