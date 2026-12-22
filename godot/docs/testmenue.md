# Testmenü

Eine Seite im Pausenmenü (Esc, dann „Testmenü“), auf der man sich zum Ausprobieren alles holt, ohne es sich zu verdienen.
Die Taste **F2** öffnet die Seite direkt aus dem Spiel und schließt sie wieder.
Es ist ein eigenes System (`godot/scripts/cheats/cheat_system.gd`) und kennt nur den Kern. Direkt dorthin: `-- --cheats`.
Ohne das Menü spielen: `-- --systems=game,traffic,tram,shops,crime`.

## Was drin ist

| Gruppe | Knöpfe | Woher |
| --- | --- | --- |
| oben | „Alles holen“: Geld, Ware, Joints, volle Gesundheit, jede Waffe mit voller Munition | Testmenü |
| Geld | +1.000 € Schwarzgeld, +1.000 € sauber | Testmenü |
| Ware | +50 g, +5 Joints | Testmenü |
| Waffen | je Waffe des Händlers ein Knopf (Pistole, Revolver, Schrotflinte, Maschinenpistole, Schläger, Messer; voll geladen) und „Munition 9 mm / Revolver / Schrot“ (eine Packung bis zur Obergrenze) | Überfälle |
| Körper | Voll heilen, Unverwundbar an/aus | Testmenü |
| Polizei | Polizei beruhigen (Aufmerksamkeit 0, Verfolgung und Alarm zu Ende) | Testmenü |
| Uhrzeit | Morgen 8, Mittag 13, Abend 20, Nacht 1 Uhr | Testmenü |
| Orte | Zum Büdchen, die Treffpunkte der Kunden, Zum Waffenhändler | Testmenü, Überfälle |
| Wetter | je ein Knopf für klar, bewölkt, leichter Regen, Schauer, Gewitter, Nebel, „automatisch“, „Blitz und Donner“ | Straßenleben |
| Leben | Gesprächsgruppe, Raucher, Straßenmusiker, Betrunkener, Lieferant, Café-Gäste (je „vor dir“), Leute wegschicken, Tauben auffliegen lassen, Radiosender wechseln, Ort „Zu den Tauben“ | Straßenleben |
| Blut | Blut: aus / wenig / viel, Passant anschießen (Bein / Arm / Rumpf), Verletzte versorgen | Überfälle (Blut) |
| Autobrand | nächstes Auto: heller Rauch / dunkler Rauch / anzünden / sofort sprengen, eigenes Auto anzünden, Wracks wegräumen | Autobrand (`autobrand.md`) |
| Fundsachen | Münze, Schein, Pfandflasche, Geldbörse „vor dir“, Feuerzeug und Stummel, 10 Pfandflaschen, „Müllabfuhr: Säcke an die Straße“ | Kleinleben |

Über den Knöpfen steht der Stand (Schwarzgeld, sauberes Geld, Ware, Joints, Gesundheit) und der letzte Satz, was passiert ist.
Versetzen geht nur zu Fuß und draußen: Im Laden (der Innenraum liegt weit abseits der Karte) und im Fahrzeug würde der Zustand
der anderen Systeme reißen. Danach schließt sich das Menü. „Unverwundbar“ (`GameState.invulnerable`) steht nicht im Spielstand;
festgenommen werden kann man trotzdem.

## Etwas Neues einhängen

Wer ein neues Ding zum Einsammeln baut (Waffe, Fahrzeug, Schlüssel, Gegenstand einer Mission), hängt es **im eigenen System** ein.
Das Testmenü fragt beim Öffnen der Seite mit dem Ereignis `cheats_collect`:

```gdscript
Events.on("cheats_collect", func(d: Dictionary) -> void:
    # add(gruppe, text, aktion, bei_alles := false): Die Aktion darf einen Satz zurückgeben, er steht dann oben.
    d["add"].call("Waffen", "Schrotflinte", func() -> String:
        armory.give("shotgun")
        return "Schrotflinte geholt", true)
    # place(text, Vector3 oder Node3D): ein Ort zum Hinversetzen
    d["place"].call("Zum Hehler", fence_node))
```

Neue Gruppen erscheinen von selbst hinter den festen (`GROUP_ORDER`). Läuft das Testmenü nicht, hört niemand zu und nichts bricht.
Waffen brauchen keinen eigenen Eintrag: Das Überfall-System hängt alles ein, was in `WeaponDefs.DEFS` einen Preis hat.
Stellwerte (Beträge je Klick, Uhrzeiten) stehen oben in `cheat_system.gd`.

## Prüfen

`godot --headless --path godot --script tools/check_cheats.gd` (49 Prüfungen: Seite, jeder Knopf, Versetzen, „Alles holen“, Taste F2, Lauf ohne
die anderen Systeme, Startangabe).

## Der Knopf fehlt?

Unten im Pausenmenü steht der Stand, mit dem das Spiel läuft („Stand“ und sieben Zeichen, der Kurzname des Commits;
`Menus.read_build_stamp`). Steht dort nichts oder ein älterer Kurzname, läuft noch eine alte Fassung: Dann fehlen auch das
Testmenü und F2. Das Pausenmenü legt seine Knöpfe in Zweierreihen (`Menus._pause_rows`), damit es auch in ein kleines
Fenster passt; `check_together` prüft das bei 960 × 540.
