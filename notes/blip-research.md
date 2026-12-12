# Blips in GTA VI: was wir wissen (Recherche 2026-12-11, nichts davon ist umgesetzt)

## Quellen

- **OpenRAGE** (github.com/reditec/openrage, jetzt ragetools/openrage): Namenslisten für GTA VI
  (`assets/gta6_script_names/names-text.tsv`, `assets/gta6_names/vocabulary.txt`).
- **VISE**: `scripts/lib/game_ui_styles.luau` = die 1101 Hashes der Blip-Stil-Tabelle des Spiels
  (Stile *und* Modifier stehen in derselben Tabelle), dazu die Native-Notizen in `docs/`.
- Abgleich: Wörter aus den OpenRAGE-Listen als `blip_style_…` / `blip_modifier_…` gehasht (joaat)
  und mit der Tabelle verglichen. 250 Treffer, alle in `blip-names-found.txt`. Ein Treffer heißt:
  diesen Namen gibt es im Spiel wirklich.

## Was zu unserem Problem passt

| Name | Hash | Bedeutung (Vermutung aus dem Namen) |
|---|---|---|
| `blip_style_waypoint` | 0x85C4987B | **unser bisheriger Stil**: der Wegpunkt des Spielers. Daher „Destination“, der Marker in der Welt und wohl auch der Fokus-Ring |
| `blip_modifier_vehicle_jason` | 0x3081450D | das türkise Fahrzeug-Symbol mit **J** |
| `blip_modifier_vehicle_lucia` | 0x90300B6B | das türkise Fahrzeug-Symbol mit **L** |
| `blip_modifier_vehicle` | 0x3FA9C76A | Fahrzeug allgemein |
| `blip_style_car` | 0xAC6A6B7B | Auto (vermutlich das weiße Symbol für gefahrene, fremde Autos) |
| `BLIP_STYLE_PERSONAL_VEHICLE` | 0xD5287ECC | persönliches Fahrzeug (Name aus eigenem Raten, nicht in OpenRAGE) |
| `blip_style_partner_vehicle` | 0xA19A6223 | Fahrzeug des Partners |
| `blip_style_garage_vehicle` | 0x07D256F7 | Fahrzeug in einer Garage |
| `blip_modifier_safehouse_vehicle` | 0x33EA7C39 | Fahrzeug am Unterschlupf |
| `blip_modifier_show_height` | 0x3E605A6D | Höhenanzeige, vielleicht der Marker in der Welt |
| `blip_modifier_short_range` / `_medium_range` / `_long_range` | 0x52521B55 / 0x9048DBB1 / 0x707A120F | Sichtweite (Karte oder Welt) |
| `blip_modifier_focused` | 0xB9DC88A0 | im Spiel belegt: sitzt auf neuen Wegpunkt-Blips; abnehmen half nicht |
| `blip_modifier_attention` | 0x0240DE18 | ebenso |
| `blip_modifier_pinned` | 0xC0902F30 | angepinnt |
| `blip_modifier_hidden` | 0xB946AEF0 | versteckt (92-mal in Spieltexten) |
| `blip_style_new_item` | 0xB19D84B1 | „neu“ |

Unbekannter Waypoint-Modifier 0x17A664B2 (blendet den Weltmarker aus, im Spiel belegt): Name nicht gefunden.

## Hypothesen

1. Ring, Anwählen in der Welt und „Destination“ kommen alle vom **Wegpunkt-Stil**. Das Spiel
   behandelt jeden solchen Blip wie den Wegpunkt des Spielers.
2. Das persönliche Fahrzeug des Spiels ist sehr wahrscheinlich **ein Fahrzeug-Stil plus
   `blip_modifier_vehicle_jason`/`_lucia`**: das türkise L/J ist ein Modifier, kein eigenes Sprite.
3. Ob ein Fahrzeug-Stil einen Marker in der Welt zeichnet, ist offen; `blip_modifier_show_height`
   könnte ihn liefern.

## Was noch ginge

- **Die Stil-Definitionen selbst lesen.** OpenRAGE-Vokabular nennt die Dateien
  `data/ui/loose/map/data/blip_data`, `data/ui/loose/map/data/fwuiareablipstyle`,
  `levels/americas/worldblips`, `data/ai/components/blipcomponent`. OpenRAGE 0.2.0 kann GTA-VI-RPF9
  entpacken (Schlüssel aus der eigenen `game_scarlett_master.exe`). Damit stünde fest, welcher Stil
  welches Bild, welchen Namen, welchen Weltmarker und welche Modifier hat.
  Download: `openrage-0.2.0-windows-x64.zip`, 85 MB, github.com/ragetools/openrage/releases.
- Im Spiel nebeneinander testen: Fahrzeug-Stile mit und ohne `vehicle_jason`/`vehicle_lucia`.

## Runde 2: Spieldateien mit OpenRAGE 0.2.0 gelesen (2026-12-11)

OpenRAGE 0.2.0 (sha256 0633b85f…, stimmt mit der Release-Seite) liegt in
dem OpenRAGE-Ordner. Nur gelesen, nichts im Spielordner geändert.
Entpackt aus `data.rpf`: `data/ui/loose/map/data/blip_data` (PSO, als XML in `work/blip_data.named.xml`).

