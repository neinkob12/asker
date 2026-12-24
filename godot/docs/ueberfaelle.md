# Überfälle: Waffen, Blut, Läden, Polizei (Auftrag 54)

Fiktives Erwachsenen-Spiel, keine echten Waffenmarken, Personen, Gruppen oder Wappen. Keine Kinderfiguren, keine abgetrennten
Körperteile, kein Nachtreten als Spielziel. Der Waffenhändler („Zapp“) ist erfunden.

## Aufbau

`scripts/crime/crime_system.gd` ist das System (Eintrag `crime` in `SYSTEMS` von `main.gd`) und hängt alles zusammen:

| Teil | Datei | Aufgabe |
| --- | --- | --- |
| Waffendaten | `scripts/weapons/weapon_defs.gd` (`WeaponDefs`) | Waffen als Daten (Fäuste, Pistole, Revolver, Schrotflinte, Maschinenpistole, Schläger, Messer), siehe `waffen.md` |
| Waffen des Spielers | `scripts/weapons/armory.gd` (`Armory`) | Besitz, Munition je Art, Auswahl (Q, 1–6, Mausrad), Schießen, Dauerfeuer, Nahkampf, Blutung, Nachladen (R), Spielstand |
| Treffer | `scripts/weapons/shot.gd` (`Shot`) | Strahl, Wirkung auf Passanten, Autos, Gegenstände, Wände |
| Stellwerte | `scripts/crime/crime_balance.gd` (`CrimeBalance`) | alle Zahlen für Blut, Panik, Überfall, Polizei, Händler |
| Blut, Wunden | `scripts/crime/gore.gd` (`Gore`), `gore_balance.gd`, `wound_site.gd`, `crawl_pose.gd`, `cry_voice.gd` | Stufen aus/wenig/viel, Spritzer, Lachen, Tropfspur, Wand- und Fahrzeugblut, Fußabdrücke, Wundmasken, Verbluten, Humpeln, Kriechen, Hilferuf (alles in `docs/blut.md`) |
| Einschüsse | `gore.gd` | Einschusslöcher (Pool 60), Staub, Funken |
| Anzeige | `scripts/crime/crime_hud.gd` (`CrimeHud`) | Munition unten rechts, Fadenkreuz, Raub-Balken, roter Bildrand |
| Klang | `scripts/crime/crime_audio.gd` (`CrimeAudio`) | Schuss, Einschlag, Nachladen, leer, Alarm (WAV aus `tools/build_crime_audio.py`) |
| Überfall | `scripts/crime/robbery.gd` (`Robbery`) | Ablauf, Beute, Alarm, Sperrzeit |
| Panik | `scripts/crime/panic.gd` (`Panic`) | Passanten rennen bei `weapon_fired` weg |
| Waffenhändler | `scripts/crime/arms_dealer.gd` (`ArmsDealer`) | Figur und Kauf-Fenster (Sortiment wechselt täglich) |
| Hände hoch | `scripts/crime/hands_up.gd` (`HandsUp`) | Skelett-Modifier: Hände hoch, ducken, zielen |
| Hände des Spielers | `scripts/hands.gd` | `Mode.GUN`: Pistole aus Quadern, Rückstoß, Zielen, Nachladen |
| Polizei | `scripts/patrol.gd` | feindlich, zielen, schießen, Verstärkung |

Prüfung: `godot --headless --path godot --script tools/check_crime.gd` (72 Prüfungen, läuft nur mit dem System `crime`, Läden
sind Attrappen); Blut und Wunden prüft `tools/check_gore.gd` (103 Prüfungen, ohne Bild). Die Klänge baut `python3 godot/tools/build_crime_audio.py` (numpy).

## Bedienung

* **Mehrere Waffen (Auftrag 55, Einzelheiten in `waffen.md`):** **1–6** wählen (Pistole, Revolver, Schrot, MP, Schläger, Messer), **Mausrad**
  wechselt, **Q** zieht die zuletzt benutzte Waffe oder steckt weg. Die Auswahlleiste unten rechts (über der Munition) zeigt kurz nach jedem Wechsel, was man hat.
