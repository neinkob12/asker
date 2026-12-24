# Alltag: Leute und Tiere (Auftrag 69 H)

System `alltag` (`scripts/alltag/alltag_system.gd`). Es gibt den Leuten Dinge in die Hand und Gründe, unterwegs zu sein, lässt sie auf dich reagieren und
bringt Hunde, Katzen, Ratten, einen Fuchs, Spatzen und Möwen in die Stadt. Abschalten mit `-- --alltag=0`, einzelne Teile mit `-- --alltag=carry,animals`.
Das Aussehen der Leute gehört Auftrag 68 B; hier entstehen nur Dinge, Haltungen und Verhalten. Es gibt keine Kinder als Figuren, und Tieren kann nichts
passieren: Sie haben keinen Treffkörper und fliehen.

## Teile

| Teil | Datei | Was es tut | Daten |
|---|---|---|---|
| `carry` | `carry.gd` | Tüten, Kaffee, Blumen, Rollkoffer, Gehstock … in Händen, auf Rücken und Kopf; pendeln, abstellen, fallen lassen | `carry_data.gd` (`KINDS`, `POSES`) |
| `drops` | `drops.gd` | was herunterfällt: rollt, zerbricht, wird überfahren; Kleckse und Krümel | `carry_data.gd` |
| `doings` | `doings.gd` | kleine Handlungen: niesen, Schuh binden, Schlüssel suchen, Foto vom Tor, Umarmung, Streit, der Bahn hinterherlaufen … | `doings_data.gd` (`DOINGS`) |
| `notice` | `notice.gd` | Rempeln, Aufheben, Helfen, Dreck, Hupe, Knall, Nässe, Anstarren, Verfolgen | Zahlen in `alltag_balance.gd` |
| `places` | `places.gd` | Schachspieler, Lager an der Hauswand, Schlange vor Läden, Zeitung auf der Bank, Jogger, Karneval | `places_data.gd` |
| `animals` | `animals.gd`, `animal_body.gd`, `birds.gd` | alle Tiere | `animal_data.gd` |

Jeder Teil hat `setup`, `tick`, `clear`, `cheats` und, wo nötig, `save`/`load_state`, und darf fehlen. Alle Modelle, Klänge und Tiere lädt
`AlltagSystem._warm` im Hintergrund; davor ruht das System.

## Etwas Neues bauen

- **Ding in der Hand:** eine Zeile in `CarryData.KINDS` (Modell, Halteart `hold`, Haltung `pose`, Gewicht `w`, Alter, Uhrzeit, Wetter). Modelle kommen aus
  `tools/build_alltag.py` oder heißen wie ein Ladenmodell (`ShopModels`). `w = 0`: nur auf Zuruf (`sys.carry_give(ped, key)`).
- **Handlung:** ein Eintrag in `DoingsData.DOINGS`: Schritte mit Dauer `t`, Armhaltungen `main`/`off`, Kopf `nod`/`turn`, Rumpf `bend`/`squat`, Ding `prop`, Satz `say`,
  Weg `go`, Funktion `run`. `w = 0`: nur ausgelöst (`doings.start(ped, key, [], [Ort, Blickziel])`).
- **Schlange vor einer Ladenart:** Zeile in `PlacesData.QUEUES` (Ladenart → was man danach trägt).
- **Hund, Fell, Tierart:** Zeile in `AnimalData.DOGS`/`COATS`; eine neue Art ist eine Zeile in `SPECIES` in `tools/build_animals.py`.

## Wem gehört eine Figur

Treffer und Sturz > Flucht > Bedrohung > Befehle > Alltag (`zusammenspiel.md`). Alltag nimmt nur Leute, für die `sys.is_free(ped)` gilt (nie jemanden mit der Marke `reserve`: Busgäste und
Fahrgäste führt ihr eigenes System, zwei Herren ziehen eine Figur minutenlang hin und her), belegt sie mit
`sys.take(ped, warum)` (Marken `alltag`, `feel`, `keep_live`) und gibt sie mit `sys.let_go(ped)` zurück. Wer Alltag von außen beendet, braucht nichts zu tun:
Wechselt die Figur in Flucht oder Sturz, merkt es das selbst. Haltungen liegen als letzte Schicht in `AlltagPose`, `act_layers.gd` bleibt unberührt.

## Schlange

Sie beginnt erst, wenn jemand Freies wirklich hinkommt (`_who_comes`, `_way_open`), und diese Person ist die erste; dazu müssen die ersten drei Plätze frei sein (`_room`).
**Das Wegenetz kennt Tische und Auslagen vor den Läden nicht**, deshalb fährt eine Kapsel die letzten zehn Meter des Weges ab. Jeder geht dann über das Wegenetz an
seinen Platz, die letzten zwei Meter geradeaus (`_to_place`). Wer 3,5 s nicht vom Fleck kommt (`QUEUE_PATIENCE`, Warten am Bordstein zählt kaum), versucht es neu, beim zweiten
Mal oder nach zu langem Weg gibt er auf und stellt sich eine Minute nicht wieder an. Wer schon steht, ist vor dem dran, der noch läuft. Zeiten laufen in Spielzeit (`sys.clock`).

