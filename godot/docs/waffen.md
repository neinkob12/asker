# Waffen: Revolver, Schrotflinte, Maschinenpistole, Schläger, Messer (Auftrag 55, Strang „arms“)

Fiktives Erwachsenen-Spiel. Alle Namen sind erfunden (keine Marken, keine echten Modelle), keine Kinderfiguren, keine abgetrennten
Körperteile, kein Nachtreten als Spielziel: Ein Liegender wird nicht geschlagen und nicht gestochen. Blut hängt weiter an
`Gore.blood_on` (Schalter im Pausenmenü), auch Stiche und Blutungen hinterlassen dann keinen Fleck.

Die Waffen sind **Daten** (`scripts/weapons/weapon_defs.gd`). Armory, Händler, Auswahlleiste, Testmenü, Spielstand und Anzeige lesen
nur diese Daten. Alle Schalter und die übrigen Zahlen stehen in `scripts/weapons/arms_balance.gd`. Ist `ArmsBalance.ENABLED` aus,
gibt es nur die Pistole, wie vor Auftrag 55.

## Die sieben Waffen

| Waffe | Taste | Schaden (Körper) | Magazin | Schussabstand | Besonderheit | Preis |
| --- | --- | --- | --- | --- | --- | --- |
| Fäuste | – | wie vorher | – | – | Standard ohne Waffe, rechte Maustaste = Deckung | – |
| Pistole | 1 | 28 (Kopf ×2,6) | 12 | 0,28 s | 9 mm, Lautstärke 70 m | 650 € |
| Revolver | 2 | 62 (Kopf ×2,4) | 6 | 0,62 s | eigene Patrone, Hahn spannt nach dem Schuss, Lautstärke 95 m | 1.450 € |
| Schrotflinte | 3 | 9 Kugeln à 12 (Kopf ×2,0) | 6 | 0,95 s | Streukegel 4,2°, nah tödlich, weit schwach; lädt einzeln nach; Pumpe; 115 m | 1.900 € |
| Maschinenpistole | 4 | 16 (Kopf ×2,2) | 30 | 0,075 s | Dauerfeuer bei gedrückter Maustaste, Streuung wächst (bis 7°), 9 mm | 2.600 € |
| Schläger | 5 | 46 (Kopf ×1,6) | – | 0,7 s | Ausholen, Kraft vom Tempo, bewusstlos statt tot; leise | 180 € |
| Messer | 6 | 22 (Kopf ×2,2) | – | 0,38 s | schnell, Blutung (3,6 pro Sekunde, 7 s), kann töten; leise | 90 € |

Passanten haben `Balance.PED_HEALTH` = 55: Pistole Kopf ein Schuss, Körper zwei; Revolver Körper ein Schuss; MP Körper vier;
Schrot aus 3 m tötet sicher. Ein Beintreffer des Revolvers tötet nicht gleich (zwei Schuss).

## Bedienung

* **1–6** wählt die Waffe (erneut drücken steckt sie weg), **Mausrad** wechselt durch die Waffen im Besitz, **Q** zieht die zuletzt
  benutzte oder steckt weg. Nach jedem Wechsel gilt eine kurze Pause (`SWITCH_COOLDOWN` 0,25 s).
* **Linke Maustaste:** Fernwaffe schießt (MP im Dauerfeuer, solange gehalten); Nahkampfwaffe holt aus (halten) und schlägt beim Loslassen.
  **Rechte Maustaste:** zielen (Fernwaffen, jede mit eigenem Zoom `aim_fov`). Mit Nahkampfwaffe bleibt die rechte Taste Deckung (außer beim Messer: dort zielt sie zum Werfen, siehe „Messer“),
  der Faustschlag ist gesperrt (`player.melee_drawn`).
* **R** lädt nach. Pistole, Revolver und MP laden das Magazin auf einmal (Rest aus der Reserve), die Schrotflinte **einzeln**: ein
  Schuss bricht das Nachladen ab, die bisher geladenen Patronen bleiben.
* Unten rechts, über der Munition, zeigt die **Auswahlleiste** die Waffen im Besitz mit Tastennummer; sie bleibt nach einem Wechsel 2,6 s sichtbar,
  wenn die Waffe weggesteckt ist. Die Munitionsanzeige unten rechts nennt die Art (9 mm, Revolver-Patronen, Schrot), bei Nahkampf
  nur den Namen. Fadenkreuz je Art: Striche (Pistole, Revolver, MP), weiter Ring (Schrot), Punkt (Nahkampf).