* **Q** Waffe ziehen oder wegstecken, **linke Maustaste** ein Schuss je Klick (MP: gedrückt halten), **rechte** zielen (Zoom, kleinere Streuung), **R** nachladen.
  Ohne gezogene Waffe bleibt alles wie vorher (Fäuste, rechte Maustaste = Deckung). Im Auto, auf dem Rad, am Boden und in der Blende
  steckt die Waffe weg.
* Pause-Menü: Schalter **Blut** in drei Stufen (aus / wenig / viel, Standard viel, im Spielstand gemerkt). Aus: nichts Rotes, keine Wundmasken, kein roter Bildrand. Alles dazu: `docs/blut.md`.
* **E** beim Waffenhändler öffnet das Fenster: Waffen und Munition je Art, nur Schwarzgeld. Nicht jeden Tag ist alles im Angebot (die Pistole schon).
* Startargument `--pistol`: Pistole mit vollem Magazin und 48 Schuss Reserve sofort.
* Auf einen Verkäufer zielen (Gruppe `clerks`): Hände hoch, nach `ROBBERY_AIM_HOLD` beginnt der Überfall.

## Stellwerte (alle in `crime_balance.gd` bzw. `weapon_defs.gd`)

Die Werte aller sieben Waffen stehen in `waffen.md`; hier die der Pistole als Beispiel.

**Pistole:** Schaden 28, Zonen Kopf ×2,6 / Körper ×1 / Beine ×0,6 (Gegner haben `Balance.PED_HEALTH` = 55: Kopf ist ein Schuss,
Körper zwei), Magazin 12, Reserve (9 mm, mit der MP geteilt) bis 150, Schussabstand 0,28 s, Streuung 1,2° (Zielen ×0,35, Rennen bis +180 %), Rückstoß 1,7°,
Reichweite 80 m, Lautstärke 70 m, Nachladen 1,6 s, Schaden am Auto 9.

**Passanten:** Panik bis 0,5 s verzögert nach Abstand; Bedrohung ab 11 m (Verkäufer 14 m), Hände oben oder geduckt (40 %), 3–6 s,
dann Flucht; Verletzte fliehen mit 55 % Tempo, Beintreffer unter 50 % Gesundheit werfen um; Tote bleiben 90 s.

**Blut:** höchstens 40 Flecken (bleiben 70 s, verblassen in 35 s), 60 Einschüsse; roter Bildrand 0,55. Seit Auftrag 55 dazu Tropfen
(110), Lachen (14, wachsen unter Verletzten und Toten, trocknen dunkel), Wandspritzer (28), Blut auf Fahrzeugen (24, je Auto 6),
Fußabdrücke (56), Wundmasken (64); alle Zahlen in `gore_balance.gd`. Wer nach einem Treffer unter 80 % Gesundheit liegt, blutet
(0,45 Gesundheit je Sekunde), Beintreffer humpeln oder kriechen, Armtreffer lassen das Handy fallen (siehe `docs/blut.md`).

**Überfall:** Reichweite 9 m, Blickwinkel 28°, Dauer 7 bis 9 s (Trotzige länger, dazu der Fußweg), Alarm nach 2,5 s. Wegsehen: bis 3 s
(`ROBBERY_LOOK_AWAY`), ist die Waffe weg oder der Spieler zu weit, 0,7 s. Sperre 6 Spielstunden nach Erfolg, 2 nach Abbruch. Beute bis rob2 (€, Schwarzgeld; seitdem gilt die Kasse unten): Kiosk 180–320,
Späti 220–380, Supermarkt 380–650, Apotheke 260–460, Elektro 300–520, Tabak 200–340, Kneipe 160–300, Imbiss 100–210,
Bäckerei 90–180, Café 90–190, Friseur 80–160, Kleidung 150–300, sonst 150–300. Nie: Bank, Sparkasse, Post, Heins Büdchen.

