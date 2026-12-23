# Animation: aufgenommene Bewegungen (Auftrag 59)

Bewegungen echter Menschen (100STYLE, EMM) und handanimierte Handlungen (Quaternius) auf dem Skelett unserer Figuren. **Stand: im Spiel
eingeschaltet** (Ja des Spielers vom 22.12.2026); die gebauten Gangarten aus `gaits.res` bleiben als Schalter:

```bash
godot --path godot                      # Standard: Passanten gehen, joggen, rennen und stehen mit Aufnahmen
godot --path godot -- --anim=alt        # die alten, gebauten Bewegungen zum Vergleich
```

Was umgeschaltet wird: Gehen, Joggen, Rennen und Stehen der Passanten und Beamten, 20 Gangstile fest aus dem Seed der Person (Alter, Körperbau, Tüte
in der Hand). Nicht umgeschaltet: Kampf, Zielen, Treffer, Flucht geduckt mit Händen über dem Kopf, schnelles Laufen alter Leute, Ego-Hände.

## Dateien

| Datei | Aufgabe |
|---|---|
| `tools/mocap_source.py` | liest BVH und GLB |
| `tools/mocap_retarget.py` | überträgt auf `DEF-…`, heftet Füße, streckt oder verkürzt Schritte |
| `tools/mocap_clips.py` | sucht die Auftritte, schließt Schleifen, korrigiert Haltung, Knie, Ellbogen, Blick |
| `tools/mocap_run.py` | Rennen aus Messpunkten echter Läufer |
| `tools/mocap_specs.py` | **die Liste der Clips** mit ihren Werten; hier trägt man Neues ein |
| `tools/build_mocap.py` | ein Befehl für alles, ruft am Ende `tools/pack_mocap.gd` |
| `assets/characters/people/mocap.res` | Ergebnis, 99 Clips, 1.30 MB (1299111 Bytes) |
| `scripts/figures/mocap_style.gd` | wählt je Person den Stil; Weichen in `ped_motion.gd`, `ped_anim.gd`, `person_life.gd` |
| `scripts/figures/ped_steps.gd` | Loslaufen, Anhalten, Drehen und Kurven im Spiel (siehe „Übergänge im Spiel“) |
| `scripts/figures/ped_feet.gd` | Füße fest am Boden: Beine folgen per Rechnung (IK), nur nah an der Kamera |
| `scripts/credits.gd` | „Mitwirkende“ im Hauptmenü und Pausenmenü |

```bash
python3 godot/tools/build_mocap.py --cache=/leerer/ordner        # lädt nur die gebrauchten Aufnahmen (nie ins Repo), baut alles neu
godot --headless --path godot --script tools/check_mocap.gd      # -- --tabelle zeigt alle Messwerte
godot --headless --path godot --fixed-fps 60 --script tools/check_steps.gd      # Loslaufen, Anhalten, Drehen, Flucht, Schreck
```

## Filme

```bash
xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_anim.gd -- \
  --auftrag=res://tools/film_jobs.json --out=/ordner [--nur=gehen,werfen]     # eine Figur, alt und neu nebeneinander
xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --script tools/film_street.gd -- \
  --out=/ordner [--tempo=4.4] [--ab=300]                                      # neun Passanten im echten Betrieb, alt gegen neu
# --szene=wege (losgehen, anhalten, umdrehen) oder --szene=schreck (Knall, dann Flucht); --blick=seite|vorn|hinten, --name=…, --sek=…
```

**Eine Bewegung ist erst fertig, wenn jemand den Film oder die Bildfolge angesehen hat.** Die Zahlen fanden rutschende Füße; hängende Arme, verdrehte
Unterarme und starre Blicke sah man nur im Bild.

## Übergänge im Spiel (Session „Körper“, Schritt 1)

- **`PedSteps`** wählt aus Wunschtempo und Richtung einen Clip: losgehen, losrennen (auch mit Kehrtwende), anhalten, im Stand drehen. Ruhige Leute
  gehen so schnell los, wie es die Aufnahme zeigt. Wer es eilig hat (Flucht, Kampf, Beamte), behält sein altes Tempo, der Clip läuft schneller mit.
- **`PedFeet`** hält den Fuß fest, der laut `contact` trägt, und führt ihn weich zurück, wenn er abhebt. Nur bis `STEPS_RANGE` und nur, solange die Person
  auf den Beinen ist; wer ruhig steht, kostet nichts. Im schnellen Rennen lässt es los.