* Startargument `--pistol` (wie vorher): Pistole mit vollem Magazin und Reserve. Neu (Entwicklungshilfe): `--waffe=revolver,bat` oder `--waffe=all` gibt die
  genannten Waffen voll geladen und zieht die erste (`WeaponDefs.parse_arg`).

## Vier Nahkampfwaffen dazu (Auftrag 56)

| Waffe | Taste | Art | Schaden | Preis | Hält |
|---|---|---|---|---|---|
| Brechstange (`crowbar`) | 7 | eine Hand, schräg über die Schulter; harte Beulen am Blech | 38 | 140 € | ewig |
| Schlagring (`knuckles`) | 8 | die normalen Faustschläge, Schaden × 1,8 (`fist.mult`) | 1,8 × Faust | 110 € | ewig |
| Holzlatte (`plank`) | 9 | zwei Hände, von oben | 40 | nur gefunden | 14 Treffer |
| Abgebrochene Flasche (`broken_bottle`) | 0 | Stoß, blutet | 18 | nur selbst gemacht | 8 Treffer |

Abnutzung zählt `Armory.wear` (im Spielstand); die Anzeige nennt „Zustand x %“, am Ende kommt das Ereignis `weapon_broken {weapon, pos}`.
Eine Waffe mit `fist` ist weder Fern- noch Nahkampfwaffe im Sinn von `is_ranged`/`is_melee`: vorher `WeaponDefs.is_fist` fragen.
Die Schwungbahnen stehen in `HandsBalance.MELEE_KEYS`; Fundorte und Flasche in `aktionen.md`.

## Munition je Art

Die Reserve gehört der **Art**, nicht der Waffe: Pistole und MP teilen sich 9 mm (Reserve bis 150, Packung 12 für 45 €), Revolver
hat eigene Patronen (bis 48, Packung 6 für 60 €), Schrot (bis 40, Packung 8 für 70 €). Das Magazin gehört der Waffe
(`armory.ammo[id]["mag"]`), die Reserve `armory.reserves[kind]`. Wer eine Waffe nicht besitzt, kann ihre Munition nicht kaufen
(`noweapon`); Nahkampfwaffen haben keine.

## Schießen

* **Streuung:** Kegel um die Zielrichtung aus Hüfte, Zielen, Bewegung und „Bloom“ (Pistole, Revolver, MP, `spread_gain` je Schuss bis
  `spread_gain_max`; klingt erst ab, wenn eine Weile (`BLOOM_HOLD_FACTOR` Schussabstände) nichts fiel, mit `spread_recover`
  Grad je Sekunde).
* **Schrot** schießt `pellets` Strahlen in einem Kegel (`pellet_spread_deg`); der Schaden fällt mit der Entfernung
  (`falloff`: bis `near` Meter voll, bei `far` nur noch `min`). Ein Knall meldet ein Ereignis, nicht eins je Kugel; ein Passant,
  den mehrere Kugeln treffen, stirbt einmal.
* **Stoß:** Revolver (4,4 m/s) und Schrot (6,8 m/s, einmal je Getroffenem, nicht je Kugel) werfen einen Getroffenen, der taumelt oder stirbt,
  zurück (`knockback`, weit weg schwächer; Standard des Taumelns sind 2,4 m/s). Schalter `KNOCKBACK_ENABLED`.
* **Dauerfeuer** meldet `weapon_fired` und `crime` nur alle 0,3 s (`AUTO_EVENT_INTERVAL`), der erste Schuss nach einem Waffenwechsel
  sofort; Tote melden sich immer.
* Pause zwischen Schüssen trägt den Überhang des Bildschritts mit (`cooldown`), damit die MP echte 13 Schuss je Sekunde schafft.

## Schussgefühl (Auftrag 65)

Jeder Schuss drückt: in die Hand, in den Blick, ins Ohr und in die Wand. Alles rechnet mit echter Zeit (geschlossene Federn oder feste
Teilschritte von 1/240 s) und ist damit bei 30, 60 und 144 Bildern je Sekunde gleich (`check_gunfeel`).