**Kasse:** 300 bis 1000 € je Laden und Tag (`Robbery.loot_for`, fest aus Laden und Tag, Spanne je Ladenart in `CrimeBalance.LOOT`). Wie das
Geld auf die Theke kommt, steht unter „Der Verkäufer leert die Kasse“. Es liegt als Haufen da (`pile`), der Spieler nimmt es mit der freien Hand,
sobald er höchstens `TILL_PICK_RANGE` 2,5 m davor steht; nach `TILL_PILE_LIFETIME` 60 s ist es weg. Bei einem Abbruch bleibt liegen, was schon liegt.

**Polizei:** Verbrechen (`CRIMES`): Schuss 60 gesehen / 45 gehört (≤ 45 m), Mord 100/70 (≤ 60 m), Überfall 100, Autodiebstahl 45,
Schlägerei 35 Aufmerksamkeit. Gezogene Waffe in Sicht: +25 je Sekunde. Danach 14 s feindlich, Alarm 90 s. Beamte bleiben ≤ 12 m
stehen, rufen, zielen 1,3 s, schießen alle 1,15 s auf höchstens 30 m. Schaden 11. Trefferchance 62 % bis 5 m, fällt linear auf
7 % bei 30 m; Rennen ×0,55, Gehen ×0,8, Deckung ×0,5, Fahrzeug ×0,5. Von einem Schuss gefällte Beamte (tot oder mit Weste überlebt und am Boden, `shot_down`) rufen Verstärkung (6 s Verzug, je 2, höchstens
6 Beamte, Pause 18 s, kommen vom Kartenrand 190 m, gehen 14 s nach Ende zurück); gefallene Streife wird nach 25 s ersetzt.

**Autodiebstahl:** beim ersten Nehmen eines geparkten oder fahrenden Autos `crime`/`car_theft`; mit 50 % rennt ein Passant im
Umkreis von 45 m als Besitzer auf den Spieler zu (`confront`).

## Der Verkäufer leert die Kasse (Auftrag 66)

Zielst du auf ihn, gerät er in Panik: Er zuckt zusammen, reißt die Hände vor das Gesicht, macht sich klein und zittert. Er hastet einmal zur Kasse,
haut neben die Taste, trifft sie, greift mit beiden Händen in die Lade, rafft **alle Scheine auf einmal** heraus und wirft sie als wirren Haufen
auf die Theke (zwei verliert er unterwegs). Dann schiebt er dir den Haufen hin, weicht zurück und bleibt mit den Händen vor dem Gesicht stehen, solange du
ihn bedrohst. Steht er an der Kasse, dauert das 3 bis 4 s.

**Die Angst ist aufgenommen** (`PanicPose`, `scripts/crime/panic_pose.gd`, Daten `data/angst.json`): sieben Aufnahmen von Schauspielern aus „Emotional
body motion data“ (CC BY 4.0), gebaut mit `tools/build_panic.py`. `HandsUp` legt sie über **jeden** Bedrohten (`up` sechs Arten, `duck` eine), welche Art, steht je Person fest.
Während der Handgriffe geht der Körper nur teilweise mit (`amount_want`), die Hände führt `HoldupAct`; `cower(s, zeit)` gibt eine Hand an die Angst zurück.
Alle Arten nebeneinander: `film_robbery.gd --szene=angst [--art=duck] [--blick=seite]`.

