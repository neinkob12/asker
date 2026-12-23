# Aktionen: ausrauben, Taschendiebstahl, aus dem Auto schießen, werfen, Nahkampf (Auftrag 55, Strang „actions“)

Fiktives Erwachsenen-Spiel. Beute und Namen sind erfunden. Keine Kinderfiguren, keine abgetrennten Körperteile, kein Nachtreten als
Spielziel; Blut hängt wie überall am Schalter `Gore.blood_on`, dieses System erzeugt keines selbst.

## Aufbau

`scripts/actions/actions_system.gd` ist das System (Eintrag `actions` in `SYSTEMS` von `main.gd`, am Ende der Liste). Es kennt andere
Systeme nur über Ereignisse und `has_method`: Die Waffen (`armory`) holt es sich aus dem System `crime`, die Türen für die Flaschen aus
`shops`, das Testmenü über `cheats_collect`. Fehlt eines, läuft der Rest. `-- --actions=0` oder `ActionsBalance.ENABLED = false` schaltet
alles ab; jede Fähigkeit hat außerdem einen eigenen Schalter (`ROB_ENABLED`, `PICK_ENABLED`, `DRIVEBY_ENABLED`, `THROW_ENABLED`,
`MELEE_ENABLED`). Aus bedeutet: Die Taste tut nichts und es wird nichts gebaut.

| Teil | Datei | Aufgabe |
| --- | --- | --- |
| Stellwerte | `scripts/actions/actions_balance.gd` (`ActionsBalance`) | alle Zahlen mit Kommentar, Schalter |
| Rechnung | `scripts/actions/action_rules.gd` (`ActionRules`) | Beute, Gegenwehr, Erfolg, Wurf- und Schlagkraft; alle Würfe fest aus dem Samen der Figur |
| Ausrauben | `action_rob.gd` (`ActionRob`) | Balken, Beute, Gegenwehr, Zeugen, Sperre |
| Taschendiebstahl | `action_pick.gd` (`ActionPick`) | Rücken-Prüfung, Balken, Erfolg, „Erwischt“ |
| Schießen aus dem Auto | `action_driveby.gd` (`ActionDriveBy`) | Strahl, Streuung, Mündungsfeuer, Q im Auto |
| Werfen | `action_throw.gd` (`ActionThrow`), `throwable.gd` (`Throwable`) | aufheben, ausholen, werfen, Treffer, Splittern, Verteilung vor Türen |
| Nahkampf | `action_melee.gd` (`ActionMelee`) | schwerer Schlag, Kombination, Ausweichen, Schubsen, Ausdauer |
| Anzeige | `actions_hud.gd` (`ActionsHud`) | Balken, Hinweiszeile, Ausdauer, „in der Hand“; eigene Ebene im Glas-Look |

Prüfung: `godot --headless --path godot --script tools/check_actions.gd` (133 Prüfungen, Zahlen statt Bild: Verteilungen über viele Samen,
dann das Spiel mit `--systems=crime,shops,cheats,actions`, auch die Eingabewege: linke Maustaste als Tipp, Halten und Wurf, E im Rücken,
mit Waffe und vor der Flasche). Endet immer mit `quit()`. Haken für Prüfskripte: `test_hold` (E gehalten), `test_attack`,
`test_captured` (Maus erfasst, ohne Fenster nicht möglich).

Randfälle (Prüfer): `godot --headless --path godot --script tools/check_actions_edge.gd` startet das Spiel vier Mal (mit allen Systemen,
nur mit `actions`, mit `--systems=none`, mit `--actions=0`) und prüft: Figuren, die mitten im Ausrauben oder Taschendiebstahl freigegeben
werden; Pause oder Blende beim Ausholen (nichts schlägt oder wirft danach von selbst, kein Balken bleibt stehen); Neues Spiel mit Ding in der
Hand; Spielstand mit 64-Bit-Samen durch JSON und kaputte Abschnitte; Deckel der Wurfdinge; Kombination nur mit ausgeführten Schlägen; Würfe
an geschützten Figuren (Hein); Waffe im Auto steckt bei `--actions=0` weg wie vorher.

## Kleine Eingriffe außerhalb des Ordners