| Datei | Aufgabe |
|---|---|
| `scripts/weapons/gun_recoil.gd` (`GunRecoil`) | Rückstoß im Blick: `DATA` je Waffe (Stoß je Schuss, erster Schuss, Obergrenze, Seite, Wandern, Halten, Rückweg). Der Blick wandert wirklich, also wandern auch die Kugeln |
| `scripts/hand_motion_data.gd` (`SHOT`) | Stoß in Hand und Arm, Verschluss, kleiner Stoß am Kopf (`haende.md`) |
| `scripts/weapons/muzzle_fx.gd` (`MuzzleFx`) | Mündungsfeuer: kleiner Gasball und kurzer Strahl, ein Bild lang, jedes Mal anders hell, wird addiert (am Tag fast unsichtbar, nachts deutlich); dünner Rauch, ein heißer Lauf raucht nach |
| `scripts/weapons/gun_fx.gd` (`GunFx`) | Rauch, Staub, Splitter, Funken, Löcher und liegende Hülsen in sechs `MultiMesh` (höchstens sechs Zeichenaufrufe, beim Schießen entsteht kein Knoten) |
| `scripts/weapons/shot_surface.gd` (`ShotSurface.of(hit)`) | Material eines Treffers: `stone`, `asphalt`, `metal`, `glass`, `wood`, `earth`, `plastic`; Fenster der Häuser aus der Wandtafel |
| `scripts/weapons/gun_place.gd` (`GunPlace.at`) | Ort des Halls: Straße, Gasse, Raum, Station (sieben Strahlen, das Ergebnis wird gemerkt) |

* **Maßstab ist die echte Waffe** (Wunsch des Spielers vom 23.12.2026: „deutlich weniger“, „keine Pistole sprengt sich vorne weg“):
  * Das Feuer dauert in Wirklichkeit ein bis zwei Tausendstel Sekunden, also steht es höchstens ein Bild. **Kein Stern, keine langen Zungen.**
  * Die Mündung ist nach rund 30 ms ganz oben und geht in etwa einer Viertelsekunde ohne Nachfedern zurück. Weitester Weg je Schuss: Pistole 6° und
    2 cm, Revolver 12° und 3,5 cm, Schrotflinte 6,5° und 5,5 cm (Schulter), MP 1° und 1 cm. `check_gunfeel` hält Unter- und Obergrenzen.
  * Der Schlitten ist nach 50 ms wieder vorn. Der Blick selbst wackelt kaum, das Bild zoomt nicht.
  * Kupfergeschosse schlagen aus Blech fast keine Funken, Putz gibt eine handgroße Staubwolke.
  * Winkel und Wege sind geschätzt (leichte Waffe, schwerer Arm), gemessene Winkel waren nicht zu finden; belegt sind Dauer des Feuers und Zeitfolge:
    stärkster Druck nach etwa 14 ms, Hub nach etwa 18 ms, das Handgelenk selbst steigt kaum (Loeffler 2014, PLOS ONE, Sensoren am Handgelenk).
* **Fertige Animationen** aus dem Netz geprüft: Die Pistole von DJMaesen (OpenGameArt, CC BY 4.0) kippt 13° nach unten, federt über eine Sekunde nach, ihr
  Schlitten braucht 130 ms. Nichts davon ist übernommen. Pakete auf itch.io
  ließen sich nicht laden (Sperre gegen automatische Abrufe).
* **Gegenhalten:** Zieht der Spieler die Maus gegen den Rückstoß, verbraucht das zuerst den Weg des Rückstoßes (`counter`). Danach sinkt der Blick nicht unter das Ziel.
* **Pausenmenü „Rückstoß“:** sanft, normal, stark (`user://rueckstoss.cfg`). Die Kamerabewegung der Hände folgt mit.
* **Hülsen** fliegen in der Welt, nicht an der Kamera, schlagen hörbar auf und bleiben liegen (die letzten 48).
* **Neues Material:** Eintrag in `GunFx.LOOK`, Klang `impact_<sound>` in `CrimeAudio.FILES`, Erkennung in `ShotSurface`.
* **Trefferzeichen** am Fadenkreuz springt kurz auf, bei einem Tod größer und in Warnfarbe (`crime_hud.gd`). Das Fadenkreuz stößt bei jedem Schuss auf.
* Aus dem Auto: Feuer am Fenster, der Wagen ruckt (`DRIVEBY_JOLT`), Hülsen fallen nach draußen.
* Bilder: `tools/build_gun_fx.py` (`assets/fx/`, danach `--import`). Ansehen: `tools/film_ego.gd -- --nur=mp,schiessen,revolver,schrot,wand`
  (`--sek=1.6` kürzt, `--material=metal` wählt die Wand), im Spiel `tools/shot_gunfeel.gd`.
