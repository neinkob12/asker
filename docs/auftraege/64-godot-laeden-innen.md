# Auftrag 64: Godot, Läden von innen neu (23.12.2026)

Wunsch des Spielers: In allen Läden werden **wirklich alle** 3D-Modelle neu gemacht und deutlich besser: Artikel, Regale, Kassen, Theken,
Sitzmöbel, Lampen und Licht, Tafeln und Anzeigen, Mitarbeiter. Passend zum Laden: im Dönerladen ein Spieß mit Fleischschichten, Salattheke vorn und
Kasse, im Buchladen richtige Bücherregale. „Es soll einfach nur richtig gut werden.“

Zwei Sessions, nach Ladenart geteilt. Grundlage ist der Zweig `claude/laeden-offen` (Auftrag 62 Teil B: Räume am echten Platz, durch die offene Tür zu sehen).

| | Session 1 „Essen und Trinken“ | Session 2 „Handel und Dienste“ |
|---|---|---|
| Zweig | `claude/laeden-innen-essen` | `claude/laeden-innen-handel` |
| Räume (`interiors/kinds/`) | doener, imbiss, nudel, baeckerei, baeckerei_cafe, cafe, kneipe, kiosk, spaeti, supermarkt | apotheke, bank, blumen, buecher, drogerie, elektro, fahrrad, friseur, haushalt, kleidung, optiker, waschsalon |
| Gemeinsame Dinge, die sie für beide baut | **Kassen** und Kartengerät, Theken und Glasvitrinen, Kühlregal, Truhe, Kühlschrank, Lebensmittel, Flaschen und Dosen, **Lampen und Licht**, der Lader `shop_models.gd` und der Python-Baukasten `tools/shopkit.py` | **Mitarbeiter** (Kleidung je Laden, Haltung, Handgriffe), **Tafeln und Anzeigen** (Menütafel, Leuchtkasten, Bildschirm, Preisschilder, Uhr, Aushänge), Regale, Stühle, Hocker, Tische, Pflanzen, Bilder |
| Modelle | `tools/build_shop_food.py` → `assets/shops/essen.glb` | `tools/build_shop_retail.py` → `assets/shops/handel.glb` |

Regeln:
- Jede Datei hat genau einen Besitzer. Braucht die andere Session etwas daran, schreibt sie der Besitzerin.
- Neue Netze statt Kästen: Rundungen, Fasen, Materialstärke, Normalen aus dem Modell, echte Maße. Etiketten und Packungen mit gezeichneten Bildern
  und erfundenen Marken, keine Logos.
- Raummaße, Türen und Gehwege im Raum gehören Auftrag 62 (`room_plan.gd`, `shop_room.gd`, `kit.gd`, `batch.gd`).
- Bis zu drei Räume stehen gleichzeitig: wenige Materialien, gleiche Dinge gebündelt, ferne Stufen, Bau auf mehrere Bilder verteilt.