* `player.gd`: `invuln_left` (Unverwundbarkeit, `take_damage` tut dann nichts), `attack_hooked` (das System übernimmt die linke Maustaste),
  `punch_now(power := 0)` (ein Schlag von außen, mit Kraft ein schwerer). Ohne das System bleibt alles wie vorher.
* `weapons/armory.gd`: `shot_exclude` (Körper, durch die ein Schuss geht) und `car_ok_fn` (Callable): Im Auto steckt die Waffe nur weg, wenn es `false` meldet; sonst überlässt das Arsenal
  Schießen und Nachladen im Auto dem System `actions`.
* `crime/crime_balance.gd` und `wanted/wanted_balance.gd`: Verbrechen `robbery_ped` und `pickpocket`.
* `main.gd`: eine Zeile in `SYSTEMS`, eine Zeile in `HELP_TEXT`.
* `crime/crime_system.gd` (`_watch_aim`): Eine eben ausgeraubte Figur wird `ROB_FREE_SECONDS` lang nicht gleich wieder bedroht
  (Meta `rob_free_until` an der Figur), sonst risse das Zielen sie aus dem Weglaufen.

## Bedienung

| Taste | Wirkung |
| --- | --- |
| E bei gezogener Fernwaffe vor einer Figur mit erhobenen Händen | Ausrauben (Balken `ROB_TIME`) |
| E halten im Rücken einer Figur (höchstens 1 m, ±60° um die Rückenlinie) | Taschen durchsuchen (Balken `PICK_TIME`), keine Waffe nötig |
| Q im Auto | Pistole, Revolver oder Maschinenpistole ziehen oder wegstecken |
| Linke Maustaste im Auto | Schuss aus dem Fenster in Blickrichtung (Maschinenpistole: halten), R lädt nach |
| E vor einem Ding (Flasche, Dose, Stein, Ziegel) | aufheben, es sitzt in der Hand; liegen mehrere Dinge da, nimmt E das, worauf man schaut (`aimed`), auch wenn ein anderes näher liegt |
| Linke Maustaste halten und loslassen mit Ding in der Hand | werfen (Wurfkraft nach Haltedauer) |
| Rechte Maustaste halten, dann links, mit gezogenem Messer | Messer werfen; E hebt es wieder auf (`waffen.md`, „Messer“) |
| G | Ding in der Hand vor die Füße legen |
| Linke Maustaste halten (ohne Ding, ohne Waffe) | schwerer Schlag, Kraft steigt von `HEAVY_MIN_HOLD` bis `HEAVY_MAX_HOLD`; ein Tipp schlägt beim Loslassen wie bisher zu |
| A oder D zweimal tippen, oder Alt + Richtung | Ausweichschritt (`DODGE_DISTANCE`), unverwundbar `DODGE_INVULN` |
| F | Schubsen: stößt die Figur weg, kein Schaden; aus dem Lauf (Wucht ab `SHOVE_RAGDOLL_FROM`) fällt sie hin |

## Was passiert

**Ausrauben.** Die Bedrohung kommt aus `crime` (Fernwaffe auf eine Figur, sie hebt die Hände). Dann zeigt der Hinweis „E  Ausrauben“.
Danach führt `PurseAct` (`purse_act.gd`, erbt von `HoldupAct`, siehe `ueberfaelle.md`) die Figur: Die Person ist in Panik (aufgenommene Angst, `PanicPose`), fährt mit einer Hand in
Hose, Jacke oder Umhängetasche, rutscht ab und reißt die Geldbörse heraus. Wie es weitergeht, steht je Person fest (`plan_of`): alle Scheine auf einmal herausreißen und dir mit abgewandtem Gesicht hinstrecken, die ganze Börse reichen, sie dir vor die Füße
werfen (18 %) oder losschlagen. Was hingehalten wird, nimmt deine freie Hand (`Hands.take_thing`). Die leere Börse steckt sie ein oder lässt sie fallen.
Das dauert `ROB_TIME` 1,9 s; schaust du weg, zögert sie (`ROB_HESITATE`), ein Schuss macht sie schneller. Bei einem Abbruch fällt zu Boden, was sie in der Hand hat.
Prüfung `check_robbery.gd --nur=strasse`, Film `film_robbery.gd --szene=strasse --art=notes|whole|throw|fight`.
Beute: 5 bis 120 € Schwarzgeld, schief verteilt (viele kleine Beträge, `ROB_SKEW`), fest aus dem Samen der Figur. Ein Anteil wehrt sich
(`ROB_RESIST_BASE` 7 %, Figuren mit Charakter „fight“ zusätzlich 38 %, im Mittel etwa 16 %): keine Beute, die Figur geht auf den Spieler
los. Sonst rennt sie weg und ruft um Hilfe (`ped_cry`, Ton), Passanten mit Sichtlinie im Umkreis von `ROB_WITNESS_RADIUS` rennen mit. Das
Verbrechen `robbery_ped` geht an die Polizei (Streife, die es sieht, und Zeugen über das System `wanted`). Je Figur gibt es eine Sperre
von `ROB_LOCK_HOURS` Spielstunden. Nie bei Verkäufern, Polizisten, Toten und Liegenden (`why_not`). Das Zielen muss gehalten werden,
Waffe wegstecken oder zu weit weg gehen bricht ab.