* Offen: nur an Bildfolgen beurteilt, die Klänge hat niemand gehört.

## Nahkampf

* Treffer geht über einen Kegel vor der Kamera (`arc_deg`, ganz nah auch seitlich) bis `reach`; Wände und Autos zwischen Kamera
  und Ziel zählen (Sicht wird geprüft). Liegende, Tote und geschützte Figuren (Kontakte, Hein, Händler) werden nicht getroffen.
* **Schläger:** Maustaste halten holt aus (`charge_max` 0,55 s): Kraft bis ×1,55. Rennen gibt bis +40 % (`speed_mult`). Ein Schlag, der die
  Gesundheit auf 0 bringt, macht **bewusstlos** (`stay_down`, K.O. wie `Pedestrian.State.KO`), nicht tot; der Getroffene taumelt
  mit dem Stoß (`impulse` m/s) oder fällt als Ragdoll. Kopftreffer ×1,6.
* **Messer:** wie ein Schuss (`take_shot`, tötet, wirft Verwundete um), dazu eine **Blutung** (`bleed_dps`): bis zu 12 Blutende gleichzeitig
  (`BLEED_MAX_TRACKED`), sie ziehen Gesundheit ab, tropfen unterwegs Blut und verbluten (Ereignis `bled_out`, danach `crime`/`kill`).
  Ein gesunder Passant überlebt zwei Stiche samt Blutung.
* **Zeugen:** Wer in `witness_radius` (Schläger 14 m, Messer 9 m) um einen Treffer steht, rennt weg (`Pedestrian.panic`, je weiter, desto später bis
  `MELEE_PANIC_DELAY_MAX`); Beamte, Verkäufer, Bewusstlose und Geschützte bleiben (das regelt `panic`). Schalter `MELEE_PANIC_ENABLED`.
* **Fahrer auf Rad und Roller** (Strang `riders`): Ein Hieb auf einen Körper mit `take_punch` ruft es mit einem Teil des Schadens
  (`MELEE_RIDER_DAMAGE_SCALE`), Schüsse gehen über `take_shot` (`Shot.apply`, Treffer wie bei einem Passanten). Ohne das System geht beides an die Welt.
* Beamte werden nicht bewusstlos geschlagen (`role == "officer"`: normaler Treffer).
* **Pause und Menü:** Ein Menü hält das Spiel an; wer gerade ausholt, holt danach nicht weiter aus (kein verspäteter Schlag, `NOTIFICATION_PAUSED`).
  Dasselbe gilt für eine Blende (Ladentür) und eine freie Maus.
* Treffer auf Auto, Gegenstand oder Wand: Schlaggeräusch, kleiner Stoß auf Gegenstände (`MELEE_PROP_SPEED`), nie ein Einschussloch.

## Messer (Auftrag 66: zustechen und werfen)

* **Stechen:** Linke Maustaste, wenn jemand im Blick und bis 1,6 m nah ist (`KnifeBalance.REACH`, Entfernung bis zur Haut aus `BodyHit`). Die Klinge geht genau dort hinein, wo der Blick
  liegt (Tiefe je Körperteil `DEPTH`), bleibt kurz stecken und kommt wieder heraus; das Opfer reagiert an dieser Stelle. Ist niemand nah genug, schneidet das Messer wie bisher.
* **Leise von hinten:** Im Rücken (±60°) mit `BACK_POWER`; nur wer bis 7 m nah ist und hinsieht, erschrickt. Getroffene rufen 6 s nicht. Tat und Zeugen laufen über dieselben Ereignisse wie bei anderen Waffen.
* **Werfen:** Rechte Maustaste halten hebt das Messer und zeigt den Bogen, dann links werfen. Es dreht sich im Flug (`TURN`), steckt in Körper, Holz, Erde, Kunststoff und Reifen (Reifen verliert Luft), prallt von
  Stein und Blech ab und liegt danach da. **E** hebt es auf, auch aus Körpern. Steckt es in jemandem, der weiterläuft, fällt es nach 9 bis 15 s heraus. Geworfene Messer stehen im Spielstand (`knives`).
* **Wunden:** Jeder Treffer mit der Klinge hinterlässt eine Stichwunde, die weiterblutet (`docs/blut.md`, „Stich- und Schusswunden“).
* **Wo:** Ablauf `weapons/knife.gd` (`KnifeWork`), Werte `knife_balance.gd`, fliegendes Messer `thrown_knife.gd`, Bewegung der Hand `hand_stab.gd` (`HandStab`), Griff `knife_stab_r` in `HandsBalance.GRIPS`.
  `STAB_ENABLED` und `THROW_ENABLED` schalten beides einzeln ab.
