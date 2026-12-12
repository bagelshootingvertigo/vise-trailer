# vise-trailer: Trailer-App fürs Handy (Titel 1.0.2.1, VISE 0.4.0)

Ein Luau-Skript für VISE: Über das Handy kaufst du Anhänger und Auflieger. Sie werden zu dir
geliefert und bleiben dir wie eigene Fahrzeuge erhalten: Sie verschwinden nicht, und nach einem
Neustart oder dem Laden eines Spielstands stehen sie wieder dort, wo du sie abgestellt hast.

> **Version 0.3.65, im Spiel teilweise getestet.** Alles unten ist gegen den Quellcode von
> VISE 0.4.0 gebaut und offline getestet. Was erst im Spiel geprüft werden kann, steht unter
> [Im Spiel noch ungetestet](#im-spiel-noch-ungetestet).

## So funktioniert es

1. Im Handy erscheint ein Icon **„Trailer Hoes“** (türkiser Anhänger, `scripts\lib\vise_trailer_icon.png`). Beim Öffnen zeigt die App wie die Apps des Spiels 1,5 s lang ihren Startbildschirm (`splash_seconds`). Er ist aus Formen und Schrift gezeichnet; das Bild `scripts\lib\vise_trailer_splash.png` (512×1024, `tools\make_splash.ps1`) nur mit `splash_picture = true`, denn mit dem Bild in 690×1206 stürzte das Spiel in 0.3.13 ab.
2. Solange das Handy draußen ist, steht unten rechts neben den Handy-Prompts der spieleigene
   Prompt **„RB Trailer“**. **RB** (Controller), die Taste des Prompts oder **Bild ↑** (Tastatur)
   öffnet die App. Das Icon selbst öffnet nichts: VISE meldet nicht, dass ein Icon gewählt wurde.
   VISEs eigene Beispiel-App und VICEHUSTLING öffnen ihre Apps aus demselben Grund genauso.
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
     **zu dir liefern** lassen oder **verkaufen** (mit Rückfrage, „Nein“ ist vorgewählt).
   - Meldungen wie „wird geliefert“ oder „verkauft“ erscheinen unten in der App. Ist die App
     geschlossen, kommen sie als Hinweis des Spiels.
4. Du kannst höchstens 10 eigene Trailer haben.
5. Jeder eigene Trailer hat einen **Kartenmarker** (Blip) im Stil des Spiels für ein
   **geparktes eigenes Fahrzeug** (`BLIP_STYLE_PERSONAL_VEHICLE`, `blip_style_hash`): ein blaues
   Auto, Name „Geparktes Fahrzeug“. Dieser Stil hat, anders als der Wegpunkt-Stil bis 0.3.10, keinen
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
- Russisch, Koreanisch, Japanisch und Chinesisch bekommen Englisch, weil die Schrift im UI-Kit
  dafür nicht sicher alle Zeichen hat.
- Fest einstellen: `language = "de"` (oder `"en"`, …) in `SETTINGS`.

### Persistenz

- Die eigenen Trailer werden mit Modell und letzter Position in
  `scripts\.data\vise_trailer.json` gespeichert (VISE-Speicher des Skripts). Verschiebst oder
  ziehst du einen Trailer, wird die neue Position spätestens nach 10 s gespeichert.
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

Seit 0.3.25 kostet ein Trailer seinen Preis in **Bargeld** (`charge_money`, Standard an). Ein
Luau-Skript kann den Geldbeutel nur lesen, nicht verringern. Deshalb gehört das kleine Plugin
**vise-trailer-cash** dazu (`plugin/`, gebaut mit `plugin\build.cmd`, kommt als
`vise-trailer-cash.asi` in `bin\plugins\`):

1. Die App liest dein Bargeld. Reicht es nicht, sagt sie, wie viel fehlt, und kauft nichts.
2. Sie sucht den Lieferplatz und schreibt eine Bezahl-Anfrage `{ id, amount, inv }` unter dem
   Schlüssel `pay` in ihren eigenen Speicher (`scripts/.data/vise_trailer.json`).
3. Das Plugin schaut viermal pro Sekunde in diese Datei. Eine neue Anfrage (Datei jünger als 15 s,
   jede id nur einmal) zieht es vom Bargeld ab. Dafür holt es dein Inventar über seine Nummer `inv`
   so, wie es der Bargeld-Native des Spiels selbst tut (seit Plugin 0.1.2; 0.1.0 und 0.1.1 gingen den
   Weg von vise-menu und fanden den Geldbeutel nicht). Dort sucht es den Eintrag `CURRENCY_CASH`, und
   zwar wie das Spiel selbst über die Definition des Eintrags (seit 0.1.3; 0.1.2 nahm die des
   Pathsets und stürzte bei der Suche ab, abgefangen).
   Seit 0.1.4 mit eigener Such-Funktion, die tut, was die Bargeld-Funktion des Spiels tut; das Log
   nennt bei einem Fehler Schritt, gesehene Einträge und Betrag. Seit 0.1.5 liegen ihre Daten dort,
   wo das Spiel sie sucht (am Anfang des Funktionsobjekts; 0.1.1 bis 0.1.4 legten sie 16 Bytes
   dahinter, daher die Fehlschläge). Seit 0.1.6 liest sie den Bargeld-Eintrag aus der Tabelle des
   Inventars, wie die Mengenabfrage des Spiels (`plugin/src/cash_table.hpp`, offline getestet).
   Seit 0.2.0 (App 0.3.30) zahlt sie wie VICEHUSTLING (sylvester, CC BY-NC 4.0): die App schickt die
   Spielfigur mit, das Plugin sucht die Bargeld-Stapel in deren Inventar (`plugin/src/ped_cash.hpp`) und
   lässt das Spiel selbst den Betrag abziehen, statt ihn zu überschreiben. Nachgebaut, kein Code übernommen.
   Seit 0.2.1 (App 0.3.31) zahlt man vom Bankkonto (`pay_pathset`, PATHSET_PLAYER_BANK), nicht vom Bargeld:
   die App prüft vorher den Kontostand und schickt ihn mit; das Plugin bucht nur von dem Stapel ab, der
   genau diesen Betrag hält (sonst nichts).
   Seit 0.2.2 (App 0.3.32): das Spiel nennt Skripten keinen echten Kontostand (immer $100.000), daher prüft
   das Plugin selbst. Das Konto sind zwei Geld-Stapel im Inventar (Schlüssel 81CC2559 und 006854CF, zusammen
   der Buckme-Stand); das Plugin bucht nur von ihnen ab und antwortet der App über das „Ped-Geld“ der
   Spielfigur (PED::GET_PED_MONEY: 40000 + Code·1000 + Anfrage-Nr.; 1 bezahlt, 2 zu wenig, 3 fehlgeschlagen).
   Die App setzt den Wert danach zurück und liefert erst nach „bezahlt“. Es bucht nur ab, wenn der Eintrag
   genau den Betrag hält, den das Spiel selbst nennt.
   Seit Plugin 0.3.0 (App 0.3.38) bringt ein Verkauf 80 % des Kaufpreises zurück (`Core.SELL_SHARE`): die
   Verkaufsfrage nennt den Betrag („Ja, für $1.200 verkaufen“), die App bittet das Plugin um die
   Gutschrift (`"credit": true` in der Anfrage), und der Trailer ist erst weg, wenn das Plugin sie
   bestätigt. Das Plugin nimmt dafür die Funktion des Spiels, die Gegenstände ins Inventar legt (so legt
   VICEHUSTLING seine Ware ab), auf dem Inventar mit dem Konto. Welchen Geld-Stapel das Spiel dafür nimmt,
   bestimmt es selbst: Das Log nennt alle Stapel vorher und 2 s danach.
   Seit Plugin 0.3.2 erhöht das Plugin den Betrag des Konto-Stapels, von dem auch der Kauf abbucht, direkt
   und prüft 2 s später, ob er geblieben ist. Erst dann bekommt die App ihre Antwort. Setzt das Spiel ihn zurück,
   gibt es das Geld als Bargeld, und die App sagt das („als Bargeld“). 0.3.1 ließ das Spiel die Buchung
   selbst ausführen: Es nahm sie an, änderte den Stapel aber nicht, und das Geld ging verloren.
   0.3.2 änderte den Stapel, aber die Buckme-Anzeige des Spiels blieb gleich: Sie folgt nur den Buchungen
   des Spiels. 0.3.3 schreibt deshalb $1 mehr und lässt das Spiel diesen Dollar mit seiner normalen Abbuchung
   wieder abziehen, damit eine echte Buchung auf dem Stapel läuft. Nimmt das Spiel den Dollar nicht, wird das
   Schreiben rückgängig gemacht und das Geld kommt als Bargeld.
   0.3.3 klappte, nur zeigte das Spiel „-$1“ an. 0.3.4 (App 0.3.40) bucht deshalb zuerst mit einem negativen
   Betrag ab, damit das Spiel „+$X“ zeigt, und prüft bis zu 5 s, ob genau X dazukam. Sonst repariert es den
   Stapel auf den alten Stand + X über den $1-Weg; fehlt der Stapel ganz, gibt es seinen alten Stand und X als
   Bargeld. Die App wartet beim Verkauf bis zu 12 s auf die Antwort.
   0.3.4 ging nicht: Das Spiel ignorierte die negative Abbuchung. Plugin 0.3.5 nutzt wieder den Weg aus 0.3.3
   (Anzeige „-$1“).
4. Die App liefert erst, wenn das Bargeld wirklich um den Preis gesunken ist. Nach 5 s ohne
   Abbuchung (`pay_timeout`) wird nichts gekauft, und die App fragt, ob das Plugin fehlt.

Der Geldzähler oben rechts folgt dem Geldbeutel von selbst. Ob er die Abbuchung als „-$“ animiert,
zeigt erst der Test im Spiel. Das Plugin arbeitet nur mit der Titel 1.0.2.1; bei anderen Versionen
bucht es nichts ab (und die App kauft dann nichts). Mit `charge_money = false` ist alles kostenlos
wie vorher.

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
- Bezahlt wird wie in der App (Plugin vise-trailer-cash). Der Trailer steht danach neben ihr, ohne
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

Für die Lackfarbe hat der Titel 1.0.2.1 laut VISE-Katalog keine bekannten Natives. Gespeichert werden
deshalb Modell, Position und Ausrichtung, die Farbe nicht.

### Lager im Anhänger (seit 0.3.49, am Heck seit 0.3.50)

Wie viele Taschen ein Anhänger fasst, steht in `SETTINGS.storage_spaces` oben in `scripts\vise_trailer.luau`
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

Voraussetzung ist **VISE 0.4.0**. Aus `VISE-Runner-Bundle-0.4.0-windows-x64.zip` brauchst du nur
diese Dateien:

| Aus dem Bundle | Nach `bin\` (der Ordner mit der VISE-Runner-.exe) |
|---|---|
| `vise_core.dll`, `xinput1_4.dll` | ersetzen |
| `profiles\1.0.2.1.json`, `profiles\natives.1.0.2.1.json` | ersetzen |
| `plugins\vise-luau.asi` | neu |
| `scripts\lib\list_menu_helpers.luau` | neu |
| `scripts\lib\ui_kit_draw.luau`, `ui_kit_font.luau`, `ui_kit_atlas.png` | neu (zum Zeichnen) |

Dazu aus diesem Projekt:

| Datei | Nach |
|---|---|
| `scripts\vise_trailer.luau` | `bin\scripts\` |
| `scripts\lib\vise_trailer_core.luau` | `bin\scripts\lib\` |
| `scripts\lib\vise_trailer_icon.png` | `bin\scripts\lib\` |
| `scripts\lib\vise_trailer_splash.png` | `bin\scripts\lib\` |
| `scripts\lib\vise_trailer_bg.png` | `bin\scripts\lib\` |

Die Mod zeichnet mit den Sprites des Spiels und braucht dafür das VISE-Overlay nicht.
`enable_overlay = true` in der `vise.ini` schadet nicht; das Overlay dient dann als Rückfallebene.

Im `vise.log` sollte danach stehen:

```
vise_trailer: 0.3.2 loaded, 0 trailers owned
ui_kit: drawing with game (game sprites)
vise_trailer: phone icon added
vise_trailer: phone prompt made
vise_trailer: the app is on the phone's display (render target …)
```

### Einstellungen

Oben in `scripts\vise_trailer.luau` steht der Block `SETTINGS`. VISE lädt das Skript nach dem
Speichern sofort neu. Einstellbar sind:

- Pad-Knopf und Taste zum Öffnen (`open_pad = "RB"`, Bild ↑)
- Prompt an/aus und sein Text
- `app_display`: `"phone"` (ins Handy), `"screen"` (über das Handy) oder `"list"` (Listen-Menü)
- ob das Handy bei offener App gesperrt wird
- Handy-Icon an/aus, Preise anzeigen
- `map_blip`, `blip_sprite`, `blip_color`, `world_marker_range`, `far_blip`, `near_modifier`, `game_marker`, `splash_seconds`, `splash_picture`, `delivery_out_of_view`, `delivery_far`, `delivery_parking`, `delivery_range`, `toasts`, `toast_seconds`, `charge_money`, `pay_timeout`, `arrival_hint`, `delivery_by`, `courier`, `trace_app_seconds`, `blip_modifiers`, `blip_unmodifiers`, `blip_style_hash`, `blip_attach`, `blip_probe`, `marker`, `marker_fade_from`, `marker_distance`
- die Radien 200/350 m und die Lieferabstände
- `log_world` (Spawnen, Finden, Löschen im Log; ab Werk an) und `log_debug`

Die Trailer-Liste mit Namen und Preisen steht in `scripts\lib\vise_trailer_core.luau`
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
   `GET_CLOSEST_VEHICLE` mit drei Filterwerten. Was diese Werte im Titel bedeuten, ist unbekannt.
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
12. **Sprachwert.** `GET_CURRENT_LANGUAGE` liefert im Titel den Hash des Sprachkürzels (im Spiel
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

    Das Log nennt jeden Schritt (`a pickup starts at …`, `hitched to the pickup`, `the driver is on
    her way`, `unhitched …`) oder den Grund fürs Aufgeben (`delivery by pickup given up (…)`).

## Tests

```powershell
.\tests\run-tests.cmd
```

Der erste Lauf baut Luau (Commit `3d91c9d`, derselbe wie in vise-luau 0.4.0) und einen kleinen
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

  Der Test schlägt auch fehl, wenn das Skript einen Native aufruft, den die Nachbildung nicht
  kennt.

`tests\lib\list_menu_helpers.luau`, `ui_kit_draw.luau` und `ui_kit_font.luau` sind unveränderte
Kopien aus dem VISE-0.4.0-Bundle (MIT). Sie liegen dort nur für die Tests.

## Dateien

```
scripts\vise_trailer.luau            das Skript (Handy, Prompt, App, Welt, Marker)
scripts\lib\vise_trailer_core.luau   Logik ohne Spiel (Katalog, Speichern, Planung, App-Seiten)
scripts\lib\vise_trailer_icon.png    Handy-Icon
scripts\lib\vise_trailer_splash.png  Startbildschirm der App
scripts\lib\vise_trailer_bg.png      Hintergrund der App-Seiten (Neon-Lila-Muster, abgedunkelt, 512×1024; seit 0.3.65)
tools\make_splash.ps1                erzeugt den Startbildschirm neu
tests\                               Offline-Tests und Runner
third_party\luau\                    Luau-Quellen für den Test-Runner (MIT)
```