**Taschendiebstahl.** Die Erfolgschance ist `PICK_BASE_CHANCE` 68 % plus das Glück der Figur (fest aus dem Samen, ±28 %), minus 16 %, wenn
sie geht, minus bis 22 %, wenn der Spieler rennt. Über 200 Figuren gelingt es bei stehenden etwa 70 %, bei gehenden etwa 58 %, beim Rennen
etwa 50 %. Erfolg: 10 bis 60 € Schwarzgeld, niemand merkt etwas. Misserfolg („Erwischt!“): Die Figur dreht sich um, ruft (Zeugen hören es),
schlägt zu (`PICK_NOTICED_FIGHT` 40 %, sonst weg), und die Polizei kann es sehen (`pickpocket`, kleine Schwere). Sperre `PICK_LOCK_HOURS`.

**Schießen aus dem Auto.** Im Auto (nicht auf Rad und Roller) bleibt eine erlaubte Fernwaffe in der Hand. Der Schuss geht von der Mündung
am linken Fenster (`DRIVEBY_ORIGIN`) zu dem Punkt, den die Kamera ansieht, mit mehr Streuung als zu Fuß (`DRIVEBY_SPREAD` 2,6° plus 0,12°
je m/s Tempo, höchstens 9°). Zu sehen sind Mündungsfeuer mit Rauch, fallende Hülsen und ein Ruck des Wagens (`DRIVEBY_JOLT`), keine Hand; unten in der Bildmitte steht die Zeile „Fenster: Linke Maustaste schießt · R lädt nach · Q steckt weg“. Der Strahl geht durch das eigene Auto (`Armory.shot_exclude`). Schrotflinte, Schläger und Messer stecken beim
Einsteigen weg. Das Arsenal meldet den Schuss wie jeden anderen (`weapon_fired`, `crime`): Zeugen, Panik und Polizei reagieren wie gewohnt.

**Werfen.** Flaschen und Dosen liegen vereinzelt vor Kneipen, Kiosken und Spätis (fest aus `THROW_LOT_SEED`, höchstens `THROW_LOT_MAX`,
nur mit dem System `shops`). Insgesamt höchstens `THROW_MAX_ITEMS` Wurfdinge in der Welt (das älteste verschwindet). Wurftempo 7 bis 17
m/s nach `THROW_CHARGE` Sekunden Ausholen, mit leichtem Bogen (`THROW_ARC`). Treffer an Figuren: Schaden nach Art und Tempo (Ziegel 16,
Flasche 9, Dose 4 bei vollem Wurf), Zucken, Verbrechen `assault`; harte Dinge lassen die Scheibe eines Autos springen; Glas zersplittert
über `THROW_SHATTER_SPEED` (Scherben als Partikel, höchstens sechs Wolken zugleich). Mit gezogener Waffe ist das Ding weggesteckt.
Neue Klänge gibt es nicht: Splittern und Treffer nutzen die vorhandenen Töne `hit`, `click`, `thud` (neue Klänge wären ein eigener Schritt
in `tools/build_crime_audio.py` samt Eintrag in `assets/LIZENZ.md`).