- **Bild und Physik laufen selten genau gleich.** Kommt ein Bild auf mehrere Physikschritte, schob die Physik den Körper weiter, während die Beine noch
  standen: Das Rutschen war auf langsamen Rechnern viel größer als hier gemessen. `Pedestrian._hold_model` lässt das Modell bis zum nächsten Bild dort,
  wo seine Haltung gerechnet wurde (höchstens ein paar Zentimeter; der Körper der Physik ist unverändert).
- **Schreck:** Ein Knall lässt Leute zusammenzucken, sich ducken und dann losrennen.

Anteil des Weges, um den der tragende Fuß rutscht (`film_street.gd`, ohne Bild gemessen):

| Bilder je Sekunde | Losgehen, Anhalten, Umdrehen alt / neu | Schreck und Flucht alt / neu |
|---|---|---|
| 60 | 25 % / 1,3 % | 13 % / 4 % |
| 45 | 69 % / 7,3 % | 46 % / 3,9 % |
| 30 | 26 % / 2,4 % | 9 % / 3,1 % |
| 25 | 40 % / 3,4 % | 30 % / 3,9 % |

**Messen nur nach allen Schichten:** `get_bone_global_pose` zeigt von außen die Haltung **vor** `PedFeet`. Prüfungen hängen ein `BoneAttachment3D` an und
lesen am Ende des Bildes (`Late` in `check_mocap` und `film_street`).

**Ego-Sicht:** `tools/film_ego.gd` filmt die eigenen Hände in einem Testraum, alt neben neu (Szenen und Aufruf im Kopf der Datei). Die Hände
nutzen keine Clips, sie werden gerechnet: `docs/haende.md`, „Neue Bewegung“.

## Regeln der Clips

- Gangarten sind Schleifen auf der Stelle: ein Doppelschritt je Sekunde, linker Fuß zuerst, Meta `stride` = Schrittlänge des Doppelschritts bei
  Größe 1. Clips mit zwei Sekunden enthalten zwei Doppelschritte. Der Takt im Spiel ist Tempo durch Schrittlänge.
- Loslaufen, Anhalten und Drehen tragen ihren Weg im Meta `travel` (je Bild x, z, Drehung); das Spiel muss die Figur damit bewegen.
- Die Datei hat sechs Metas: `stride`, `travel`, `source`, `about`, dazu je Bild `phase` (Stelle im Doppelschritt) und `contact` (welcher Fuß trägt:
  1 links, 2 rechts, 3 beide).
- Clips mit `_M` am Ende und `Turn_R180` sind gespiegelt: So beginnt das Losgehen mit dem Fuß, der gerade frei ist.
- `check_mocap` verlangt: Standfuß rutscht höchstens 5 % des Tempos (oder unter 4 cm/s), nichts unter dem Boden, Schleife ohne Sprung,
  Knie und Ellbogen in menschlichen Grenzen, jede Quelle unter „Mitwirkende“ genannt.

## Übersicht

Urteil nach Ansehen der Bildfolgen (nicht im laufenden Spiel auf einer echten Grafikkarte).

