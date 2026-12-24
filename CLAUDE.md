# Köln Tycoon – Hinweise für Claude-Sessions

Browserspiel (Vite + TypeScript + Preact + MapLibre). Was das Spiel werden soll: `docs/konzept.md`.
Daneben entsteht ein 3D-Ableger in Ego-Sicht (eigenes Spiel, gleiche Welt): `docs/3d/konzept.md`, Code `src/game3d/`.
Ausführliche Architektur mit allen Modulen, APIs, Befehlen und Ereignissen: `docs/architektur.md`.
Recherche zur echten Gang-Szene (je Stadt 12 Veedel, Vorschläge mit Stufen ECHT/NAH/HEIKEL, Kölner Randbezirke):
`docs/recherche/README.md`. Wer an Gangs (`gangs/data.ts`, `gangs/texts*.ts`) oder neuen Veedeln arbeitet, liest das zuerst;
HEIKEL (echte Personen, Familien, Clubs, Labels) kommt nie ins Spiel.
**Liste für morgen:** offene Punkte aus dem Probespielen in `docs/todo.md`.
**Parallele Sessions:** Regeln, Phasen und wer welche Ordner besitzt stehen in `docs/auftraege/README.md`. Lies das zuerst.
Phase 0 (Fundament), Phase 1 (Aufträge 10–14) und Phase 2 (Integration, Auftrag 20) sind erledigt; alle Systeme
sind verbunden. Dazu Auftrag 21: echtes Straßennetz (`roads`), Logistik mit Hafen, Fahrern und mehreren Lagern
(`logistics`), Lieferanten zum Freischalten. Auftrag 24: Geldbuch und Kasse (`finance`), Stillhaltegeld in Haft, Leutnants mit bis
zu drei Spots, Rechte Hand, Polizei-Härte nach Größe des Geschäfts. Auftrag 26: Handy aufgeräumt (sechs Apps, vier im Dock,
schwarzer Startbildschirm, Verlauf und Wetter in den Einstellungen, Chats löschen, Banner nur für Dringendes, HUD mit
Ruf · Reviere und aufklappbarem Lager). Auftrag 28: Spots in jedem Veedel, keine Kuriere mehr, nur die Rechte Hand fährt
Aufträge aus und hat Aufgaben mit Stufen (`hierarchy/tasks.ts`); Nachrichten tragen `routine` (Rechte Hand darf antworten)
oder sind Chefsache. Auftrag 27: Kasse als Bilanz (Zeitraum, Filter Köln/Veedel/Spot/Leutnant, `balance`), Geldwäsche mit
drei Wegen (`laundering/config.ts`), mehr Bewerber und Rumfragen mit Rollenwahl, Gangs-Kopf mit Stärke, Optik-Regeln in den
Bausteinen (Chips statt „a · b“, Gruppen mit Unterlage, `Disclosure`, kein Umbruch im Wort). Auftrag 29: Quests von Peter
(`quests`, Karte unter Geld und Heat im HUD, HUD-Platz `'below'`), Intro mit Spielername beim ersten Start (`src/ui/player.ts`),
gemeinsame Bestenliste (`leaderboard`, Server `api/leaderboard.ts` auf Vercel mit Upstash Redis, lokal aus).
Auftrag 30: Köln komplett erst bei 12 Veedeln (7 = Meilenstein „Boss von Köln“), Anrufe im Handy (`messages.call`),
Vollmacht der Rechten Hand (80 % vom Tagesgewinn), zweite Stadt Hamburg (Modul `city`: aktive Stadt live, die andere
schläft mit Tagesergebnis; `present`, Fahrt über die A1), Rechte Hand pro Stadt, Straßennetz pro Stadt plus A1
(`roads`), Routen mit Fahrplan und Zoll (`logistics/routes.ts`), Stadt-Events (`events`), Klüngel, Kneipen.
Auftrag 31 (Karte lebt): Verkehr als Kulisse (`roads.traffic`, `createFleet`: eine WebGL-Ebene, eigener Zufall, Einstellung
Verkehr aus/wenig/normal), Leute an Spots (`spots.people`, SDF-Figur), Fahrzeuge halten an der Straße (`roadRoute(…).drive`,
Fußweg `addFootpath`), Autobahn-Zufahrten (`roadApproach`, `Supplier.via`), Rhein und Elbe aus Overture (`shipRoute`,
`tools/build-water.py`), Hamburger Wahrzeichen, Quellenangabe im Spiel, Prüfskript `scripts/check-roads.mjs` in `npm run lint`.
Optik liest nur und nutzt nie `ctx.random()`; Layer bekommen `update()` nur bei Änderungen; Animationen hängen am gemeinsamen
Takt `onMapFrame` (Pause bei Tempo 0). Budget und Messhilfe `?perf=1`: `src/map/README.md`, Abschnitt "Performance-Budget".
Nach Auftrag 30: Zufahrten auch in Hamburg (`Supplier.via` pro Stadt, `supplierVia`), Elbe bis zum Liegeplatz, Kamera pro
Stadt (`CITIES` `view.pitch`/`bearing`), Verkehr in der aktiven Stadt, Deutschland-Ansicht (Marker der Stadt mit
`addHtmlMarker({ near: true })` sind unter `FAR_ZOOM` aus, Wechsel beim Zoomen, A1 in Gold während einer Fahrt), Kneipen
mit Bierglas, Kölner Lichter und Hafengeburtstag auf der Karte (`events/ui/map.ts`, Effekt `firework`).
Auftrag 35 (Konfrontationen neu): Jede Runde zeigt die Absicht der Gegenseite (`encounters/intents.ts`), zwei Zeiger
(Aggression ab 70 Schlägerei, Entschlossenheit unter 30 Abzug), die Polizei-Uhr und die Einsätze (einen pro Runde
schützen, `result.parts`); Handlungen verschieben die Zeiger (`actions.ts`), der Würfel entscheidet nur die Stärke
(`tactics.ts`). Crew bis zu drei mit Spezialzügen (`crew.ts`, Haken `specialMoves(member)`), Rat der Rechten Hand
(`advice.ts`), Zollkontrolle `customsCheck` (`request.setting` 'autobahn'/'port'). Neue Anlässe, Absichten,
Handlungen und Situationstexte sind reine Daten.
Anrufe mit Stimme und Figuren mit Gesicht: Im Anruf spricht die Figur ihre Zeilen (`audio.speak`) mit dem Sprachmodell
Piper im Browser (`src/audio/piper/`: Worker mit ONNX Runtime Web und espeak-ng als WebAssembly, Modelle „Thorsten“ und
„Kerstin“ einmalig von Hugging Face in den Cache, Einstellungen › Ton zeigt und löscht sie; die Sprachausgabe des
Browsers ist nur die Notlösung); abschaltbar in Einstellungen › Ton und im Gespräch. Im Gespräch sind Musik, Effekte
und Geräusche aus (`audio.setCall`), klingelt es, lädt das Modell schon (`audio.prepareVoice`), die Zeilen werden
vorgerechnet (`audio.prepareSpeech`). Was danach kommt (Reaktion, Rückfrage), wird noch im Gespräch beantwortet, und
ist nichts mehr offen, legt die Figur auf. Fietes Übergabe läuft im Anruf (`city.handOver`).
Kontakte tragen `role`, `about`, `look` (Aussehen, auch teilweise) und `voice`; Personen ohne eigenes Aussehen bekommen
eines fest aus dem Namen (`personLook`, `src/core/looks.ts`), gezeichnet von `Face` bzw. `<Avatar look>`. Antippen des
Porträts im Chat öffnet das Profil (`core.contact`). Die Porträts sind Kiez: `Look` hat neben Frisur, Bart, Brille,
Kopfbedeckung und Oberteil (Fade, Cornrows, Dreads, Cap nach hinten, Durag, Bandana, Sturmhaube nur für `gang:`-Seeds,
Daunen-, Leder-, Bomberjacke …) auch Kopfform, Brauen, Augen, Mund, Narbe, Veilchen, Tattoo, Goldzahn/Grill, Zigarette,
Ohrringe, Kette und Maske; jedes Merkmal würfelt fest aus Seed und Merkmalsname (`roll`), gewichtet nach Alter,
Geschlecht und einem Straßen-Faktor. Das alte Feld `extra` bleibt als Eingabe gültig, `lookTraits` beschreibt alles.
Auftrag 23: Texte mit Varianten über den Text-Helfer `texts.pick(ctx, '<art>:<wer>:<anlass>', liste, vars)` aus dem Kern
(keine direkte Wiederholung, Gedächtnis im Spielstand), nie `ctx.pick` für Nachrichten. Gangs haben Stimmen und Methoden
(`gangs/texts.ts`, `traits.methods`, `gangs/methods.ts` mit Vorfällen und `gangs.respond`), Lieferprobleme Gründe und
Entscheidungen (`suppliers/problems.ts`, `troubles.ts`, `suppliers.resolveProblem`), Spots Arten, Bekanntheit und Ausbau
(`spots/kinds.ts`, `spotDemandFactor`, `spotModifiers`).
Auftrag 32 (Markt und Verträge): Preisindex pro Ware und Stadt (`market.priceIndex`, Richtpreis ganz, Einkauf über
`purchaseIndex` zur Hälfte), Rabatt-Aktionen (`suppliers.getDeals`), Marktereignisse ohne Gebiet (`events.marketEvents`),
Marktbericht montags, Bestellregel mit `maxIndex`, Qualität treibt Nachfrage am Spot (`customers/quality.ts`),
Wochenverträge (`quests/contracts.ts`, Befehl `quests.acceptContract`, Belohnung `trust`). Neue Zufallswürfe ändern die
Würfelfolge eines Moduls: Szenario-Tests mit festem Seed können dann kippen (Autopilot läuft deshalb mit Seed 12).
Auftrag 33: Lager haben Platz in Gramm und Ausbau (`goods.upgradeWarehouse`: Regale, Tresor, Tarnung; `warehouseModifiers`
fragen `police` und `encounters`). **Lieferungen und Fahrten lagern mit `storeFitting` ein** (nimmt nur, was passt, und meldet
den Rest); `store` überfüllt (nur für Beute und Rückgaben). Neues Modul `fleet` (Fahrzeuge mit Ladung, Tempo, Kontrollfaktor;
ohne eigenes das Privatauto, in der Stadt ohne Grenze, auf Routen 5 kg), Fahrten wählen `vehicleId` und `choice` (Autobahn, Landstraße, nachts; `roads` nimmt
`{ weights }` pro Straßenart), Liegeplatz-Stufen (`logistics.upgradeBerth`), Container-Pakete (`container: 'full' | 'shared'`),
Warenfluss (`goods.usagePerDay`) in der Lager-App, Ebene „Lieferwege“.
Auftrag 34 (Leute und Gegner): Leute haben Eigenschaften (`traits`, `TRAITS` in `staff/config.ts`, Wirkung nur über
`traitFactor`), Beziehungen (`relationsOf`) und Geschichten als Daten (`staff/stories.ts`, Antwort `staff.storyChoice`);
**Würfeln, das Spielstände nicht verschieben soll, geht fest aus einem Schlüssel** (`rollTraits`, `keyedRandom`) statt mit
`ctx.random()`. Gangs merken sich etwas mit `remember(ctx, gangId, kind)` (`MEMORIES`, verblasst), Verhältnisse unter den
Gangs stehen in `gangs/data.ts` (`GANG_RIVALRY`), Gang-Kriege in `gangs/war.ts`. Dealer sind Stammabnehmer mit Vertrauen
(`customers/dealers.ts`), Capos führen Leutnants (`hierarchy/capo.ts`, `getCapos`), der Rat im Tagesbericht ist eine
Liste von Regeln (`REPORT_TIPS` in `hierarchy/advice.ts`).
Auftrag 36 (Deutschland): Reihenfolge der Städte nach Köln frei (`NEXT_CITY` ist eine Liste, Angebote pro Stadt in
`city.offers`, `city.answerOffer`/`city.handOver` mit Stadt, `city.requestCall`; jede Stadt in `CITIES` mit `contact`
und `pitch`, Gespräche in `CITY_OFFERS`), Autobahn-Netz (`roads/autobahn.ts`, sechs Linien, `autobahnPath`,
`interCityRoute` über eine Stadt hinweg; neu bauen mit `build-roads.py --autobahn all`), Statthalter (`rightHandTitle`),
Razzia im Schlaf, Startgeld und Fahrzeuge bei der Übergabe (`city.handOver`, `pack.vehicleIds`), Ränge des Spielers (`city/ranks.ts`, `playerRank`, Ereignis `player.rankUp`), Quest-Kapitel pro Stadt (`cityId`
an der Quest). Stellschrauben für das Tempo späterer Städte: `FULL_POWER_SHARE`, `HANDOVER_START_MONEY_DAYS`,
`START_MONEY_MIN_BY_CITY`. **Leute bleiben in ihrer Stadt** (Feedback vom 05.10.2026): kein Startpaket mit Rechter
Hand oder Leuten, kein `staff.relocate`, Fahrer auf Routen in eine andere Stadt kommen immer zurück. In jeder neuen
Stadt fängt der Spieler ohne Rechte Hand, ohne Leute und ohne Routen an und bestellt selbst.
Auftrag 37 (Berlin): dritte spielbare Stadt nur aus Daten (`veedel/data-berlin.ts`, `spots/config-berlin.ts`,
`gangs/texts-berlin.ts`, `roads/network-berlin.ts`, Einträge in den Listen der anderen Module). Neu und allgemein:
`Spot.weekHours` (Öffnungszeiten über die Woche, Berliner Clubs Fr 22 bis Mo 8 Uhr) und `Supplier.home` (Lieferant ist
in einer Stadt zu Hause, Hein in Hamburg, Mirko in Berlin). Neue Städte legen Spots und Gang-Stimmen am besten in eigene
Dateien und spreizen sie in die Listen ein.
Auftrag 38 (München): vierte spielbare Stadt, nur Daten nach der Checkliste (`veedel/data-muenchen.ts`, Gangs `mu-` mit
Stimmen in `gangs/texts-muenchen.ts`, `network-muenchen.ts`); Dreh teuer und streng über `CITIES`, `MIN_TIER_BY_CITY`,
`CHECK_FACTOR_BY_CITY`, Events Oktoberfest und Bayern. Neu und allgemein: `Supplier.customs` (Zoll an einer Grenze),
`requires.city` (Lieferant meldet sich erst in dieser Stadt), Bot `cityOrder` (`BALANCE_ORDER=muenchen npm run balance`).
Auftrag 39 (Frankfurt, optional): fünfte spielbare Stadt nach Checkliste, Dreh nur als Daten (Kofi am Flughafen mit
`Supplier.customs` und Weg `'air'`, `LAUNDERING_CAPACITY_BY_CITY`, `CityDef.offerRank`). Gang-Stimmen einer neuen Stadt in
eigener Datei (`gangs/texts-frankfurt.ts`). Würfe, die für noch nicht freie Städte nichts bewirken, unterbleiben (sonst
verschiebt jede neue Stadt die Kölner Würfelfolge, siehe `market.stepIndex`).
Auftrag 40 (Verkauf und Hafen): Sind alle spielbaren Städte komplett (`isBossOfGermany`), ruft Jansen an; `city.sell`
verkauft das Geschäft an die Statthalter (Preis `SALE_PROFIT_DAYS` Tagesgewinne, Rotterdam `ROTTERDAM_SHARE` davon) und
fährt dich nach Rotterdam (Ort im Ausland: `ABROAD_CITIES`, `CityDef.abroad`, ohne Veedel). Ereignis `business.sold`: Module
räumen ihren Teil selbst auf (logistics Routen, laundering vierter Weg). Danach `isBusinessSold`: keine Kasse pro Stadt,
kein Schlaf, Rang Importeur. Neues Modul `trade`: Kunden (alte Organisationen mit Abnahmevertrag, je Stadt eine Gang,
fremde Städte als Daten), eine Bestellung pro Kunde und Woche mit Waren (`OrderItem`, Teillieferung), Konkurrenz aus
`suppliers.rivalOffers`, Container bei Produzenten (`trade/data.ts`), Zoll-Heat pro Hafen in `police` (`customsHeat`,
`customsArrival`), Häfen als Daten in `logistics` (`HARBOR_PORTS`), Lkw nur an einem Ort im Ausland (`harborOnly`). Eine App
kann zeitweise eine andere im Dock ersetzen (`registerPhoneApp({ dock: { replaces, when } })`). Ein Ort ohne Veedel darf
nichts kaputt machen: Code, der `liveVeedel(state)[0]` o. ä. nimmt, braucht einen Fall für die leere Liste.
Auftrag 41 (Schiffe und Europa): Seewege aus Overture-Tiefen (`roads.seaRoute`, `build-water.py --sea`), Laufzeit aus
Kilometern, Hafen-Lager mit Platz und Hallen (`trade.buildHall`, Rest wartet am Kai mit Liegegeld), eigene Schiffe in
`fleet` (`VehicleModel.ship`, `trade.sail` hin und zurück; Schiffe fahren nie auf der Straße, `freeVehicles` lässt sie
weg), Deckladung (`COVERS`), Europa-Kunden als Daten (`EUROPE_CITIES` mit Grenze, Woche, Preis) über neue
Autobahn-Linien.
Auftrag 42 (Produktion): Neues Modul `grow` (Fincas in Kolumbien und Marokko, Kette bis ins Ausfuhrlager, Kartell und
Behörden als zwei Zahlen pro Region, Ziele `growGoals` für die Ränge Produzent und Europa). Regionen im Ausland sind
Daten in `city` (`REGIONS`, `isRegion`), keine Orte zum Spielen; Leute dort (Rollen `worker`, `gardener` in `staff`)
haben die Region als `cityId` und sind nie live. Eigene Ware fährt über `trade` (`OWN_ORIGINS` als Produzenten,
`storeExport`, `StockLot.own`, `trade.delivered` mit `ownAmount`), keine zweite Logistik. grow würfelt nur über
`cityDayDice`/`keyedDice`. Seewege über den Atlantik in einem eigenen Ausschnitt (`build-water.py`, `OCEAN_LANES`).
Auftrag 43 (Feedback 05.10.2026, `docs/auftraege/43-feedback-staedte-hafen.md`): Leute bleiben in ihrer Stadt (siehe
oben), das Handy zeigt nur die aktive Stadt (`shipmentsInTransit(state, cityId)`, `tripTouchesCity`, `placeCity`),
Test-Spielstände pro Stadt. Hafen-Phase: Kapitel „Rotterdam“ mit Jansen (`QuestDef.voice`, `requires`, `goTo`
`trade`/`tradeHarbor`, `openPhone('trade.app', { view })`), mit dem Verkauf fallen die alten Kapitel weg; erste Runde
Bestellungen nur mit Ware aus der Halle; Fenna übernimmt Annehmen, Ausliefern und Nachkauf (`trade/plans.ts`,
`trade.setPlan`, `trade.addRestock`); Kunden-Seite `trade.customer`; „Dein Preis“ wirkt auf den Preis pro Gramm; nach
dem Verkauf führen alte Hafen-Seite und Lieferanten-App in die App Handel, Apps und Tabs können mit `hiddenWhen`
zeitweise verschwinden, das HUD zeigt Zoll und Ruf als Lieferant. Beim Verkauf schaltet `city` sofort auf Rotterdam
(die alte Stadt ist schon während der Fahrt nicht mehr live) und legt die alten Chats ab (`messages.archive`, Liste
„Frühere Städte“); Slots können mit `hiddenWhen` verschwinden; Bestand der Häfen verteilt `trade.deliveryReadiness`.
Liste M (Hamburg): Lieferungen lesen ihren Lieferanten mit `shipmentSupplier` (so, wie er in ihrer Stadt auftritt),
Fluss pro Hafen `portRiver`; `[hidden]` versteckt global (auch Marker mit `display:flex`); `rightHandMissing` ist der
Teil von `fullPowerMissing` bei der Rechten Hand; der Anteil des Statthalters zählt im Bericht nicht als Kosten.
Liste N (Oberfläche): Dialoge können `dismissable` als Funktion der Angaben haben; Karten-Marker sind kein Tab-Stopp
(Tastatur über die Suche); `HudPill`-Karten schließen bei Esc und Tipp daneben, nur eine offen; „Boss von <Stadt>“ bei
der Mehrheit nur in Köln (`majorityMakesBoss`).
Auftrag 44 (Minispiele, `docs/auftraege/44-minispiele.md`, fertig): Modul `minigames` (Arten als Daten in
`kinds/<art>.ts`, eine Datei pro Art; `startMinigame`, Befehle `minigames.finish { id, score, picks }`,
`minigames.delegate`, Ereignisse `minigame.started`/`minigame.finished`, `history` neueste zuerst). **Pflicht**, wenn
der Spieler selbst betroffen ist; nur die aktive Rechte Hand der Stadt kann übernehmen (Chance aus ihrem Wert, gewürfelt
im Kern). Ohne Oberfläche läuft nach `MINIGAME_TIMEOUT` die Frist ab (`by: 'timeout'`), dann gilt genau das alte
Verhalten (Bot löst sofort auf, `npm run balance` unverändert). Eine Art startet erst mit `ready: true`; alle zehn sind
scharf: Verfolgungsjagd (`chase`), Straßenkampf (`brawl`), Razzia-Countdown (`stash`, `police/stash.ts`),
Verkehrskontrolle (`traffic`), Zivi oder Kunde (`undercover`, `police/undercover.ts`), Tresor (`safe`, `gangs/safe.ts`),
Bude (`search`, `gangs/search.ts`), Container (`container`, `trade/packing.ts`), Papiere (`papers`), Bewerbungsgespräch
(`interview`, `recruiting`). Folgen hängen am `origin` und laufen im startenden Modul; Konfrontationen starten über
`EncounterKind.minigames`, Folgen in `encounters/minigames.ts`. Oberfläche: Rahmen und Baukasten in `minigames/ui/`
(`registerMinigameView` mit `resultLabel` für eigene Stempel, `kit/` mit `useFrameLoop`, `goods.ts` …), Inhalte aus
`challenge.seed` mit `createRng`, nie `ctx.random()`. `layout: 'map'`: Der Rahmen übernimmt die Karte (`takeOverMap`,
`activeMap()` aus `src/map`). Dauerklänge mit `audio.loop(id)` (`registerSound` mit `kind: 'loop'`). Minispiele aus dem
Ausgang einer Konfrontation warten, bis die Ergebnis-Karte zu ist (`ui/flow.ts`). Polizei- und Zollmütze als `hat: 'police' |
'customs'`, Figurenfarben `LOOK_COLORS` aus `src/ui`. Vorschau `?minispiel=<art>`, Bilder `npm run screenshot:minigames
-- --kind=<art>|alle` (auch `--uhr`, `--spielstand`), Dev-Haken `window.koeln.dev.minigame*`. Elftes Minispiel:
`docs/architektur.md`, Abschnitt "Minispiele".
Auftrag 45 (Feedback 07.10.2026, `docs/auftraege/45-feedback-bestellung-handy-quests.md`): Minispiele kommen früher
(Zivis mit Grundrauschen `UNDERCOVER_BASE_CHANCE_PER_HOUR`, eine Kontrolle trifft dich, wenn du selbst am Spot stehst,
`playerStandingIn`). Lieferanten-Angebot nach Warenart (`PRODUCT_CATEGORIES` in `goods`) mit „Einzeln |
Sammelbestellung“: `suppliers.orderBatch { lines, mode: 'group' | 'single' }`, Sammellieferung mit Rabatt und höherer
Beschlagnahme in einer Lieferung (`Shipment.extra`, **alle Pakete einer Lieferung über `shipmentItems` lesen**, Werte
`GROUP_ORDER`), bei drohender Beschlagnahme die Wahl „Papiere fälschen“ (Minispiel, origin `suppliers`). Handy Schritt
für Schritt: In einem neuen Spiel kommen die Apps mit Peters Quests (`PHONE_APP_STEPS`, `phoneAppLocked` im `hiddenWhen`
jeder App; alte Stände und andere Städte haben alles, Einstellungen › Einstieg schaltet es ab). Neue Quests kommen als
goldenes Banner (`ui.toast` mit `title`, `color`, `appId`, `duration`), die Quest-Karte klappt auf und hat in den
ersten Kapiteln „Zeig mir wie“.
Auftrag 46 (Feedback 07.10.2026, `docs/auftraege/46-feedback-minispiele.md`): Drei Minispiele neu, ohne Fragen mit
Antworten (Wahrscheinlichkeit nur noch bei der Rechten Hand). Verfolgungsjagd als Arcade-Rennspiel von hinten im Canvas
(`layout: 'stage'`, eigene Bühne statt Karte): drei Spuren, Verkehr, Streifen, die rammen, drängen und blockieren,
Sperren, Turbo, Balken „Abhängen“ (`SHAKE_*`), Skyline je Stadt (`SKYLINES` in `chase/draw.ts`). Verkehrskontrolle als
„Verstecken und Nerven“: Blick von oben ins Auto, der Beamte leuchtet Station für Station in Stellen (`traffic/model.ts`,
Sätze in `lines.ts`), Pakete rechtzeitig umräumen, Puls im Takt; picks `flee`, `bribe`, `found:<n>`. Bewerbungsgespräch
als Lügendetektor: Zeichen (`TELL_KINDS`) rechtzeitig antippen, Gesten sind Fehlalarme (`interview/model.ts`,
Overlay `Tells.tsx`). Razzia-Countdown neu gezeichnet. Minispiele etwa doppelt so oft, nur auf Pfaden des Spielers
(`PLAYER_CHECK_THRESHOLD`, `PLAYER_CHASE_CHANCE`, `UNDERCOVER_BASE_CHANCE_PER_HOUR` 6 %, `PLAYER_CHECK_FACTOR` in
`logistics`, Überfall auf den Spot, an dem du stehst, mit dir drin). Test-Spielstände je Minispiel (`?spielstand=minispiel-<art>`,
Gruppe „Minispiele“, `src/playtest/minigameSaves.ts`): Das Spiel steht an und öffnet sich nach dem Laden von selbst; Auslöser ohne
Wurf dafür in `police` (`playerChase`, `startUndercoverShift`).
Auftrag 46b (Modul `tutorial`, Teil von Auftrag 46 „Intro neu“, `docs/auftraege/46-intro-neu.md`): Stufen 0 bis 12 und
Missionen mit Teilzielen als Daten (`tutorial/config.ts`, `missions.ts`), Belohnung aus den Verkäufen der letzten 24
Stunden (`missionReward`, `reward.ts`), Missions-Karte im HUD (`placement: 'below'`, Anker `data-tour="hud.mission"`).
**Startet nur über `tutorial.start`** aus der Oberfläche (Dialog „Neues Spiel“ im Modus normal, `?neu=normal&tutorial=1`);
Bot, Tests, Test-Spielstände, `npm run balance` und Hardcore laufen mit `enabled: false`, dann ist alles frei. Befehle
`tutorial.advance` (Erklär-Stufen 0, 3, 4, 10 enden damit; eine erledigte Mission schaltet von selbst weiter),
`tutorial.skip` (Einstellungen › Einstieg), `tutorial.scripted { key }` (46c). **Freischalten:** Was eine Stufe
freigibt, steht in `FEATURE_STAGE`; Module fragen `tutorialAllows(state, feature)` am Anfang ihres Ablaufs bzw. im
`hiddenWhen` der App (ersetzt `phoneAppLocked` aus `quests`), `tutorialAllowsRole(state, role)` beim Personal,
`spots` fragt `tutorialSpotOpen`/`tutorialSpotCost` (`lockedSpots`, `getAllSpots`, `unlockCostOf`), `suppliers`
`tutorialSupplierOpen` (`getSuppliers`). Ein neues Feature anhängen: Eintrag in `TutorialFeature` und `FEATURE_STAGE`,
dann ein `if (!tutorialAllows(state, '…')) return` an der Stelle, die es anbietet (Kommentar „Auftrag 46b“). Der Spot
sperrt sich mit `spots.lock` (nur ohne Leute und Verkäufe). Der Kern-HUD blendet Teile über
`registerHudPartHidden` aus (sauberes Geld). Dev-Haken
`window.koeln.dev.tutorialStage(n)`, Szenen `npm run screenshot -- --scenes=tutorial,tutorial-teilziele`.
Auftrag 46d (Rückbau, `docs/auftraege/46d-rueckbau.md`): Weg sind Peters Quests (Quest-Karte, „Alle Quests“,
`PHONE_APP_STEPS`, `phoneAppLocked`, `phoneStepsEnabled`, `questsSuppressed`, Einstellungen › Einstieg für die Handy-Schritte,
Quest-Belohnungen). Das Modul `quests` heißt weiter so, enthält aber nur noch die Wochenverträge (`quests/contracts.ts`,
Befehl `quests.acceptContract`, Ereignisse `contract.offered/accepted/finished`, Zustand `{ offers, active, history, stats }`,
Version 10 mit Migration aus dem alten Zustand); Verträge gibt es erst nach Köln (`contractsOpen(state)`: Geschäft nicht
verkauft und aktive Stadt nicht Köln oder Köln komplett), HUD-Karte „Wochenvertrag“ (`quests.contract`, Platz `'below'`),
Panel `quests.contracts`. „Boss von Köln“ (`MILESTONE_TITLE`, `milestoneTitle(state)`) liegt in `territory`, Peter als
Kontakt nur noch in `tutorial/config.ts`, alte Quest-Chats bleiben lesbar. **Konfrontationen ohne Akte:** Jede wird beim
Start sofort automatisch entschieden (`resolveNow`/`playOut` in `encounters/engine.ts`; Absichten, Zeiger, Handlungen,
Taktik und Crew laufen als innere Automatik weiter); steht der Spieler selbst am Spot, startet zuerst das Minispiel
(Straßenkampf) über `EncounterKind.minigames`, danach spielt der Rest automatisch zu Ende. Das Ergebnis ist eine kurze
Glas-Karte über der Karte (Dialog `encounters.result`: Stempel Erfolg/Rückzug/Verloren, Kosten, „Okay“). Schnittstelle
für Module unverändert (`encounters.start`, Ereignis `encounter.resolved`), einziger Befehl `encounters.auto`, Version 6
schließt offene Konfrontationen alter Stände beim ersten Tick; `TIPOFF_HEAT` bleibt. **Spot-Ausbau weg** (`spots.upgrade`,
`spots.upgraded`, Zustand `upgrades`; Version 5), `spotModifiers` liefert nur noch `heatFactor` aus Art und Bekanntheit,
Spot gründen geht nicht mehr über die Karte (Platzhalter im Shop mit 46e). **Dynamic Island weg** (`registerLiveActivity`,
`pulseIsland`): An ihrer Stelle oben im Handy die feste `StatusPill` (`src/ui/phone/StatusPill.tsx`) mit Zählern, die Module
über `registerStatusCounter({ id, order, icon, count(state), label(count), open?(ui) })` aus `src/ui` anmelden; der
einzige ist „n Lieferungen unterwegs“ (`suppliers/ui/island.ts`, Tipp öffnet die Lieferanten-App), sichtbar nur bei n > 0;
liegt das Handy weg, schwebt sie über der Karte. **Keine Push-Banner:** `ui.toast(text, kind, options)` schreibt nur noch
in den Verlauf (Einstellungen › Verlauf, ohne Badge; ein Badge gibt es nur an den Nachrichten), `urgent` markiert den Eintrag nur als ungelesen;
`PhoneNotification`, `ui.notify`, `holdBanner`, die Mitteilungszentrale (`NotificationCenter`), `soundOnEvent`-Banner und
die Einstellungen dazu sind weg. Einzige Einblendung: die kurze Fehlermeldung zu einem fehlgeschlagenen Befehl des
Spielers (`ui.error`, `ErrorNotice.tsx`, oben im Handy bzw. über der Karte). Neue Nachricht: nur Badge an der
Nachrichten-App, kurzer Ton nur bei Fragen mit Frist. Missions-Karte und Tour-Box des Tutorials bleiben. Restzeiten mit
`hourCountdown` (`src/ui/phone/countdown.ts`). **Chats, die es nicht mehr gibt:** Bewerber-Chats aus `recruiting`
(Empfehlungen, Milieu, Kumpel von Stammkunden, Knast-Kontakt stehen nur in der Personal-App; `EVENT_INTROS` weg),
Geschichten der Leute (`staff/stories.ts`, `staff.storyChoice`, `staff.story`/`staff.storyResolved`, `STORY_*`; staff
Version 8 nimmt `stories` heraus), Marktbericht montags (`marketReport`, `REPORT_*`), Tonis Begrüßung beim Spielstart,
Ankündigung der Stadt-Events per Handy (das Pop-up zum Start kommt aus 46e). Gangs und Polizei melden sich höchstens einmal pro Spieltag von selbst: Kern-Helfer
`messages.sentToday(state, contactId)`; `say()` in `gangs/common.ts` lässt Nachrichten ohne Antwortmöglichkeit aus, wenn
die Gang heute schon geschrieben hat (Fragen mit Antworten gehen immer durch), die Polizei-Nachricht zur Stufe ebenso.
Tagesberichte der Rechten Hand bleiben.
Auftrag 47 (Performance, `docs/auftraege/47-performance.md`): Leute haben einen Index nach ID und Stadt
(`staff/members.ts`; `getStaff` mit `cityId`/`spotId`/`veedelId` liest nur diese Stadt, Routinen laufen über
`liveMembers`; wer `cityId` einer Person direkt setzt, ruft `invalidateStaffIndex()`). Module können mit `tickOffset`
versetzt ticken (nur, wenn der Tick nicht an `now % MINUTES_PER_DAY` hängt). Spielstände liegen in IndexedDB
(`openBrowserSaveStorage`, Spiegel im Arbeitsspeicher, Notfallspeicher im localStorage), der Autosave schreibt nur bei
Änderung. Spot-Marker nur für die aktive Stadt (`mapSpots`). Abgebrochene Sitzungen meldet der Verlauf, Fehler
stehen in `koeln-tycoon:errors` (`src/ui/crashlog.ts`, Lebenszeichen je Tab `koeln-tycoon:alive:<tab>`). Messen: `PERF=1 npm run perf:sim` (auch ein Spieltag je
großem Test-Spielstand) und `scripts/perf-browser.mjs`.
Auftrag 46e (Wirkungen, `docs/auftraege/46e-wirkungen.md`): Spezialisten wirken (`SPECIALIST_EFFECTS` in
`staff/config.ts`, nur über `specialistFactor(state, key, cityId)` an der Stelle, die würfelt oder bucht; eine Person
pro Stadt, die beste, skaliert mit dem Mittel ihrer Schlüsselwerte, „gut“ ab 70): Polizei-Kontakt gegen Zoll
(`suppliers`, `logistics`), Heat-Zuwachs (`addHeat`) und Kontrollen; Anwalt gegen Festnahmen (`arrestChanceFor` in
`police`) und halbe Haft; Buchhalter nur einer pro Stadt (`canHireRole`), mehr Erlös auf jeden Verkauf (`customers`),
weniger Löhne (`wageFactor`, Kasse zeigt die Zeile „Buchhalter“), die Geldwäsche-Gebühr macht er nicht mehr billiger.
Die Rechte Hand kommt aus den Leutnants (`canBeRightHand`: Leutnant der Stadt und Loyalität, kein Level mehr;
`RIGHT_HAND_MIN_LIEUTENANTS` 1), Capos gibt es im Tutorial nicht (`tutorialAllows(state, 'staff.capos')`, `NEVER`).
Lieferanten stellen sich einmal mit einem Pop-up vor (`supplier.introduced`, `SuppliersState.introduced`,
`Supplier.intro`, kein Chat-Gruß und keine Chat-Vermittlung mehr; freischalten über die App), Stadt-Events kommen halb so
oft mit mehr Nachfrage (`EVENT_DEMAND_BOOST`, `eventDemand`) und als Pop-up mit „Ware bestellen“ statt Ankündigung per
Handy; Gangs und Polizei halb so oft, dafür größer (`RAID_EFFECTS`, `METHOD_INTERVAL_BY_CITY`, `CHECK_*`, `RAID_SCOPES`,
Tests `frequency.test.ts`). Spot gründen ist ein Shop-Platzhalter (`spots.shop`, `SHOP_SPOT_PRICE_CENTS`, kein Kauf).
Auftrag 46c (Touren und Momente, `docs/auftraege/46c-touren-und-momente.md`): Das Spiel startet mit einer
Willkommen-Seite (`IntroDialog.tsx`: Name, dann Modus), die Story-Seiten sind weg. Jede Stufe hat ihre Tour mit Peter
als reine Daten (`tutorial/ui/tours.ts`, `stageTour`, höchstens 140 Zeichen pro Schritt, nur Anker aus `TOUR_ANCHORS`);
`TourStarter` im HUD startet sie, sobald der Zustand eine Stufe ohne gesehene Tour zeigt (`toursSeen`, Befehl
`tutorial.tourSeen`, Migration 2), also beim Erreichen und nach dem Laden. Erklär-Stufen (0, 3, 4, 10) enden mit
`tutorial.advance` aus der Tour, nach Stufe 0 steht das Tempo auf 1. Touren, in denen der Spieler selbst etwas tun muss,
laufen mit laufender Uhr (`pause: false`) und sind überspringbar; **sagt ein Schritt „Tipp auf …“, braucht er ein
`waitFor`** (`{ event }`, `{ state }` oder `{ ui }` für die Oberfläche, etwa „ein Lieferant ist offen“), sonst sperren
die Blocker auch den Anker (Stufe 5: Lieferant antippen, einmal bestellen; Feedback 08.10.2026). Die geskripteten Momente prüft `tutorial/scripted.ts`
jede Spielminute (Ereignis `tutorial.scriptedMoment`): Handy-Bestellung bei 3.000 € (`customers.scriptedOrder`),
Pop-up „Lager fast leer“ (Dialog `tutorial.lowStock`, bis zu dreimal, eins pro Tag, `LOW_STOCK_POPUP`), erster
Gang-Angriff bei 6.000 € (`gangs.scriptedRaid`, Kategorie `loss.gang`, Ereignis `gang.raided`; bis dahin kein
zufälliger Überfall), Beschlagnahme der zweiten Rotterdam-Lieferung am Kai (`scriptedSeizure` in `suppliers`,
`SCRIPTED_SEIZURE`), die die Tour der Stufe 9 startet. Peter schreibt im Tutorial nicht, was die Tour sagt; die
Belohnung ist eine Zeile im Chat. Wetter steht wieder im HUD neben der Uhr (`weather/ui`, Anker `hud.weather`,
HUD-Platz `'time'` auch am Handy-Bildschirm). Neue Anker (nur Attribute): `spot.marker`, `chat.reply`,
`staff.lieutenants`, `staff.hire`, `suppliers.shipments`, `suppliers.offer`, `suppliers.orderMode`,
`laundering.kiosk`, `port.berth`, `routes.new`. Pop-ups über der Karte warten, solange eine Tour läuft (`ui.state.tour`
in `popupMayOpen`). Szenen `npm run screenshot -- --scenes=tutorial-tour,tutorial-tour-spot,tutorial-tour-handy`.
Auftrag 47 (Fragerunde 07.10.2026, `docs/auftraege/47-minispiele-3d.md`): Minispiele in 3D mit three.js (Paket nur im
`ui/`-Ordner eines Moduls erlaubt, Modelle aus Grundformen im Code, nichts wird geladen). Baukasten `minigames/ui/kit/stage3d.ts`
(`useStage3d`: Renderer, Größe, Pixelverhältnis) und `kit/scene3d.ts` (`buildCar`, `lightScene`, `setBlueLight`,
`facadeTiles`, `disposeObject`). Verfolgungsjagd mit freiem Lenken im Straßennetz (`chase/model.ts`: Raster `GRID` × `PITCH`,
Gebäude, Parks, Fluss mit Brücken, `steer` −1 bis 1 mit Drift, Verkehr biegt ab, Streifen suchen über das Raster und rammen,
Sperren mit Lücke, Balken „Abhängen“, voll = Tiefgarage `hideout` leuchtet, rein = entkommen; `chase/scene.ts` mit Kamera
hinter dem Wagen, Wahrzeichen je Stadt, Regen, Bloom; Touch: linke Hälfte lenken, Minikarte). Verkehrskontrolle als Gespräch mit
Widersprüchen aus dem Auto (`traffic/questions.ts`: Fragen und Antworten als Daten mit `fits(ev, story)`; `traffic/model.ts`:
Fakten aus dem Seed, genau eine passende Antwort, zwei Treffer = Aussteigen, Nachfragen zu früheren Antworten, Schein nur bei
mittlerem Misstrauen, Gas = Jagd; `traffic/scene.ts`: Ego-Blick aus dem Fenster, Gesicht des Beamten aus dem Look-System als
HTML über dem projizierten Kopf, Stimme über `audio.speak`). Tresor leichter (`PROXIMITY_RANGE`, `crossedTarget`). Noch offen
(Auftrag 48): Razzia-Lauf, Bude in Ego-Sicht, Gespräch mit Druck, Licht und Material der 2D-Spiele.
Feedback vom 08.10.2026: Ein Klick auf einen Spot mit wartenden Kunden verkauft direkt an den dringendsten, den die
Ware bedienen kann (`clickSaleCustomer` in `spots/ui/map.ts`, fehlt die Ware, meldet `customers.serve` das); ohne
Kunden öffnet er das Spot-Fenster. Zivis kommen nicht mehr von selbst (`UNDERCOVER_SHIFTS` in `police/config.ts`),
das Minispiel bleibt über Vorschau und Test-Spielstand spielbar.
Feedback vom 12.10.2026: Alle Minispiele sind aus (Hauptschalter `MINIGAMES_ENABLED` in `minigames/config.ts`,
`isMinigameReady` liefert dann false und jedes Modul bleibt beim Ablauf ohne Minispiel; in den Tests an über
`minigames/test-setup.ts`). Spot-Marker sinken beim Herauszoomen stufenlos auf ihren Spot (`spotLift`, CSS-Variable
`--spot-lift` am Kartencontainer), sonst wanderte die Blase am Stiel über die Karte. Danach: Spot-Marker ohne flachen
Bodenring und Schein, die Geduld zeigt ein schmaler Ring um die Blase, in 2D (`is-2d`) sitzt die Blase ohne Stiel auf
dem Spot; das Tutorial legt `TUTORIAL_START_STOCK` (160 g) Startware drauf.
Die eigentliche Ursache des Verrutschens: `.spot-marker { position: relative }` schlug im Build (andere CSS-Reihenfolge
als im Dev-Server) MapLibres `position: absolute`, die Marker lagen im Seitenfluss untereinander. `src/map/map.css`
erzwingt deshalb `.maplibregl-map .maplibregl-marker { position: absolute }`; Marker-Klassen setzen nie selbst `position`.
Ein Klick auf einen Marker schaltet den Doppelklick-Zoom kurz ab (`holdDoubleClickZoom` in `src/map/markers.ts`).
Aufräumen vom 12.10.2026 (doppelte Infos): HUD hat getrennte Kacheln Rang, Ruf (`people`) und Reviere (`place`, Anker
`hud.territory`); jede Handy-App steht nur einmal da (Kasse und Personal nur im Dock, Dock mit Namen); sauberes Geld in
Kasse und Geldwäsche nur am Handy-Bildschirm (`SummaryTiles compactOnly`); Filter nach Rolle im Personal erst ab fünf
Leuten; Lager-Marker zeigen nur den Bestand; Konfrontations-Karte ohne doppelte Chips (was als Einsatz dasteht, fehlt
oben) und ohne Blatt-Titel (`MapDialog sheetTitle={false}`).
Danach: Spot-Hover zeigt nur den Namen; Spots werden beim Herauszoomen kleiner (`--scale` aus `--spot-lift`), unter
`NAMES_ZOOM` ohne Plaketten, gesperrte nur als Punkt; die Art eines Spots (Club, Park, Kneipe …) hat kein Symbol und
keinen Chip mehr (`SPOT_TYPES` bleibt als Daten, wirkt nur noch über `spotModifiers`).
Lager im Handy (13.10.2026): Rang, Ruf und Reviere sind kein HUD mehr, sondern kleine Widgets oben auf dem
Startbildschirm (Slot `'phone.home'`, Klassen `phone-widget phone-stat` mit `--stat-accent`); darunter die Apps, darunter
das Lager-Widget (Slot `'phone.homeBottom'`): 8 Fächer (bei mehr Waren 10) mit Icon und Menge, grün, was unterwegs ist
(Lieferungen, Kai, Abholungen); Tipp öffnet die Lieferanten, „Lager-Optionen“ die Lager-App (`goods.app` ist `hidden`).
Icons `cannabis`, `hashish`, `vape`, `cake`, `oil` im Icon-Set, Aussehen je Ware in `PRODUCT_LOOK` (`goods/ui`), Farben
per `data-product` in `goods.css`.
Die Reviere haben keine Kachel mehr (`NOT_ON_HOME` in `PhoneFrame.tsx`, das Widget öffnet sie), die Kasse steht im
Raster statt im Dock.
Gesperrt statt versteckt (13.10.2026): Was im Tutorial noch nicht frei ist, steht schon da, ausgegraut mit Schloss
(`lockedWhen: (state) => tutorialLockText(state, …)` an Tab bzw. App, Widgets mit `<LockedWidget hint>` aus `src/ui`);
ein Tipp zeigt kurz „Schaltest du frei mit ‚<Stufe>‘“ (`ui.notice(text)`, Einblendung mit Schloss statt Warnzeichen),
gesperrte Tabs fehlen in Suche und Tastenkürzeln. `hiddenWhen` bleibt für das, was es wirklich nicht gibt (nach dem
Verkauf). Rang und Ruf sind im Tutorial von Anfang an frei. Die Widgets haben keine Fußzeile („ab …“) mehr: Ruf und
Reviere öffnen per Tipp die Reviere, der Rang zeigt den nächsten Rang kurz an. Am Handy-Bildschirm ist das offene Handy
Vollbild über der HUD-Reihe. Reihenfolge im Raster: Gangs, Geldwäsche, Kasse, Einstellungen.
Ganz oben auf dem Startbildschirm steht der Streifen „Mitteilungen“ (`src/ui/phone/HomeNotices.tsx`): Eine kurze
Rückmeldung (`ui.error`, `ui.notice`) steht dort statt schwebend, sonst die neueste Meldung aus dem Verlauf (ungelesene mit
Zähler); ein Tipp schließt die Rückmeldung bzw. öffnet den Verlauf. In den Apps schwebt die Rückmeldung wie bisher.
In jeder App am Desktop ein sichtbarer Home-Knopf (`.phone__home-button`). Tour-Anker `hud.stock`, `hud.reputation`,
`hud.rank`, `hud.territory` sitzen jetzt an den Widgets.
Feedback 13.10.2026 (2D und Handy): Die Karte ist nur noch 2D von oben (kein Kippen/Drehen, Gebäude und Wahrzeichen
als flache `fill`-Flächen, kein Himmel; Kamera-Schalter, Norden-Knopf und Menü Ebenen sind weg). Minispiele mit three.js
laden erst beim Start (`lazyView` in `minigames/ui/kit/lazyView.tsx`). Dringende Ratschläge stehen im Streifen
„Mitteilungen“ (`urgentAdvice` in `HomeNotices.tsx`), nicht mehr als eigene Zeile; im Spot-Fenster gibt es keinen
Verkaufen-Knopf mehr, bedient wird nur mit einem Tipp auf den Spot. Wartet dort jemand ohne Läufer, ist der Klickrand
größer (`spotHitExtra`, `--spot-hit`, nie bis zum nächsten Spot). Revier-Namen erscheinen beim Klick ins Veedel, ein
Doppelklick öffnet die Reviere mit dem Veedel. Spielfarben über der Karte statt Gold: `--hud-pause`, `--hud-mission`,
`--hud-go`, `--hud-meter`, `--hud-alert`. Schleier offener HUD-Popover liegt per Portal in der Shell (kein Abschalten
des backdrop-filter mehr, das ließ den Bildschirm beim Schließen kurz schwarz werden).
Danach (13.10.2026): Der Startbildschirm des Handys scrollt nicht mehr (`overflow: hidden`, Container `home` mit
Höhenabfragen in `phone.css` und `goods.css`, die auf kleinen Bildschirmen Abstände und Fächer verkleinern). White Mode
des Handys: Einstellungen › Anzeige › Handy Dunkel | Hell (`ui.phoneTheme`, `api.setPhoneTheme`, pro Gerät gemerkt),
setzt `data-appearance="light"` am Handy; Creme-Werte unter `.phone[data-appearance="light"]` in `tokens.css`. Der
Startbildschirm nimmt seine Flächen und Akzente aus `--home-*` (`--home-bg`, `--home-card`, `--home-cell`,
`--home-brand` …), nie feste Weißwerte; Widgets setzen `--stat-accent` auf ein `--home-*`-Token.
Danach (13.10.2026, Karte ruhiger): Keine Kreise mehr auf der Karte (Hotspots der Spots, Puls-Ring bei dringend und
Razzia, goldener Hinweis-Ring `is-coach` samt `CoachHighlight`, Ping bei Konfrontationen, Ring in Gang-Farbe bei einem
Vorstoß einer Gang). Klick auf einen Spot, dessen
Ware fehlt: keine Meldung, sondern der Startbildschirm des Handys und das Fach dieser Ware leuchtet rot und wackelt
(`ui.flash('goods.missing:<ware>')`, `UiState.flash`, `useUiSelector` aus `src/ui`; verfällt nach `FLASH_MS`). Im
Lager-Widget steht „+ unterwegs“ in der Gruppe unter der Menge. Aachener Weiher liegt an der Aachener Straße.
Personal-App neu (13.10.2026): Startseite mit Tabelle „Dein Team“ (Gruppe, Leute, Lohn pro Tag aus `wageDue`, Summe;
Gruppen `STAFF_GROUPS` in `staff/ui/index.tsx`, Führung = Rechte Hand, Capos, Leutnants), ein Tipp öffnet die Seite der
Gruppe (Panel `staff.role` mit `{ group }`, bei `'lead'` der Aufbau aus Slot `staff.tree`, bei Fahrern „Anheuern“).
Darunter bis zu acht Problemfälle als Kacheln (Level, Loyalität als „8/100“, erklärt vom i im Kopf; Haft zuerst mit Gitter und Freikaufen, dann
niedrigste bekannte Loyalität, jede mit Feuern) und „Bewerber“: bis zu neun Kacheln, drei pro Reihe (recruiting). Läufer und Sicherheit gibt es nur noch am
Spot (`staff.hireSecurity`, `SECURITY_HIRE_COST`; Gewicht 0 im Pool), das Rumfragen ist aus der Oberfläche raus.
Gangs-App neu (13.10.2026): oben „Deine Stärke“ neutral mit Teilen (`playerPowerParts`: Leute, Veedel, Schwarzgeld,
Ware) und „Sicherheit an <Spot>“ (`staff.hireSecurity` am belebtesten Spot ohne Sicherheit), darunter die Gangs als
Kacheln, zwei pro Reihe (Name, Status als Wort: Ruhig, Warnt, Droht, Angriff, Verbündet, Erledigt; Stärke, Veedel;
Knöpfe Angriff `swordsCrossed`, Bündnis `handshake`, Schutzgeld als Menü `ProtectionSheet`). Kein Gang-Kriege-Abschnitt.
Akzent im Handy ist iOS-Blau (`--phone-tint`, Flächen `--phone-tint-fill` mit `--phone-on-tint`), nicht mehr Gold.
Lieferanten-App neu (13.10.2026): Lieferanten als Kacheln, zwei pro Reihe (Symbol je Herkunft `SUPPLIER_ICONS` in
`suppliers/ui`, Icons `windmill`, `towers`, `tvTower`, `lighthouse`, `canalHouse`, `plane`, `arena`, `dom`; Lieferart als
Abzeichen, Lieferzeit, Beziehung als fünf Stufen bis „Familie“), gesperrte mit Schloss und gleich „Freischalten“,
sobald alles erfüllt ist. Unten nur noch der Hafen (Logistik); Routen erst ab der zweiten Stadt (`LogisticsLinks`).
Fahrer stehen in der Lager-App (Slot `'goods.app'`, `DriverSection` in `logistics/ui`): anheuern und der Hafen-Fahrer
(`logistics.setHarborDriver`, `harborDriverOn`, Zustand `harborDriver` pro Stadt, Version 7): ein freier Fahrer holt
Ware am Kai von selbst ins Lager und beantwortet die Frage des Hafens. „Lager-Optionen“ am Startbildschirm ist größer.
Nachrichten, Reviere und Shop (Feedback 13.10.2026): Die Nachrichten-App zeigt höchstens fünf offene Chats (Frage oder
ungelesen, `INBOX_MAX` in `MessagesApp.tsx`), darunter „Archiv“ (`openPhone('core.messages', { view: 'archive' })`) mit
allen Chats und Suche; keine Gruppen nach Kontaktart. Per Chat kommt nur noch, was eine Antwort braucht: Tagesbericht
und stille Notizen der Rechten Hand und der Leutnants, Gang-Nachrichten ohne Antwort (`say()`), Polizei-Stufe,
Lieferanten-Infos (`tell()`) und Rabatt-Aktionen stehen im Journal; ist der Hafen-Fahrer frei, kommt keine Hafen-Frage.
Wochenverträge sind aus (`CONTRACTS_ENABLED` in `quests/config.ts`, in den Tests an über `quests/test-setup.ts`). Kein
Rang-Widget mehr (der Rang wird weiter berechnet); oben links am Startbildschirm der Shop (`spots.shop`: Spot gründen
gegen Schwarzgeld je Art, Ort per `ui.pickLocation`, `spots.found`), daneben breiter Ruf und Reviere. Die Reviere sind eine
Seite: Kacheln Ruf (Slot `'territory.tiles'`, Tipp zeigt die letzten Gründe) und Fortschritt, darunter die Veedel als
Tabelle (Einfluss, Spots, Heat); Spots stehen in den Veedel-Seiten, Stadtleben und Polizei-Karte sind weg.
Karte weit draußen (14.10.2026): Unter `OVERVIEW_ZOOM` (9,5, `src/map/style.ts`) ist die Grundkarte ein Atlas: nur
Autobahnen (schmaler), Flüsse, Wald, Städte als Flächen mit Namen, Landes- und Staatsgrenzen; Köln im Überblick und
näher bleibt wie bisher. Details: `src/map/README.md`, Abschnitt "Städte und Deutschland-Ansicht".
Feedback 16.10.2026 (Ruckeln bei vielen Bestellungen, Hamburg): Lieferungen fahren auf der Karte als Konvoi, ein
Fahrzeug je Lieferant und Ziel mit Etikett „3 Lieferungen · 62 %“ (`shipmentConvoys` in `suppliers/ui/convoys.ts`), und
nur die der aktiven Stadt; Fahrten der Logistik nur, wenn sie die aktive Stadt berühren (`tripTouchesCity`). Die Flotte
(`src/map/vehicles.ts`) zeichnet nur Fahrzeuge im Bildausschnitt, `VehicleHandle.setTitle` ändert den Hover-Text.
Messen: `npm run perf:browser -- --save=public/spielstaende/boss-von-hamburg.json --scenes=lieferungen`.
Feedback 16.10.2026 (Tutorial, drei Kunden): In der Mission „Drei Kunden bedienen“ zählt nur der Tipp auf den Spot.
Läufer anheuern (`staff.runners`, auch `ROLE_FEATURE.runner`) und sich hinstellen (`customers.stand`) sind erst ab
Stufe 2 frei; `staff.hireRunner` und `customers.standAt` lehnen vorher ab, das Spot-Fenster zeigt beide mit Schloss.
Auftrag 48 (Minispiele fühlen sich gut an, 20.10.2026, `docs/auftraege/48-minispiele-gefuehl.md`, Notizen je Teil in
`48-minispiele-<teil>.md`): Rahmen zeigt die Lage aus `difficulty` (Ruhig bis Kritisch), im Ergebnis die Wertung mit
Schwelle und „Knapp!“ und bis zu vier Werte aus dem Spiel (`onFinish(score, picks, stats?)`, `MinigameStat`, je Spiel
`<art>Stats` im Modell, nur Anzeige); Pause, wenn Tab oder App in den Hintergrund gehen (`running` kann mitten im Spiel
false und wieder true werden: dort weitermachen, nichts neu starten); `audio.setFocus` (Musik 25 %, Stadt still);
am Handy-Bildschirm liegt das Minispiel über der Tab-Leiste. Jagd mit Läden, Fassadenstilen, parkenden Autos und
Laternen als Wände (`city3d.ts`), „Knapp vorbei“ und Lücke in der Sperre füllen „Abhängen“, Ramm-Warnung
(`Cop.charging`), Fahr-Bot (`chase/bot.ts`), Baukasten `buildHeroCar`, `cityEnvironment`, `useStage3d(…, { maxDpr })`.
Straßenkampf mit federnden Haltungen, Licht, Serie, Block hält die Flamme nicht (`HELD_BLOCK_HEAVY`), Test-Bot; Zivi
oder Kunde: Merkmale zeigen sich nach und nach (`reveal`, `REVEAL_MARGIN`). Razzia als seitlicher Lauf in 3D (neues
Modell, Score und picks gleich), Bude im Ego-Blick mit Taschenlampe (3D), Tresor erlaubt `CORRECTION` Striche zurück.
Bewerbungsgespräch mit drei Fragekarten und Druck („Blick halten“, Zone der Person), Verkehrskontrolle mit „Du
sagtest“, Geduld und sichtbarem Widerspruch. Container mit Licht und Gewicht, Scanner rollt an (`SCANNER_APPROACH`);
Papiere mit Lupe und Wertewähler zum Vergleichen. Palette für Canvas-Spiele `kit/palette.ts` (`readPalette`). Alle
Minispiele bleiben aus (`MINIGAMES_ENABLED`).
Auftrag 49 (Minispiele, zweite Runde, 20.10.2026, `docs/auftraege/49-minispiele-runde-2.md`, Notizen je Teil in
`49/<teil>.md`): Spielhalle in Einstellungen › Minispiele (Panel `minigames.arcade`, `ui/arcade.tsx`: jedes Spiel als
Vorschau mit Lage, neuer Seed je Start und „Nochmal“, Bestwert pro Gerät in `ui/records.ts`, localStorage
`koeln-tycoon:minigames`, origin `ARCADE_ORIGIN`, nichts im Spielstand). Esc hält jedes Minispiel an, am Handy der
Pause-Knopf `<PauseButton />` aus `kit/pause.tsx` vorn in der HUD-Leiste (der Rahmen gibt `PauseContext` nur, solange
das Spiel läuft); in der Vorschau „Zurück“ und „Aufhören“; am Handy sitzen Einleitung, Pause und Ergebnis unten. Jede
Art hat eine Schwierigkeits-Simulation (`model.balance.test.ts`: guter, schwacher, kein Spieler bei 0,2/0,5/0,9).
Jagd mit Rückspiegel (`MIRROR_RANGE`, `setMirror`), Hit-Stop, „Knapp vorbei“ lädt Turbo (`NEAR_MISS_TURBO`), Unfälle je
Stufe (`CRASH_FACTOR`). Kampf mit Figuren aus Kapseln, Zuschauern (`brawl/crowd.ts`), `FOE_HP` 140, Crew zieht nur mit,
wenn du kämpfst; Tresor hakt an der Zahl (`catchTime`), Störklicks ab `DECOY_FROM`, Schwung. Razzia mit Rammbock zum
Schluss (`RAM_FROM`), `scene.warm` gegen Ruckler; Bude als Gang durch die Wohnung (Türen im Flur, `RoomView.exits`);
Innenraum-Baukasten `kit/indoor3d.ts` (`ParticlePool`, `createFlashlight`, `createCrackLight`, `HitStop`). Zivi mit
ganzer Figur und Requisiten, Tempo steigt (`TEMPO_END`, `FIRST_CARD`); Bewerbung: ohne Druck verrät niemand etwas
(`TENSE_NEEDED`), „Schweigen aushalten“ (`SILENCE`, `AFTERWORDS`), Hände auf dem Tisch; Container lobt dichtes Packen
(„Passt! ×n“, „Reihe dicht!“), Scanner je Stufe schärfer (`SCANNER_STRENGTH`). Verkehrskontrolle in 3D neu (Beamter
`traffic/officer.ts` mit Haltungen, Gesicht als Textur `faceTexture.ts`, Tropfen auf der Scheibe im Blaulicht,
Bedenkzeit aus Lesezeit `READ_CPS`, Fangfragen, Stunde aus der Spieluhr); Papiere mit Stichproben des Zöllners
(`PEEK_*`). Jagd-Karre mit Form (`buildHeroCar`).
Auftrag 50 (Flüssiger, Plan vom 21.10.2026): `isMobile()` aus `src/map` liest eine gemerkte Media Query (nie
`window.innerWidth` pro Update, das erzwang am Handy 40 ms Layout); Straßennetze baut `roads/ui` in ruhigen Momenten vor
(`prewarmRoadNetwork`), die erste Route kostete sonst 15–50 ms; ein eingeplanter Stadt-Anruf lädt die Stimme schon vorher
(`VoicePrewarm` in `city/ui`), eine Fahrt holt die Kacheln der Zielstadt (`prefetchMapView`); `Face` nimmt nach dem ersten
Zeichnen den fertigen SVG-Inhalt. Spitzen messen: `PERF=1 npx vitest run src/playtest/spikes.bench.test.ts --silent=false`.
Auftrag 51 (Charakter der Städte, Look und Klang): Jede Stadt hat in `CITIES` einen `look` (Stimmung der Karte für Tag,
Nacht und Dämmerung, `glowTint` färbt die nachts leuchtenden Hauptstraßen: Köln Bernstein, Hamburg Flutlicht, Berlin
Neon, München Weiß, Frankfurt Blau) und `sounds` (Geräusch-Schleifen `harbor`, `club`, `airport`, mit `night` und
`weekHours`); `city/ui/look.ts` legt beides als Stimmung `'city'` auf die Karte und an `audio`. Musik je Stadt über
`Track.cities` (`tracksForCity`, `audio.setCity`), Schlagzeug `four` (Techno, House) und `dub`. Eine neue Stadt bekommt
`look`, `sounds` und zwei bis vier Stücke mit ihrer Kennung.
Auftrag 52 (erster Abend je Stadt): `CITIES[].opening` (`CityOpening`) gibt jeder Stadt nach Köln bei der ersten
Ankunft einen kleinen Einstieg (etwa ein halber Spieltag Umsatz): `cargo` (Hamburg: Ware am Kai über `receiveCargo`),
`spot` (Berlin: geschenkter Club über `giftSpot`, mit `SpotsState.boosts` doppelte Kundschaft bis Ende des ersten
Öffnungsfensters, `firstOpeningEnd`; spots Version 6), `order` (München: Bestellung über `scriptedOrder` mit `amount`
und `priceFactor`, sobald Ware im Lager liegt) und `delivery` (Frankfurt: Probe ins erste Lager). Was auf ein Lager wartet,
steht in `CityState.openings` (city Version 8) und prüft `tickOpenings` stündlich.
Auftrag 53 (3D-Ableger, `docs/3d/konzept.md`, `docs/auftraege/53-3d-stil-labor.md`): Ein eigenes Spiel in Ego-Sicht (Low Poly
mit Pixel-Texturen, Gaming-PC im Browser, nicht Handy), Start am Chlodwigplatz; noch ohne Spielregeln, es steht das
**Stil-Labor** (zweiter Einstieg `3d/index.html` neben `index.html`, `vite.config.ts` `input`, Code `src/game3d/`,
Beschreibung `src/game3d/README.md`, ausprobieren mit `npm run dev` und `/3d/`, Bilder mit `npm run screenshot:3d`). Kiez aus
Overture-Daten (`tools/build-kiez.py`, `world/data/`, nur Wahrzeichen behalten Namen, Läden und Kneipen sind erfunden),
Pixel-Texturen im Code (`textures/`), Welt (`world/`), Figuren aus dem Code nach dem Look-System (`people/figure.ts`) und
aus einem freien Paket (`people/packFigure.ts`, CC0, Herkunft in `public/game3d/models/LIZENZ.md`). Die Code-Figuren haben 13
Knochen mit Füßen, einen Gang mit Gewichtsverlagerung, Gesten (`GestureKind`, `Figure.gesture`) und nachts ein Gesichtslicht
(`Figure.setNightLift`); gerechnet wird in `people/motion.ts` (reine Mathematik, getestet), Requisiten stehen in
`people/props.ts`. **Entschieden (12.12.2026): Figuren aus dem Code**, das Paket bleibt nur Reserve für Passanten. Dritte
Runde (Details): Gesicht mit Nase und Ohren als Quader, vier Augenbildern (Blinzeln, Reden: `FaceDriver` in
`people/face.ts`) und `Figure.lookAt` (Rechnung `people/gaze.ts`), gezeichnet in `people/paintFace.ts`; Körperbau (`Build`,
`people/rig.ts`), Zubehör und Dienstkleidung für Polizei und Zoll **ohne Waffen** (`people/details.ts`: `planDetails`,
`FigureOptions`, eigener Würfelstrom `…:details`), Farbhelfer `liftDark` und `edge` in `people/paintKit.ts`, ein Bogen mit
MaxRects-Packer (`people/sheet.ts`; im Mittel 390 Dreiecke, 1 Draw Call je Figur). Die Labor-Ansicht „Vielfalt“
(`?ansicht=vielfalt&gruppe=1..4&rueck=1`, Daten `lab/gallery.ts`) zeigt 20 erfundene Figuren, `&blick=0` schaltet das
Ansehen der Kamera ab. Die Ego-Sicht (`ego/`): Hände mit Handy, Übergabe und Fäusten (`createHands`, Arm-Rechner `solveArm`,
Haltungen als Daten in `POSES`; Tab, G, F und `?haende=`) auf einer zweiten Ebene der Bühne (`stage.addOverlay`: eigene
Kamera, Tiefe gelöscht, vor dem Bloom) und die ruhige Anzeige (`createHud`: Uhr, Termin, Geld, Ort mit Aufmerksamkeit,
Fadenkreuz mit Hinweis; `?anzeige=0`). `src/game3d` darf den
Kern (`src/core/index.ts`) benutzen, aber keine Module und keine Oberfläche des 2D-Spiels; Würfe fest aus einem Schlüssel
(`keyedRandom`), nie `Math.random()`. Vierte Runde (Antworten des Spielers vom 12.12.2026): zuerst Kunden, Dealer und Läufer (Vielfalt `&gruppe=5`), Vorbild
Schedule 1 nur dunkler (Kölner Street, Regen, Abend, Gasse; nicht pixeliger), **Gesichter zeigen Stimmung** (`Mood` in
`people/paintFace.ts`: ruhig, froh, wütend, ängstlich, traurig, je vier Bilder; `Figure.setMood`, Labor `&stimmung=`) und
**Regen nur manchmal** (`world/weather.ts`, Labor `&regen=auto|0|1`, Standard auto). Noch offen: kantig oder leicht
abgeschrägt und die Pixelgröße (Vorschläge mit Bildern in `docs/3d/konzept.md`, "Ergebnis des Stil-Labors", "Offene
Punkte" 9); Hände und Anzeige zeigt das Labor seit der zweiten Runde.
Fünfte Runde (13.12.2026, Fragerunde in `docs/3d/konzept.md`): **kein Pixel-Look mehr**, Welt glatt und detailreich
(Texturen in Metern mit Normalen und Rauheit, zurückgesetzte Fenster, Straßenmöbel, Bäume, Autos, Farbkorrektur in
`engine/stage.ts`, Labor `&textur=mittel|hoch`). **Weiche Figuren** hinter `createFigure` (`people/soft/`: runde Körper,
Kopf mit Morph-Zielen, Kiefer-, Augen- und Lid-Knochen, gemalte Haut, Mimik mit weichen Stimmungen und Haltung,
ferne Stufe ab 10 m ohne Schatten, `FAR_DISTANCE`); die Quader-Figur bleibt als `createBlockFigure`. **Leben auf der Straße**
(`life/`, `createLife`: Passanten mit Wegsuche, Szenen, Verkehr mit Ampeln und Kreisel, Stadtbahn ohne Logo, Tauben;
Labor `&leben=0`, `&zeitpunkt=`). Bäume sind echte Low-Poly-Modelle aus Blender (`tools/build-trees.py` mit dem
Python-Paket `bpy`, Ausgabe `world/data/trees.json` und `tools/trees.blend`). Budget 600 Draw Calls und 3 Mio. Dreiecke.
Sechste Runde (13.12.2026, „mehr 3D-Modeling“): Fahrzeuge (`tools/build-vehicles.py` → `world/data/vehicles.json`, `world/vehicles.ts`), Straßenmöbel (`build-furniture.py` → `furniture.json`, `world/furniture.ts`, Galerie `?moebel=alle`) und Hausbauteile (`build-facade-parts.py` → `facade-parts.json`, `world/facadeParts.ts`, `roofs.ts`) sind Blender-Modelle mit Detailstufen nach Abstand (Neusortieren alle 0,5 s bzw. 3 m); Messwerte auf Augenhöhe 360–440 Draw Calls, 1,6–1,9 Mio. Dreiecke. Details je Abschnitt in `src/game3d/README.md`.
Siebte Runde (14.12.2026, Überarbeitung nach dem Probespielen): **Verkehr in festen Schritten** (`TRAFFIC_STEP`, im Bild interpoliert), Fahrgestell mit stetigem Lenken und Neigung (`life/chassis.ts`), Hauskacheln bauen verteilt über mehrere Bilder (`buildings.build()`), Anzeige `&fps=1`, Messskript `scripts/game3d-frames.mjs`. **Kollision** mit allem Beweglichen (`engine/colliders.ts`: `DynamicColliders`, `pushOut`; `life` trägt Fahrzeuge, Bahn, Busse und Leute ein), **Fäuste treffen** (`ego/melee.ts`, `life.punch`, Reaktionen in `people/reactions.ts`: zucken, decken, fallen, aufstehen, fliehen; ohne Blut). **Läden zum Reingehen** (`world/interiors/`, eine Datei je Art in `kinds/`, Taste E). Platz und Boden (`world/plaza.ts`, `world/layers.ts` gegen Flimmern, `world/grass.ts`, Bordsteinrampen und Zebrastreifen in `world/ground.ts`). **Stadtbahn in Weiß und Rot und Busse** (`life/tramView.ts`, `life/busPlan.ts`, `life/signs.ts`, Modelle in `world/data/transit.json`; Linien und Ziele ohne Logo, Recherche ungeprüft in `docs/recherche/kvb-chlodwigplatz.md`). Gang der Figuren mit Fußkontakt und Abrollen (`people/motion.ts`, `gaitStyleOf`), Baumkronen als geschlossene Körper. **Autos klauen und fahren** (`drive/`: Fahrmodell `model.ts` in festen Schritten, Kollision `collide.ts`, Kamera `rig.ts`; E einsteigen, V Verfolgerkamera, Labor `&auto=1`; geparkte Autos über `ParkedCars.take`/`put`).
Achte Runde (14.12.2026, zweites Probespielen): Busse sind Fahrzeuge des Verkehrs (`traffic.buses`, gleiche Regeln, fester Schritt), Kreuzungen als Bögen mit stetiger Krümmung (`life/curves.ts`), Dauertest gegen Stau und Überlappung (`life/flow.test.ts`, `FLOW_LOG=1`). Fahrzeuge neu aus Blender: geschlossene Karosserie mit eingeschnittenen Fenstern und getrennten Rädern (`tools/road_vehicles.py`, API `vehicleWheels`, `wheelMatrix` in `world/vehicles.ts`, Galerie `?fahrzeuge=alle`), Stadtbahn und Busse in `tools/build-transit.py`. **Fahren in der dritten Person** (`drive/rig.ts`: Verfolgerkamera als Standard, V wechselt; kein Cockpit mehr), Fahrrad und E-Roller zum Aufsteigen (`world/twoWheelers.ts`, Labor `&auto=rad|roller`). **Springen** mit der Leertaste (`engine/body.ts`), niedrige Hindernisse haben eine Oberkante (`top`) zum Draufspringen; vor jeder Ladentür bleibt ein Streifen frei (`world/doorZones.ts`, Test `world/interiors/access.test.ts`). **Kampf**: Fallen über ein Verlet-Skelett (`people/ragdoll.ts`), Aufstehen (`people/rise.ts`), Gesundheit, K.o. und Tod ohne Blut, Gegenwehr und Umstehende (`life/fights.ts`, `life.strike`), Lebensleiste des Spielers (`ego/vitals.ts`). Boden: Übergänge aus reiner Geometrie (`world/crossings.ts`, `world/clip.ts`, Tests in `world/ground.test.ts`), Wiese aus einem Rasenfeld in TypeScript und GLSL (`world/lawn.ts`, `world/grass.ts`).
Neunte Runde (14.12.2026, drittes Probespielen): Räder drehen und schlagen ein (`world/wheelRig.ts`), Fahrer sitzt auf Rad und E-Roller über Kontaktpunkte und IK (`people/ridePose.ts`, `people/rideAnimator.ts`, Bodenhöhe aller Spielerfahrzeuge `drive/contact.ts`). **Spurlage aus einer Regel** (`world/roadSpace.ts`: freie Fahrbahn = Breite minus Parkstreifen, Spuren mittig; Parker nach Regel in `world/cars.ts`; Dauertest `life/laneAudit.test.ts`, Labor `&spuren=1`). Passanten lenken über die Blickrichtung (nie rückwärts), nutzen Übergänge und Ampeln (`life/crowd.ts`, `life/walkEnv.ts`, `life/signals.ts`, Probe `life/walkHarness.ts`), Tempo bewusst gemächlich (`WALKER_SPECS`). Kampf aus gesetzten Haltungen (`people/clips.ts`, `people/fall.ts`, `people/fighter.ts`, Standhaftigkeit `poise` in `people/reactions.ts`). Stadtbahn in zwei Typen (Niederflur, Hochflur) mit Innenraum, **zum Einsteigen und Mitfahren** (`life/tramRide.ts`, `life/tramRideMath.ts`; in `build-transit.py` nur die Bahn-Modelle neu bauen, die Busse nicht). Wartehäuschen halten Abstand zu allen Gleisen (`world/shelters.test.ts`).
Zehnte Runde (14.12.2026, viertes Probespielen): **Eine Wahrheit der Bodenhöhe** (`world/raised.ts`, `Kiez.ground`: Bahnsteige, Rampen, Beete) und **Gleiskörper** (`world/trackbed.ts`: Gehweg und Rasen weichen den Gleisen, Rillenschienen bündig). Verkehr, Busse und Bahn in einer Simulation (`life/trafficWorld.ts`, `life/tramSim.ts`, `life/railZones.ts`): Die Bahn hat Vorrang per Vorausrechnung, im Gleis wartet niemand, der Kreisel hat eine Fassungsgrenze, nur Solobusse; strenge Probe `life/strict.test.ts` (0 Überlappungen in der gezeichneten Lage), Messschleife `FLOW_TABLE=1` in `life/flowTable.test.ts`. Licht ruhig (`engine/lightStyle.ts`, `world/lightPicker.ts`, Messskript `scripts/game3d-flicker.mjs`). Reifen breit (`tireWidth`), Test „kein Lack vor dem Glas“. Kampf mit Fäusten und Boxhaltung (`people/boxing.ts`), Sturz aus Schlüsselhaltungen mit Federn (`people/fall.ts`, `fallClips.ts`, `spring.ts`), Fliehende bremsen nicht im Gedränge. Spieler: Landung als gedämpfte Feder (`engine/eye.ts`), **Sterben mit Wahl** (`ego/vitals.ts`: J Joint rauchen = 35 % Gesundheit, Enter aufgeben = Respawn am Büdchen mit 30 % weniger Schwarzgeld; Labor `&tot=1`, `&joints=n`).
Godot-Spiel (`godot/`, Godot 4.8, GDScript; eigenes 3D-Spiel am Chlodwigplatz, Anleitung `godot/README.md`): Auftrag 54
(`docs/auftraege/54-godot-leben-und-spiel.md`) macht es ausbaubar. Der Kern (`scripts/main.gd`) lädt sieben Systeme aus der
Liste `SYSTEMS`, jedes in eigenem Ordner mit Beschreibung und Prüfung: `game` (Missionen als Daten, Kontakte, Marker, Karten;
`godot/docs/missionen.md`), `traffic` (Verkehr; `verkehr.md`), `tram` (Stadtbahn; `bahn.md`), `shops` (Läden nach echter Lage,
erfundene Namen, 24 zum Betreten; `laeden.md`), `crime` (Pistole, Blut abschaltbar, Überfälle, bewaffnete Polizei;
`ueberfaelle.md`), `soundtest` (Klangprobe im Pausenmenü: jeden Ton anhören; `klangprobe.md`, Messung `tools/audit_audio.py`), `cheats` (Testmenü im Pausenmenü: Geld, Ware, Waffen, Orte per Klick; `testmenue.md`; **wer etwas Neues zum Einsammeln baut, hängt es über das Ereignis `cheats_collect` dort ein**). **Systeme kennen einander nicht direkt:** Sie reden über den Autoload `Events` (`on`/`send`), Gruppen,
`GameState.register_section` (Spielstand) und die Andockstellen des Kerns (`interactable`, `Controls.add_key`,
`menus.open_custom`, HUD-Plätze); jedes darf fehlen (`-- --systems=all|none|a,b`). Namen von Läden, Linien und Figuren sind
erfunden (HEIKEL gilt auch hier, `tools/build_shops.py` hat eine Sperrliste). Prüfen: `tools/load_all.gd -d` (Warnungen),
`check_game`, `check_systems`, je System `check_<name>`, zusammen `check_together`, Dauerlauf `check_long`; Bilder ohne die Stadt mit
`tools/shot_room.gd`, vom Verkehr mit `shot_traffic.gd`, von Beamten und Bahnsteig mit `shot_scene.gd`. Innenräume der Läden sind ein Baukasten
(`scripts/shops/interiors/`: `kit.gd`, `props.gd`, eine Datei je Art in `kinds/`), Fahrgäste am Bahnsteig laufen eigene Wege
(`Pedestrian.walk_path`, die Bahnsteige liegen nicht im Navigationsnetz). Flach geschattete Shader richten die Normale am Blickvektor aus (nie über `FRONT_FACING`, sonst kommt
unter Vulkan kein Licht an). Missionen entstehen gemeinsam mit dem Spieler: Im Code steht nur das System und eine Beispiel-Mission.
Auftrag 55 (Godot: Wucht und Leben, 18.12.2026, `docs/auftraege/55-godot-wucht-und-leben.md`): Neue Systeme in `SYSTEMS`, jedes mit eigener
Beschreibung unter `godot/docs/` und eigener Prüfung: `impact` (Autos, Verkehr und Bahn fahren Passanten um und über sie, `impact.md`),
`riders` (Rad- und Rollerfahrer abwerfen und abschießen, `zweiraeder.md`), `carjack` (Fahrer wehren sich beim Autoraub, `autoraub.md`),
`figures` (Figuren mit Nacht- und Nässe-Shader, Schreck, Galerie, `figuren.md`), `life` (Wetter, Schirme, Straßenmenschen, Tauben, Autoradio auf Y,
`leben.md`), `wanted` (Fahndung mit Zeugen, Sternen, Streifenwagen und Rettungsdienst, `fahndung.md`). Dazu im Bestand: Fahrphysik und
`PhysBudget` (`fahrphysik.md`), Hände und Waffenmodelle (`haende.md`, `weapons/weapon_models.gd`), sechs Waffen auf den Tasten 1 bis 6
(`waffen.md`), Blut in drei Stufen mit Lachen, Spuren, Wundmasken und Verbluten (`crime/gore.gd`, `blut.md`), mehr Läden und Kunden
(`laeden.md`), Streaming von Läden und Lichtern nach Entfernung (`scripts/stream/`, `leistung.md`, `--stream=0` schaltet es ab, `tools/census.gd`).
Zweiter Anlauf (nach dem Konto-Limit): `actions` (Ausrauben, Taschendiebstahl, Schießen aus dem Auto, Werfen, schwerer Schlag, Schubsen, Ausweichen;
`aktionen.md`), Streaming der Figuren in vier Stufen nach Abstand (`stream/actor_lod.gd`, `-- --akteure=0` schaltet es ab, `leistung.md`),
Szenarien- und Zufallslauf über alle Systeme (`tools/check_scenarios.sh`, `check_monkey.gd`, `qa_audit.gd`, `zusammenspiel.md`) und Korrekturen
(`check_fixes`, `fixes.md`: HUD der Fahndung, Knoten im Wetterwechsel, Schirme nur über `life`, Hand-Haut mit Lichtgrenze). Offen: Spielgefühl und
Optik sind nur durch Zahlen belegt, keine echte Bildrate; Zeitprüfungen (`check_traffic` unter 1,5 ms, `check_stream`/`check_tram` mit über 150 s)
hängen von der Rechnerlast ab.
Wie alles zusammenspielt: `docs/architektur.md`, Abschnitte "Zusammenspiel der Systeme" und "Städte".
Dritter Anlauf (19.12.2026, nach dem Probespielen des Spielers; Fehlerliste und Ausbau, zwei Wellen mit Sonnet-Agents):
Zweiräder (`godot/docs/zweiraeder.md`): Beim Abschuss verschwindet der sitzende Fahrer sofort (`clear_rider`, nur eine Figur), Fahrrad mit fünf Gängen
(`TwoWheeler.GEARS`, C/X, Bild hoch/runter, Mausrad, HUD „Gang n/5“), Entklemmen an Masten (S im Stand rückwärts, Wegdrehen), Klingel auf B, Absteigen findet freien
Platz in zwölf Richtungen, KI-Radler mit festem Gang (`TrafficBalance.BIKE_GEARS_ON`), Bremsquietschen. Busse (`verkehr.md`): Bremsmodell mit begrenzter Verzögerung
(Bus komfortabel 1,6, Not 4,5 m/s²; Reaktionszeit), drei echte Doppeltüren mit Scheibe, die an Haltestellen aufgehen, Wartende und Fahrgäste
(`traffic_bus_pax.gd`, `--passengers=0` schaltet ab), Dauerwartende an den Haltestellen, Ding-dong und Piepen. Polizei (`fahndung.md`): Lichtbalken und
Frontblitzer messen das Dach aus dem Modell (`TrafficEmergency.roof_of`), Sirene mit Zweiklang, 3D, Doppler, in der Kabine dumpfer; mehr Streifen und Sperren,
schnellere Verstärkung, Westen (`OFFICER_HEALTH_FACTOR`), Rammen ab Stern 3, Deckung hinter dem Wagen, Funkruf bei Schüssen (alles Schalter in
`wanted_balance.gd`). Hände (`haende.md`): komplett neu, ein Mesh je Hand mit Skeleton3D (16 Knochen, Finger aus drei Gliedern, Daumenballen, rund 2000
Dreiecke), Haltungen als Knochendrehungen. Autoraub (`autoraub.md`): Fahrer blieben am 14 cm hohen Bordstein hängen; `pedestrian.gd` hat Bordsteinhilfe
(`_curb_help`), Fluchtziele mit Wegprüfung (`_flee_goal`), Mindestabstand `flee_min` und eine Fortschrittswache (`_watch_flee`). **Prüfskripte im
`--script`-Modus kennen keine Autoloads: Skripte, die in Fahrzeugen oder Verkehr liegen, dürfen nie den Typ `Player` (player.gd, GameState) zitieren,
sonst kompiliert `check_riders` nicht mehr.** Offen und ehrlich: Spielgefühl, Klang (Sirene, Klingel, Quietschen, Ding-dong) und die meisten Handhaltungen sind nur durch Zahlen
und wenige Bilder belegt; `check_carjack_curb` schwankt unter Last (ein Fahrer bleibt gelegentlich 3 bis 5 s stehen, nicht alle 30 m in 12 s); `check_actions` (E-Taste:
Taschendiebstahl, Ausrauben) ist allein 133/0, bei drei bis sechs parallelen Prüfläufen 133/2, also lastabhängig.
Vierter Anlauf (19.12.2026 abends, Rückmeldung des Spielers; Einzelheiten `docs/auftraege/55-godot-wucht-und-leben.md`): Scheiben bleiben nach einem Unfall dunkel und
deckend (`CarDamage.set_glass_state`: Risse statt Alpha, nie durchsichtig), `Vehicle` kollidiert nicht mehr mit Passanten (Ebene 8 raus aus der Maske, Treffer rechnet `impact`),
Einsatzwagen (Streife, Rettung, Löschfahrzeug) lassen sich klauen, Beamte steigen nacheinander aus und verteilen sich, neues Löschfahrzeug `firetruck`
(`tools/build_firetruck.py`, `CarModels`), Laden-Überfall mit Kasse (300 bis 1000 € auf dem Tresen, `robbery.gd`), Geldbörse beim Ausrauben, Spaziergänger mit Richtung
(`Pedestrian._wander_angle`). Offen: nichts davon im laufenden Spiel gesehen, die Tür des Streifenwagens schwingt nicht auf, die Wege der Personen sind nur geraten.
Hände neu (20.12.2026, Rückmeldung des Spielers, `godot/docs/haende.md`, Abschnitte „Modell-Hand“ und „Griffe“): Die Ego-Hände sind ein von Hand modellierter
Low-Poly-Arm (CC0, `tools/build_hands.py` → `data/hand_arm.json`, Stil `modell` in `hand_style.gd` ist Standard, `klassik` der alte Stand). **Griffe sind vom Gegenstand
aus gedacht:** Hand im Bild = Lage des Gegenstands × Griff (`HandsBalance.GRIPS`, `Hands._hand_in_item`), die Finger rechnet `HandGrip` (`scripts/hand_grip.gd`) aus den
groben Formen des Gegenstands (Meta `shapes` aus `ModelKit`), der Arm folgt per IK mit einem Kegel für das Handgelenk. Pistole einhändig, Revolver beidhändig, Handy
zwischen Fingern und Daumen, Messer im Hammergriff, Schläger mit zwei Fäusten (Hiebe drehen per Quaternion), MP und Schrotflinte mit Pistolengriff. **Wer ein
Waffenmodell oder einen Griff ändert, lässt `check_hands` laufen** (misst u. a., ob der Zeigefinger am Abzug liegt) und sieht sich die Haltung mit Hilfslinien an
(`tools/shot_hands.gd … --skelett`, Studie mit `--blicke=g_links,g_unten --solo`): Nach Zahlen allein sah vieles gut aus, was im Bild falsch war, und umgekehrt.
Griffe werden beim Bauen der Hände vorgerechnet (`warm_grips`, rund 0,5 s einmal je Programmlauf). Offen: alles nur an Standbildern beurteilt.
Ruckeln behoben (20.12.2026, `godot/docs/leistung.md`, Teil C): Der Einbruch auf 15 FPS war eine Physik-Todesspirale, nicht die
Grafik. Physik läuft mit **Jolt** und höchstens 3 Schritten je Bild; Passanten rechnen Sichtbares einmal je Bild und rufen im Stand
`move_and_slide` selten (`_slide`); Zufallspunkte im Navigationsnetz über `NavPoints` (nie `map_get_random_point` im Spiel); neue
Figuren bauen grobe LOD-Stufen verteilt; Beulen biegen nur die Enden neu. Messen: `tools/perf_stress.gd`, `tools/gd_profile.py`.
Unter Jolt übergeht `test_move` einen Körper, den man schon berührt: für „ist es dort frei?“ zusätzlich `intersect_shape` am Ziel.
Auftrag 56 (Godot: die Südstadt wächst, 21. und 22.12.2026, `docs/auftraege/56-godot-suedstadt.md`): Karte vom Sachsenring bis zum Rhein aus echten
Straßendaten (`godot/docs/karte.md`), Ladenfronten nach Fotos mit erfundenen Namen (`tools/front_specs.py`, `laeden.md`). Neue Systeme in `SYSTEMS`:
`finds` (Müll, Münzen, `kleinleben.md`), `deal` (Handy, Verhandeln, Sorten, Lieferanten, Aufträge, `handel.md`), `home` (Wohnung in der Elsaßstraße
mit Hof und Lager, `wohnung.md`), `feel` (Zufallsereignisse, Dinge zum Benutzen, Mission „Erster Tag“, `gefuehl.md`), `wheel` (Auswahlrad auf Tab, HUD ohne
Kästen, `hud.md`) und `saves` (**immer der letzte Eintrag**; Hauptmenü, Ladeseite, elf Testspielstände in `data/saves/`, neu mit `tools/build_saves.gd`,
`spielstaende.md`). Dazu: Einsatzwagen und Mannschaftswagen, Autobrand und Explosion (`autobrand.md`), Tragen und Werfen von Möbeln, Bahn und Bus zum
Mitfahren, Figuren mit richtigem Körper, Grafikstufen und Verdeckung (`leistung.md`).
Regeln daraus: **Welt neu bauen** in dieser Reihenfolge: `build_world.py`, `curbs.py`, `build_occluders.py`, `build_lanes.py`, `build_tram.py`, `build_map.py`,
`build_map_vector.py`, `build_street_net.py`, `--import`, `bake_navmesh.gd`, `build_shops.py`, `--import` (erzeugte Dateien nie von Hand mischen, sondern neu bauen).
Zuhörer in `Events` und Abschnitte in `GameState` hängen an der Kennung ihres Besitzers: **Auf `Callable.is_valid()` ist bei Lambdas mit gelöschtem
Besitzer kein Verlass** (Absturz mit Signal 11), ebenso stürzt ein Methodenaufruf auf eine freigegebene Figur ab (`check_events`, `check_freed`).
Lambdas an Zeitgebern merken sich `get_instance_id()` und holen die Figur mit `instance_from_id`, nie die Figur selbst.
**Straßen queren** (`karte.md`): Das Wegenetz hat vier Regionen, Gehweg auf Ebene 1, Übergang, Fahrbahn und Gleise auf Ebene 2. Mit Ziel, im Kampf und auf der Flucht
nutzen Leute alles, beim Schlendern nur den Gehweg und die 218 Übergänge (`crossings.gd`). Punkte sucht man nur mit `NavPoints.closest` (Gehweg) oder
`NavPoints.closest_any` (auch Fahrbahn), nie direkt mit `map_get_closest_point`. **Verdeckung und Grafikstufen** (`leistung.md`, Teil F): `--verdeckung=0` schaltet sie ab.
Doppelt belegte Tasten nur mit `Controls.add_key(…, shared)`. Hinweise über `HudAlert`, Plätze über `hud.slot_switches`, Rad über das Ereignis
`wheel_collect`, Testmenü über `cheats_collect`. Eine Figur, die ein System festhält, trägt die Marke `keep_live` (sonst räumt der Streamer sie weg).
Wer Maße von Türen oder Fronten ändert, zieht `front_models.gd` nach. `check_ui_input` braucht ein Fenster (`xvfb-run`, Vulkan), der Rest läuft headless.
Fotos des Spielers sind nur Vorlage, nie Textur und nie im Repo. Offen und ehrlich: Bildrate, Klang und Bewegung hat niemand live gesehen.
Auftrag 57 (Godot: neue Grafik, 22.12.2026, `docs/auftraege/57-godot-grafik.md`, `godot/docs/grafik.md`): Materialien von Poly Haven (CC0), nasse
Spiegelungen, Schmutz, Dunst und Farbstimmung, seit der Zustimmung des Spielers auf der **ganzen Karte**.
Pausenmenü „Neue Grafik“, `-- --probe=0`. Karten nur über `mat_farbe`/`mat_flaeche` lesen (NaN an Hauskanten gibt sonst weiße Bälle), niedrig behält die
alten Oberflächen. Vergleichsbilder: `tools/shot_grafik.gd`. Offen: nur Standbilder gesehen, keine Bildrate.
Auftrag 58 (Godot: neue Gegenstände, 22.12.2026, `docs/auftraege/58-godot-gegenstaende.md`, `godot/docs/waffen.md`): Pistole, Messer, Bierflasche, Handy und
Warentütchen neu, nach der Zustimmung des Spielers auch alle übrigen Waffen, Wurfdinge, Kasten, Geld, Geldbörse, Sporttasche (`scripts/items/`: `item_look.gd`, `item_view.gd`; `assets/items/`,
gebaut mit `tools/build_items.py`, `build_items_more.py` und `build_item_textures.py`), Schalter „Neue Gegenstände“ bzw. `-- --gegenstaende=0`. Getauscht werden nur Netze und Material; die groben Griffformen (`shapes`) bleiben, sonst
verrutschen die Finger. `ItemLook` darf keine Autoloads und kein `PhysProps` nennen (Hände laufen auch in Prüfskripten). Prüfung `check_items`, Bilder `shot_items.gd`.
Auftrag 59 (Godot: alle Modelle neu, 22.12.2026, `docs/auftraege/59-godot-modelle.md`): Fahrzeuge, Personen und Gegenstände neu gezeichnet, dazu Van
`minivan` und Motorrad `motorbike`. **Normalen kommen jetzt aus dem Modell** (weich auf Rundungen, hart an Kanten), nicht mehr aus den
Bildschirm-Ableitungen. Alles entsteht in Python: Autos `tools/build_cars.py` (Baukasten `car_kit.py`), Bus und Bahn `build_transit.py`, Zweiräder
`build_two_wheelers.py`/`build_motorbike.py`/`build_moped.py`, Straßenmöbel `build_props.py` (`propkit.py`, Shader `prop.gdshader`), Bäume `trees.py` (`leaf.gdshader`), Personen
`build_people.py` (danach `--import`, dann `build_gaits.gd` für Haltung und Hände), Fronten `shop_fronts.py` (Stuhl, Tisch und Kiste stehen ein zweites Mal in
`front_models.gd`, beide gleich halten, `check_fronts`). Bilder ohne Stadt: `shot_props.gd`, `shot_cars.gd`, `shot_people.gd`, `shot_transit.gd`.
`check_placement.py` ist keine reine Prüfung: Es baut die Welt und schreibt `placement.json` und `assets/world/`. Offen: nur an Standbildern beurteilt.
Auftrag 59 (Godot: Animation neu, 22.12.2026, `docs/auftraege/59-godot-animation.md`, `godot/docs/animation.md`): Schritt 0 steht. Aufgenommene
Bewegungen (100STYLE, EMM, Quaternius UAL 2; Rennen aus Messpunkten echter Läufer, `tools/mocap_run.py`) liegen in `assets/characters/people/mocap.res`, gebaut mit `tools/build_mocap.py` aus der Liste
`tools/mocap_specs.py`; im Spiel Standard seit dem Ja des Spielers (`MocapStyle`), `-- --anim=alt` schaltet zurück. Bewegungen immer als Film
ansehen (`tools/film_anim.gd`, `film_street.gd`), Prüfung `check_mocap`. **Fremdes Material** gehört in `scripts/credits.gd` („Mitwirkende“) UND
`assets/LIZENZ.md`; bei CC BY ist die Nennung Pflicht.
Session „Körper“, Schritt 1 (Probe, wartet auf das Ja des Spielers): Loslaufen, Anhalten, Drehen, Schreck und Flucht aus Aufnahmen (`figures/ped_steps.gd`), der tragende
Fuß bleibt stehen (`figures/ped_feet.gd`, Prüfung `check_steps` mit `--fixed-fps 60`). Haltungen misst man nach allen Schichten (`BoneAttachment3D`, Ende des Bildes) und auch bei
30 und 45 Bildern je Sekunde, nicht nur bei 60.
Auftrag 59, Session „Ego“ (22.12.2026, `godot/docs/haende.md`, „Neue Bewegung“): Seit dem Ja des Spielers Standard (`--anim=alt` schaltet zurück): Es bewegen sich alle Waffen, Würfe, Fäuste, Alltagsgriffe und die Kamera
aus Federn und Stößen (`scripts/hand_motion.gd`, Werte je Waffe `hand_motion_data.gd`, Nachladen `hand_reload.gd`, Hiebe `hand_swing.gd`, Handy/Handel/Zugreifen `hand_daily.gd`), Faustschläge als
Gelenkkette (`scripts/hand_punch.gd`: nur Haltungen angeben, nie Zwischenpunkte). Nachlade-Zeiten und die Töne `reload*_neu.wav` immer zusammen ändern. Im neuen Stil verlässt ein Wurfding die Hand
erst im Bild des Loslassens (0,14 s). Ansehen mit `tools/film_ego.gd`, prüfen mit `check_ego` und den Hände-Prüfungen in beiden Stilen.
Auftrag 61 (Godot: Häuser, 22.12.2026, `docs/auftraege/61-godot-haeuser.md`, `godot/docs/haeuser.md`): Alle 2326 Häuser der Karte mit
Fenstern in echter Tiefe (im Shader gerechnet, Maße aus der Wandtafel `data/fassaden.bin`), Rahmungen, Erkern, Balkonen, Gauben und Eingängen in Nischen.
Gebaut mit `tools/build_facades.py` nach `build_world.py`, der alte Stand liegt unverändert daneben (Pausenmenü „Neue Häuser“, `-- --fassaden=alt|neu`).
**`build_facades.py --alles` läuft nach `build_shops.py`, danach noch einmal `--import`** (ohne `--alles` nur die Probe an zwei Straßen). Reihenfolge der Tafelwerte in Python und Shader gleich halten, Prüfung `check_facades`.
Auftrag 63 (Godot: fünf Sessions nach dem Probespielen, 23.12.2026): Plan, Zweige und wem welche Datei gehört in `docs/auftraege/63-godot-feedback-probespielen.md`.
`tools/check_placement.py` baut beim direkten Aufruf die ganze Welt neu: nie neben anderen Prüfungen starten.
Session B daraus (`godot/docs/hindernisse.md`): System `obstacles`: Räder, E-Roller und Mopeds am Straßenrand sind mit E zu klauen (Art `moped` in `TwoWheeler`), fallen vor dem Auto um,
Laternen, Eimer, Briefkästen und Schilder brechen ab einem Tempo (`BREAK`), Leute gehen über `WalkBlocks.steer` um alles herum. **Wer etwas Neues auf den Gehweg stellt, trägt es dort ein**
(Weltmöbel und Kleinleben kommen von selbst hinein, der Umriss wird aus dem Netz gemessen, `_walk_box`) und lässt `check_obstacles` laufen. Autos brauchen `continuous_cd`, sonst rutscht die Ecke bei 100 km/h durch Pfosten (`check_poles`).
Session A „Haltestellen“ (`godot/docs/bahn.md`, „Bahnsteige und Tafeln“): Bahnsteige 0,60 m hoch mit Rampen und Stufen, das Gleis bleibt auf Straßenhöhe.
**`PLATFORM_TOP` (`stops.py`), `LIFT` (`build_transit.py`) und `STOP_TOP` (`touch.gd`) immer zusammen ändern.** Abfahrtstafeln in `tram_boards.gd`, Prüfung `check_stops`
(`--nur=masse,wege,leute,tafeln`), Bilder ohne Stadt `shot_stops.gd`. `underground_suedtor.py` braucht `trimesh` und `embreex`.
Session C „Autos“ (`godot/docs/fahrphysik.md`, „Räder“ und „Glas“): Gezeichnete Räder sind `CarWheel` und hängen am Auto, nie am drehenden `VehicleWheel3D`. Scheiben haben je einen Stand (`CarGlass`);
kaputtes Glas bleibt eine deckende Fläche, der Shader zeichnet den Innenraum. Nach einer Änderung an `car_damage.glass` immer `rebuild` und `body_mi.mesh` setzen (`CarFx.show_glass`). Prüfung `check_car_looks`, Film `film_car.gd`.
Session D „Verkehr“ (`godot/docs/verkehr.md`): Bögen aus `tools/lane_curves.py`, Tempo aus einem Bremsprofil, Hinterachse läuft nach. Wer an Spuren oder Fahren
dreht, lässt `check_driving`, `check_traffic`, `check_buses` und `check_horn` laufen. Hupen ist das Ereignis `horn` (B im Auto, auch Verkehr und Bus).
Session E davon (Polizei und Leute): Sitzt der Spieler in Bus oder Bahn, führt `scripts/wanted/ride_stop.gd` (`patrol.cabin`) die Beamten (einsteigen und herausholen, oder draußen suchen und Platz machen;
`godot/docs/fahndung.md`). Schlägereien: System `brawl`, Werte `FIGHT_*` in `balance.gd` (`godot/docs/schlaegerei.md`). Eigene Optionen für Film- und Prüfskripte nie `--pause` nennen: Das hält das Spiel an.
Eigener Look (Godot, 23.12.2026, `godot/docs/hud.md`, „Farben“): Statt Pink und Lila gilt überall **Petrol mit Messing** (Wahl des Spielers), das Auswahlrad bleibt der
Torturm. Einzige Quelle ist `scripts/ui/ui_style.gd`: **Keine Farbe direkt in eine Anzeige schreiben**, immer eine Rolle nehmen (`ACCENT`, `SECOND`, `INFO`, `ROUTE`,
`MARKERS` …; `PINK`, `ORANGE`, `VIOLET`, `sunset` und `GameBalance.COLORS` gibt es nicht mehr), Schrift auf Flächen mit `UiStyle.on(…)`. Prüfung `check_look`, Bilder
`shot_look.gd` (höchstens zwei Läufe zugleich, je rund 5 GB Speicher).
Klettern (23.12.2026, `godot/docs/klettern.md`): System `climb`, Leertaste vor einem Hindernis (drüberschwingen, hochdrücken, hochziehen); Beamte, Schläger und Fliehende
steigen über alles bis 1,5 m hinterher (`climb_people.gd`, Haltung `climb_pose.gd` aus der gemessenen Kante, keine Aufnahme). Hände heftet man mit `Hands.pin` an die Welt.
Wer eine Figur kurz selbst führen will, setzt `Pedestrian.climber`. Prüfungen `check_climb` und `check_climb_people` (auch bei 30 und 45 Bildern), Filme `film_climb.gd`, `film_climb_people.gd`.
Auftrag 62, Teil A (Godot: U-Bahn, 22.12.2026, `docs/auftraege/62-godot-ubahn-und-tueren.md`, `godot/docs/ubahn.md`): System `underground`, Station „Südtor“ am
Platz ohne Taste und ohne Ladebild begehbar (Halle −5,2 m, Bahnsteig −14,6 m, Rolltreppen, Aufzug, Leute), Züge kommen in Schritt 2. Die Station ist
ein Python-Skript mit vorausberechnetem Licht (`tools/underground_suedtor.py`, danach `--import` und `underground_nav.gd`). **Wer flach misst (x, z), fragt
`WorldDepth.apart(a, b)`**, sonst trifft er durch die Decke; tiefer als −3 m darf man nur in der Station sein. Prüfung `check_underground`.
Teil B (Läden ohne Ladebild, 23.12.2026, `godot/docs/laeden.md`): Läden stehen als echter Raum im Haus, man läuft durch die Tür hinein
(`tools/build_shop_rooms.py`, `RoomPlan`, `ShopRoom`);
`-- --laeden=alt` schaltet alle auf Taste E zurück. **Maße kommen je Laden aus der Hausform**, die Lage aus `room.global_transform`, nie aus `ROOM_ORIGIN`. Räume entstehen und verschwinden nach
Abstand, Blick und Tempo (`ShopSystem._pick_rooms`, Werte `HOUSE_*`): Ein Laden kann also zu sehen sein, ohne dass jemand darin steht. **In einem Thread nie einen Shader mit `load` holen** (hängt nur
mit echtem Bild, headless nicht), sondern `preload`. `build_shop_rooms.py` und danach `plan_shops.py` laufen nach `build_shops.py` und vor `shop_city.py` und
`build_facades.py --alles`. Prüfung `check_shop_doors` (`--nur=alle --teil=1/3` geht durch jeden Laden).
Auftrag 64 (Godot: Läden von innen, 23.12.2026, `docs/auftraege/64-godot-laeden-innen.md`, `godot/docs/laeden-innen.md`, Mitarbeiter `laeden-mitarbeiter.md`): Alle Räume neu aus echten Modellen: `ShopModels`
(`put`, `counter`, `register`, `shell`, `lamp`) setzt Stücke aus `assets/shops/essen.glb` (`tools/build_shop_food.py`, Teile `shopfood_*.py`) und `handel.glb`, Baukasten `tools/shopkit.py`, danach `--import`. Modellnamen
müssen über beide Dateien eindeutig sein. **Nach jeder Änderung an Modell oder Raum** `tools/check_shop_joints.py essen|handel` (lose Teile im Modell) und `check_shop_models` (nichts schwebt, Maße, Budget) laufen lassen und das
Stück von der Seite ansehen. Ansehen mit `shot_shops.gd` (ohne Stadt) und `shot_shop_live.gd` (im Spiel). Offen: nur Standbilder gesehen, keine Bildrate.
Auftrag 64, „Handel und Dienste“ (Läden innen, 23.12.2026, `godot/docs/laeden-innen.md`, `laeden-mitarbeiter.md`): Zwölf Räume (Apotheke bis Waschsalon) und Mitarbeiter, Tafeln, Möbel für alle Läden neu.
Modelle aus `tools/build_shop_retail.py` (`shopretail_*.py`, danach `--import`; `handel.glb` nie mischen, sondern neu bauen), Kleidung `ClerkLook`, Handgriffe an der Theke `ClerkWork`. Maßstab des Spielers: benutzt,
aber geputzt, nie viele Flecken. Prüfungen `check_shop_retail`, `check_clerks` (**mit `--fixed-fps 60`**, sonst scheinbar zu schnelle Hände), `check_shop_joints.py handel`. Auf der Theke vor dem Mitarbeiter 40 cm frei lassen.
Kunden stehen neben der Mitte eines Fachs. Offen: nur Standbilder gesehen, keine Bildrate.
Startzuhause neu (Godot, 23.12.2026, `godot/docs/wohnung.md`): Der ganze Häuserblock mit Vorderhaus, Durchfahrt, Hof, Treppenhaus und Wohnung ist nach einem Video des Spielers gebaut
(`tools/build_home_block.py` → `data/home_block.bin`, Einrichtung `home_rooms.gd`, Grundriss `home_balance.gd`; Küchentür und Badtür liegen sich parallel gegenüber; im Zimmer im Uhrzeigersinn Schrank, Küchentür, Schräge mit Fenster, Wohnungstür, PC, Bett; die Wohnung steht gedreht im Haus, umrechnen mit `HomeBalance.FLAT`). Hausnummer und Laden sind erfunden,
aus dem Video steht nichts Persönliches im Repo. Hausteile des Blocks stehen in `home_yard.BLOCK`: Fehlt dort einer, steht im Hof eine unsichtbare Wand. Schnelle Bilder ohne Stadt mit `shot_block.gd`.
Auftrag 65, Session B „Waffen“ (23.12.2026, `godot/docs/waffen.md`, „Schussgefühl“): Rückstoß im Blick in `GunRecoil` (Werte je Waffe in `DATA`, Pausenmenü „Rückstoß“), Mündungsfeuer `MuzzleFx`,
Rauch, Staub, Funken, Löcher und Hülsen in `GunFx` (`GunFx.current`, kann null sein), Material eines Treffers `ShotSurface.of(hit)`, Hall je Ort `GunPlace`. Der Blick wandert wirklich, also auch die Kugeln: **Wer den
Rückstoß erhöht, lässt `check_arms_all` laufen** (sonst schießt Dauerfeuer über alle Köpfe). Prüfung `check_gunfeel`, Filme `film_ego.gd` (`--sek=`, `--material=`), im Spiel `shot_gunfeel.gd`. Ein Feld des
Sammelbilds der Gegenstände einzeln neu malen: `build_item_textures.py --nur=bildschirm`. Offen: Klänge hat niemand gehört, Bewegung nur als Bildfolge gesehen.
Zweite Runde (Wunsch des Spielers: echt statt Spielhalle): Stoß je Waffe in `HandMotionData.SHOT` (steil hoch, ohne Nachfedern zurück), Feuer nur ein Bild lang und addiert, kein Stern, kein Zoom, wenig Kamera. **Nicht wieder aufdrehen**, `check_gunfeel` hat Obergrenzen.
Auftrag 65, Session „Körper“ (23.12.2026, `godot/docs/impact.md` „Anfahren“, `blut.md` „Liegende und Tote“, `waffen.md` „Trefferflächen“): Schüsse, Stiche und Schläge fragen `BodyHit` (Hüllen um das gezeichnete Netz, in
jeder Haltung), nie eine Kapsel oder feste Höhe; **nach neuen Personen-Netzen `tools/build_hit_hulls.gd` laufen lassen**. Liegende weckt `Pedestrian.wake_body`/`stir`. Anfahren rechnet ein unsichtbarer Stoßkörper in Wagenform
(`impact_plate.gd`, Ebene 64), nicht ein fester Schubs. Prüfungen `check_body_hits`, `check_koerper` (`--fixed-fps 60`, `--nur=wurf|liegen`), Filme `film_koerper.gd` (`--mode=auto|rollen|schuss|treppe|flaechen`). Offen: nur Bildfolgen gesehen.
Auftrag 65, Session C „Polizei“ (Godot, 23.12.2026, `godot/docs/fahndung.md`, „Lagestufen“): Hinter den fünf Sternen liegen 14 Lagestufen (`WantedBalance.STAGES`), nur daraus folgt, was kommt:
`cars` ist die eine Obergrenze für Streifen, Mannschaftswagen, Sperren und Rettung zusammen. **Wer Einsatzwagen losschickt, fragt `police_budget()`** und legt nichts oben drauf. `Patrol.all_cops()` enthält keine Gefallenen
(`Patrol.is_fallen`, eigene Liste `fallen`, Signal `officer_down`). Nach Änderungen `check_wanted_stages` (mit `--fixed-fps 60`), `check_wanted`, `check_emergency`; den Verlauf je Sekunde zeigt `measure_wanted.gd`.
Auftrag 65, Session E „Bahn und Straßendinge“ (23.12.2026, `godot/docs/hindernisse.md` „Kaputt“, `zweiraeder.md` „Handbremse“, `bahn.md`): Leichte Dinge halten nie ein Auto auf, sie werden zu Wracks und
überrollt (`scripts/obstacles/run_over.gd`), Masten bekommen Delle, Knick oder Abriss mit Stumpf und Kabeln (`poles.gd`). **Neue Arten sind nur Daten** (`BREAK`, `FLAT`, `SPILL` in `obstacles_balance.gd`), danach
`check_run_over`. Unter Jolt reicht eine passende Maske: Ein leichter Körper mit Maske 4 stößt das Auto, auch wenn dessen Maske ihn nicht kennt. Leertaste auf dem Zweirad = Hinterradbremse mit Drift und Burnout (`riders/bike_drift.gd`,
`skid_fx.gd`, Prüfung `check_drift`); die Fahrtrichtung ist `TwoWheeler.travel_dir()`, nicht die Nase. Innenraum von Bahn und Bus aus gemeinsamen Teilen, Prüfung `check_transit_inside`.
Bilder ohne Stadt: `shot_wreck.gd`, `film_drift.gd`. Offen: nur Standbilder gesehen, Klang nicht gehört, keine Bildrate.
Auftrag 65, Session D „Stadt“ (23.12.2026, `godot/docs/karte.md`, „Straßen einrichten“): Loser Müll auf ein Viertel, dafür Tonnen und Container mit Säcken. Alle Straßen eingerichtet nach
Regeln (`tools/street_dress.py`: Profile je Straße, Parkbuchten im Gehweg mit Marke `bay`, Bügel, Bänke, Schilder, Markierungen; `tools/verges.py`: Ufergrün), nichts von Hand gestreut.
Vermessen mit `measure_streets.py`, prüfen mit `check_streets.py` (beide lesen nur). **Neue Dinge in `placement.json` schneiden das Wegenetz nur, wenn sie in `BIG_PROPS` stehen
(`build_street_net.py`): Ab rund 20.000 Flächen ist es beim Start zu spät fertig und niemand findet einen Weg** (`check_crossing`). Mehr Bänke heißt mehr Funde: danach `check_finds`.
Auftrag 66 (Godot: Häuser nach Fotos und amtlichen Maßen, 23.12.2026, `docs/auftraege/66-godot-strassenfotos.md`, `godot/docs/strassenfotos.md`): Freie Quellen statt Google (Geobasis NRW LoD2, OSM, Panoramax,
Wikimedia Commons, Mapillary mit 360°-Bildern; dessen Schlüssel ist ein Netzwerk-Geheimnis der Umgebung). `photo_fronts.py` rechnet Hausfronten daraus gerade heraus, beschriftet mit der Adresse (zum Ablesen; Nachbarn vergleichen, die Lage irrt bis 5 m). `photo_index.py` (wo gibt es Fotos, für jeden Ausschnitt), `house_facts.py` und `street_facts.py` schreiben Steckbriefe nach `tools/kiez/`, jede Angabe mit Sicherheit und Quelle; auf Fotos Gesehenes kommt von
Hand in `suedstadt-gesehen.json`. `house_known.py` (Häuser) und `street_known.py` (Parken, Laternen, Bügel, Radstreifen) bauen danach die **ganze Karte**; erfundene Regeln gelten nur, wo nichts bekannt ist. Nach neuen Hausdaten genügen
`house_facts.py`, `build_facades.py --alles`, `build_occluders.py` und `--import`, nach neuen Straßendaten der ganze Weltbau. Häuser ohne Foto übernehmen ihr Aussehen von ähnlichen Nachbarn (`geschätzt`, nie „nach Foto“ nennen), Dachfarben kommen aus dem Luftbild der Stadt (`aerial.py`). **Welches Haus ein Foto zeigt, an lesbaren Hausnummern oder der Denkmalliste prüfen**: Blickrichtungen bei Panoramax sind teils falsch. **Fotos nur ansehen, nie ins Repo, nie als Textur;** Läden, Namen und Werbung bleiben erfunden. Hausnummern an Koordinaten prüfen: Auf Fotos verwechselt man leicht die Nachbarn.
Haltestellen und Stau am Platz (Godot, 23.12.2026, `godot/docs/bahn.md`): Auf Wunsch des Spielers tragen Haltestellen ihre **echten Namen** und die Bahnen echte Linien (15, 16, unten 17); das ist die
einzige Ausnahme von „Namen sind erfunden“, Logos bleiben draußen. Klingelt eine wartende Bahn, schickt sie das Ereignis `horn` und die Leute machen Platz. **Niemand darf nah am Gleis warten**
(`Crossings.in_clearance`): Die Bahn hielte für ihn, er wartet auf die Bahn, und der ganze Platz steht. Übergänge wählt `Crossings.near` nur, wenn man sie auf dem Gehweg erreicht. Prüfung `check_crossing`.
Schlendernde verlassen den Gehweg nie (`Pedestrian._stay_on_walk`, `_go_home`; ob ein Punkt Straße ist, sagt `NavPoints.on_road`). **Fahrer müssen Leute weiter sehen, als `impact` sie treffen lässt** (`PED_RANGE` über `TRAFFIC_RANGE`). Wer gegen etwas läuft, das dem Wegenetz fehlt, geht daran entlang (`_along_wall`).
Wer in einer Prüfung absichtlich jemanden auf die Fahrbahn stellt, gibt ihm die Marke `keep_live`, sonst geht er nach 2 s weg.
Auftrag 66, Session A (Godot: Überfall, 23.12.2026, `docs/auftraege/66-godot-ueberfall.md`, `godot/docs/ueberfaelle.md` „Der Verkäufer leert die Kasse“, `aktionen.md` „Ausrauben“): `HoldupAct` führt Überfallene
(`beat`, `reach` mit IK), `TillAct` rafft alle Scheine auf einmal heraus (`CashHeap`), `PurseAct` streckt das Geld sofort hin, jeder Bedrohte zeigt aufgenommene Angst (`PanicPose`, `data/angst.json`), `Hands.take_thing` nimmt, was daliegt oder hingehalten wird. Kasse und Ablage findet `TillSpot` beim Bau des Raums:
**nach Änderungen an Theke, Kasse oder Verkäufer `check_robbery` laufen lassen** (`--nur=raeume --teil=1/3`, `ablauf`, `weite`, `strasse`, auch mit 30 und 45 Bildern). Drehen in solchen Abläufen einmal je Bild (`_turn`), sonst rutschen die Füße.
**Ein Figurenmodell dreht man nur mit `Pedestrian.face(yaw)`** (Weltwinkel), nie über `model.rotation.y`: Im Ladenraum ist schon der Elternknoten gedreht.
Bilder ohne Stadt: `film_robbery.gd`, im Spiel: `film_robbery_live.gd`. Offen: nur Bildfolgen gesehen, Klang nicht gehört.
Auftrag 66, Session C „Wheelies und Anfahren“ (23.12.2026, `godot/docs/impact.md` „Der Spieler fliegt“, `zweiraeder.md`): Spieler und Passanten bekommen denselben Stoß, ob zu Fuß oder auf dem
Zweirad. **Wer den Spieler umwirft, ruft das System `impact`** (Gruppe `impact_player`: `vehicle_hits_player`, `player_crashes`), nie einen eigenen Schubs; der fliegende Körper ist `impact.you`. Strg = Wheelie
(`bike_wheelie.gd`), mit S Stoppie. Abgestellte Räder haben fahrbare Gegenstücke (`TwoWheeler.LOOKS`): Neue Art am Straßenrand heißt auch neue Ausführung. Prüfungen `check_player_hit`, `check_wheelie`
(auch bei 30 und 45), Prüfstand `hit_lab.gd`. Offen: nur Bildfolgen gesehen, Klang nicht gehört, keine Bildrate.
Auftrag 66, Session G „Messer und Arme“ (Godot, 23.12.2026, `godot/docs/waffen.md` „Messer“, `haende.md` „Vorschläge für neue Arme“): Links sticht das Messer in den Körperteil im Blick (bis 1,6 m, sonst Schnitt), rechts halten und links wirft es, E hebt es auf
(`weapons/knife.gd`, Werte `knife_balance.gd`, Bewegung `hand_stab.gd`). Prüfung `check_knife` mit `--fixed-fps 30`, `45` und `60`, Bildfolgen `film_knife.gd`. Neue Arme `glatt`, `natur`, `kante` waren **nur Vorschläge** (`-- --haende=<stil>`), Standard ist seit dem Ja des
Spielers `echt` (siehe unten). Offen: nur Bildfolgen gesehen, Klang nicht gehört.
Echte Hände (Auftrag 66, `godot/docs/haende.md` „Echte Hände“): Stil `echt` mit eigenem Skelett in echten Maßen und gemalter Haut, Standard seit dem Ja des Spielers (`-- --haende=modell` zeigt den alten). Bauen mit `tools/build_hands_real.py`, danach `--import`. **Ein neuer Griff in `GRIPS` braucht für diesen Stil
einen Blick**: Alltagsgriffe mit `tools/tune_grips.gd`, Waffen mit `tools/fit_grips.py` (rechnet alle Gelenke gegen die sichtbare Waffe) suchen, eintragen in `REAL_GRIPS`, mit `lab_grips.gd --skelett` ansehen (Hilfslinien bis zur Schulter), dann
`check_hands -- --haende=echt`. Der Unterarm liegt in Verlängerung der Waffe (`_straight_arm`), nie geknickt. Offen: nur Standbilder und Bildfolgen gesehen, keine Bildrate.
Stich- und Schusswunden (Auftrag 66, `godot/docs/blut.md` „Stich- und Schusswunden“): `BodyWounds` (`gore.body`) zeichnet Schnitt oder Einschussloch, wachsenden Fleck und Tropfen, die nicht aufhören, bis jemand hilft. **Wer mit einer
Klinge trifft, setzt vorher `ped.blade_hit`**, sonst gibt es ein Einschussloch. Die Gesundheit regelt weiter nur `bleeding`. Prüfungen `check_knife -- --nur=wunden` und `check_gore`, Bilder `shot_wounds.gd`.
Blutbilder (`assets/blood/`) sind Dicke und Normale statt Farbe, gebaut mit `tools/build_blood.py`, danach `--import`; Farbe, Glanz und Trocknen macht der Shader in `gore.gd`. Ansehen mit `shot_blood.gd` (auch `--nacht=1`).
Schrot ruft `Gore.blast` einmal je getroffener Figur; Lachen spritzen beim Reintreten (`_step_splash`), Sohlen nutzen sich in drei Stufen ab. **Schmierer und Tropfen (`drop`) sind nie eine Lache**, sonst spritzt man in der eigenen Spur.
Rauchen (Auftrag 66, `godot/docs/haende.md` „Rauchen“): `Hands.start_smoke` mit `HandSmoke` (Ablauf), `SmokeFx` (Flamme, Glut, Asche, Kippe), `SmokeHaze` (Pausenmenü „Rausch im Bild“). Heilung hängt am Signal `dragged`, nie am Start. `is_busy()` ist dabei falsch: Wer die Hände
braucht, nimmt sie sich und ruft `stop_smoke()`. Prüfungen `check_ego` und `check_smoke`. Offen: nur Bildfolgen gesehen, Klang nicht gehört.
Auftrag 66, Session H „Bordsteine und Fahrdienste“ (23.12.2026, `godot/docs/bordsteine.md`, `fahrdienste.md`): Nah am Betrachter besteht die Bordsteinkante aus einzelnen Steinen (`CurbStones` aus `data/curbs.bin`), fern
und für Kollision und Wegenetz bleibt die einfache Kante in `ground.glb`. **`tools/curbs.py` läuft nach `build_world.py` und vor `--import`, `curbs.bin` gehört zu genau einem Boden** (`check_curbs`). Im Verkehr fahren die
erfundenen Fahrdienste „Rüber“ und „Flitz“: Marken sind Daten in `HailBrand.BRANDS`, die Folie sitzt im Lack-Shader, der Halt ist `TrafficVeh.hail_stop`, die Fahrgäste führt `RideHail` (`check_ride_hail`, `--fixed-fps 60`). Die
Tüte im Wind (`WindBag`) fliegt nur bei trockenem Wind. Offen: nur Standbilder gesehen, keine Bildrate, Klang nicht gehört.
Zweiter Teil davon: Fahrrad 25, E-Roller 21 km/h mit Akku (`TwoWheeler.battery()`). Liegende Zweiräder hebt man erst auf (`riders/bike_lift.gd`, hängt an `Riding._take`; wer jemanden sofort draufsetzen will, ruft
`mount`). Stürze (`player_crashes` → `_tumble`) rechnen mit dem Tempo **vor** dem Aufprall (`hit_velocity`), Leute vor dem Zweirad prüft `_check_player_bike` wie beim Auto. Prüfung `check_bikes`, Filme `film_crash.gd`, `film_lift.gd`.
Auftrag 66, Session F „Kontakt“ (Godot, 23.12.2026, `godot/docs/kontakt.md`): Treffer rechnet `ContactShape.touch` aus dem gezeichneten Umriss (`data/car_outlines.json`), nie aus einem Rechteck; **nach neuen Fahrzeugmodellen
`tools/build_outlines.gd` laufen lassen**. Wer trifft wen steht in `ContactRules`; Neues zum Treffen braucht dort eine Art (Gruppe oder Marke `contact_kind`), sonst wird `check_contacts` rot. Schäden an Zweirädern sind Daten
(`BikeDamage.STAGES`), Bilderbogen `shot_bike_wrecks.gd`. Prüfskripte ohne Bild laufen schneller als die Helfer-Threads: auf `wrecker.busy()` in echter Zeit warten. Personen trifft noch das alte Rechteck in `impact`.
Vor den Läden (Nachtrag): Schirme, Auslagen, Säcke und Kartons sind Bild im Netz und werden in der Nähe zu Körpern (`obstacles/front_things.gd`, Schirm `parasol.gd`). **Eine neue Auslage braucht eine Zeile in `STANDS` und `FLAT`** (`obstacles_balance.gd`), sonst wird
`check_contacts` rot. Prüfung `check_front_things`, Bilder `shot_wreck.gd --was=parasol,…` und in der Stadt `shot_terrace_hit.gd`.
**Wer Autos aus Daten aufstellt** (Spielstand, Hof), ruft danach `CarSpot.settle(v)`: Liegt der Platz nach einem Umbau in einer Mauer, drückt die Physik das Auto sonst durch den Boden.
Wer den Häuserblock der Wohnung ändert, zieht `HomeBalance.YARD_CARS` nach. Prüfung `check_car_spot` (`godot/docs/spielstaende.md`).
Auftrag 66, Session E „Rettungsdienst und Feuerwehr“ (23.12.2026, `godot/docs/rettung.md`): Einsätze werden wirklich ausgespielt (Trage, Verbinden, Wiederbelebung, Schlauch, Feuerlöscher), alles als
Daten in `scripts/rescue/rescue_tasks.gd` (Aufgabe → Phasen → Schritte je Rolle). **Neue Aufgaben nur dort**, dazu eine Zeit in `check_rescue.gd` (`TEMPO`). Führt ein Einsatz eine Figur, muss am Ende `release()` laufen. Gerät und
Wagen aus `tools/build_rescue.py`, `build_ambulance.py`, `build_firetruck.py`, danach `--import` und `build_outlines.gd`. Prüfung `check_rescue` (`--fixed-fps 60`), Bilder `film_rescue.gd`, `shot_rescue_live.gd`. In Prüfräumen ohne
Stadt immer eine eigene Kamera zu den Leuten stellen: Ab 30 m Abstand zur Kamera werden Füße absichtlich nicht mehr geheftet.
Auftrag 66, Session D „Feuer“ (23.12.2026, `godot/docs/autobrand.md`): Feuer ist ein eigener Knoten `Blaze` (Gruppe `fires`) mit Schaden nach Abstand; gelöscht wird nur über das Ereignis `fire_douse`. Autos brennen in 8 s
sichtbar ab (`CarBurn`) und zerfallen in vier Explosionen in echte Teile und ein Gerippe (`CarWreck`, Bus `BusWreck`). **Ablauf und Teile sind Daten in `wreck_balance.gd`**, Schaden in `fire_balance.gd`; nach einem neuen Automodell
`check_fire` laufen lassen. Kinder von `main.vehicles` sind nicht nur `Vehicle`, dort liegen auch lose Teile. Flammenbilder rechnet `tools/sim_fire.py`. Ansehen mit `film_fire.gd` (`--mode=wrack|knall|bus|person`), in der Stadt `shot_fire_live.gd`.
Auftrag 67, Session F „Läden“ (24.12.2026, `godot/docs/laeden-grundriss.md`, Mängelliste `docs/auftraege/67-godot-laeden.md`): Alle 379 Läden der Karte haben einen Raum im Haus, geschnitten aus der Hausform (`build_shop_rooms.py`, 46 Raumarten).
**Eine Raumart nennt nur Möbel als Bausteine, `RoomLayout` stellt sie auf: nie feste Koordinaten, nie annehmen, dass der Raum ein Rechteck ist oder die Theke zur Tür zeigt** (`info["counter_yaw"]`, `spot["yaw"]`, `RoomPlan.contains`, `way_end`).
Nach jeder Änderung an Raum oder Modell `python3 tools/plan_shops.py [--nur=<art>]` (sucht je Laden die beste Aufstellung, merkt sich `salt` und Laufweg), dann `check_shop_layout` (vier Teile), `check_shop_models -- --alle`. Der Boden ist auf 0,03 gezeichnet:
Teppiche darüber legen. Am Kartenrand weicht die unsichtbare Randwand Ladenräumen und Türen aus (`WorldBounds.room_cuts`, `door_bays`). `plan_shops.gd -- --eintragen` und das Spiegeln von Räumen gibt es nicht mehr. An der Tür lassen Leute dem Spieler den Vortritt (`ShopRoom._tick_yield`).
In Prüfungen auf Räume und Wegenetz in echter Zeit warten (`wait_real` in `check_shop_doors`), nie in Bildern. Offen: nur Standbilder gesehen, keine Bildrate.
Auftrag 67, Session A „Alle treffbar“ (24.12.2026, `godot/docs/waffen.md` „Alle Figuren sind treffbar“): Treffer fragen nur `BodyHit.cast` mit den Gruppen `bodies` (jeder `Pedestrian`) und
`seated_people` (Insassen: `SeatedPerson`, `CarOccupant`). **Eine neue Figur außerhalb davon macht `check_everyone_hit` rot.** Bahn und Bus kann man übernehmen und fahren (`bahn.md`, `verkehr.md`): Die Bahn bleibt ein `Train` der
Simulation mit `manual`, der Bus wird ein fahrbares `Vehicle`. Skripte am Verkehr nennen auch `Events` nicht beim Namen (sonst laden Prüfskripte nicht). Bilder `film_hits.gd`. Offen: nur Standbilder gesehen, Klang nicht gehört, keine Bildrate.
Auf Aufträge im Hintergrund wartet der Hauptfaden nur mit `PoolWait.done(task)`, nie direkt mit `WorkerThreadPool.wait_for_task_completion` (Godot, 23.12.2026): Sonst friert das Spiel
ein, wenn davor in der Schlange ein Laden-Raum Netze oder Texturen anlegt. Prüfung `check_car_spot`. In `NOTIFICATION_PREDELETE` stattdessen `PoolWait.on_delete(task)`: Das Objekt kann im Hilfsfaden gelöscht werden und wartete dort auf sich selbst.
Auftrag 67, Session E „Details“ (Godot, 24.12.2026, `docs/auftraege/67-godot-details.md`, `godot/docs/details.md`, `wasser.md`, `details-autos.md`): Ein System `details` mit Teilen aus `details_balance.gd` (`PARTS`), jedes mit
`tick`, `clear`, Obergrenzen und eigener Grafikstufe; Neues ist eine Zeile in den Daten (`KINDS`, `PUFFS`, `SHIPS`, `BREAK`). Fenster trifft man über `ShotSurface.windows()`. **Autos kleidet `CarScreen.dress` beim Laden ein** (Wischer, Glas und
Kunststoff als `ShaderMaterial`, UV2 am Kunststoff): Material von Autoteilen nie als `StandardMaterial3D` voraussetzen. Wer im Vertex-Shader selbst in den Kameraraum rechnet, braucht `skip_vertex_transform`; nur `POSITION` zu setzen lässt Licht
und Abstand falsch rechnen. Prüfung `check_details` (`--nur=glas|strom|luft|autos`), Bilder `shot_details.gd`. Offen: nur Standbilder gesehen, keine Bildrate, Klang nicht gehört.
Auftrag 67, Session „Schläge“ (Godot, 24.12.2026, `godot/docs/haende.md` „Schläge aus Aufnahmen“): Faustschläge und Deckung aus Boxaufnahmen (CMU, `tools/build_punches.py` → `data/schlaege.bin`, `HandBox`) sind **Vorschlag** (Pausenmenü „Neue Schläge“, `-- --schlag=neu`), Standard erst nach dem Ja des
Spielers. Im Stil `echt` ist der Ärmel ein Stück (`HandSleeve`). Nach Änderungen `check_ego`, `check_melee_feel`, `check_melee_game` mit und ohne `--haende=echt --schlag=neu`, ansehen mit `shot_punch.gd`. Dazu Block, Hiebe (`HandTool`, `build_swings.py`) und die Schläge der Leute (`PedBox`, `build_brawl.py` → `kampf.res`, `docs/schlaegerei.md`): **Der Treffer liegt fest bei `FIGHT_WINDUP + FIGHT_IMPACT`, wer das ändert, baut neu.**
Schubs, Flasche und Rückhand sind weiter gesetzt. Offen: nur Bildfolgen gesehen, Klang nicht gehört.
Auftrag 67, Session B (Godot: Wohnung neu modelliert, 24.12.2026, `godot/docs/wohnung.md`, „Modelle“): Wohnung, Treppenhaus und Tor bestehen aus echten Modellen nach dem Video des Spielers (`tools/build_home_models.py bau|zimmer|kueche`,
danach `--import`; aufgestellt in `home_zimmer.gd`, `home_kueche.gd`, `home_bad.gd`, `home_bau.gd`, Treppe `home_stairs.gd` mit denselben Maßen wie `tools/home_bau.py`). Nach jeder Änderung `check_home_models` und `check_shop_joints.py` laufen lassen.
**Kein `TIME` im `vertex()` von `shop_model.gdshader`** (sonst zeichnet jede Schattenlampe alle Möbel in jedem Bild neu), Drehendes nimmt `shop_model_dreh.gdshader`. Offen: nur Standbilder gesehen, keine Bildrate.
Auftrag 67 (Godot: Leistung, 24.12.2026, `godot/docs/leistung.md`, Teil G): Ruckler bei Explosion, Polizei und Flucht. **Karosserie nach einem Schaden nur mit `Vehicle.show_body()` (innen `CarDamage.show_on`) zeigen**, nie `mesh` direkt zuweisen (verteilt
auf mehrere Bilder). **Aufträge im Hintergrund, die Netze oder Texturen anlegen, starten mit `PoolWait.add`**, sonst friert das Spiel beim Wechsel der Grafikstufe für immer ein. System `messfahrt`: Bildrate auf dem Rechner des Spielers messen
(Pausenmenü, `-- --messfahrt`). Messen mit `perf_stress.gd` (Lagen, `--ausreisser=`), immer allein und abwechselnd gegen main. Offen: nur Rechenzeit gemessen, keine Bildrate; Speicher und Ladezeit unverändert.
Auftrag 67, Session D „Wiesen“ (Godot, 24.12.2026, `godot/docs/wiesen.md`): Alle Grasflächen aus Fotos (CC0) mit Parkwegen, Laub und Trittstellen, nah am Spieler Halme im Wind, die sich unter Füßen, Reifen und
Liegenden biegen (`scripts/wiese/`, Drücken mit `Halme.press`), Hecken als Kästen, Bäume im Park ohne Steinring. **Nach jedem Neubau der Welt `tools/build_wiese.py` laufen lassen** (vor `--import`), sonst stehen Halme auf dem Weg
(`check_wiesen`). `Halme.share` und `menge` in `halm.gdshader` immer zusammen ändern. Wind kommt aus dem globalen Shaderwert `wind` (`Wiese.set_wind`). Offen: nur Standbilder gesehen, keine Bildrate.
Parkbänke (`bench_grid`) und Mülleimer (`litter` silbern, `litter_park` grün) stehen an echten Stellen aus OpenStreetMap und Straßenfotos: `tools/park_benches.py` und danach `tools/litter_bins.py`, **beide nach
jedem Neubau der Welt und vor `build_wiese.py`**. `WorldBuilder` mischt sie erst beim Laden dazu: Wer Möbel sucht, liest `world.placement`, nie die Datei `placement.json`.
Auftrag 68 (Godot: Vorzeige-Platz, 24.12.2026, `docs/auftraege/68-godot-vorzeige-platz.md`, `godot/docs/platz.md`): Realistisches Bild im Umkreis von 95 m um den Chlodwigplatz (HDR-Himmel, VoxelGI, 2K-Materialien,
neue Bäume, Autos, Leute, Fronten), System `platz`, Pausenmenü „Vorzeige-Platz“, `-- --platz=0`. Wo das neue Bild gilt, sagt nur `PlatzLook`. Nach einem Neubau der Welt `tools/build_licht.gd` mit Vulkan laufen lassen. **Der Software-Treiber legt für jede
Shader-Variante viel Speicher an**: Mit allen Teilen reichen 16 GB nur für ein Bild je Lauf (`--systems=platz`), mit 12 GB Auslagerungsdatei für beliebig viele. **`RenderingServer`-Einstellungen zur Schattengüte nur setzen, wenn sich der Wert ändert** (`GraphicsLevel.apply`): Auch derselbe Wert baut alle Shader neu. Offen: keine Bildrate, keine Bewegung gesehen.
Auftrag 69 (Godot: Die Stadt lebt, 24.12.2026, `docs/auftraege/69-godot-stadt-lebt.md`): Systeme `hausleben` (Markisen, Rollgitter, Fenster), `loses` (Papier im Wind, Werfen, Treten), `anprall` (Gegenfahren, Aufräumen), `alltag` (Dinge in
Händen, Rempeln, Tiere), `betrieb` (Müllabfuhr, Pakete, Baustellen, Himmel), Beschreibung je `godot/docs/<system>.md`, abschalten mit `-- --<system>=0`. **Ein Ding, das brechen kann, steht in `BREAK` (`obstacles_balance.gd`) und als „brechen“ in
`throw_list.gd`**, sonst wird `check_loses` rot. Wer Passanten für sich nutzt, fragt vorher, ob sie frei sind (`is_free` in `alltag`, Marke `reserve`). Weltbau: nach `build_shops.py` auch `build_markisen.py`, nach `build_facades.py` auch
`build_haustueren.py`. Tiere haben keinen Treffkörper, Kinder gibt es nicht als Figuren. Offen: Klang nicht gehört, keine Bildrate.

## Architektur in Kürze

```
src/core/      Kern: Spielzustand, Simulation (feste Schritte), Befehle, Ereignisse, Zufall, Uhr,
               Geld (wallet), Journal, Nachrichten, Spielende, Speichern/Laden, Spielschleife
src/modules/   Spielsysteme, je ein Ordner = ein Modul (veedel, spots, staff, roads, logistics …), automatisch gefunden
  <id>/index.ts     Registrierung (defineModule) + öffentliche API. Andere importieren NUR hieraus.
  <id>/config.ts    einstellbare Werte (Balancing)
  <id>/*.test.ts    Tests neben dem Code
  <id>/ui/index.tsx Oberfläche des Moduls (Panels, Tabs, HUD, Karten-Layer …), automatisch geladen
  _template/        kommentierte Kopiervorlage (wird nicht registriert)
src/ui/        Oberfläche (dunkel; iPhone als Zentrale): Shell, Registries, Bausteine, Design-Tokens (styles/), Handy (phone/)
src/map/       Grundkarte (MapLibre, gedämpfter Look), Registry für Karten-Layer, Effekt-Werkzeuge (3D-Fahrzeuge, Hotspots …)
src/audio/     Musik und Soundeffekte (für Module über src/ui erreichbar)
src/playtest/  Tests über alle Module: Bot fürs Balancing (bot.ts), Spielende (endings.test.ts)
src/game3d/    3D-Ableger in Ego-Sicht (zurzeit das Stil-Labor, Einstieg 3d/index.html), siehe docs/3d/konzept.md
scripts/       Ordnerregel-Check, Vorlagen-Test, Screenshots, Ende-zu-Ende-Test, Durchspielen im Browser
```

Datenfluss: **Die UI liest den Zustand und schickt Befehle, sonst nichts.** Die Simulation ändert den Zustand
nur in `tick`, Befehls-Handlern und Ereignis-Handlern. Alles ist deterministisch (gleicher Seed + gleiche Befehle
= gleiches Ergebnis).

## Ordnerregeln (werden von `npm run lint` geprüft)

1. Module nutzen andere Module nur über deren `index.ts` (Exporte), ihre Befehle und ihre Ereignisse.
2. Module importieren den Kern nur aus `src/core/index.ts`, Tests zusätzlich aus `src/core/testing.ts`.
3. Nur der `ui/`-Ordner eines Moduls darf `src/ui`, `src/map`, `preact` und `maplibre-gl` importieren
   (jeweils nur über `index.ts`). Der Rest eines Moduls bleibt DOM-frei.
4. Der Kern importiert keine Module, keine UI, keine Karte.
5. UI und Karte importieren keine Module; die melden sich über Registries an.
6. Keine Top-Level-Nutzung fremder Module (nur in Funktionen), sonst gibt es Import-Zyklen.
7. Der 3D-Ableger `src/game3d` nutzt vom 2D-Spiel nur den Kern über `src/core/index.ts` (keine Module, keine UI, keine Karte), und das 2D-Spiel importiert nichts aus `src/game3d`.

## Sprachregel

- Code-Bezeichner (Variablen, Funktionen, Typen, IDs von Befehlen/Ereignissen): **Englisch**
- Kommentare, UI-Texte, Journal- und Nachrichtentexte, Commits und PRs: **Deutsch**

## Ein Modul anlegen

1. `src/modules/_template` nach `src/modules/<id>` kopieren (`<id>` = Ordnername, klein).
2. Überall `template`/`Template` durch deine ID bzw. deinen Namen ersetzen.
3. Fertig. Keine Datei außerhalb des Ordners ändern (CI prüft das mit `npm run template:smoke`).

```ts
// src/modules/<id>/index.ts
declare module '../../core' {
  interface ModuleStates { casino: CasinoState }                 // eigener State-Bereich
  interface GameCommands { 'casino.bet': { amount: number } }     // Befehl: '<modul>.<verb>'
  interface GameEvents { 'casino.won': { amount: number } }       // Ereignis: '<thema>.<was passiert ist>'
}
export default defineModule({
  id: 'casino', version: 1, dependsOn: ['goods'],
  init: (ctx) => ({ ... }),                        // Anfangszustand
  tick: (ctx) => { ... }, tickEvery: 60,           // optional, Standard jede Spielminute; tickOffset: 7 = um x:07
  commands: { 'casino.bet': (ctx, payload, meta) => ({ ok: true }) },   // oder { ok: false, reason: '…' }
  on: { 'sale.completed': (ctx, payload) => { ... } },
  migrations: { 2: (old: CasinoStateV1) => ({ ...old, neu: 0 }) },
  solvency: (state) => ...,                        // optional: Beitrag zur Pleite-Regel
});
```

- **Lesen mit `state`, schreiben mit `ctx`.** Öffentliche Lese-Funktionen nehmen `state: GameState`,
  schreibende nehmen `ctx: Ctx` (hat `emit`, `dispatch`, `random`, `nextId` …).
- **Zufall nur über `ctx.random()`, `ctx.chance()`, `ctx.pick()`, `ctx.randomInt()`**, nie `Math.random()` oder `Date`.
  Dokumentierte Ausnahme (Auftrag 40): Würfe fest aus Seed und Schlüssel mit `keyedRandom(key)`, `keyedDice(key)` bzw.
  `cityDayDice(seed, zweck, stadt, tag)` aus dem Kern (`src/core/rng.ts`), deterministisch, aber ohne Zustand im
  Spielstand. Dafür, dass ein Wurf die Würfelfolge der Module nicht verschiebt (Eigenschaften der Leute) und für Würfe
  pro Stadt (Marktindex, Rabatt-Aktionen, Marktereignisse): Was eine Stadt würfelt, hängt nicht davon ab, welche und
  wie viele Städte frei sind.
- Zustand nur als JSON-Daten (keine Klassen, Maps, Funktionen, `undefined` in Arrays).
- Befehle kommen vom Spieler, aus Handy-Antworten oder von Leutnants (`ctx.dispatch(cmd, { actor: 'staff:<id>' })`).
- Ereignisse werden am Ende des Schritts bzw. Befehls in fester Reihenfolge zugestellt.
- Geld: `wallet.pay(ctx, amount, kind, reason, category)`, ebenso `earn` und `lose`, dazu `convert` (Schwarzgeld
  `'dirty'`, sauber `'clean'`; Legales wie Liegeplatz und Lager kostet sauberes Geld). **Immer mit Kategorie** aus
  `MONEY_CATEGORIES` (`src/core/wallet.ts`), z.B. `'wages.runner'`, oder `{ category, spotId, staffId }`, damit die
  Kasse (`finance`) Gewinn und Verlust pro Spot und Leutnant zeigen kann (Löhne und Handgeld geben den Spot schon bei der
  Buchung mit: Die Kasse liest sie erst später im Schritt, dann kann die Person schon abgetaucht oder weg sein). Beträge sind
  endliche Zahlen ab 0, sonst wirft der Kern (NaN im Konto machte jeden Vergleich falsch). Journal: `journal.add(ctx, text, kind)`.
- Leutnants führen **Spots, nicht Veedel** (bis zu drei, `lieutenantOfSpot`, `lieutenantSpots` aus `hierarchy`).
- **Städte (Auftrag 30):** Alles, was an einem Ort hängt, gehört zu einer Stadt (`cityId` an Veedel, Lager, Gangs,
  Leuten, Ware am Kai; Spots über ihr Veedel, `spotCity`). Lesefunktionen bekommen eine Stadt (`getSpots(state, cityId)`,
  `getStaff(state, { cityId })` …), ohne Angabe meint man die aktive (`activeCity`). Ticks arbeiten nur für die Stadt,
  die live ist (`isCityLive`, `liveVeedel`); die schlafende bekommt um Mitternacht ein Tagesergebnis von `city`, ihre
  Lager bleiben, Fahrten dort fahren zu Ende. Wer selbst handelt (am Spot stehen, abholen, Konfrontationen), muss in
  der Stadt sein (`isPlayerIn`). Geld für eine bestimmte Stadt mit `{ category, cityId }` buchen. Werte pro Stadt als
  Daten (`CITIES` in `city/data.ts` oder `…_BY_CITY` in der eigenen `config.ts`), nie `if (cityId === 'hamburg')` im
  Ablauf. Die Rechte Hand gibt es pro Stadt (`getRightHand(state, cityId?)`). Neue Felder im Zustand mit Stadt brauchen
  eine Migration, die alte Stände auf `'koeln'` setzt.
- Lieferungen fährt **nur die Rechte Hand** (`customers.acceptOrder` mit `by: 'rightHand'`, `rightHandDriver`); alles,
  was sie selbständig tun soll, ist eine Aufgabe in `hierarchy/tasks.ts` und läuft über `ctx.dispatch` mit Actor.
- Wege und Fahrzeiten immer über `roads` (`roadRoute`, `travelMinutes`), nie Luftlinie; zwischen zwei Städten nehmen
  beide von selbst die A1 (`interCityRoute`). Fahrzeuge auf der Karte fahren `roadRoute(…).drive` und zeigen die letzten
  Meter mit `addFootpath`. Straßennetze neu erzeugen: `src/modules/roads/tools/build-roads.py` (`--city <id>`,
  `--autobahn <a> <b>`), die Wasserwege `tools/build-water.py` (Anleitung im Kopf der Dateien). Neue Spots, Lager oder
  Häfen müssen `scripts/check-roads.mjs` bestehen (höchstens 60 m bis zur nächsten Straße).
  Nachrichten: `messages.send(ctx, { contact, text, options, expiresIn?, silent? })` – alle Figuren reden per Handy mit
  dem Spieler. Benannte Figuren geben im Kontakt Aussehen und Stimme mit (`look`, `voice`, `role`, `about`), nie ein
  Emoji als Gesicht. Banner gibt es seit Auftrag 46d nicht mehr: Eine neue Nachricht zählt am Badge der Nachrichten-App,
  einen kurzen Ton gibt es nur für Fragen mit Antwortfrist (`options` + `expiresIn`). Gangs und Polizei melden sich
  höchstens einmal pro Spieltag von selbst (`messages.sentToday(state, contactId)`). Gelöschte Chats bleiben im
  Zustand (`messages.hidden`) und kommen wieder, sobald die Figur neu schreibt. Spielende: `outcome.gameOver(ctx, 'killed')`,
  `outcome.win(ctx)`.

## Migrationen

Ändert sich die Form des eigenen Zustands: `version` hochzählen und `migrations[neueVersion]` schreiben
(bekommt den alten Stand, gibt den neuen zurück). Kam ein Modul bisher ohne Zustand aus, bekommt die Migration
`undefined`. Fehlt ein Modul im Spielstand, wird es frisch mit `init` angelegt. Einen Test dazu schreiben
(siehe `src/core/persistence.test.ts`).

## Oberfläche eines Moduls

In `src/modules/<id>/ui/index.tsx` (Beispiel in `_template/ui/`): `registerHudItem`, `registerTab`,
`registerSlot` (z.B. in `'tab:territory'`, `'tab:staff'`, `'spots.spotPanel'`, `'goods.warehouse'` (Lager-Seite), `'goods.app'` (Lager-App), `'suppliers.top'` (oben in der Lieferanten-App), `'finance.app'`
(unten in der Kasse), `'core.settings'` (eigener Abschnitt in den Einstellungen mit `title`, `icon`, `color`) oder `'map.overlay'`
über der Kartenfläche), `registerPanel`,
`registerDialog` (mit `area: 'map'` nur über der Kartenfläche, dazu `MapDialog`), `registerMapLayerOption` (Menü Ebenen),
`registerPhoneApp`, `registerStatusCounter` (Zähler in der festen Anzeige oben im Handy), `registerAdvisor` (Karte "Nächster Schritt"), `registerSearch` (Strg/⌘+K), `registerGameStat`
(Game-Over-Bildschirm), `onGameEvent`, `soundOnEvent` aus `src/ui`, `registerMapLayer` und `mapEffects` aus `src/map`.
**Optik-Regeln (Auftrag 27):** Eigenschaften in Listen als Chips (`ItemContent tags`, `Chip`/`Chips`), nie als „a · b · c“;
Abschnitte als `Group` (seit 13.10.2026 im iOS-Stil: Titel klein, grau und fast bündig über einem randlosen Kasten mit 12 px Rundung, kein Symbol und keine Farbe im Kopf, Fußnote grau darunter; `value`, `collapsible`); höchstens ein Satz Erklärung sichtbar, mehr in
`Disclosure` oder `Group more`; Namen und Werte brechen nie im Wort um.
HUD-Anzeigen mit `<HudPill>` (mit `details` klappt beim Drüberfahren eine Glas-Karte auf). **Das Handy hat seit Auftrag 26 sechs Apps**
(Kasse, Reviere, Gangs, Personal, Geldwäsche, Einstellungen), dazu seit dem Hamburger Lager-Kauf die App „Lager“ (`goods.app`: eigene Lager, Standorte kaufen) und vier im Dock (Nachrichten, Lieferanten, Personal,
Kasse; jede App steht nur einmal da, im Dock mit Namen wie im Raster): Neues hängt sich als Abschnitt oder Seite an eine davon (Slots oben, `registerPanel`), eine neue App braucht einen Grund;
`hidden: true` hält eine App vom Startbildschirm fern, `ui.openPhone(id)` öffnet sie trotzdem. **Keine Banner (Auftrag 46d):**
`ui.toast(text, kind, { urgent })` schreibt nur in den Verlauf (Einstellungen › Verlauf, Seite `core.history`); `urgent`
(Standard bei `'bad'`/`'warn'`) markiert den Eintrag im Verlauf als ungelesen (ohne Badge, Feedback 14.10.2026: Badges nur an
den Nachrichten, auch nicht im Streifen „Mitteilungen“). Die einzige Einblendung ist die
kurze Fehlermeldung zu einem fehlgeschlagenen Befehl des Spielers (`ui.error`).
Nur Bausteine aus `src/ui/components` (auch `Select`, `Avatar`, `Icon` …) und Design-Tokens (`var(--color-…)`,
`var(--space-…)`) verwenden. **Farben tragen Bedeutung**: `color="money" | "dirty" | "danger" | "warn" | "place" | "goods" | "people" | "chat" | "law" …`
(Bedeutungsfarben `--cat-*`, Hell und Dunkel, Kontrast geprüft), möglichst keine freien Hex-Werte in Modul-UIs. Eine Karte
(MapLibre) versteht kein `light-dark()`: dort `mapToken()` aus `src/map`. Details: `src/ui/README.md`, `src/map/README.md`,
Plan und Prüfung des Handy-Designs: `docs/handy-design.md`.
Über der Karte gilt der Look „Glas“ (Auftrag 24): dunkles Glas (`--hud-glass*`), Barlow (`--font-hud*`), Tokens und Regeln in
`src/ui/README.md`, Abschnitt "Über der Karte: Look Glas".
Komponenten lesen mit `useGame()` und ändern nur mit `dispatch`.

## Vor jedem Push

```bash
npm run check    # Typecheck + Lint (Biome + Ordnerregeln) + Tests
npm run build
npm run format   # behebt Formatierung und Import-Reihenfolge
```

Selbst ausprobieren:
- `npm run screenshot` (Desktop + Handy nach `screenshots/`, meldet Browser-Fehler)
- `npm run screenshot -- --scenes=alle` (Look Glas: Normalbetrieb in vier Tageszeiten, Konfrontation, Razzia, Lieferung, Übernahme nach `screenshots/glas/`)
- `npm run screenshot:phone` (alle Handy-Seiten für Desktop und Handy-Bildschirm nach `screenshots/handy/`, mit `--scenes`, `--sizes`, `--appearance=light`)
- `npm run audit:phone` (misst am laufenden Spiel Zieltreffer ≥ 44 px, Schrift ≥ 11 px und Kontrast; Fehlercode bei Verstößen)
- `npm run monkey:phone` (klickt zufällig, mit festem Seed, durch jede Handy-App und meldet Browser-Fehler, verdeckte oder nicht erreichbare Bedienelemente, ungültige Zahlen im Spielstand und Sackgassen; mit `--apps`, `--sizes`, `--steps`, `--seed`)
- `npm run e2e` (Ende-zu-Ende-Test mit Playwright: neues Spiel, verkaufen, anheuern, bestellen, speichern, laden)
- `npm run playthrough` (der Bot spielt ~20 Minuten im Browser, Screenshots der wichtigen Momente)
- `npm run balance` (Balancing-Bericht über mehrere Seeds, siehe `docs/architektur.md`, Abschnitt "Balancing")

Im Browser: `?neu=normal&seed=1&tempo=0` startet ein frisches Spiel; `window.koeln.session` in der Konsole.
Test-Spielstände (vom Bot gespielt, nicht in der Bestenliste), einer für jeden Abschnitt des Bogens (`koeln-anfang` bis
`europa`; jede Stadt in der Reihenfolge Hamburg, Berlin, München, Frankfurt mit `ankunft-<stadt>`, `boss-von-<stadt>`
und `<stadt>-komplett`) und einer je Minispiel (`minispiel-<art>`): `?spielstand=koeln-komplett` oder Spielstände › Test-Spielstände; Liste in `src/playtest/testSaves.ts` und
`src/ui/builtin/testSaves.ts`, Dateien in `public/spielstaende/`, neu erzeugen mit `npm run saves:build` (etwa zwei
Minuten; `testSaves.test.ts` prüft, dass sie laden und den Moment zeigen; Übersicht in `docs/architektur.md`, Abschnitt
"Spielstände").
Kartenkacheln (Esri, OpenFreeMap) lädt das Skript über Node (auch hinter einem `HTTPS_PROXY`).
TypeScript-Eigenheit: Dateien, die Module importieren, nicht in einen Ordner legen, der alphabetisch vor
`src/core` steht (z.B. `src/balance`), sonst gehen die `declare module`-Erweiterungen verloren.