* **Prüfen und ansehen:** `check_knife` (mit `--fixed-fps 30`, `45` und `60`), Bildfolgen `film_knife.gd` (`--mode=stich|ruecken|wurf|holz|stein|reifen`).
* **Offen:** nur Bildfolgen ohne die Stadt gesehen, Klang nicht gehört, Blutstufe „aus“ nur durch die Prüfung belegt.

## Verbrechen und Panik

| Waffe | `crime` | Wirkung |
| --- | --- | --- |
| Pistole, MP | `shot` | wie bisher: gesehen 60, gehört 45 (Reichweite 45 m) |
| Revolver, Schrot | `shot_loud` (neu in `CrimeBalance.CRIMES`) | gesehen 60, gehört 55, Reichweite 65 m |
| Schläger, Messer | `assault` | Schlägerei (35 Aufmerksamkeit, nur wenn gesehen), **kein** Schussalarm, keine Panik in der Ferne (`silent`) |

`weapon_fired` trägt `loudness` (Pistole 70 m, MP 85, Revolver 95, Schrot 115) und `silent`; `Panic` nutzt nur `loudness`.
Polizei und Überfall reagieren auf **Schusswaffen** (`armory.drawn()`); `armory.armed()` ist wahr bei jeder Waffe, auch Nahkampf.

## Waffenhändler

`ArmsDealer.stock_for(day)` würfelt das Angebot **je Spieltag fest** (Samen `DEALER_STOCK_SEED` + Tag): die Pistole steht immer
da (`DEALER_PISTOL_ALWAYS`), jede weitere Waffe mit `DEALER_STOCK_CHANCE` 62 %, mindestens `DEALER_MIN_EXTRA` 2 weitere. Munition
je Art steht immer in der Liste. Die Liste scrollt, wenn das Fenster klein ist (`DEALER_CHROME`, `DEALER_LIST_MAX`; geprüft bei 1600×900,
1280×720 und 1024×600). Gründe einer Ablehnung (`buy_weapon`): `owned`, `stock`, `money`, `unknown`; bei `buy_ammo`:
`noweapon`, `full`, `money`, `unknown`. Nur Schwarzgeld. Ist `DEALER_ROTATION_ENABLED` aus, steht immer alles da.

## Schnittstellen (für andere Systeme)

* Armory: `give(id, mag := -1, reserve := -1)`, `add_ammo(kind_or_weapon, n)`, `reserve_of(kind)`, `mag()`, `drawn()` (Fernwaffe in der
  Hand), `armed()` (jede Waffe), `melee_drawn()` (Nahkampfwaffe in der Hand), `owned_list()`, `draw(id := "")`, `holster()`, `select_slot(n)`, `cycle(step)`,
  `try_fire(dir)`, `try_melee(charge, instant, dir_override)`, `bleeding_count()`, `current_def()`, `current_spread()`.
  Signale `drawn_changed`, `weapon_changed(id)`, `fired`, `swung`, `reload_finished`.
* Ereignisse (`Events`): `weapon_fired {pos, dir, weapon, by, loudness, silent}`, `crime {kind: shot|shot_loud|assault|kill, pos,
  severity}`, `melee_hit {target, weapon, pos, damage, zone, killed, stunned}`, `bled_out {target, pos}`.
* Hände (Strang `hands`): Die Armory ruft nur über `has_method` `hands.set_weapon(id)` (sonst `set_gun`), `hands.swing(kind)`
  (`"bat"`/`"knife"`, sonst `punch`) und `hands.set_windup(0..1)` (optional). Das Feld `hold` jeder Waffe nennt die Haltung
  (`"pistol"`, `"two_hand"`, `"melee_swing"`, `"knife"`), die Modell-IDs sind die Waffen-IDs.
* Testmenü: ein Knopf je Waffe (geht auch in „Alles holen“) und je Munitionsart, über `cheats_collect` im System `crime`.

## Spielstand