### Gehen

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `Walk_Angry` | 100STYLE, `Angry_FW` | 1,50 m | wütend | gut |
| `Walk_ArmsBehindBack` | 100STYLE, `ArmsBehindBack_FW` | 1,36 m | Hände auf dem Rücken, Ältere | gut |
| `Walk_ArmsBySide` | 100STYLE, `ArmsBySide_FW` | 1,29 m | Arme ruhig an der Seite | gut |
| `Walk_ArmsFolded` | 100STYLE, `ArmsFolded_FW` | 1,24 m | Arme verschränkt | gut |
| `Walk_BigSteps` | 100STYLE, `BigSteps_FW` | 2,13 m | sehr große Schritte | gut |
| `Walk_Carry` | UAL 2, `Walk_Carry_Loop` | – | trägt eine Kiste | gut, Schrittlänge fehlt noch |
| `Walk_CrowdAvoidance` | 100STYLE, `CrowdAvoidance_FW` | 1,26 m | weicht im Gedränge aus | gut |
| `Walk_Depressed` | 100STYLE, `Depressed_FW` | 1,07 m | müde, Kopf unten | gut |
| `Walk_DragLeftLeg` | 100STYLE, `DragLeftLeg_FW` | 0,79 m | zieht ein Bein nach (nach einem Treffer) | gut |
| `Walk_Drunk` | 100STYLE, `Drunk_FW` | 1,09 m | betrunken, schwankt | gut |
| `Walk_DuckFoot` | 100STYLE, `DuckFoot_FW` | 0,81 m | Füße nach außen | gut |
| `Walk_Elated` | 100STYLE, `Elated_FW` | 1,82 m | beschwingt | gut |
| `Walk_Followed` | 100STYLE, `Followed_FW` | 1,24 m | schaut sich um, fühlt sich verfolgt | gut |
| `Walk_HandsInPockets` | 100STYLE, `HandsInPockets_FW` | 1,43 m | Hände in den Taschen | gut |
| `Walk_Heavyset` | 100STYLE, `Heavyset_FW` | 1,33 m | kräftige Leute | gut |
| `Walk_LeanBack` | 100STYLE, `LeanBack_FW` | 0,90 m | zurückgelehnt | gut |
| `Walk_LegsApart` | 100STYLE, `LegsApart_FW` | 0,90 m | breitbeinig, langsam | gut |
| `Walk_LimpLeft` | 100STYLE, `LimpLeft_FW` | 0,85 m | hinkt links | gut |
| `Walk_LimpRight` | 100STYLE, `LimpRight_FW` | 0,87 m | hinkt rechts | gut |
| `Walk_LookUp` | 100STYLE, `LookUp_FW` | 0,96 m | schaut nach oben | gut |
| `Walk_Neutral` | 100STYLE, `Neutral_FW` | 1,30 m | ganz normal | gut |
| `Walk_Old` | 100STYLE, `Old_FW` | 0,55 m | sehr alt, winzige Schritte | braucht Nacharbeit: Rücken stark gebeugt, nur bis etwa 0,6 m/s |
| `Walk_OnPhoneLeft` | 100STYLE, `OnPhoneLeft_FW` | 1,42 m | telefoniert links | braucht Nacharbeit: wie rechts |
| `Walk_OnPhoneRight` | 100STYLE, `OnPhoneRight_FW` | 1,38 m | telefoniert rechts | braucht Nacharbeit: Handy in der Hand fehlt, deshalb nicht im Spiel |
| `Walk_PigeonToed` | 100STYLE, `PigeonToed_FW` | 0,61 m | Füße nach innen | gut |
| `Walk_Proud` | 100STYLE, `Proud_FW` | 1,53 m | stolz, Brust raus | gut |
| `Walk_Rushed` | 100STYLE, `Rushed_FW` | 1,87 m | eilig | gut |
| `Walk_Sneak` | 100STYLE, `Crouched_FW` | 0,80 m | schleicht geduckt | gut |
| `Walk_StickRight` | 100STYLE, `WalkingStickRight_FW` | 1,22 m | mit Gehstock | braucht Nacharbeit: Stock fehlt, deshalb nicht im Spiel |
| `Walk_Stiff` | 100STYLE, `Stiff_FW` | 0,78 m | steif | gut |
| `Walk_Strutting` | 100STYLE, `Strutting_FW` | 1,08 m | stolziert | gut |
| `Walk_Swat` | 100STYLE, `Swat_FW` | 1,25 m | Beamter, Waffe im Anschlag | gut |
| `Walk_SwingShoulders` | 100STYLE, `SwingShoulders_FW` | 1,42 m | breite Schultern, Türsteher | gut |
| `Walk_WideLegs` | 100STYLE, `WideLegs_FW` | 0,76 m | sehr breitbeinig | gut |