### Aufbau eines Stils
Jeder Stil hat einen Eltern-Stil (`AC2A1CA7`) und eine Liste von Bausteinen (`18526E8A`). Die Typen sind aus den Werten erschlossen:

| Baustein | Bedeutung (belegt durch) |
|---|---|
| 9F26A868 | **Name/Label** (Waypoint: Text-Schlüssel 0x393F91E2 = „Destination“/„Ziel“) |
| 7C8747C8 | Sprite (blip_waypoint, blip_car, blip_bag) |
| DEE924E6 | Farbe (color_waypoint, color_friendly …) |
| 7D76DEFE | Kategorie/Legende (waypoint, local_player_vehicle, Jobs) |
| 0A91E37B | Priorität (Waypoint 1, eigenes Fahrzeug 8) |
| ED240C45 | **Fokus-Verhalten**: nur bei Waypoint, Objectives, Collectible, Race-Checkpoint; `blip_modifier_focused` setzt hier ein Flag |
| 6554A792 | ItemType (Waypoint: 94F33EB5, Objectives: „Objective“, Partner) |
| 8AF38AC9 / 73DE39AE / 3311B73D | Sichtweiten (Fade-Bereiche) für drei Anzeigen, je drei Zustände |
| 15DC3AAF | Abzeichen über dem Symbol (J/L bei vehicle_jason/lucia) |
| BC99CBFF | Skalierung |
| A9849ACB | Höhenanzeige/„ShowWhenOffscreen“ |

### Die wichtigsten Stile
- **blip_style_waypoint** (Eltern `default_coords`, Name „Destination“): hat Fokus-Baustein + ItemType Waypoint, Sichtweite des Weltmarkers 100–155 m, im dritten Zustand unendlich. Daher Ring, Auto-Fokus und der Name.
- **BLIP_STYLE_PERSONAL_VEHICLE** (0xD5287ECC): Name 0x8DC1E472 = „Parked Vehicle“/„Geparktes Fahrzeug“, Sprite blip_car, Kategorie local_player_vehicle, Priorität 8, **kein Fokus-Baustein, kein ItemType**. Weltmarker-Fade `8D51E733`: unter 3–6 m aus, über 20–25 m aus (in Fahrzeug 10–15 m).
- **blip_style_partner_vehicle**: erbt von PERSONAL_VEHICLE, Farbe color_companion.
- **blip_style_car**: nur Name „Vehicle“ + color_friendly, keine Sichtweiten-Bausteine → vermutlich deshalb unsichtbar.
- **blip_modifier_vehicle_jason / _lucia**: nur ein Abzeichen-Baustein (Buchstabe, weiß). Das J/L ist also ein Modifier auf einem Fahrzeug-Stil.
- **blip_modifier_safehouse_vehicle**: Abzeichen + Farbe weiß + kurze Sichtweiten.
- 0x17A664B2 (unser „Weltmarker aus“): Abzeichen + Skalierung 1,3.

### Natives (laut OpenRAGE-Daten)
- `_BLIP_SET_TEXT` (0x6D50…) erwartet ein **Text-Objekt** aus `_CREATE_LOCALIZED_TEXT` (0x2383CE86E9D52467, (0, labelHash, args)), keinen String → Ursache des Absturzes in 0.3.5.
- `_BLIP_SET_TEXT_BY_HASH` (blip, labelHash): Spielskripte rufen es direkt nach BLIP_ADD_FOR_ENTITY(objective) auf. Beim Waypoint überschreibt vermutlich der Stil-Name.
- `_BLIP_SET_STYLE` (0x67B53D6E12269B48, blip, style → bool) und `_BLIP_ADD_STYLE` (0x665C250F429D2678).
- `BLIP_ADD_FOR_ENTITY` hat 8 Zellen: (style, entity, hash2, int, vec3, bool).
- Text-Schlüssel „Trailer“ im Spiel: z. B. 0x1B644F90 (idb_vehicle) und mehrere in global.

### Test im Spiel (0.3.10, Stil-Vergleich)
Sichtbar waren nur 3 von 8: Waypoint (blaues Auto, „Destination“), PERSONAL_VEHICLE (blaues Auto, „Parked Vehicle“), OBJECTIVE_MINOR (pinkes Auto, „Objective“). Das passt zu den Daten.

## Runde 3: Spielskripte (OpenRAGE `script export`, 749 Programme)
- Eigenes Fahrzeug: `_BLIP_ADD_FOR_STYLE(0xD5287ECC)`, dann `BLIP_ADD_MODIFIER(blip, jason ? 0x3081450D : 0x90300B6B)`,
  dann `_BLIP_SET_ATTACHED_ENTITY(blip, fahrzeug, 0x48C76438, 0, true)` und `SET_BLIP_SPRITE(blip, sprite_für_modell, true)` (shared.cs).