Abschnitt `crime` → `armory`: `{owned, ammo: {id: {mag}}, reserves: {kind: n}, last}`. **Alte Stände** (Pistole mit `reserve`
je Waffe) laden: die Reserve wandert auf `9mm`, das Magazin bleibt, `last` wird die Pistole. Unbekannte Waffen im Stand werden ignoriert;
fehlt der Abschnitt, ist nichts im Besitz. Kaputte Typen (`owned` keine Liste, `ammo`-Eintrag keine Zahl …) und Werte außerhalb der Grenzen
(Magazin über der Größe, Reserve über der Obergrenze der Art, negative Zahlen) werden abgefangen. Hat der Spieler beim Laden eine Waffe in der
Hand, die der geladene Stand nicht kennt, steckt er sie weg; kennt er sie, bleibt sie gezogen (ohne halbes Nachladen oder Ausholen).
„Neues Spiel“ setzt alles zurück. Die Blutenden werden nicht gespeichert (eine Blutung
dauert höchstens 7 s).

## Klänge

23 neue WAV aus `tools/build_crime_audio.py` (numpy, feste Samen; die alten Klänge sind byte-gleich geblieben): `revolver`, `shotgun`,
`smg` (je mit Varianten), `pump`, `hammer`, `shell`, `reload_revolver`, `reload_smg`, `swing_bat`, `swing_knife`, `thud_body`, `stab`.
Seit Auftrag 65 sind die Schüsse neu: `gun()` schichtet Schlag, Körper und Bass, je fünf Fassungen (MP sechs), nie zweimal dieselbe hintereinander.
Der Hall ist eine eigene Datei je Ort (`tail_street`, `_alley`, `_room`, `_station`) und läuft höchstens alle 0,22 s an. Dazu Einschläge je
Material (`impact_*`) und Hülsen (`casing_*`, `casing_shot_*`). Messung: `python3 tools/audit_audio.py --only crime` (71 Dateien, 0 Mängel; Tabelle in `klangprobe.md`).

## Neue Gegenstände (Auftrag 58)

Alle Waffen, Bierflasche, Handy, Ware, Wurfdinge (Stein, Dose, Ziegel), Getränkekasten, Geld (Beute auf dem Tresen, Bündel in der Hand), Geldbörse,
Sporttasche, Joint, Zigarette und Patronenhülsen haben neue Formen und Oberflächen (erst fünf als Probe, nach der Zustimmung des Spielers der Rest).
Schalter: Pausenmenü „Neue Gegenstände“, Start mit den alten: `-- --gegenstaende=0`.

| Datei | Aufgabe |
|---|---|
| `scripts/items/item_look.gd` | Schalter, Netze, geteilte Materialien, Einkleiden von Waffen, Handy und Tütchen; kennt keine Autoloads |
| `scripts/items/bottle_view.gd` | Bild der Flasche: nah Glas mit Bier, ab 7 m und auf „niedrig“ ein undurchsichtiger Körper |
| `scripts/items/item_view.gd` | Bild aller übrigen Dinge in der Welt: nah fein, ab 7 m und auf „niedrig“ das Netz `<name>_fern`, ausgeschaltet das alte |
| `shaders/gegenstand.gdshader` | alles Undurchsichtige: Stoff aus dem Sammelbild, blanke Kanten, Spiegelung, Regentropfen |
| `shaders/gegenstand_glas`, `_folie`, `_schirm` | Flaschenglas mit gerechnetem Bierspiegel, Folie, leuchtender Bildschirm; je eine Lage |
| `tools/build_item_textures.py` | Sammelbild mit 24 Feldern (4 × 6; gleiche Reihenfolge in `NAMES`, `G_*` im Shader und `slices` der `.import`-Dateien) (`assets/items/farbe.png`, `flaeche.png`) |
| `tools/build_items.py`, `build_items_more.py` | Formen aus Blender: die ersten fünf, alle übrigen (`assets/items/gegenstaende.glb`), danach `--import` |

* **Griffe:** `WeaponModels` baut die alten Modelle weiter; `ItemLook.dress_weapon` tauscht nur die Netze. Marker und grobe Formen (`shapes`) bleiben, also
  sitzen die Finger und der Zeigefinger am Abzug genau wie vorher. Nur an der Flasche ist der Griff neu: Der Daumen steckte 18 mm im Glas, jetzt liegt er davor.
* **Überall gleich:** Dienstpistole der Beamten, Handys der Passanten, Flaschen am Boden, beim Tragen und Werfen, Fundwaffen, Umriss im Auswahlrad. Die
  Pfandflaschen (`build_finds.py`) tragen dasselbe Etikett.