**Nahkampf.** Der schwere Schlag kostet Ausdauer (`STAMINA_HEAVY`), macht bis `HEAVY_DAMAGE_MULT` (2,4) mal den Schaden und wirft ab halber
Kraft um (Ragdoll). Der dritte Tipp-Schlag in `COMBO_WINDOW` Sekunden ist ×1,7 stärker. Ausweichen kostet Ausdauer und hat eine Abklingzeit.
Der Zuschlag kommt über das Ereignis `punch_hit` des Kerns, der den normalen Schaden schon verteilt hat. Die Ausdauer (kleiner Balken
unten links, blendet aus) sinkt beim Sprinten und bei diesen Zügen und wächst von selbst; ohne Rest gibt es keinen schweren Schlag, kein
Ausweichen und kein Schubsen.

Wie es sich anfühlt (Auftrag 56, Bewegungen in `haende.md`, Abschnitt „Faustkampf“): Beim Halten holt die rechte Faust ab
`HEAVY_SHOW_HOLD` sichtbar aus. Schaden, Ton und Stoß fallen genau im Trefferbild der Hände (`strike_contact`), das gilt auch fürs Schubsen mit F
(`begin_shove`; `shove()` wirkt sofort). Ein Tipp in den letzten `PUNCH_BUFFER` Sekunden des Cooldowns geht nicht verloren. Der Spieler geht
mit bis zu `Balance.PUNCH_LUNGE` (0,7 m) in den Schlag, wenn jemand knapp zu weit weg steht (nicht beim Zurückweichen, nicht in der Luft), und
Getroffene rutschen je nach Schlag 10 bis 20 cm weg, beim Haken zur Seite, und ihr Kopf fliegt in Schlagrichtung.

## Hochheben, tragen, werfen (Auftrag 56)

`action_carry.gd` (`ActionCarry`, Kind von `ActionThrow`) macht jedes lose Ding greifbar: alles in der Gruppe `physprops`, das ein
`PhysProps.PropBody` ist. Wer neue Dinge auf die Straße legt, muss nichts anmelden; ein Eintrag in `CarryBalance.KINDS` gibt Namen, Lage und
Griffpunkte, ohne Eintrag fassen die Hände die Kollisionsform an den Seiten.

| Klasse | Masse | Beispiele | Verhalten |
|---|---|---|---|
| leicht | bis 2,5 kg | Flasche, Dose, Karton | rennen geht, weiter Wurf |
| mittel | bis 16 kg | Hütchen, Stuhl, Tisch, Obstkiste, Aufsteller, Kasten, Fahrrad | beide Hände, kein Rennen, langsamer gehen und umsehen, kürzerer Wurf |
| schwer | bis 42 kg | Mülltonne | schleppen (40 % Gehtempo, kostet Ausdauer), Maustaste stößt um |
| zu schwer | darüber | Pflanzkübel | kurzer Versuch, dann „Zu schwer: Pflanzkübel, 55 kg“ |

* **E** hebt an, **linke Maustaste** halten holt aus (Balken, Punkte der Flugbahn aus `ThrowArc`), loslassen wirft, **G** stellt ab,
  **rechte Maustaste** hebt das Ding als Deckung: Es fängt von vorn 88 % eines Schlags ab, ohne Heben 45 %.
* Beidhändig bleibt das Ding ein echter Körper, der mit begrenztem Tempo zur Stelle vor dem Bauch gezogen wird. Deshalb hält ihn jede Wand
  auf, und Schweres hinkt beim Drehen nach. Klemmt es, weicht der Spieler zurück; hängt es fest, rutscht es aus den Fingern.
* Es fällt beim Ziehen einer Waffe, Einsteigen, Telefonieren, Sterben, bei der Festnahme und wenn die Kraft ausgeht. Im Spielstand steht es nicht.
* Treffer rechnet `ThrowHit` aus Masse × Tempo: Zucken, ab `HIT_FALL` Umfallen, Beule, Scheibe; schwere Einschläge verscheuchen Umstehende.
  Das Verbrechen geht über `crime` an die Fahndung.