| Datei | Aufgabe |
| --- | --- |
| `scripts/crime/holdup_act.gd` (`HoldupAct`) | gemeinsames Handwerk: Handgriffe der Reihe nach (`beat`), Hände auf Bahnen zu Zielen (`reach`, Arme per IK), Rumpf beugt sich nur so weit wie nötig, Zittern, Atem, Ducken, kleine Seitschritte, Fallenlassen |
| `scripts/crime/till_act.gd` (`TillAct`) | der Ablauf an der Kasse |
| `scripts/crime/till_drawer.gd` (`TillDrawer`) | die Lade mit Fächern |
| `scripts/crime/cash_heap.gd` (`CashHeap`) | die losen, geknickten Scheine: in der Lade, als Knäuel in den Händen (`clutch`), als Haufen (`spill`), verlorene (`lose`), zusammengerafft vom Spieler (`gather`) |
| `scripts/shops/interiors/till_spot.gd` (`TillSpot`) | findet beim Bau eines Raums Kasse und freie Ablage daneben; Meta `till` am Verkäufer |
| `scripts/hand_take.gd` (`HandTake`) | deine freie Hand nimmt ein Ding aus der Welt (`Hands.take_thing`) |

* **Charakter** (fest je Person, `TillAct.temper_of`): ängstlich 42 % (schnell), ruhig 32 %, trotzig 14 % (ist erst 0,8 s starr vor Schreck), Alarmdrücker 12 % (greift unter die Theke:
  Ereignis `alarm` mit `silent`, im Laden hört man nichts).
* **Druck:** Wegsehen lässt ihn zögern (`ROBBERY_HESITATE`), ein Warnschuss oder Schlag macht ihn schneller. Schießt die Polizei, duckt er sich und es ist vorbei.
* **Neue Theke oder Kasse:** Steht das Kassenmodell über `ShopModels.put` da, findet `TillSpot` sie von selbst. Danach `check_robbery --nur=raeume` laufen lassen.
* **Neuer Ablauf:** Von `HoldupAct` erben, in `beat` sagen, was geschieht. `ped.holdup` führt die Figur, solange sie bedroht ist; verlässt sie den Zustand, endet alles von selbst.
* Schneller als `WALK_SPEED` 1,7 m/s nicht: Dazwischen (2,0 bis 2,6) mischen sich Gehen und Joggen, und die Füße rutschen (gemessen).
* Drehen nur mit `_turn` (einmal je Bild), sonst rutschen die Füße unter 60 Bildern je Sekunde.

Prüfung: `check_robbery.gd` (`--nur=raeume|ablauf|weite|strasse`, `--teil=1/3`, mit `--fixed-fps 30`, `45` und `60`): Hand höchstens 30 mm neben Lade, Geld und Theke
(verschiedene Körpergrößen 40 mm), Füße, Zeit, Abbruch zu jedem Zeitpunkt. Filme ohne Stadt: `film_robbery.gd` (`--laden=`, `--blick=`, `--hand=pistol`),
im laufenden Spiel `film_robbery_live.gd`.

**Stirbt er dabei (Auftrag 67):** Der Ablauf bricht ab, die Scheine in seinen Händen fallen, die Kasse springt auf, wenn sie noch zu war. Die ganze Beute gehört
dir, sobald du nah genug am Tresen stehst (`Robbery._leave_money`). Auf der Straße fällt die Geldbörse und lässt sich im Vorbeigehen aufheben
(`ActionRob._ground`). Kunden im Laden erschrecken auch ohne Knall (`ShopCustomers._on_crime`), und bei einem Toten kann man nichts kaufen.

## Die Pistole in der Hand (`hands.gd`)

**Seit Auftrag 55 (Strang hands) baut `WeaponModels` (`scripts/weapons/weapon_models.gd`) die Modelle** (Pistole, Revolver, Schrotflinte,
MP, Schläger, Messer; Marker `Muzzle`, `Grip`, `Support`, `EjectPort`, bewegliche Teile `Slide`, `Mag`, `Hammer`, `Cylinder`, `Pump`, `Bolt`),
`Hands` zeigt sie mit `set_weapon(id)`; Maße, Haltungen und Stellwerte stehen in `godot/docs/haende.md` und `scripts/hands_balance.gd`
(Maßstab je Waffe in `WEAPONS`, Eigenleuchten `GUN_LIFT`). Die alten Namen `gun_slide`, `gun_mag`, `GUN_COLORS`, `GUN_SCALE`, `GUN_HOLD` gibt es
nicht mehr. Die Beschreibung der Haltungen darunter gilt weiter sinngemäß (`GUN_AIM_SHIFT` heißt jetzt `HandsBalance.AIM_SHIFT_LEGACY`).