* **Ware:** `Hands.start_handover(dauer, true, sorte)` zeigt Blüten in der Farbe der Sorte, bei Platanenharz eine Platte, bei Veedelsmische Krümel (`ItemLook.GOODS`).
* **Noch ein Gegenstand:** Form in `build_items_more.py` mit einem Feld aus `NAMES`, Stoff wenn nötig in ein Feld des Sammelbilds, in der Welt `ItemView.create(name, altes_netz)`, in der Hand `ItemLook.dress`.
* Prüfen: `tools/check_items.gd` (Sekunden). Bilder: `tools/shot_items.gd` (gestellt oder mit `--welt` auf dem Platz, `--alt` für vorher).

## Eine Waffe ergänzen

1. Eintrag in `WeaponDefs.DEFS` (Felder im Kopf der Datei) und der Kennung in `ORDER`; bei neuer Munition in `AMMO_KINDS` und `AMMO_ORDER`.
2. Modell in `WeaponModels` (Strang `hands`, gleiche ID), Klang in `tools/build_crime_audio.py` (`sound`, `reload_sound`) und in
   `CrimeAudio.FILES`.
3. Fertig: Händler, Auswahlleiste, Testmenü, Spielstand und Anzeige lesen die Daten. Gehört die Waffe zu einer neuen Verbrechensart,
   Eintrag in `CrimeBalance.CRIMES`.

## Prüfen

`tools/check_gunfeel.gd` (Sekunden): Rückstoß bei 30, 60 und 144 Bildern, Gegenhalten, Feuer, Hülsen, Materialien, Hall, Klänge.
`godot --headless --path godot --script tools/check_arms.gd` (190 Prüfungen, 45 bis 110 s je nach Last): Daten, Auswahl, Munition je Art, jede Fernwaffe
(Ereignis, Verbrechen, Lautstärke, Schussabstand), Schadenszonen und Schüsse bis zum Tod, Schrot (Kugeln, Abfall, ein Knall),
Dauerfeuer (Rate, Streuung, Meldungen), Nachladen (auch einzeln), Nahkampf (Kraft, Ausholen, K.O., Stoß, Liegende, Welt), Blutung,
Lautstärke, Zeugen, Haken für Fahrer im Verkehr (Attrappe), Spielstand neu und alt, Händler (Sortiment, Kauf, Gründe, Fenster in drei Größen), Anzeige samt Lage der Leiste, Klänge, Testmenü. Randfälle (Gegenprüfung, 75 Prüfungen; mit erfasster Maus 84) in `tools/check_arms_edge.gd`: Laden mit gezogener Waffe, kaputte Spielstände, Waffe ohne Magazin-Eintrag, Ausholen bei Menü
und Blende, Wegstecken im Schlag, Durchschalten, freigegebene Blutende, Neues Spiel (F9) mitten im Schlag, Händler an den Rändern, die Tasten 1 bis 6 und Q über echte Eingabe-Aktionen. Maustaste und Mausrad lassen sich kopflos nicht erfassen (`Input.mouse_mode` bleibt sichtbar):
dieser Teil der Prüfung läuft dort nur mit erfasster Maus; er wurde einmal mit erzwungener Erfassung durchlaufen (Ausholen, Schlag, MP-Dauerfeuer 14 Schuss in einer Sekunde, Rad, Rad bei offenem Menü). `tools/check_arms_all.gd` (15 Prüfungen, alle Systeme): jede Waffe gegen Zivilist, Beamten, Verkäufer, Kunden und Händler; nach 700 Bildern hängt niemand im Taumeln,
Ragdoll oder Aufstehen; Dauerfeuer in eine Menge; Neues Spiel mitten im Feuer. Dazu weiter `check_crime.gd`
(69, an das Munitionsmodell angepasst) und `check_cheats.gd` (49).

Bild der Anzeige (Leiste, Munition, Fadenkreuz; ohne die Stadt, Sekunden): `xvfb-run -a godot --path godot --rendering-driver vulkan
--resolution 1280x720 --script tools/shot_arms_hud.gd -- --bild=/abs/pfad.png --waffe=shotgun` (auch `pistol`, `revolver`, `smg`, `bat`, `knife`).

## Bekannte Grenzen

* Waffenmodelle und Schwung kommen aus dem Strang `hands`; ohne ihn zeigt der Schläger die Fäuste (Fallback `punch`) und alle
  Fernwaffen die Pistole (`set_gun`).
