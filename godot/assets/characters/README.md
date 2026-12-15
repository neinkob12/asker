# Figuren

Zurzeit liegt hier `quaternius/` (Quaternius Universal Animation Library, CC0).
`scripts/person_model.gd` lädt `quaternius/AnimationLibrary_Godot_Standard.gltf` und färbt die Figur je Passant anders ein.

Ein anderes Paket einsetzen (etwa die Quaternius-Pakete „Universal Animation Library 2“ oder „Ultimate Modular Men/Women“):

1. Das Paket als glTF/GLB in einen neuen Unterordner legen, z. B. `characters/meinpaket/`. Godot importiert es beim Öffnen des Projekts.
2. In `scripts/person_model.gd` die Konstante mit dem Pfad ändern.
3. Skelett: Die Knochennamen (`DEF-hips`, `DEF-spine.001` …) stehen in `scripts/ragdoll.gd` (Liste `BONES`). Heißen sie im neuen Paket anders (z. B. `Hips`, `Spine`), die Namen dort anpassen.
4. Animationen: Die Namen `Idle`, `Walk`, `Jog_Fwd`, `Sprint`, `Hit_Chest`, `Punch_Jab` werden in `scripts/pedestrian.gd` gesucht. Andere Namen dort eintragen.
5. Lizenz in `../LIZENZ.md` nachtragen.