### Joggen und Rennen

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `Jog_Drunk` | 100STYLE, `Drunk_FR` | 1,58 m | betrunken | gut |
| `Jog_Heavyset` | 100STYLE, `Heavyset_FR` | 1,74 m | kräftige Leute | gut |
| `Jog_Neutral` | 100STYLE, `Neutral_FR` | 1,55 m | normaler Lauf | gut |
| `Jog_Old` | 100STYLE, `Old_FR` | 0,58 m | alt, trippelt | gut |
| `Jog_Proud` | 100STYLE, `Proud_FR` | 1,81 m | aufrecht | gut |
| `Jog_Rushed` | 100STYLE, `Rushed_FR` | 1,93 m | zügiger Lauf | gut |
| `Jog_Swat` | 100STYLE, `Swat_FR` | 1,30 m | Beamter, geduckt | gut |
| `Jog_Easy` | Läufer 2 | 2,14 m | lockeres Laufen | gut |
| `Jog_Quick` | Läufer 3 | 2,57 m | zügiges Laufen | gut |
| `Run_Light` | Läufer 2 | 3,21 m | Rennen, leichtfüßig | gut |
| `Run_Long` | Läufer 7 | 3,42 m | Rennen, lange Schritte | gut |
| `Run_Quick` | Läufer 1 | 3,44 m | Rennen, flache Schritte | gut |
| `Run_Strong` | Läufer 3 | 3,38 m | Rennen, Knie und Ferse hoch (im Film) | gut |
| `Run_Panic` | Läufer 3, Arme aus 100STYLE `WildArms_FR` | 3,38 m | Flucht mit rudernden Armen | gut |

### Rückwärts und seitwärts

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `Back_Neutral` | 100STYLE, `Neutral_BW` | 0,74 m | rückwärts gehen | gut |
| `Back_Swat` | 100STYLE, `Swat_BW` | 0,84 m | rückwärts mit Waffe | gut |
| `SideRun_L` | 100STYLE, `Neutral_SR` | 0,83 m | schnell nach links | gut |
| `SideRun_R` | 100STYLE, `Neutral_SR` | 0,81 m | schnell nach rechts (gespiegelt) | gut |
| `Side_L` | 100STYLE, `Neutral_SW` | 0,72 m | Schritt nach links | gut |
| `Side_R` | 100STYLE, `Neutral_SW` | 0,67 m | Schritt nach rechts (gespiegelt) | gut |

### Loslaufen, Anhalten, Drehen

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `Start_Jog` | EMM, `basic_locomotion_2` | – | loslaufen | gut |
| `Start_Jog180` | EMM, `basic_locomotion_2` | – | umdrehen und loslaufen | starke Schräglage, im Spiel aufgerichtet |
| `Start_Walk_M`, `Start_Walk180_M`, `Stop_Walk_M` | gespiegelt | – | wie ohne `_M`, mit dem anderen Fuß | gut |
| `Start_Jog_M`, `Start_Jog180_M`, `Stop_Jog_M` | gespiegelt | – | wie ohne `_M`, mit dem anderen Fuß | gut, bei 180° starke Schräglage |
| `Turn_R180` | gespiegelt aus `Turn_L180` | – | ganz umdrehen, rechts herum | gut |
| `Start_Walk` | EMM, `basic_locomotion_1` | – | aus dem Stand losgehen | gut |
| `Start_Walk180` | EMM, `basic_locomotion_1` | – | umdrehen und losgehen | gut |
| `Stop_Jog` | EMM, `basic_locomotion_2` | – | abbremsen | gut |
| `Stop_Walk` | EMM, `basic_locomotion_1` | – | stehen bleiben | gut |
| `Turn_L180` | EMM, `turn_in_place` | – | ganz umdrehen | gut |
| `Turn_L60` | EMM, `turn_in_place` | – | Drehung im Stand 60° links | gut |
| `Turn_L90` | EMM, `turn_in_place` | – | 90° links | gut |
| `Turn_R60` | EMM, `turn_in_place` | – | 60° rechts | gut |
| `Turn_R90` | EMM, `turn_in_place` | – | 90° rechts | gut |

### Stehen

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `Stand_Akimbo` | 100STYLE, `Akimbo_ID` | – | Hände in den Hüften | gut |
| `Stand_Angry` | 100STYLE, `Angry_ID` | – | wütend | gut |
| `Stand_ArmsBehindBack` | 100STYLE, `ArmsBehindBack_ID` | – | Hände auf dem Rücken | gut |
| `Stand_ArmsFolded` | 100STYLE, `ArmsFolded_ID` | – | Arme verschränkt | gut |
| `Stand_Depressed` | 100STYLE, `Depressed_ID` | – | niedergeschlagen | gut |
| `Stand_Drunk` | 100STYLE, `Drunk_ID` | – | schwankt | gut |
| `Stand_Followed` | 100STYLE, `Followed_ID` | – | unruhig, schaut sich um | gut |
| `Stand_HandsInPockets` | 100STYLE, `HandsInPockets_ID` | – | Hände in den Taschen | gut |
| `Stand_Neutral` | 100STYLE, `Neutral_ID` | – | ruhig | gut |
| `Stand_Old` | 100STYLE, `Old_ID` | – | alt, gebeugt | braucht Nacharbeit: Rücken stark gebeugt |
| `Stand_OnPhoneLeft` | 100STYLE, `OnPhoneLeft_ID` | – | telefoniert links | gut, braucht ein Handy in der Hand |
| `Stand_OnPhoneRight` | 100STYLE, `OnPhoneRight_ID` | – | telefoniert rechts | gut, braucht ein Handy in der Hand |
| `Stand_StickRight` | 100STYLE, `WalkingStickRight_ID` | – | mit Gehstock | gut, braucht einen Stock |