* Kein Waffenwechsel im Auto, keine Aufsätze, kein Waffenfund in der Welt (Kauf oder Testmenü).
* Der Schläger wirft keine Figuren über große Strecken: Stoß und Ragdoll sind bewusst moderat (`impulse` 5,5 m/s).
* Gehört wurde nichts: Die Klänge sind nach Zahlen geprüft (Spitze, Anfang, Ende), nicht nach Gehör.

## Trefferflächen (Auftrag 65)

`scripts/body_hit.gd` (`BodyHit`) fragt nicht mehr eine Kapsel, sondern Hüllen um das gezeichnete Netz: 17 Knochengruppen, längs in Scheiben
geteilt, je Kleidungsstück vorberechnet (`tools/build_hit_hulls.gd` nach `assets/characters/people/hit_hulls.bin`). Sie folgen jeder Haltung,
auch im Liegen, im Fallen und auf dem Rad. **Wer Personen-Netze neu baut, baut danach die Hüllen neu.**

- `BodyHit.ray(…)` liefert Punkt, Knochen, Teil (`head`, `chest`, `belly`, `arm`, `leg`) und Zone für den Schaden. Ein Arm vor der Brust dämpft nur,
  wenn dahinter kein Rumpf ist (`torso_behind`).
- Die Zone geht als Meta `shot_zone` am Körper an `take_shot`.
- Gemessen gegen das Netz (`tools/check_body_hits.gd`, Mittel über alle Haltungen): Treffer neben der Haut 55,4 % → 13,2 % (höchstens 6 cm daneben),
  Schüsse durch sichtbare Haut 42,3 % → 0,4 %. Bei Liegenden und Radfahrern ging vorher alles durch.
- Ansehen: `tools/film_koerper.gd -- --mode=flaechen` (rot Kopf, gelb Rumpf, grün Arme, blau Beine).

### Alle Figuren sind treffbar (Auftrag 67)

**Eine Stelle für alle:** `BodyHit.cast(tree, von, nach)` kennt zwei Gruppen und sonst nichts. `Shot`, Messer, Schläger, Faust, Würfe und Explosionen
fragen dort; niemand geht mehr selbst `pedestrians`, `clerks` und `shoppers` durch.

| Gruppe | Wer | Trägt sich ein |
| --- | --- | --- |
| `bodies` (`BodyHit.BODIES`) | jeder `Pedestrian`: Straße, Kunden, Verkäufer, Beamte | von selbst in `Pedestrian._ready` |
| `seated_people` (`BodyHit.SEATED`) | wer in einem Fahrzeug sitzt oder steht: `SeatedPerson` (Bahn und Bus), `CarOccupant` und `SeatGhost` (Autos, `verkehr.md`) | beim Hineinsetzen (`attach`, `add`) |

- **Wer eine neue Figur baut, die kein `Pedestrian` ist, hängt ihr einen dieser Knoten an.** Vergisst man es, wird `check_everyone_hit` rot: Es sucht
  jedes gezeichnete Skelett der laufenden Stadt und schießt darauf, ohne Liste der bekannten Arten.
- Ein Insasse beantwortet `body_ray`, `take_shot`, `take_punch`, `dead`, `host_is` (gehört dieses Blech zu meinem Wagen?). Eine Kugel, die ein Fahrzeug
  trifft, sucht dahinter die Insassen (`Shot.seated_target`), durch Glas voll, durch Blech gedämpft (`THROUGH_METAL`).
- Trefferhüllen werden nur gerechnet, wenn ein Strahl nah genug vorbeikommt; im Leerlauf kostet das nichts.
- **Zusammensacken im fahrenden Wagen:** `BodyStage` lässt den Körper auf einer unsichtbaren Bühne weit über der Stadt fallen und überträgt die Haltung auf
  die Figur, die im Wagen bleibt. Liegt er still, verschwindet die Bühne.
- An Bord von Bahn und Bus bleibt die Waffe in der Hand (`Armory.hands_free`), nur nicht am Steuer. Fahrzeuge sind für die Physik hohl: Was von innen
  auf Wand oder Scheibe trifft, sagen `inside_hit` und `Shot.leave_cabin`.
- Prüfung `tools/check_everyone_hit.gd` (`--nur=alle|bahn|steuer|wurf|laden`, Teile nebeneinander starten), Autos genauer `check_car_people.gd`, Bus
  `check_bus_drive.gd`. Bildfolgen im Spiel: `tools/film_hits.gd` (`--was=gast|fahrer|laden`).
