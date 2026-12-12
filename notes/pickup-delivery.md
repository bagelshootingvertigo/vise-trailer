# Recherche und Umsetzung: Lieferung per Pickup mit Fahrerin (gebaut in 0.3.15)

Ziel: Statt den Anhänger einfach erscheinen zu lassen, fährt ein Pickup mit angehängtem Trailer vor, parkt, koppelt ab und fährt weg. Am Steuer sitzt immer eine Frau.

## Ablauf (geplant)
1. Startpunkt: ein Straßenknoten 150–300 m vom Ziel entfernt, außer Sicht (`PATH::GET_NTH_CLOSEST_VEHICLE_NODE_FAVOUR_DIRECTION` / `..._ID_WITH_HEADING`, `_IS_ROAD_NODE_REGION_LOADED`).
2. Pickup mit `VISE::_CREATE_VEHICLE` (wie heute der Trailer), Trailer dahinter, dann `VEHICLE::ATTACH_VEHICLE_TO_TRAILER(pickup, trailer, radius)` (87 Aufrufe in den Spielskripten, Muster `(veh, trailer, 0)`).
3. Fahrerin: `VISE::_CREATE_PED` existiert in vise_core.dll (Signatur noch unbekannt, vermutlich wie `_CREATE_VEHICLE`: Modell, Position, Richtung). Danach `PED::SET_PED_INTO_VEHICLE(ped, pickup, -1)`. Alternative des Spiels: `PED::_CREATE_ASYNC_PED_INSIDE_VEHICLE(vehicle, model, seat, …)`, das asynchron ist (Task) und deshalb in Luau schwer nutzbar.
4. Immer weiblich: Die Modellnamen der Fußgänger sind nur als Hashes in den Skripten. Zwei Wege:
   - ein festes Frauenmodell, sobald ein Name bestätigt ist (Modellliste aus den Ped-Daten im RPF ziehen; `rpf9 find` hat beim ersten Versuch nichts geliefert)
   - robust ohne Namen: Fußgängerin aus einem Populationsset (`POPULATION::GET_PED_MODEL_NAME_IN_POPULATION_SET`) erzeugen, mit `PED::IS_PED_MALE` prüfen (595 Aufrufe im Spiel) und bei Mann löschen und neu würfeln.
5. Fahren: `TASK::TASK_VEHICLE_DRIVE_TO_COORD(ped, veh, coords, speed, style, model, mode, stopRange, …)` (24 Aufrufe), das letzte Stück `TASK::TASK_VEHICLE_PARK(ped, veh, coords, heading, mode, radius, keepEngineOn)` (10 Aufrufe).
6. Abkoppeln: `VEHICLE::DETACH_VEHICLE_FROM_TRAILER(pickup)` („model-verified“, 16 Aufrufe), evtl. `VEHICLE::SET_TRAILER_LEGS_RAISED` für die Stützen.
7. Wegfahren: `TASK::TASK_VEHICLE_DRIVE_WANDER(ped, veh, speed, style, b4)` (369 Aufrufe), dann `SET_PED_AS_NO_LONGER_NEEDED` / `SET_VEHICLE_AS_NO_LONGER_NEEDED`, damit das Spiel beide aufräumt.

## Was die Mod dafür zusätzlich braucht
- Rückfall: Wenn die Fahrt hängt (kein Fortschritt über 30–60 s, Pickup steckt fest), wird der Trailer wie heute direkt am Ziel abgestellt.
- Boote und Anhänger ohne Kupplung: Prüfen, ob `ATTACH_VEHICLE_TO_TRAILER` mit jedem unserer Modelle geht.
- Die Lieferung muss einen Ladebildschirm oder Skript-Reload überstehen (heute: Trailer wird gespeichert und wiederhergestellt; während der Fahrt hieße das: Trailer direkt ans Ziel).
- Tests: neue Fakes für ATTACH/DETACH, Tasks und Ped-Erzeugung.

## Offen / erst im Spiel prüfbar
- Signatur von `VISE::_CREATE_PED`
- ob die KI mit Anhänger sauber einparkt (`TASK_VEHICLE_PARK` mit Trailer)
- ein Pickup-Modell mit Anhängerkupplung (Hash)