### Handlungen

| Clip | Quelle | Schrittlänge | Wofür | Urteil |
|---|---|---|---|---|
| `ClimbUp_1m_RM` | UAL 2, `ClimbUp_1m_RM` | – | klettert auf etwa 1 m | braucht Nacharbeit: Höhe muss genau passen; Figuren klettern deshalb ohne Aufnahme (`docs/klettern.md`) |
| `Consume` | UAL 2, `Consume` | – | trinkt oder isst | gut |
| `Farm_Harvest` | UAL 2, `Farm_Harvest` | – | bückt sich, sammelt auf | gut |
| `Hit_Knockback` | UAL 2, `Hit_Knockback` | – | wird umgeworfen | braucht Nacharbeit: fliegt wie im Comic, für starke Treffer |
| `Idle_FoldArms` | UAL 2, `Idle_FoldArms_Loop` | – | steht mit verschränkten Armen | gut |
| `Idle_Lantern` | UAL 2, `Idle_Lantern_Loop` | – | hält etwas vor sich (Taschenlampe) | gut |
| `Idle_No` | UAL 2, `Idle_No_Loop` | – | schüttelt den Kopf | gut |
| `Idle_Rail` | UAL 2, `Idle_Rail_Loop` | – | lehnt am Geländer | gut, braucht passende Stelle |
| `Idle_Rail_Call` | UAL 2, `Idle_Rail_Call` | – | ruft vom Geländer | gut, braucht passende Stelle |
| `Idle_TalkingPhone` | UAL 2, `Idle_TalkingPhone_Loop` | – | steht und telefoniert | gut, braucht ein Handy in der Hand |
| `LayToIdle` | UAL 2, `LayToIdle` | – | steht vom Rücken auf | gut |
| `Melee_Hook` | UAL 2, `Melee_Hook` | – | Haken | gut |
| `OverhandThrow` | UAL 2, `OverhandThrow` | – | Werfen mit dem ganzen Körper | gut, aber schwungvoller als ein echter Wurf |
| `Yes` | UAL 2, `Yes` | – | nickt | gut |

### Aus der ersten Bibliothek (Quaternius UAL 1, schon im Spiel)

| Clip | Wofür | Urteil |
|---|---|---|
| `Pistol_Idle`, `Pistol_Aim_*`, `Pistol_Shoot`, `Pistol_Reload` | ziehen, zielen, schießen, nachladen | gut, Rückstoß schwach |
| `Hit_Chest`, `Hit_Head` | leichte Treffer | gut |
| `Roll`, `Jump_*`, `Crouch_*`, `PickUp_Table`, `Push`, `Fixing_Kneeling`, `Interact` | noch nicht alle genutzt | nicht neu angesehen |
| `Dance`, `Spell_*`, `Sword_*`, `Swim_*` | passt nicht zum Spiel | verworfen |

### Verworfen

| Aufnahme | Grund |
|---|---|
| 100STYLE `BentForward`, `Waving` | zu gebückt; nur halbes Winken |
| 100STYLE `LimpLeft` und `Neutral` rückwärts gerannt | Füße rutschen 8 bis 10 % |
| 100STYLE Zombie, Roboter, Tiere und ähnliche Spaßstile | passen nicht nach Köln |
| UAL 2 Schwert, Schild, Ninja, Rutschen, Holzhacken, Truhe, Zombie | passen nicht zum Spiel |

## Was noch unecht aussieht