* **Hüfte:** rechte untere Bildhälfte, Lauf zur Mitte gedreht (`GUN_YAW_HIP`), von oben und links zu sehen (Seite, Oberkante).
* **Zielen** (`set_aim(1)`): die Hände wandern zur Bildmitte (`GUN_AIM_SHIFT`), Gieren auf 0, Kimme und Korn liegen in einer
  Linie im Fadenkreuz; die Stützhand folgt (`GUN_SUPPORT_FOLLOW`).
* **Ziehen und Wegstecken:** `set_gun(true)` hebt die Waffe in `GUN_DRAW_TIME` von unten ins Bild, `set_gun(false)` senkt sie
  erst aus dem Bild, dann geht es zurück in die Ruhe (Zustand `_holstering`).
* **Schuss** (`fire_kick`): Hand kippt (`GUN_RECOIL_DEG`) und wandert zurück, der Schlitten läuft `GUN_SLIDE_BACK` nach hinten,
  Mündungsfeuer sitzt an der Laufspitze.
* **Nachladen** (`set_reload(0..1)`): Waffe kippt, die Stützhand greift zum Griff, das alte Magazin fällt (0,2 bis 0,4), das
  neue kommt von unten (0,55 bis 0,8), zuletzt wird repetiert (0,82 bis 0,96).
* Die Schnittstelle blieb gleich (`set_gun`, `set_aim`, `fire_kick`, `set_reload`).

Bilder: `tools/shot_hands.gd` kennt die Haltungen `gun`, `gun_aim`, `gun_fire`, `gun_draw`, `gun_reload`, `gun_reload2`
(`--only=<name>`), dazu `--grund=hell|dunkel`, `--kreuz` (Fadenkreuz-Markierung in der Bildmitte) und `--dreh=<grad>`.
**Beamte** (`Pedestrian.build_gun`): Dienstpistole mit hellerem Griffstück, Abzugsbügel, Kimme, Korn und dunkler Mündung; sie
ist nur im Zustand `AIM` zu sehen.

## Ereignisse (`Events.send`)

| Ereignis | Daten | von |
| --- | --- | --- |
| `crime` | `kind` (`shot`, `kill`, `robbery`, `car_theft`, `assault`), `pos`, `severity` | Armory, Robbery, System; hört `patrol.on_crime` |
| `weapon_fired` | `pos`, `dir`, `weapon`, `by` (`player`, `police`), `loudness` | Armory, Patrol; hört Panic |
| `robbery_started` | `shop` | Robbery |
| `robbery_finished` | `shop`, `loot`, `success` | Robbery |
| `alarm` | `pos` (Ladentür), `shop` | Robbery; hört `patrol.on_alarm` |

Gruppen: `arms_dealer` (der Händler, nicht in `pedestrians`), `clerks` (Verkäufer, vom Läden-System), `shops` (Läden).

## Neue Methoden an `Pedestrian` (`pedestrian.gd`)

`take_shot(direction, damage, shooter_pos, hit_pos, zone_mults)` → `{zone, damage, killed, ped}`; `die(direction)`;
`threaten(from_pos)` / `release_threat()` (Zustand `THREAT`); `confront(target_pos, fight)`; `panic(from_pos)`; `aim_at(point)` /
`is_aiming()` (Zustand `AIM`, Polizei); `build_gun()`, `flash_gun()`. Neue Zustände `THREAT`, `DEAD`, `AIM`; Variablen `dead`,
`stay_down`, `wounded`, `shot_down`. Signal `shot_taken(from_pos)`. Hein und der Händler nehmen keinen Schaden.

## Neue Methoden an `Patrol` (`patrol.gd`)