## Umsetzung 0.3.15
- `VISE::_CREATE_PED`: Signatur `u64,v3,f32->i32` (Modell-Hash 64 bit, Richtung im Bogenmaß), liefert kein Handle (vise-src core/include/vise/ped_spawn.hpp). Die Mod findet die Figur über ein Itemset (Entity-Typ 1 = Figuren, so in den Spielskripten) und `MISC::_GET_PED_FROM_INDEXED_ITEM`.
- Pickup: Bravado Bison `0x81BDC927EE9C8D03`. Fahrerinnen: 7 Modelle `a_f_y_*_casual` aus vise-menu `ped_catalog_data.hpp` (Kerosene-Liste, MurmurHash3-64).
- Aufrufe wie in den Spielskripten:
  - `TASK_VEHICLE_DRIVE_TO_COORD(ped, veh, xyz, speed, 0, model, 0x00104017, 3.0, -1.0)`
  - `TASK_VEHICLE_DRIVE_WANDER(ped, veh, 16.0, 0x00104083, false)`
  - `SET_PED_INTO_VEHICLE(ped, veh, -1)`
  - `ATTACH_VEHICLE_TO_TRAILER(veh, trailer, 0)`, danach Radius 2.5 und 5.0 als Ersatz
- Zielpunkt: der Lieferort plus beide halben Längen und 0,6 m in Anfahrtsrichtung (Start → Lieferort). So steht der Trailer bei gerader letzter Anfahrt auf dem Lieferort.
- Bei Fehlern wird der Trailer auf den Lieferort gesetzt (wenn es ihn schon gibt) oder klassisch erzeugt.

## 0.3.19 im Spiel / 0.3.20 (2026-12-11)

- 0.3.19: Pickup kam, keine der Kupplungs-Prüfungen sagte ja, Trailer folgte nicht, Ersatzweg
  setzte ihn auf den Lieferort. Nutzer: der Bison hat ab Werk keine Anhängerkupplung (Anbauteil).
- Spieldaten mit OpenRAGE 0.2.0 gelesen (nur lesend, Kopien im Scratchpad):
  `data.rpf` → `data/ai/vehicletowinginfo` (PSO). Aufbau: Zugfahrzeug-Modell → je Kupplungs-Teil
  (32-bit-Schlüssel, je Fahrzeug eigen) → Liste der ziehbaren Anhänger mit Kupplungs-Versatz.
  - `bison`: Teile `0x9B2775F1` und `0x3A49F3FF`, ziehen u. a. trailersmall, trailersmoker,
    trailercar, trailerboats1–5, trailerfood, trailermotorbike (Kupplung ~2,9 m hinter der Mitte).
  - `sandking_4dr` (Sandking XL): Teil `0xC59F5FC3`, nur `trailergooseneck`.
  - `data/ai/vehiclemodelsets_trailers`: Anhänger-Sets für den Verkehr.
- 0.3.20: Stufe "part" nach dem Pickup: `_PRELOAD_MOD_ITEM_ASSET`, `_ADD_MOD_ITEM_TO_VEHICLE(h,u32,b)`,
  bis 4 s auf `_IS_MOD_INSTALLED_ON_VEHICLE` warten, sonst nächstes Teil; keins → Ersatzweg.
  Start nur außer Sicht (`GET_SCREEN_COORD_FROM_WORLD_COORD` für Pickup und Trailerende; nach 15 s
  notfalls im Blick). Wegfahren mit 8 m/s; Löschen erst außer Sicht und > 90 m oder nach 90 s.
- Unsicher: ob die Schlüssel wirklich Mod-Item-Hashes sind. Das Log zeigt es:
  "tow hitch 0x… fitted to the pickup" bzw. "not fitted (installed: …, its slot: …)".

## 0.3.20 im Spiel / 0.3.21 (2026-12-11)

- 0.3.20 im Log: `tow hitch 0x9B2775F1 not fitted (installed: false, its slot: 0xFFFFFFFF)`, ebenso
  0x3A49F3FF. Die Schlüssel aus `vehicletowinginfo` sind keine Mod-Items. Folge: Ersatzweg, der
  Trailer erschien nach einer Weile einfach; den Bison sah der Nutzer gar nicht.
- Text-Tabelle `idb_vehiclemod` (american_final) mit OpenRAGE exportiert: „Tow Hitch“ 0x613FFC10,
  0x86937B59; „Ball Tow Hitch“ 0x356A0F50, 0x6BCFB4EC; außerdem „Tow Hook“ 0x2C9A93F6, „Bolted Tow
  Hook“ 0x24BB91AC. Ob Text-Schlüssel = Item-Hash, zeigt erst das Spiel (Slot ≠ 0xFFFFFFFF).