## Rempeln

Ab 2,4 m/s stößt du jemanden an, ab 4,6 m/s fällt alles aus den Händen (`BUMP_*`), auch das Handy (Riss im Display). Je nach Mensch wird geschimpft oder
entschuldigt, dann sammelt die Person selbst ein, manchmal hilft ein Passant. **E an der Person** hebt bis zu zwei Dinge auf; dafür gibt es Dank.
Gefallenes liegt auf keiner Kollisionsebene und hält nie ein Auto auf.

## Tiere

Vierbeiner sind weiche Körper mit 22 Knochen aus `tools/build_animals.py` (`assets/alltag/tiere/*.json`), mit Fellhüllen bis 6,5 m und grober Stufe ab 13 m. Der Gang ist
gerechnet, nicht aufgenommen (`AlltagAnimal.step`): Schritt, Trab und Galopp gehen ineinander über, ein stehender Fuß wandert genau so schnell nach
hinten, wie der Körper läuft. Man setzt Wünsche (`speed`, `sit`, `lie`, `sniff`, `lift`, `wag`, `look` …), keine Posen.

- **Hunde** (Labrador, Schäferhund, Terrier, Dackel) an der Leine: schnüffeln an Laternen und Bäumen, heben das Bein, begrüßen sich, bellen bei schnellen Leuten und
  gezogener Waffe, ducken sich bei Schüssen. Liegt ihr Mensch, bleiben sie bei ihm. E streichelt (nicht die ängstlichen).
- **Katzen** auf Mauern, Kästen und Bänken: langsam hingehen, sonst sind sie weg.
- **Ratten** nachts (21:30 bis 5:30) an Tonnen und Containern, **Fuchs** nachts (23 bis 5 Uhr), wo Bäume stehen.
- **Spatzen** bei Krümeln und Bänken, **Möwen** am Rhein; sie stehlen Eis, Brezel und Döner. Tauben gehören weiter `life`.

## Ereignisse

Hinaus: `alltag_dropped {ped, kind, pos, by}`, `alltag_helped {ped, count}`, `alltag_petted {animal}`, `alltag_litter {pos, kind}`.
Herein: `horn`, `weapon_fired`, `vehicle_crashed`, `vehicle_exploded`, `person_splashed`, `player_bloody`, `player_washed`, `player_got_up`, `player_outfit`,
`tram_arrived`, `tram_departed`.

Im Spielstand stehen nur zwei Zähler: gegebenes Geld und gestreichelte Tiere. Alles andere entsteht neu.

## Leistung

Teile und Haltungen zusammen: im Mittel 0,12 bis 0,32 ms, Spitze 1,0 bis 1,2 ms, mit Schlange in der Nähe 2,1 bis 2,5 ms (eine Wegsuche, höchstens alle 3 s; `check_alltag -- --nur=lauf`, ohne Grafik, allein laufen lassen). Laufen mehrere
Prüfungen nebeneinander, zeigt `höchstens` 2 bis 13 ms: Das ist Wartezeit auf den Prozessor (Zeitscheiben von 4 ms), nicht Rechenarbeit, nachgemessen mit
`/proc/thread-self/schedstat`. Schach und Lager öffnen nur, wenn ihre Figuren fertig im Vorrat stehen (eine frisch zu bauen kostet rund 12 ms). Dafür sorgen: höchstens 14, 11 oder 6
Träger je Grafikstufe (`EQUIP_MAX`), Haltungen und Tiere nur im Blick (`sys.seen`, gröber als `in_view`, mit Rand), Finger nur bis 5,5 m (`FINGERS`).
`AlltagPose.spent` zählt mit, was im Skelett gerechnet wird: Das steht in keinem Takt und war anfangs das Teuerste.

## Ansehen und prüfen

- Testmenü: „Alltag“, „Alltag: Orte“, „Alltag: Tiere“ (jede Handlung, jedes Ding, jedes Tier, Karneval).
- `tools/check_alltag.gd` mit `--fixed-fps 60`, Teile `--nur=dinge,rempeln,hund,katze,voegel,orte,lauf` (drei nebeneinander gehen gut). `lauf` misst die Zeit je Bild.
- Bilder ohne Stadt: `tools/shot_alltag.gd` (`--was=modelle|tragen|tun|orte|tiere`), in der Stadt: `tools/shot_alltag_live.gd`.
- Neu bauen: `tools/build_alltag.py` (Modelle, danach `--import`), `tools/build_alltag_audio.py` (Klänge, danach `--import`), `tools/build_animals.py` (kein Import nötig).