`on_crime(kind, pos, severity)`, `on_alarm(door_pos)`, `is_hostile()`, `player_armed()`, `hit_chance(dist, player)`,
`request_reinforcements(immediate)`, `spawn_reinforcements()`, `dismiss_reinforcements()`, `all_cops()`, `active_count()`; Haken
`player_armed_fn`, `shoot_allowed_fn`, Feld `audio`; Signale `shot_at_player(damage, hit, from_pos)`, `reinforced(count)`.
Ohne das System `crime` (Haken nicht gesetzt) bleibt alles beim Alten: verfolgen und verhaften.

## Eine Waffe ergänzen

Siehe `waffen.md`, Abschnitt "Eine Waffe ergänzen": ein Eintrag in `WeaponDefs.DEFS` und in `ORDER`, bei Bedarf ein Modell im Strang
`hands` (`WeaponModels`) und ein Klang in `tools/build_crime_audio.py`. Händler, Testmenü, Auswahlleiste, Spielstand und Anzeige
lesen die Daten.

## Andocken an die Läden (Absprache `shops`)

`Robbery` braucht nur die vereinbarten Felder: ein Knoten in Gruppe `shops` mit `shop_id`, `kind`, `title`, `door_pos`, `counter_pos`,
`clerk`, `is_open()`; der Verkäufer ist ein `Pedestrian` in der Gruppe `clerks` (nicht `pedestrians`) mit Meta `shop` (Knoten oder
`shop_id`), alternativ liefert `systems["shops"].current_shop()` den Laden. `kind` bestimmt die Beute (`CrimeBalance.LOOT`) und
ob er sich ausrauben lässt (`NOT_ROBBABLE`, `NOT_ROBBABLE_IDS`). `tools/check_crime.gd` baut so eine Attrappe (`FakeShop`).
Ein Laden, der mehr will (etwa Kameras), hört auf `robbery_started` / `robbery_finished`.
Mit den echten Läden zusammen prüft `tools/check_together.gd` (Überfall in einer Kneipe: Beute, Alarm an der Ladentür draußen,
Sperre, Zähler im Gerüst). Die Beute für die Arten aus `data/shop_kinds.json` steht in `CrimeBalance.LOOT`; fehlt eine Art,
gilt `default`. Figuren in der Gruppe `protected` (Kontakte der Missionen) nehmen wie Hein keinen Schaden (`Pedestrian.is_protected`).

## Spielstand

Abschnitt `crime`: Waffen im Besitz, Munition (Magazin/Reserve), Blut-Stufe (`blood_level`, ältere Stände: `blood`), Sperrzeiten je `shop_id` (absolute Spielstunde).
„Neues Spiel“ setzt alles zurück (auch Blut auf „viel“), die Streife ersetzt Gefallene, Verstärkung verschwindet. Nach Festnahme und
Aufgeben steckt die Waffe weg, ein laufender Überfall bricht ab und die Streife wird zurückgesetzt.

## Bekannte Grenzen

* Überfall: nur als Bildfolgen ohne Stadt gesehen, Klang von Lade und Scheinen nicht gehört. Beugt er sich weit, blitzt an der Schulter kurz Haut durchs Hemd. Die vier Banken haben keine Kasse.
* Kein Deckungssystem, kein Schießen aus dem Auto, keine Zeugen und Fahndungsstufen, kein Banküberfall.
* Verkäufer rennen nie weg, auch nicht, wenn die Polizei schießt; Umstehende reagieren nur auf Schüsse, nicht aufs bloße Ziehen
  aus der Ferne (Zielen aus ≤ 11 m schon).
* Die Beamten-Pistole (`build_gun`, Knochen `DEF-hand.R`) und die Handhaltung beim Zielen sind nach Bildern ausgerichtet, nicht
  für jede Figurengröße gemessen.
* Das Mündungsfeuer sieht man bei Tag schwach (nur ein kurzer Lichtblitz).
* Zufall der Streuung und der Polizei kommt aus festen Samen (`WEAPON_SEED`, `COP_SEED`, `OWNER_SEED`), die Zeit zwischen den
  Schüssen hängt aber von echter Zeit ab.