* **Fundstücke** (`FoundWeapon`): vier Latten, eine Brechstange, ein Schlagring neben festen Ladentüren. Mitgenommenes steht im Spielstand (`found`).
* **Flasche abschlagen:** mit einer Flasche in der Hand R, übrig bleibt die Waffe `broken_bottle`.
* **Auswahlrad:** Das Ding in den Händen meldet sich über `wheel_collect` im Fach „Werfen“.
* **Vor den Lokalen:** Stühle, Tische und Obstkisten der Ladenfronten sind greifbar (`docs/laeden.md`, „Einzelne Möbel“). Sitzt jemand auf dem Stuhl
  oder an dem Tisch, geht es nicht; ein weggetragener Stuhl ist für Gäste vergeben.
* Wer Körper aus der Welt räumt, lässt solche mit `has_meta("carried")` in Ruhe.

Zahlen: `carry_balance.gd`. Prüfung: `tools/check_terrace.gd` (Gast sitzt, Auto durch die Terrasse) und `tools/check_carry.gd` (Bilder mit `-- --bilder=<Ordner>`, Auswahl über die Umgebungsvariable `NUR`).

## Ereignisse
Neu mit Auftrag 56: `carry_started {kind, mass, class, pos}`, `carry_ended {kind, pos, thrown}`, `carry_failed {kind, mass}`,
`carry_blocked {kind, amount}`, `weapon_found {weapon, draw}` (hört `crime`, setzt `taken`), `thrown` mit `mass`, `throwable_hit` mit `power`, `fell`.

Gesendet: `robbery_ped {ped, loot, success, resisted}`, `pickpocket {ped, loot, success}`, `crime {kind: "robbery_ped" | "pickpocket"}`,
`ped_cry {pos}`, `driveby_shot {pos, dir, weapon, spread}`, `throw_picked {kind}`, `thrown {kind, speed}`, `throwable_hit`,
`throwable_shattered {pos, kind}`, `shoved {ped, force}`. Gehört: `punch_hit`, `cheats_collect`, `game_ready`.

## Testmenü (F2, Gruppe „Aktionen“)

„Wurfflaschen erhalten“ (fünf Flaschen in die Hand), „Ziegel, Stein und Dose erhalten“, „Passanten-Szene (Opfer vor dir)“ (die nächste
Zivilfigur steht drei Meter vor dir, mit dem Rücken zu dir: zum Taschendiebstahl heranschleichen, oder Waffe ziehen, zielen, E),
„Ausdauer füllen“.

## Spielstand

Abschnitt `actions`: die Sperren je Figur (Samen → Spielstunde) und die Ausdauer.

## Stellschrauben (alle in `actions_balance.gd`)

Beute und Gegenwehr: `ROB_MIN`, `ROB_MAX`, `ROB_SKEW`, `ROB_RESIST_*`. Taschendiebstahl: `PICK_BASE_CHANCE`, `PICK_LUCK_SPREAD`,
`PICK_*_PENALTY`. Auto: `DRIVEBY_SPREAD`, `DRIVEBY_SPEED_SPREAD`. Werfen: `THROW_SPEED_*`, `THROW_ARC`, `THROW_DAMAGE`,
`THROW_SHATTER_SPEED`. Nahkampf: `HEAVY_*`, `COMBO_*`, `DODGE_*`, `SHOVE_*`, `STAMINA_*`. Alle Werte sind nur durch Prüfskripte belegt,
nicht von Hand gespielt: Wie es sich anfühlt, muss der Spieler später beurteilen.

## Bekannte Grenzen

* Wurfdinge liegen in der Welt, der Spieler stößt aber nicht an sie (Ausnahme in der Kollision), weil er Körper sonst nicht besteigt.
* Ausrauben hat keine Übergabe-Animation der Hände (nur Ton), der Taschendiebstahl lässt die Hand das Bargeld nehmen (`start_handover`).
* Neue Klänge für Flaschensplittern fehlen (vorhandene Töne).
* Das Ding in der Hand ist ein einfacher Körper an der rechten Hand (keine eigene Haltung in `hands.gd`).
* Das Schießen aus dem Auto zeigt keine Hand und kein offenes Fenster, nur Feuer und Ton.
