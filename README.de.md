# vise-trailer: Trailer-App fürs Handy (GTA VI 1.0.2.1, VISE mit Paketordnern)

Ein Luau-Skript für VISE: Über das Handy kaufst du Anhänger und Auflieger. Sie werden zu dir
geliefert und bleiben dir wie eigene Fahrzeuge erhalten: Sie verschwinden nicht, und nach einem
Neustart oder dem Laden eines Spielstands stehen sie wieder dort, wo du sie abgestellt hast.

> **Version 0.4.0, im Spiel teilweise getestet.** Alles unten ist gegen den VISE-Quellcode mit
> Paketordnern (0.5.0 plus Paket-Loader) gebaut und offline getestet. Was erst im Spiel geprüft werden kann, steht unter
> [Im Spiel noch ungetestet](#im-spiel-noch-ungetestet).

## So funktioniert es

1. Im Handy erscheint ein Icon **„Trailer Hoes“** (pinker Neon-Anhänger mit Krone auf dunklem Violett, `packages\vise_trailer\assets\icon.png`, seit 0.4.1 aus `tools\make_icon.ps1`). Beim Öffnen zeigt die App wie die Apps des Spiels 1,5 s lang ihren Startbildschirm (`splash_seconds`). Er ist aus Formen und Schrift gezeichnet; das Bild `packages\vise_trailer\assets\splash.png` (512×1024, `tools\make_splash.ps1`) nur mit `splash_picture = true`, denn mit dem Bild in 690×1206 stürzte das Spiel in 0.3.13 ab.
2. **Das Icon öffnet die App** (seit 0.4.0): VISE 0.5.0 meldet, wenn das Icon gewählt wurde
   (`vise.gameui.phone.app_poll`). Ein Prompt „RB Trailer“ erscheint dann nicht mehr. Auf einem
   älteren VISE, das das nicht meldet, steht wie bis 0.3.65 der spieleigene Prompt **„RB Trailer“**
   neben den Handy-Prompts; **RB**, die Taste des Prompts oder **Bild ↑** öffnen die App dort.
3. Die App wird **in das Display des Handys selbst gezeichnet**. Die Mod legt ein eigenes
   Render-Target auf das Handy-Modell in deiner Hand, so wie VICEHUSTLING. Dann zeichnet sie die
   Seiten mit den Spiel-Sprites aus VISEs UI-Kit hinein. Das Bild bewegt sich also mit dem Handy.
   Das Aussehen folgt den Apps des Spiels:
   - dunkler Hintergrund
   - Titel oben links; Unterseiten mit „<“ und dem Titel in der Mitte
   - abgerundete graue Karten, die gewählte weiß umrandet
   - türkise Werte und Pfeile

   Bedienung:
   - Steuerkreuz ↑/↓ (Pfeiltasten) wählt.
   - **A** (Enter) bestätigt.
   - **B** (Rücktaste) geht eine Seite zurück und schließt auf der Startseite die App.

   Das Handy darunter reagiert in der Zeit nicht auf diese Knöpfe. Handy weglegen schließt die App
   und gibt dem Handy sein eigenes Bild zurück. Beim Öffnen zeichnet die Mod erst ein paar Frames
   ins eigene Render-Target und legt es dann aufs Handy, damit kein leeres Display (Sperrbildschirm)
   aufblitzt.

   Die Seiten:
   - **Trailer kaufen**: 11 Modelle, rechts der Preis. Wohin der Trailer kommt, siehe
     [Lieferort](#lieferort).
   - **Meine Trailer**: rechts die Entfernung, der nächste zuerst. Wählst du einen, kannst du ihn
     **zu dir liefern** lassen (seit 0.4.3 nur, wenn er nicht schon weniger als 100 m von dir steht;
     `redeliver_distance`), mit **Auf GPS markieren** eine GPS-Route zu ihm legen (ein Druck; sie geht von
     selbst weg, wenn du da bist) oder ihn **verkaufen** (mit Rückfrage, „Nein“ ist vorgewählt).
   - Meldungen wie „wird geliefert“ oder „verkauft“ erscheinen unten in der App. Ist die App
     geschlossen, kommen sie als Hinweis des Spiels.
4. Du kannst höchstens 10 eigene Trailer haben.
5. Jeder eigene Trailer hat einen **Kartenmarker** (Blip) im Stil des Spiels für ein
   **geparktes eigenes Fahrzeug** (`BLIP_STYLE_PERSONAL_VEHICLE`, `blip_style_hash`), Name „Geparktes
   Fahrzeug“. Seit 0.4.0 bekommt er einen eigenen Stil (`vise.gameui.map.style_add`, `blip_custom`):
   das Auto-Symbol (`blip_sprite`) in Pink (`blip_sprite_color = 0xEC189E`) auf dunklem Violett
   (`blip_frame_color = 0x2C063E`). Ein eigenes Bild geht nicht: VISE 0.5.0 nimmt nur Symbole des
   Spiels und zwei Farben. Ohne VISE 0.5.0 bleibt das blaue Auto des Spiels. Dieser Stil hat, anders als der Wegpunkt-Stil bis 0.3.10, keinen
   Fokus-Ring und kein automatisches Anwählen, und das Spiel zeigt seinen **Marker in der Welt**
   selbst nur bis etwa 25 m. Die Mod lässt das so (`far_blip = "keep"`, wie in 0.3.11). Versuche mit 50 m (0.3.12: Marker weg, 0.3.13: Marker kommen und gehen) sind zurückgenommen. So steht es in der Blip-Definition des
   Spiels (`blip_data`, mit OpenRAGE gelesen, siehe `notes/blip-research.md`). Die Mod setzt den
   Blip so auf den Trailer, wie es die Skripte des Spiels tun (`blip_attach`):
   `BLIP_ADD_FOR_ENTITY` mit `0xEA2BE367`, sonst ein Blip an der Position, der mit
   `_BLIP_SET_ATTACHED_ENTITY` an den Trailer gebunden wird. Klappt beides nicht, schiebt die Mod
   den Blip in jedem Tick nach. Modifier wie `blip_modifier_vehicle_jason`/`_lucia` (das J/L der
   eigenen Autos) lassen sich über `blip_modifiers` dazusetzen. Ein eigener, von der Mod
   gezeichneter Marker ist ab Werk aus (`marker = false`).
6. Eigene Trailer gelten als **deine Fahrzeuge**, nicht als gestohlen: Die Mod setzt „gehört dem
   Spieler“, nimmt das Gestohlen-Kennzeichen weg und schaltet ab, dass das Fahrzeug den
   Fahndungslevel beeinflusst. In deiner Nähe (50 m) wiederholt sie das viermal pro Sekunde, weil
   das Spiel das Kennzeichen beim Ankuppeln neu setzen kann.
7. Rückfallebenen, jeweils mit einer Zeile im `vise.log`:
   - Findet die Mod das Handy in der Hand nicht oder bekommt sie kein Render-Target, zeichnet sie
     die App auf den Bildschirm, genau über das Handy-Display. Die Ecken des Displays berechnet
     sie aus der Lage des Handy-Modells.
   - Kann VISE gar nicht zeichnen, öffnet Y das spieleigene Listen-Menü mit denselben Seiten.

### Lieferung mit Pickup (seit 0.3.21, Stand 0.3.23)

Ein neu gekaufter Trailer (und „Zu mir liefern“) erscheint sofort am Lieferort, und zwar möglichst
außer Sicht (hinter dir, um die Ecke; `delivery_out_of_view`). Gibt es keinen solchen Platz, steht
er dort, wo du hinschaust. Eine Meldung am Bildschirm gibt es nicht (`arrival_hint = false`).

Mit `delivery_by = "pickup"` erscheint dazu ein Vapid Sandking XT, als hätte er den Trailer gerade
gebracht:

1. Er steht auf dem Straßenknoten, der dem Trailer am nächsten ist (rechte Spur, in
   Fahrtrichtung; bis `courier.road_radius`, 40 m), bevorzugt außer Sicht. Ohne Straße in der Nähe
   steht er links neben dem Trailer.
2. Die Mod baut ihm die Anhängerkupplung an (`courier.hitch_parts`; im Log `tow hitch 0x… fitted`).
3. Am Steuer sitzt immer eine Frau: eins von sieben Fußgängerinnen-Modellen aus VISEs Katalog.
   Sie sitzt von Anfang an am Steuer und wird sichtbar gemacht. Setzt das Spiel sie nicht hinein,
   steigt sie nach 2 s selbst ein. Meldet das Spiel einen Mann, wird er gelöscht und das nächste Modell probiert.
4. Sie fährt langsam weg (`leave_speed`, 8 m/s). Das Auto zieht den Trailer nie.
5. Auto und Fahrerin werden gelöscht, sobald sie außer Sicht und über 90 m weg sind (oder nach
   90 s außer Sicht).

Verweigert das Spiel einen Schritt, lässt die Mod das Auto weg; der Trailer steht ja schon.
`delivery_by = "spawn"` schaltet es ab. Für den Bison statt des Sandking XT: `courier.truck =
"0x81BDC927EE9C8D03"` und `courier.hitch_parts = { 0xC6A350F0, 0x307CA4B1 }`.

Woher die Kupplungs-Teile stammen und was bis 0.3.21 schiefging: `notes/pickup-delivery.md`.

### Lieferort

Die Mod stellt einen Trailer nur dorthin, wo er frei steht. Sie probiert mögliche Plätze der Reihe
nach und nimmt den ersten, der alle Prüfungen besteht:

Seit 0.3.34 zeigt die Mod Meldungen als kleinen Kasten oben links (`toasts`, `toast_seconds`), nicht
mehr als Hinweis-Box des Spiels, die einen solange festhält.

Seit 0.3.33 (`delivery_parking`, Standard an) kommt davor noch ein **freier Parkplatz**: neben Autos,
die das Spiel geparkt hat (Parkplatz oder Straßenrand), in gleicher Richtung wie sie, 6 bis 50 m weit
weg, zuerst außer Sicht. Wartende oder fahrende Autos zählen nicht, eigene Trailer auch nicht.
Seit 0.3.44 zählt ein Auto in einer Einfahrt nicht mehr als Parkplatz (ein Anhänger landete in einem
Vorgarten): Plätze neben einem Auto gibt es nur in einer Reihe aus mindestens drei Autos nebeneinander,
Plätze davor und dahinter nur bei mindestens zwei Autos hintereinander mit einer Straße daneben.

Seit 0.3.24 (`delivery_far`, Standard an) sucht die Mod zuerst **weiter weg**, 18 bis 50 m
(`delivery_range`), damit der Trailer nicht immer direkt hinter oder neben dir steht:

- **Straßenrand:** Straßenknoten in Ringen um dich. Für jeden fragt die Mod das Spiel nach dem Platz
   am Straßenrand (`PATH::GET_POSITION_BY_SIDE_OF_ROAD`, dort parken auch die Skripte des Spiels).
   Hier reicht es, dass die Straße dorthin führt; freie Sicht ist nicht nötig („um die Ecke“).
- **Freie Fläche** (Parkplatz, Hof, Wiese) in drei Ringen um dich, jedes Mal anders gedreht. Hier
   gilt weiter: freie Sicht von dir.
- **Fahrspur** (rechts neben der Mitte) nur als Letztes.

Straßenrand und freie Fläche sind seit 0.3.25 gleichrangig gemischt (vorher kam der Straßenrand
immer zuerst, und in der Stadt gibt es fast immer einen). Der Zufall entscheidet, mit Vorliebe für
die Mitte des Bereichs; die Fahrspur bleibt das Letzte. Erst wenn so weit
weg nichts frei ist, kommen die nahen Plätze zum Zug (mit `delivery_far = false` nur sie):

- **Kandidaten zu Fuß:** zuerst eine Straße in der Nähe (bis 45 m, rechts neben der Fahrbahnmitte,
  in Fahrtrichtung), dann 6 m rechts und links neben dir, dann Ringe in 8 bis 23 m.
- **Kandidaten im Fahrzeug:** hinter dem Fahrzeug in Linie zum Ankuppeln (14, 18, 23, 11 m, auch
  3,5 m versetzt), dann neben dem Fahrzeug, dann die Straße.
- **Prüfungen** (mit den Maßen des Modells aus dem Spiel):
  - Boden in deiner Höhe (nicht auf einem Dach, nicht in einer Grube) und flach genug.
  - Nichts über dem Platz (kein Dach, keine Decke, also auch nicht in einem Haus).
  - Ringsum Platz: Sichtstrahlen entlang der Kanten und Diagonalen der Grundfläche mit
    Sicherheitsabstand, unten und auf 1,5 m Höhe. Wände, Zäune und Fahrzeuge zählen als Hindernis.
  - Freie Sicht von dir zum Platz (nicht hinter einer Wand, nicht im Nebenraum); nicht für ferne Plätze am Straßenrand.
- Findet sich kein Platz, wird nichts gekauft und die App sagt „Hier ist kein freier Platz“. Im
  `vise.log` steht, woran die Plätze gescheitert sind.

### Sprache

Die App richtet sich nach der Sprache des Spiels (`LOCALIZATION::GET_CURRENT_LANGUAGE`). Das
gilt für die Seiten, die Namen der Anhänger, die Meldungen, den Prompt und das Zahlenformat
($3.500 / $3,500). Die Mod liest die Sprache alle 5 s neu; stellst du sie im Spiel um, springt eine
offene App auf die Startseite in der neuen Sprache. Nur der Name unter dem Handy-Icon bleibt bis zum
nächsten Spielstart in der ersten Sprache.

- Übersetzt: Deutsch, Englisch, Französisch, Spanisch (auch Mexiko), Italienisch, Portugiesisch,
  Polnisch.
- Die Namen der Anhänger nimmt die App seit 0.4.0 aus dem Spiel selbst (`VISE::_GET_TEXT_LABEL`,
  `game_names`), sobald das Spiel sie geladen hat; bis dahin und für fehlende die eigenen.
- Russisch, Koreanisch, Japanisch und Chinesisch bekommen Englisch, weil die Schrift im UI-Kit
  dafür nicht sicher alle Zeichen hat.
- Fest einstellen: `language = "de"` (oder `"en"`, …) in `SETTINGS`.

### Persistenz

- Seit 0.4.0 liegen die eigenen Trailer **im Spielstand** (`vise.gameui.save_get`/`save_set`, Name
  `vise_trailer`, eine Zeile mit Modell und Position je Trailer, höchstens 4096 Bytes). Jeder Spielstand
  hat also seine eigenen Trailer; lädst du einen anderen, nimmt die Mod die alten aus der Welt und stellt
  die des geladenen hin. Beim ersten Start mit 0.4.0 wandern die Trailer aus
  `scripts\.data\vise_trailer.json` einmal in den Spielstand, der gerade geladen ist.
  Verschiebst oder ziehst du einen Trailer, wird die neue Position spätestens nach 10 s gespeichert; in
  der Spielstand-Datei steht sie, sobald das Spiel speichert (auch beim Autosave).
- Ohne VISE 0.5.0 bleibt es wie bis 0.3.65 bei `scripts\.data\vise_trailer.json`.
- Im Umkreis von 200 m stehen deine Trailer in der Welt, als *Mission Entity*. Diese Objekte
  räumt das Spiel nicht von selbst weg.
- Weiter als 350 m entfernt werden sie aus der Welt genommen; die Position bleibt gespeichert.
  Kommst du zurück, werden sie wieder dort hingestellt.
- Nach einem Ladebildschirm und nach einem Neuladen des Skripts prüft die Mod zuerst, ob an der
  gespeicherten Stelle (5 m) noch ein Trailer dieses Modells steht. Wenn ja, übernimmt sie ihn,
  statt einen zweiten hinzustellen.
- Verkaufen und „Zu mir liefern“ nehmen den Trailer aus der Welt. Hat die Mod ihn gerade nicht im
  Griff, sucht sie ihn an seiner gespeicherten Stelle. In den Sekunden danach prüft sie, ob er
  wirklich weg ist, und löscht ihn notfalls erneut. Löscht das Spiel ihn trotzdem nicht, macht sie
  ihn unsichtbar, nimmt ihm die Kollision und schiebt ihn unter die Karte.
- Nach einer Lieferung sucht die Mod den neuen Trailer nur im Umkreis von 4 m um den Lieferort.
  Ein Trailer gleichen Modells, der vorher schon dort stand, zählt nicht.

### Geld

Ein Trailer kostet seinen Preis (`charge_money`, Standard an), abgebucht **vom Buckme-Konto**
(das ganze Buckme-Konto). Verkaufen bringt 80 % des Preises zurück aufs Konto
(`Core.SELL_SHARE`); die Verkaufsfrage nennt den Betrag („Ja, für $12.000 verkaufen“).

Seit 0.4.2 bucht das Spiel selbst, über das Plugin **vise-trailer-cash** (`plugin/`,
`packages\vise_trailer\plugins\vise-trailer-cash.asi`): Es nimmt das Geld so vom Konto bzw. legt es so drauf, wie das Spiel
es tut, mit der Geld-Meldung und dem Ton des Spiels. Seit 0.4.4 (Plugin 0.5.0) sprechen App und Plugin über den
Event-Bus von VISE 0.5.0 (`vise.events`); das Plugin nennt den Stand des **ganzen** Kontos (beide Geld-Stapel
des Spiels) und meldet jede Buchung zurück, die App wartet bis zu 4 s darauf. Bis 0.4.3 las die App nur einen der
zwei Stapel und meldete z. B. bei $98.000 auf dem Konto für $15.000 „zu wenig Geld“. Reicht das Konto nicht, sagt
die App das und kauft nichts. Fehlt das Plugin oder bucht es nicht, kauft und verkauft die App nichts und
sagt, dass sie VISE 0.5.0 und das Plugin braucht. Einen anderen Weg und eine eigene Meldung gibt es nicht.

Würde ein Verkauf dein Konto über sein Limit bringen (das Limit des Spiels, es wächst mit der Story; das Plugin
liest es selbst aus dem Spiel), verkauft die App nicht und sagt „Konto ist voll“.

Mit `charge_money = false` ist alles kostenlos.

### Händlerin vor Ort (seit 0.3.27)

An der gemerkten Stelle (Position 1: x -608.83, y 1680.31, Boden 2.18, Blickrichtung 5.8) steht
eine Händlerin. Einstellungen unter `SETTINGS.trader`:

- Sie erscheint, wenn du näher als 120 m bist (`spawn_radius`), und verschwindet ab 160 m
  (`despawn_radius`). Sie steht still und lässt sich nicht verscheuchen.
- Kartenpunkt „Trailer Hoes“ (`blip_name`), nur auf der Karte, ohne Marker in der Welt (`map_only`;
  seit 0.3.29 über `blip_modifier_medium_range`, `hide_modifier`) und ohne Fokus-Ring (wird wie bei
  den Trailern viermal pro Sekunde abgenommen). Der Name kommt über ein Label des Spiels (`INTERACT_DRINK`, das letzte der
  Listenmenü-Labels; ein eigenes Label nimmt VISE nicht an) und ein Textobjekt des Spiels.
- Stehst du zu Fuß neben ihr (3 m, `talk_radius`), hängt an ihr die Interaktion des Spiels
  „Trailer kaufen“, wie bei Läden (seit 0.3.28; 0.3.27 nahm `vise.gameui.prompt`, das im Spiel
  „unavailable“ meldete). Drückst du sie, öffnet sich ihr Laden als Listenmenü des Spiels an ihr,
  wie an Tankstellen (`list_menu`, `list_at_her`). Es gibt keine Extra-Taste.
- Ihr Laden ist das Listenmenü des Spiels (`list_menu = true`). Seit 0.3.37 verfolgt die App die
  gewählte Zeile selbst: Menü-Tasten des Spiels, Steuerkreuz, linker Stick (`stick_up`) und
  Pfeiltasten, gehaltene Richtungen wiederholen sich. Die Markierung des Spiels wird erst auf diese
  Zeile gesetzt, wenn die Eingabe kurz ruht, und A gilt erst dann (so macht es auch VICEHUSTLING).
  Vorher zählte das Listen-Modul von VISE nur die Tasten, nicht den Stick: Gekauft wurde eine
  andere Zeile als die markierte. `list_menu = false` zeigt stattdessen eine eigene Seite der App
  (0.3.36), während der du stillstehst.
- Bezahlt wird wie in der App (vom Konto). Der Trailer steht danach neben ihr, ohne
  Pickup. Mit `lot = { x =, y =, heading = }` steht er immer auf diesem Platz.
  Seit 0.3.34 sucht sie dafür auch freie Parkplätze und Plätze 12 bis 45 m um sich, ohne die
  Sicht-Prüfung (vorher war nach dem ersten Trailer kein Platz mehr frei).
- Gehst du weg, schließt sich der Laden. Stirbt sie oder nimmt das Spiel sie weg, kommt sie nach
  einer Minute wieder.
- Modelle: drei Frauen-Modelle aus dem Ped-Katalog (`models`), das nächste wird probiert, wenn eins
  nicht lädt.
- Macht das Spiel die Interaktion nicht (das steht im `vise.log`), ist der Laden dort nicht zu
  öffnen. Die App im Handy geht weiterhin.

### Farben

Für die Lackfarbe hat GTA VI 1.0.2.1 laut VISE-Katalog keine bekannten Natives. Gespeichert werden
deshalb Modell, Position und Ausrichtung, die Farbe nicht.

### Lager im Anhänger (seit 0.3.49, am Heck seit 0.3.50)

Wie viele Taschen ein Anhänger fasst, steht in `SETTINGS.storage_spaces` oben in `packages\vise_trailer\scripts\main.luau`
(0 = kein Lager; seit 0.3.63). Das Spiel gibt jedem Anhänger 4; mehr als 4 ist ungetestet.

Das Spiel gibt einem Anhänger einen Kofferraum wie einem Auto (beim kleinen Anhänger 4 Taschenplätze), bietet
ihn aber nicht an. Seit 0.3.50 macht die App es wie beim Auto: Am Heck deines Anhängers (zu Fuß, etwa 2,5 m)
zeigt das Spiel „Kofferraum öffnen“ (Y). Offen: „Schließen“ (Y) und „Lager“ (X), in den Worten des Spiels.
„Lager“ öffnet die Liste wie beim Händler: je eingelagerter Tasche „Tasche 1 nehmen“ mit ihren Waren,
„Tasche einlagern“, solange du eine trägst und ein Platz frei ist, und „Schließen“. Die Tasche wandert mit
ihrem Inhalt (Verschiebefunktion des Spiels). Seit 0.3.52 spielt dabei die Kofferraum-Animation des Spiels
(wie am Auto): beim Nehmen holt deine Figur die Tasche heraus und das Spiel hängt sie ihr sichtbar um, beim
Einlagern legt sie sie hinein. Eine eigene Tasche zu erzeugen liess das Spiel abstürzen (0.3.50). Seit 0.3.59
zeigt X hinten am Anhänger „Tasche lagern“ (wenn du eine trägst und der Anhänger leer ist) oder „Lager 1/4“;
die Liste zeigt jede Tasche mit ihrem Wert, B schliesst sie, sie geht nach jedem Lagern und Nehmen neu auf, es
gibt keine Meldungen oben links mehr, und die genommene Tasche ist mit ihrem Eintrag in deinem Inventar verbunden, damit sie auch in den
Kofferraum eines Autos geht. Das Handy bietet das Lager nicht mehr an.
`trailer_storage = false` schaltet es ab.

## Installation

Voraussetzung ist der **erste VISE-Build, dessen `vise-bundle.json` in `features` den Eintrag `"packages"`
führt** (0.5.0 hat ihn nicht und ignoriert `packages/`). Aus dem Bundle dieses Builds brauchst du nur
diese Dateien:

| Aus dem Bundle | Nach `bin\` (der Ordner mit der VISE-Runner-.exe) |
|---|---|
| `vise_core.dll`, `xinput1_4.dll` | ersetzen |
| `ViceHook.dll` | neu (optional, für spätere Erweiterungen) |
| `profiles\1.0.2.1.json`, `profiles\natives.1.0.2.1.json` | ersetzen |
| `plugins\vise-luau.asi` | ersetzen |
| `scripts\lib\list_menu_helpers.luau`, `ui_kit_draw.luau` | ersetzen |
| `scripts\lib\ui_kit_font.luau`, `ui_kit_atlas.png` | neu (zum Zeichnen; in 0.5.0 unverändert) |

Dazu aus diesem Projekt:

| Datei | Nach |
|---|---|
| `packages\vise_trailer\` (der eine Ordner: `vise.mod.json`, `scripts\`, `assets\`, `plugins\`) | `bin\packages\vise_trailer\` |

Das Plugin `packages\vise_trailer\plugins\vise-trailer-cash.asi` entsteht aus `plugin\build.cmd` und liegt im
Release-Zip schon im Ordner. Die Manifestdatei `vise.mod.json` nennt das Einstiegsskript und das Plugin;
lose Dateien in `scripts\` oder `plugins\` gehören nicht mehr dazu.

Von 0.4.3 kommend: den Paketordner kopieren; die alten losen Dateien können liegen bleiben. Der
Paketordner gewinnt: VISE ignoriert `bin\scripts\vise_trailer.luau` (und schreibt es ins Log) und lädt
ein gleichnamiges flaches `bin\plugins\vise-trailer-cash.asi` nicht. Die übrigen alten Dateien werden
nicht mehr benutzt; zum Aufräumen löschen. Von 0.3.x kommend gilt dasselbe; das alte Plugin buchte
aufs Bargeld statt aufs Konto (siehe [Update](#update)).

Die Mod zeichnet mit den Sprites des Spiels und braucht dafür das VISE-Overlay nicht.
`enable_overlay = true` in der `vise.ini` schadet nicht; das Overlay dient dann als Rückfallebene.

Im `vise.log` sollte danach stehen:

```
vise_trailer: 0.4.4 loaded, 0 trailers owned
vise_trailer: story save load 0: 0 trailers
ui_kit: drawing with game (game sprites)
vise_trailer: phone icon added
vise_trailer: the phone reports the icon: it opens the app (no RB prompt)
vise_trailer: the app is on the phone's display (render target …)
```

### Update

Spiel vorher schließen (laufend sind die Dateien gesperrt).

1. Optional sichern: `bin\packages\vise_trailer\scripts\main.luau`, wenn du dort Einstellungen geändert hast. Die
   neue Datei überschreibt sie; trage deine Werte danach wieder oben in `SETTINGS` ein.
2. Aus dem neuen Release-Zip den Ordner `packages\vise_trailer\` über deinen VISE-`bin\packages\vise_trailer\`
   kopieren und ihn ersetzen (der ganze eine Ordner, Plugin eingeschlossen).
3. Spiel über VISE starten; im `vise.log` steht die neue Version (`vise_trailer: 0.4.4 loaded`).

Deine Trailer bleiben: Sie stehen im Spielstand (VISE 0.5.0) bzw. in `bin\scripts\.data\vise_trailer.json`;
den Ordner `.data` nicht löschen. Beim ersten Start ab 0.4.0 wandern Trailer aus `.data` einmal in den
geladenen Spielstand.

Von 0.4.3: den Paketordner kopieren. Die alten losen Dateien können liegen bleiben: der Paketordner
gewinnt, VISE ignoriert `bin\scripts\vise_trailer.luau` (und schreibt es ins Log) und lädt ein
gleichnamiges flaches `bin\plugins\vise-trailer-cash.asi` nicht; die übrigen alten Dateien werden nicht
mehr benutzt. Das Plugin liegt jetzt im Ordner (0.5.1); App 0.4.4 und Plugin 0.5.1 gehören zusammen,
mit dem alten Plugin wird nichts gekauft oder verkauft.

Von 0.3.x auf 0.4.x zusätzlich:

- VISE auf einen Build aktualisieren, dessen `vise-bundle.json` `"features": ["packages"]` führt
  (0.5.0 hat das nicht; Tabelle oben). Mit 0.4.0 läuft die App, kann aber nichts kaufen oder
  verkaufen.
- Das Plugin `vise-trailer-cash.asi` muss ersetzt werden: 0.3.x buchte aufs Bargeld, 0.4.x bucht wie das
  Spiel aufs Konto.
- Seit 0.4.3 kosten alle Trailer das Zehnfache. Verkaufen bringt 80 % des **heutigen** Preises.
- Liegt aus einem Testbuild noch `bin\scripts\lib\vise_trailer_buckme.png` herum: löschen, es wird nicht
  mehr gebraucht.

Deinstallieren: den Ordner `bin\packages\vise_trailer\` löschen. Die kleine Trailer-Liste im Spielstand
ignoriert das Spiel.

### Einstellungen

Oben in `packages\vise_trailer\scripts\main.luau` steht der Block `SETTINGS`. VISE lädt das Skript nach dem
Speichern sofort neu. Einstellbar sind:

- Pad-Knopf, Taste und Prompt zum Öffnen (`open_pad = "RB"`, Bild ↑; nur auf einem VISE vor 0.5.0)
- `route_slot`, `route_color`, `route_done` (GPS-Route), `redeliver_distance` (ab wie vielen Metern ein ausgeparkter Trailer neu geliefert werden kann), `game_names`, `blip_custom`, `blip_sprite_color`, `blip_frame_color`
- `app_display`: `"phone"` (ins Handy), `"screen"` (über das Handy) oder `"list"` (Listen-Menü)
- ob das Handy bei offener App gesperrt wird
- Handy-Icon an/aus, Preise anzeigen
- `map_blip`, `blip_sprite`, `blip_color`, `world_marker_range`, `far_blip`, `near_modifier`, `game_marker`, `splash_seconds`, `splash_picture`, `delivery_out_of_view`, `delivery_far`, `delivery_parking`, `delivery_range`, `toasts`, `toast_seconds`, `charge_money`, `pay_pathset`, `arrival_hint`, `delivery_by`, `courier`, `trace_app_seconds`, `blip_modifiers`, `blip_unmodifiers`, `blip_style_hash`, `blip_attach`, `blip_probe`, `marker`, `marker_fade_from`, `marker_distance`
- die Radien 200/350 m und die Lieferabstände
- `log_world` (Spawnen, Finden, Löschen im Log; ab Werk an) und `log_debug`

Die Trailer-Liste mit Namen und Preisen steht in `packages\vise_trailer\scripts\lib\core.luau`
(`Core.CATALOG`).

## Im Spiel noch ungetestet

Offline geprüft sind die Logik und der ganze Ablauf, gegen nachgebaute Natives. Ob das Spiel sich
genauso verhält, zeigt erst ein Test im Spiel. Die Zeilen im `vise.log` sagen jeweils, welcher Weg
genommen wurde.

1. **Zeichnen ins Handy.** Das Render-Target aufs Handy zu legen, ist bei VICEHUSTLING belegt.
   `SET_TEXT_RENDER_ID` vor den Sprites ist nicht belegt. Bleibt das Display schwarz oder zeigt es
   den Sperrbildschirm, landen die Sprites nicht im Render-Target. Dann in `SETTINGS`
   `app_display = "screen"` setzen.
2. **Lage im Modus „screen“.** Die Display-Ecken stammen aus VICEHUSTLINGs Messung; im Fahrzeug
   sind sie ungeprüft.
3. **Löschen.** Die Mod versucht `DELETE_VEHICLE`, dann `DELETE_ENTITY`, dann das verzögerte
   Löschen. Im Log steht, welcher Weg wirkte, oder `could not be removed: the game keeps it`.
4. **Fahrzeugsuche.** Die Mod sucht über ItemSets (Signaturen aus RDR2) und zusätzlich über
   `GET_CLOSEST_VEHICLE` mit drei Filterwerten. Was diese Werte in GTA VI bedeuten, ist unbekannt.
5. **Kartenmarker.** Im Spiel bestätigt (0.3.11): Der Blip sitzt direkt auf dem Trailer
   (`BLIP_ADD_FOR_ENTITY` mit den Argumenten der Spielskripte), ohne Ring und Auto-Fokus. Die
   **Info-Box** beim Darüberfahren zeigt nur „Parked Vehicle“: Hersteller, Name, Verkaufswert usw.
   füllt ein Spielskript nur für Fahrzeuge, die das Spiel selbst als deine verwaltet.
6. **Eigener 3D-Marker** (ab Werk aus). Er wird in jedem Skript-Tick aus der Weltposition auf den
   Bildschirm gerechnet.
   Eine Verzögerung von einem Frame gegenüber der Kamera lässt sich so nicht ganz vermeiden.
7. **Lieferort-Prüfung.** Boden-, Sichtstrahl- und Straßenknoten-Natives sind in VISE belegt,
   aber nicht von Luau aus im Spiel geprüft. Antwortet das Spiel nicht auf Sichtstrahlen, prüft die
   Mod nur den Boden (steht dann im Log).
8. **Eigenes Icon.** Es wird über `picture_load` geladen. Scheitert das, zeigt das Handy ein
   Standard-Icon.
9. **Prompt „RB Trailer“** (Steuerung `input_frontend_rb`) und das Sperren der Handy-Knöpfe.
10. **Mission Entity.** Ob die Trailer beim Ankuppeln und Wegziehen geschützt bleiben.
11. **Fahndung beim Ankuppeln.** Ob „gehört dem Spieler“ und „nicht gestohlen“ reichen. Kommt
    trotzdem ein Fahndungslevel, steht im Log, ob das Spiel den Trailer als gestohlen markiert hat
    (`marked as stolen by the game`).
12. **Sprachwert.** `GET_CURRENT_LANGUAGE` liefert in GTA VI den Hash des Sprachkürzels (im Spiel
    belegt: `joaat("en")` für Englisch). Für die anderen Sprachen sind die Kürzel geraten (`de`,
    `fr`, `es`, `es-mx`, `it`, `pt`, `pt-br`, `pl`, …). Im Log steht `game language N`; landet eine
    Sprache bei Englisch, bitte die Zeile schicken.
13. **Weltmarker auf 50 m: aufgegeben (0.3.14).** Beide Wege über Modifier gingen im Spiel schief; es bleibt bei den 25 m des Stils, die im Spiel passten.
    (`far_blip = "keep"`). `far_blip = "modifier"` (bis 0.3.10) und `"remove"` gibt es weiter.
14. **Symbol und Name des Blips.** Das Spiel kennt Blip-Bilder nur als Hash; seine eigenen Skripte
    wählen für Fahrzeuge Auto, Van, Boot, Motorrad oder Heli, ein Trailer-Bild gibt es nicht. Ab
    Werk ist `blip_sprite = "BLIP_CAR"`. `MAP::_BLIP_SET_TEXT` erwartet ein Text-Objekt aus
    `_CREATE_LOCALIZED_TEXT`, keinen Text; mit Text stürzte das Spiel ab (0.3.5). Die Mod gibt
    Blips keinen eigenen Namen.
15. **Absturz mit 0.3.11.** Etwa 1,5 min nach dem Laden, kurz nach dem Öffnen der App. In `vise.log`
    steht kein Fehler, Windows hat keinen Bericht. Ursache offen.
    **0.3.15 (beim Öffnen der App):** `logs\play.log` zeigt einen Haltepunkt im Spiel
    (`0x80000003`, `rax = 0x80070057` = E_INVALIDARG) in einem Native-Aufruf unseres Skripts über
    vise_core. Welcher Native, verraten die Adressen nicht. 0.3.16 schrieb deshalb 20 s (seit 0.3.17: 5 s) nach dem
    Öffnen der App jeden Native-Aufruf und jeden Zeichenschritt ins `vise.log`
    (`trace_app_seconds`). Mit 0.3.16 kam kein Absturz mehr; tritt er wieder auf, nennt die letzte
    `trace`-Zeile den Schuldigen.
    **0.3.17 stürzte wieder ab**, gleiche Stelle. Das Trace half nicht: VISE verwirft Log-Zeilen bei
    zu vielen auf einmal. Gemeinsam ist allen Abstürzen die eigene Handy-Anzeige (Render-Target, vom
    Spiel mit Nummer 32767 vergeben). Seit 0.3.18 ist `app_display = "screen"` Standard: die App wird
    über das Handy gezeichnet, ohne eigene Anzeige. `"phone"` geht weiter, auf eigene Gefahr.
    **0.3.18 stürzte genauso ab** (also nicht die Handy-Anzeige). Jetzt war das Trace sauber: letzte
    Zeile „drawing begins“, danach `Draw.begin_frame`, das beim ersten Mal VISE nach der Schrift des
    Spiels fragt (`vise.gameui.game_atlas`; VISE baut sie dann aus den Spieldateien). Im einzigen Lauf
    ohne Absturz (0.3.16) wurde der Bau fertig, in allen Absturz-Läufen nicht. Seit 0.3.19:
    `game_font = false` (Standard), die App nutzt die eigene Schrift des UI-Kits; `app_display` ist
    wieder `"phone"`.
16. **Lieferung per Pickup.** 0.3.16 im Spiel: Pickup kam, aber `IS_VEHICLE_ATTACHED_TO_TRAILER` sagte
    dreimal nein, die Mod gab auf, und der Trailer hing nach dem Versetzen in der Luft. Seit 0.3.17
    fragt sie alle drei Prüfungen des Spiels ab (Ergebnis je Versuch im Log: `hitch try N: …`). Sagt
    keine ja, fährt die Fahrerin trotzdem; folgt der Trailer dem Pickup nicht (Abstand), wird er auf
    den Lieferort gesetzt und mit `SET_VEHICLE_ON_GROUND_PROPERLY` auf den Boden gestellt. Offen ist:
    **0.3.19 im Spiel:** wieder nicht angekoppelt; der Bison hat ab Werk keine Kupplung. Die
    Zugdaten des Spiels (`data/ai/vehicletowinginfo`, mit OpenRAGE gelesen) nennen für den Bison zwei
    Kupplungs-Anbauteile (0x9B2775F1, 0x3A49F3FF), mit denen er `trailersmall`, `trailersmoker` und
    `trailercar` zieht (der Sandking XL nur Schwanenhals-Anhänger). Seit 0.3.20 baut die Mod die
    Kupplung per `_ADD_MOD_ITEM_TO_VEHICLE` an (`courier.hitch_parts`), startet nur auf Straßen
    außer Sicht, fährt nach dem Abkoppeln langsam weg (`leave_speed`) und löscht Pickup und Fahrerin
    erst außer Sicht (`gone_distance`, `leave_seconds`). Offen ist:
    - ob `VISE::_CREATE_PED` mit den Fußgängerinnen-Modellen eine Figur macht
    - ob `ATTACH_VEHICLE_TO_TRAILER` jeden unserer Trailer (auch Boots- und Autotransporter) an
      den Bison hängt
    - ob die Fahrerin mit Anhänger sauber bis zum Lieferort fährt (Fahr-Flags aus den Spielskripten)
    - ob das Spiel Pickup und Fahrerin nach dem Zurückgeben wirklich wegräumt

. **VISE 0.5.0 (seit 0.4.0).** Offline getestet, im Spiel noch nicht; VISE nennt die Handy-Funktionen
    selbst „nicht im Spiel geprüft“. Offen ist:
    - ob das Icon die App öffnet (Log: `the phone reports the icon`); sonst kommt der RB-Prompt nicht
      zurück, solange `app_poll` antwortet
    - ob `VISE::_ADD_CASH` Kauf und Verkauf so bucht, dass die Konto-Anzeige des Spiels folgt
    - ob die Trailer beim Laden eines anderen Spielstands richtig wechseln
    - ob die GPS-Route in Pink erscheint und der Blip-Stil die Farben zeigt
    - ob das Spiel die Namen der Anhänger unter ihren Modellnamen kennt (Log: `the game's own names`)

## Tests

```powershell
.\tests\run-tests.cmd
```

Der erste Lauf baut Luau (Commit `3d91c9d`) und einen kleinen
Test-Runner. Danach laufen zwei Tests:

- `tests\core_test.luau` prüft:
  - Katalog und Speicherformat, auch mit kaputten Einträgen
  - Lieferort und Laden/Entladen nach Entfernung
  - das Erkennen des neuen Fahrzeugs, auch wenn ein gleiches Modell daneben steht
  - das Zusammenführen der Suchergebnisse
  - App-Seiten, Auswahl, Scrollen und Display-Ecken
- `tests\flow_test.luau` lässt das echte Skript samt VISEs echtem UI-Kit gegen ein nachgebautes
  VISE laufen. Nachgebaut sind Handy, Render-Targets, Sprites, Blips, Prompt, Listen-Menü,
  Fahrzeug-Queue und Fahrzeugsuche. Durchgespielt werden:
  - Kaufen, Liefern, Ziehen, Wegfahren und Zurückkommen
  - Ladebildschirm und Übernahme nach dem Laden
  - Neuladen des Skripts
  - „Zu mir liefern“ und Verkaufen
  - ein fremder Trailer gleichen Modells am Lieferort
  - Verkaufen eines Trailers, den die Mod nicht im Griff hat
  - die Rückfallebenen
  - VISE 0.5.0: Öffnen übers Icon, Trailer im Spielstand (Umzug, Laden eines anderen Stands),
    Route, eigener Blip-Stil, Namen aus dem Spiel, Bezahlen über `VISE::_ADD_CASH`

  Der Test schlägt auch fehl, wenn das Skript einen Native aufruft, den die Nachbildung nicht
  kennt.

`tests\lib\list_menu_helpers.luau`, `ui_kit_draw.luau` und `ui_kit_font.luau` sind unveränderte
Kopien aus dem VISE-0.5.0-Bundle (MIT). Sie liegen dort nur für die Tests.

## Dateien

```
packages\vise_trailer\vise.mod.json                  Manifest (Schema, id, Einstieg, Plugin)
packages\vise_trailer\scripts\main.luau              das Skript (Handy, Prompt, App, Welt, Marker)
packages\vise_trailer\scripts\lib\core.luau          Logik ohne Spiel (Katalog, Speichern, Planung, App-Seiten)
packages\vise_trailer\assets\icon.png                Handy-Icon
packages\vise_trailer\assets\splash.png              Startbildschirm der App
packages\vise_trailer\assets\bg.png                  Hintergrund der App-Seiten (Neon-Lila-Muster, abgedunkelt, 512×1024; seit 0.3.65)
packages\vise_trailer\plugins\vise-trailer-cash.asi  Geld-Plugin (aus plugin\build.cmd)
plugin\src\                                          Quellen des Geld-Plugins
tools\make_splash.ps1                                erzeugt den Startbildschirm neu
tools\make_icon.ps1                                  erzeugt das Handy-Icon neu (seit 0.4.1)
tests\                                               Offline-Tests und Runner
third_party\luau\                                    Luau-Quellen für den Test-Runner (MIT)
```