- Neuer Ablauf auf Wunsch des Nutzers: Trailer sofort (außer Sicht bevorzugt), Bison mit Kupplung
  und Fahrerin daneben, fährt weg, wird außer Sicht gelöscht; nie angekoppelt; keine Ankunftsmeldung.

## 0.3.21 im Spiel / 0.3.22 (2026-12-11)

- 0.3.21 im Spiel: Bison und Trailer erscheinen, aber keine Fahrerin zu sehen; das Auto stand
  einige Sekunden und fuhr dann (ohne sichtbare Fahrerin) los. Keine Kupplung: alle vier
  `idb_vehiclemod`-Textschlüssel ergaben Slot 0xFFFFFFFF (keine Teile).
- Fahrerin: 0.3.22 macht sie sichtbar (RESET_ENTITY_ALPHA, SET_ENTITY_VISIBLE, wie vise-menu bei
  gespawnten Entities), lässt sie per TASK_ENTER_VEHICLE selbst einsteigen, setzt sie erst nach
  12 s per SET_PED_INTO_VEHICLE hinein und loggt IS_ENTITY_VISIBLE / GET_ENTITY_ALPHA.
- Kupplung gefunden: `packs.rpf/packs/base/data/vehicles/vehicle_metadata` (1962 headerless
  Metadaten, mit OpenRAGE extrahiert und `meta to-xml --anyway`). Der große Eintrag
  hash_6c515f365f7bdf08 enthält CVehicleSpecData (usableMods je Fahrzeug), CVehicleModData
  (name = Item-Hash, hash_37A6F9EF = Slot, features) und CVehicleRecipeData. Die Schlüssel aus
  `vehicletowinginfo` sind Recipe-Namen: 0x9B2775F1 und 0x3A49F3FF (bison), 0x73D07CDB
  (sandkingxt), 0xC59F5FC3 (sandking_4dr). Jedes dieser Rezepte setzt genau einen Slot,
  0x8D608FF1 (ohne Anzeigenamen), auf ein Teil: bison 0xC6A350F0, sandkingxt 0x8F46A9D1. Beide
  Fahrzeuge haben in dem Slot noch ein zweites Teil (bison 0x307CA4B1, sandkingxt 0xC6D498EC).
  Alle tragen das Merkmal 0xEE1A0FE2.
- Lieferauto auf Wunsch jetzt Sandking XT (0x0BC314DB3E5FF14F), steht auf dem nächsten
  Straßenknoten beim Trailer (GET_CLOSEST_VEHICLE_NODE_WITH_HEADING um den Trailer, rechte Spur).

## 0.3.22 im Spiel / 0.3.23 (2026-12-11)

- 0.3.22 im Spiel: perfekt laut Nutzer. Log: `tow hitch 0x8F46A9D1 fitted`, `delivery driver in
  the pickup after 4.1 s (visible: true, alpha: 255)`. Die Kupplung 0x8F46A9D1 ist bestätigt.
- 0.3.23: Fahrerin sitzt sofort (SET_PED_INTO_VEHICLE, danach RESET_ENTITY_ALPHA +
  SET_ENTITY_VISIBLE); nur wenn sie nach 2 s nicht sitzt, TASK_ENTER_VEHICLE.

## 0.3.24: weiter weg, Straßenrand zuerst

- Wunsch: Trailer und Pickup nicht immer direkt hinter einem, sondern 18 bis 50 m weg, wo Platz ist
  (um die Ecke, Parkplatz). Straßenrand vor Fahrbahnmitte.
- `PATH::GET_POSITION_BY_SIDE_OF_ROAD` 0x737FF61BE90B904E (v3, i32, &v3) -> b aus der gemergten
  Native-Liste (Konfidenz "listing"). Richtungswert unbekannt: probiert -1, 0, 1, der erste mit
  Antwort wird behalten und geloggt ("the side of the road: the game answers direction N").
- Reihenfolge: Straßenrand, freie Fläche (Sichtlinie nötig), Fahrspur; danach die alten nahen Plätze.
  Log: "far delivery: N road nodes, M with a side of the road" und "delivery spot ... far (kerb) ...".