- **Alte Leute** gehen sehr gebückt; für normales Alter fehlt eine Aufnahme dazwischen.
- **Losrennen mit Kehrtwende:** Die Aufnahme stammt aus vollem Lauf. `PedFeet._upright` richtet den Körper auf (`LEAN_MOST`), legt sich aber noch sichtbar zur Seite,
  und die Füße rutschen dort am meisten (bis etwa 8 %).
- **Treppen und Bordstein:** Die Füße kennen nur ebenen Boden.
- **Kampf, Zielen, Treffer:** noch die alten Bewegungen, ohne feste Füße.
- **Mehrfach dieselbe Person:** Wer denselben Stil hat, bewegt sich gleich; nur Takt und Größe unterscheiden sich.
- **Treffer** (`Hit_Knockback`) wirkt übertrieben, dem Schießen fehlt Wucht.
- **Finger** sind in den Aufnahmen nicht enthalten, die Hände bleiben halb offen.

## Rennen aus Messpunkten (nach „zu sehr gebückt, die Beine sind zu sehr geknickt“)

Das erste neue Rennen war gestrecktes Joggen aus dem 4-Meter-Raum von 100STYLE: Hüfte tief, Standbein beim Aufsetzen um rund 50° gebeugt. Es ist weg.
Jetzt kommt es von echten Läufern auf dem Laufband („Constructing predictive models of human running“, Maus u. a., **CC0**,
`zenodo.org/records/4969580`, 28 Messpunkte je Person, 250 Bilder/s). `tools/mocap_run.py` rechnet daraus Gelenke, mittelt zehn Doppelschritte und macht
aus 2,6 bis 3,1 m/s schnelles Rennen: Bodenkontakt kürzer, Flug länger, Knie höher, Arme kräftiger. Das Tempo selbst ist also **nicht** gemessen.

| Beugung im Knie des Standbeins | Aufsetzen | Mitte | Abdruck | Rumpf vor |
|---|---|---|---|---|
| alt (`gait/Run`) | 15° | 46° | 16° | 14° |
| erstes neues Rennen (weg) | 49° | 54° | 15° | 16° |
| jetzt (vier Läufer) | 21 bis 26° | 40 bis 49° | 12 bis 17° | 11 bis 13° |

## Hinweis zum alten Rennen (Vermutung des Spielers: „Fehler beim Laufen“)

Gemessen am linken Arm und am Rumpf, alt (`gaits.res`) gegen neu:

| | Rumpf nach vorn | Arm vor und zurück | Ellbogen hinter der Schulter |
|---|---|---|---|
| Rennen alt / erstes neues (weg) | 1° / 8° | 56 / 49 cm | 25 / 21 cm |
| Flucht mit rudernden Armen alt / neu | −5° / 5° | **14** / 52 cm | nie / 8 cm |
| Gehen alt / neu | −8° / −6° | 48 / 41 cm | 11 / 6 cm |

Echte Fehler im alten Stand: Bei `Run_Flail` rudern die Arme gar nicht, und wer geduckt flieht (`Run_Cover`), rutscht um 16 %, weil der Takt mit der
Schrittlänge von `Run` gerechnet wird. Mit den Aufnahmen (Standard) ist beides behoben (3 bis 4 %), mit `--anim=alt` steht es noch so.

## Quellen und Lizenzen

Angst vor der Waffe (`data/angst.json`, Auftrag 66): **Emotional body motion data**, Jung Myeongul, Cho Youngwug, Kim Jejoong, Kim Hyungsook, Kim Kwanguk (Kenny), CC BY 4.0,
`zenodo.org/records/10052504`. Nur Messpunkte (19 Gelenke), deshalb keine Clips in `mocap.res`, sondern Haltungswerte, die `PanicPose` per IK auf jede Figur legt. Im Datensatz sind
linker und rechter Arm vertauscht benannt; `tools/build_panic.py` richtet das.

100STYLE (Ian Mason) und EMM („Environment-aware Motion Matching“, Ponton, Andrews, Andújar, Pelechano) stehen unter **CC BY 4.0**: Die Nennung unter
„Mitwirkende“ und in `assets/LIZENZ.md` ist Pflicht, auch der Hinweis auf die Bearbeitung. Quaternius und die Läufer sind CC0. Nicht erlaubt: Bandai Namco, LAFAN1,
BONES-SEED, Mixamo (Gründe im Auftragsblatt 59).
