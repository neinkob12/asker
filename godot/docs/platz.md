# Vorzeige-Platz (Auftrag 68)

Realistisches Bild rund um den Chlodwigplatz, zum Vergleich mit dem alten Stand. Plan: `docs/auftraege/68-godot-vorzeige-platz.md`.

- Schalter: Pausenmenü „Vorzeige-Platz“, `-- --platz=0`, einzelne Teile `-- --platz=licht,figuren,natur,strasse`. Stufe „niedrig“ zeigt immer das alte Bild.
- Grenze: `PlatzLook` (`scripts/platz/platz_look.gd`), in Shadern `platz_maske` (`shaders/platz.gdshaderinc`). Werte dort und in `project.godot` (`platz_kreis`) gleich halten.
- Teile: je eine Datei in `scripts/platz/`, geladen von `platz_system.gd`; Beschreibungen in `docs/platz/`.
- Bilder: `tools/shot_grafik.gd -- --nur=p1_tag,p3_gold` (Blicke `p1` bis `p6`), Prüfung `tools/check_platz.gd`.
