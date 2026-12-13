# 3D-Modelle – Herkunft und Lizenzen

Stand: Auftrag 53 (Stil-Labor), geholt am 12.12.2026.

Fremde Modelle für das 3D-Spiel. Jede Datei in diesem Ordner braucht hier einen Eintrag: Quelle (Repo, Pfad, Commit),
Urheber, Lizenz mit Link und was wir geändert haben. Nur Lizenzen, die die Weitergabe im Repo klar erlauben (am liebsten
CC0), belegt aus der Quelle selbst. Keine Mixamo-Figuren, nichts von echten Marken oder Personen.

| Datei | Figur | Urheber | Lizenz | Geändert |
| --- | --- | --- | --- | --- |
| `quaternius-hoodie-mann.glb` | Mann mit Kapuzenpulli, „Casual_Hoodie“ aus dem Ultimate Modular Men Pack | Quaternius | CC0 1.0 | nichts |
| `quaternius-casual-frau.glb` | Frau mit Top und Hose, „Casual“ aus dem Ultimate Modular Women Pack | Quaternius | CC0 1.0 | nichts |

Lizenz: [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (Public Domain Dedication). Eine
Namensnennung ist nicht nötig; wir nennen den Urheber trotzdem.

## quaternius-hoodie-mann.glb

- **Quelle:** <https://github.com/haider-khalil/mellow-miles>, Pfad `assets/models/pedestrians/male-hoodie.glb`,
  hinzugefügt mit Commit `c81f2fcf4ca88a754434d51fa34cb07112d8f332` (03.12.2026), unverändert im Stand
  `b69a1b3a66f663167a9db69bcb93e3b163e22fab` (11.12.2026). Git-Blob `a132ae799f6dceb094795d20292f4c77798d8b45`.
  [Direktlink](https://github.com/haider-khalil/mellow-miles/blob/c81f2fcf4ca88a754434d51fa34cb07112d8f332/assets/models/pedestrians/male-hoodie.glb)
- **Ursprung:** Quaternius, „Ultimate Modular Men Pack“, <https://quaternius.com/packs/ultimatemodularcharacters.html>
- **Urheber:** Quaternius (<https://quaternius.com>)
- **Lizenz:** CC0 1.0 Universal, <https://creativecommons.org/publicdomain/zero/1.0/>
- **Geändert:** nichts, nur der Dateiname. 1.267.396 Bytes, SHA-256
  `d26f1b45e0dde3aa38251dc7bec90c29e5a4a0f9c339b61f62c376f910663cce`.
- **Inhalt:** 6.206 Dreiecke, 7 Farb-Materialien ohne Textur, 62 Knochen, Clips `Idle`, `Idle_Neutral`, `Interact`,
  `Run`, `Walk`, `Wave`.

## quaternius-casual-frau.glb

- **Quelle:** <https://github.com/haider-khalil/mellow-miles>, Pfad `assets/models/pedestrians/female-casual.glb`,
  hinzugefügt mit Commit `c81f2fcf4ca88a754434d51fa34cb07112d8f332` (03.12.2026), unverändert im Stand
  `b69a1b3a66f663167a9db69bcb93e3b163e22fab` (11.12.2026). Git-Blob `b70973d4eb6248f6aad44e0bdac97a0fbbc4befb`.
  [Direktlink](https://github.com/haider-khalil/mellow-miles/blob/c81f2fcf4ca88a754434d51fa34cb07112d8f332/assets/models/pedestrians/female-casual.glb)
- **Ursprung:** Quaternius, „Ultimate Modular Women Pack“, <https://quaternius.com/packs/ultimatemodularwomen.html>
- **Urheber:** Quaternius (<https://quaternius.com>)
- **Lizenz:** CC0 1.0 Universal, <https://creativecommons.org/publicdomain/zero/1.0/>
- **Geändert:** nichts, nur der Dateiname. 1.288.500 Bytes, SHA-256
  `5f92ed0e73c71b1b46bd289f20136cf3ba0acda4d9b2a57c9370965b293275d9`.
- **Inhalt:** 6.424 Dreiecke, 7 Farb-Materialien ohne Textur, dasselbe Skelett mit 62 Knochen und dieselben Clip-Namen
  wie der Mann (`Idle`, `Idle_Neutral`, `Interact`, `Run`, `Walk`, `Wave`).

## Woran die Lizenz belegt ist

1. Im Quell-Repo liegt im selben Ordner die Datei `assets/models/pedestrians/LICENSE-Quaternius.txt` (mit demselben
   Commit wie die Modelle hinzugefügt). Wortlaut:

   ```
   ------------------------------------------------------
   LowPoly Models by @Quaternius
   Consider supporting me on Patreon, even $1 helps me a lot!

   https://www.patreon.com/quaternius
   -------------------------------------------------------

   License:
   CC0 1.0 Universal (CC0 1.0)
   Public Domain Dedication
   https://creativecommons.org/publicdomain/zero/1.0/
   ```

2. Die README desselben Repos, Abschnitt „Third-party assets“: „The pedestrian GLBs are Quaternius models released
   under CC0 1.0; the license text is included in `assets/models/pedestrians/LICENSE-Quaternius.txt`.“
3. Zwei unabhängige Repos bestätigen Paket und Lizenz:
   - <https://github.com/trebeljahr/quaternius-showcase> (Commit `e47a86cdc6a7c57ea8c8e515602953da2e24c50e`),
     `LICENSES.md`: „Ultimate Modular Men Pack“ und „Ultimate Modular Women Pack“ je CC0-1.0, zuletzt am 10.10.2026
     gegen quaternius.com geprüft.
   - <https://github.com/nikitapage10/models> (Commit `bb4fd921219d53aefb21eb0823f5e90e1bb8dc35`), README: „Everything
     outside `custom/` is by Quaternius and released under CC0 1.0 (public domain).“ Die Dateien
     `men/Casual_Hoodie.glb` und `women/Casual.glb` dort haben dieselben Vertex- und Dreieckszahlen, dieselben
     Materialnamen und Farben und dasselbe Skelett (Knochen-Namen und Reihenfolge) wie unsere beiden Dateien; unsere
     sechs Clips stehen dort mit gleichem Namen und gleicher Dauer neben 18 weiteren.

## Hinweise

- Das Quell-Repo ist ein Spiel, das die Figuren benutzt, nicht die Seite des Urhebers. quaternius.com war beim Holen
  nicht erreichbar (Host nicht freigegeben). Wer die Seite erreicht, kann dort gegenprüfen und das volle Paket holen.
- Die Dateien waren in der Quelle schon bearbeitet (`asset.generator`: glTF-Transform v4.5.1): Von den 24 Clips des
  Pakets sind 6 übrig; Geometrie, Farben und Skelett stimmen mit den Kopien des Pakets in nikitapage10/models überein
  (trebeljahr/quaternius-showcase hat den Mann mit gleicher Dreieckszahl und gleichen Farben, aber ohne Clips, und die
  Frau in einem älteren Stand des Pakets). Die README der Quelle ordnet die Frau dem „Animated Women Pack“ zu; nach
  Skelett, Material- und Clip-Namen ist es die Figur „Casual“ aus dem „Ultimate Modular Women Pack“ (beide von
  Quaternius, beide CC0).
- Neuere Pakete von Quaternius stehen laut `LICENSES.md` von trebeljahr/quaternius-showcase unter der „Quaternius Asset
  License (QAL)“, die keine Weitergabe der Dateien erlaubt. Vor jedem weiteren Paket die Lizenz auf dessen Seite prüfen.