- Partner-Fahrzeug: `_BLIP_ADD_FOR_STYLE(0xA19A6223)` (blip_style_partner_vehicle).
- `BLIP_ADD_FOR_ENTITY(style, entity, 0xEA2BE367, 0, vec3(0), true)`: 73 Aufrufe so. Die Mod gab bis 0.3.10 0 und false → kein Blip.
- Sprite je Fahrzeugtyp: Auto 0x682549AA (blip_car), Van 0xE3C9FC15, Boot 0xAC367485/0xAC87DCA2, Motorrad 0x4F3BE0BA/0x525CC367, Heli 0x15EED01F. Kein Trailer-Bild.
- Text: `HUD::_CREATE_LOCALIZED_TEXT(0, labelHash, { args })` baut das Text-Objekt für `_BLIP_SET_TEXT`.
- Die Info-Box beim Darüberfahren ist nicht in blip_data definiert; vermutlich liest die UI das gebundene Fahrzeug. Ungeprüft.

## Runde 4 (0.3.11 im Spiel, 0.3.12)
- Bestätigt: `BLIP_ADD_FOR_ENTITY(0xD5287ECC, trailer, 0xEA2BE367, 0, 0,0,0, true)` liefert einen Blip auf dem Trailer. Kein Ring, kein Auto-Fokus.
- Info-Box: zeigt nur „Parked Vehicle“. Die Zeilen (Hersteller über `_GET_VEHICLE_MAKE_NAME_HASH`, Verkaufswert 0x11F329CB, Stash, Spezialist) füllt die Klasse type_71D2F9B31C53B390 in shared.cs über `UIEVENTS._EVENTS_UI_NOTIFY_FIELD_CHANGED`, nur für Fahrzeuge, die das Spiel als Spielerfahrzeug verfolgt (Decorator 0x45EEBD7D u. a.). Von Luau aus nicht erreichbar, ohne den Trailer ins Fahrzeugsystem des Spiels zu bringen.
- 50 m: Kein Modifier setzt den Weltmarker genau auf 50 m ohne Nebenwirkungen (hash_77E9016B: 0–50 m, aber auch Radar/Kompass 50 m und Kategorie Objective). Lösung 0.3.12: `blip_modifier_medium_range` (0x9048DBB1, Weltmarker bis 700 m) nur unter 50 m setzen, darüber abnehmen; dann greift wieder der 25-m-Fade des Stils.

## Runde 5 (0.3.13): Korrektur 50 m, Infobox

- **Korrektur zu Runde 4:** Bei den drei Zustandsfeldern einer Fade-Komponente ist das ERSTE (964D75F7) der Normalzustand. `blip_modifier_medium_range` / `short_range` / `long_range` setzen den Weltmarker (terrainssfbelt) dort auf „none“, d. h. sie VERSTECKEN ihn. Deshalb waren die Marker mit 0.3.12 weg.
- Neu: Modifier `0x77E9016B` (ohne Namen; Priorität 16, Kategorie Objective, alle drei Fade-Komponenten in jedem Zustand auf F218A550 = sichtbar 0–50 m, ausgeblendet 45–50 m). Die Mod setzt ihn bis `world_marker_range + 10` und nimmt ihn ab `+ 15` wieder weg. Den Schnitt bei 50 m macht das Spiel selbst. Im Spiel noch ungetestet.
- **Infobox auf der Karte nachbauen:** In den Natives gibt es nichts, was den Kartencursor oder den gehoverten Blip liefert (gesucht: PAUSE_MAP, CURSOR, HOVER, FOCUSED/SELECTED BLIP; gefunden nur `_SET_PAUSEMAP_COORDS_WITH_RADIUS`, `_SET_INSPECTING_MAP_LOCATION`, `HUD::_SET_PAUSEMAP_MESSAGE`). Die Box selbst füllt das Spielskript über UI-Events (`_EVENTS_UI_NOTIFY_FIELD_CHANGED`) nur für Fahrzeuge mit Decorator 0x45EEBD7D. Eine eigene Box bräuchte (1) die Hover-Erkennung und (2) Zeichnen über der Pausenkarte. Für (1) fehlt bisher der Weg, (2) ist ungeprüft, weil Skripte im Pausemenü womöglich nicht zeichnen. Fazit: so nicht machbar, solange keine Hover-Erkennung gefunden ist.
- **Realistischer Zwischenschritt:** Den Blip-Namen statt „Geparktes Fahrzeug“ auf den Trailer-Namen setzen. Dafür ein eigenes Label mit `VISE::_SET_TEXT_LABEL` (benutzen wir schon für den Prompt) anlegen, dann `HUD::_CREATE_LOCALIZED_TEXT(0, labelHash, …)` und `MAP::_BLIP_SET_TEXT(blip, textObj)`. Die Box zeigt dann wenigstens „Bootsanhänger“ o. ä. Noch nicht gebaut; der Crash in 0.3.5 kam von einem String statt Textobjekt.

## Runde 6 (0.3.14): zurück auf 25 m
Im Spiel mit 0.3.13 (Modifier 0x77E9016B nahe an, fern ab): Marker „tauchen mal auf, mal verschwinden sie“. Der Nutzer will die 25 m aus 0.3.11 zurück. Jetzt `far_blip = "keep"`, `world_marker_range = 25`; `near_modifier` bleibt nur als Einstellung.
