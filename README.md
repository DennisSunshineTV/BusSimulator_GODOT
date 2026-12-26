# Bus-Simulator Ochtendung – Bassenheim – Mülheim-Kärlich

Realistischer 3D-Bus-Simulator mit Godot 4.8. Die Spielwelt entsteht aus OpenStreetMap-Daten der Orte
Ochtendung, Bassenheim und Mülheim-Kärlich samt allem, was dazwischen und ringsum liegt. Alle Modelle,
Texturen und Klänge erzeugt das Projekt selbst; es enthält keine fremden Assets oder Plugins.

## Stand

| Phase | Inhalt | Status |
|---|---|---|
| 1 | Projektgrundlage, Rendering, Leistung | fertig |
| 2 | Spielwelt aus OpenStreetMap | fertig |
| 3 | Busse, Cockpit, Fahrphysik, Hauptmenü | fertig |
| 4 | Steuerung mit Tastatur und Gamepad | fertig |
| 5 | Tageszeit und Wetter | fertig |
| 6 | Linienbetrieb, Fahrgäste und Oberfläche | fertig |
| 7 | Qualitätssicherung | fertig |
| Erweiterung | Ton | fertig |
| Erweiterung | Zu Fuß unterwegs, begehbare Geschäfte | fertig |
| Erweiterung | Mülheim-Kärlich mit Gewerbegebiet Industriestraße | fertig |

Vier Busse stehen zur Wahl, drei davon mit und ohne die hinterste Tür:

| Bus | Länge | Türen | Besonderheit |
|---|---|---|---|
| Normalbus | 12,0 m | 3 oder 2 | wendig, Diesel |
| Gelenkbus | 18,0 m | 4 oder 3 | ein Gelenk, Diesel |
| Doppelgelenkbus | 24,0 m | 5 oder 4 | zwei Gelenke, elektrisch, letzte Achse lenkt mit |
| Reisebus | 13,1 m | 2 | Hochdecker, drei Achsen, 100 km/h |

Die Türzahl schaltest du im Hauptmenü auf der Karte des Busses um. Ohne die hinterste Tür stehen dort
Sitze.

Die Welt umfasst rund 13,3 × 9,3 km um Ochtendung, Bassenheim und Mülheim-Kärlich mit 30.369 Gebäuden,
200 Haltestellen mit Warteplatz, Gelände nach echtem Höhenmodell, geflickten Straßen mit Bordsteinen
und Gehwegen, Beschilderung, Bewuchs, Feldern im Jahreslauf, eingefriedeten Gärten,
Betriebshöfen, Parkplätzen, Läden, Spiel- und Sportplätzen, Friedhöfen, Bächen und Teichen. Dahinter
reicht die echte Landschaft bis zum Horizont, ist aber nicht befahrbar: Straßen aus dem Gebiet hinaus
sind gesperrt. Fahrenden Verkehr gibt es nicht.

## Linienbetrieb

Im Hauptmenü wählst du Linie, Richtung, Abfahrt, Bus und Wetter. Eine freie Fahrt ohne Fahrplan und
Fahrgäste beginnt an einer von 148 Haltestellen.

| Linie | Strecke in der Spielwelt | Halte | Länge |
|---|---|---|---|
| 350 | Ochtendung, Flöcksmühle – Koblenz, BW-Krankenhaus | 16 | 14,4 km |
| 301 | Koblenz, Amazon – Andernach, Andernacher Straße | 16 | 13,4 km |
| 331 | Mülheim-Kärlich, Industriestraße – Bassenheim, Kirche | 20 | 12,7 km |
| 332 | Mülheim-Kärlich, Depot – Kettig, Lindenstraße | 14 | 12,2 km |
| 340 | Koblenz, BW-Krankenhaus – Kobern-Gondorf, Achterspannerhöfe | 9 | 12,1 km |
| 302 | Ochtendung, Schillerstraße – Andernach, Andernacher Straße | 15 | 10,9 km |
| 330 | Mülheim-Kärlich, Rotes Kreuz – Weißenthurm, Becherstraße | 15 | 8,4 km |
| 14 | Koblenz, BW-Krankenhaus – Koblenz, Amazon | 10 | 7,5 km |
| 300 | Kretz, Zentralhaltestelle – Andernach, Andernacher Straße | 8 | 5,2 km |
| 356 | Ochtendung, Kartalsweg – Ochtendung, Waldorferhof | 6 | 2,9 km |

Halte und Länge gelten für die genannte Richtung; die Gegenrichtung kann davon abweichen.

Linienwege, Haltestellen und Ziele stammen aus OpenStreetMap. Die Abfahrtszeiten rechnet das Projekt
aus Strecke und Tempolimits; es sind nicht die Zeiten des echten Fahrplans.

1. Der Bus steht vor der Abfahrt an der ersten Haltestelle. **T** öffnet die Türen; die Fahrgäste
   steigen vorn ein, zahlen oder zeigen ihre Karte und suchen sich einen Platz.
2. Fahr nicht vor der Abfahrtszeit los. Oben links stehen die nächsten Halte und die Verspätung,
   unten links läuft die Karte mit; **M** zeigt die ganze Linie.
3. Halte, wenn „Wagen hält“ leuchtet oder jemand wartet. Die Haltehilfe zeigt den Abstand zum
   Haltepunkt und den Spalt zum Bordstein. An leeren Haltestellen ohne Haltewunsch fährst du durch.
4. Nach der letzten Haltestelle folgt die Auswertung mit bis zu fünf Sternen. Danach kannst du die
   Rückfahrt antreten, die Fahrt wiederholen oder frei weiterfahren.

| Wertung | Anteil | Das zählt |
|---|---|---|
| Pünktlichkeit | 30 % | Bis zwei Minuten Verspätung gelten als pünktlich; zu frühes Abfahren kostet am meisten |
| Fahrweise | 30 % | Scharfes Bremsen, ruckartiges Anfahren und zu schnelle Kurven |
| Haltestellen | 25 % | Abstand zum Haltepunkt und zum Bordstein, ausgelassene Halte |
| Tempo | 15 % | Überschreiten des Tempolimits |

## Zu Fuß

Halte an und drück **+**: Der Fahrer steigt aus. Mit **W A S D** oder den Pfeiltasten gehst du, mit
**Umschalt** läufst du, die Maus dreht den Blick und **C** wechselt zwischen Augen- und Außensicht. Zum
Einsteigen gehst du an den Bus heran und drückst wieder **+**. Der Bus bleibt so lange mit angezogener
Feststellbremse stehen.

Alle 538 Geschäfte, Gaststätten, Banken, Praxen, Autohäuser, Werkstätten und Säle der Spielwelt sind
begehbar. Dazu gehören in Ochtendung etwa Hoefer, Lidl, Netto, KiK, die Marien-Apotheke und die
Kulturhalle, im Gewerbegebiet Industriestraße in Mülheim-Kärlich etwa Kaufland, Decathlon, Roller,
Tesla und Burger King. Die Türen öffnen sich von selbst; Personal und Kundschaft sind da. Einkaufen kannst du nicht. Namen und
Grundrisse stammen aus OpenStreetMap, die Einrichtung ist erfunden und nicht den echten Räumen
nachgebaut.

## Zeit und Wetter

Haupt- und Pausenmenü bieten dieselbe Auswahl; im Pausenmenü zieht neues Wetter allmählich auf.

| Einstellung | Auswahl |
|---|---|
| Wetter | Wechselhaft, Sonnig, Heiter, Bedeckt, Regen, Starkregen, Nebel, Schnee |
| Jahreszeit | Frühling, Sommer, Herbst, Winter; Schnee stellt auf Winter um |
| Uhrzeit | 0 bis 24 Uhr, Sonnenstand für Ochtendung |
| Zeitablauf | angehalten, Echtzeit, 5-, 15- oder 60-fach |

Straßen werden allmählich nass, bilden Pfützen, verschneien und trocknen wieder. Die Haftung
sinkt mit: trocken 100 %, nass 74 %, bei stehendem Wasser 62 %, verschneit 36 %. Abblendlicht und Scheibenwischer
arbeiten automatisch, bis du sie von Hand schaltest.

## Ton

Du hörst Motor, Reifen, Bremsen, Druckluft, Türen und Schalter, dazu Regen, Wind, Vögel, Grillen, Bäche,
die Autobahn und die Glocken der Pfarrkirchen. Im Bus klingt die Außenwelt gedämpft; offene Türen
lassen sie herein. Nach einem Gong sagt eine Stimme die nächste Haltestelle an. Sie kommt von
Windows; ist dort keine deutsche Stimme installiert, bleibt es beim Gong.

In den Einstellungen stellst du unter „Ton“ die Lautstärke von Bus, Umgebung, Ansagen und Menü getrennt ein,
schaltest die Ansagen ab und legst fest, ob das Spiel im Hintergrund verstummt.

## Starten

`project.godot` mit Godot 4.8 öffnen und F5 drücken. Voraussetzung ist eine
Vulkan-fähige Grafikkarte.

Zum Losfahren: **F** legt die Fahrstufe ein, **Leertaste** löst die Feststellbremse, **W** gibt Gas.
Mit dem Gamepad: **Steuerkreuz hoch**, **B**, **RT**.

Wechselst du das Fenster oder fällt das Gamepad aus, hält das Spiel die Fahrt an. Ein Gelenkbus bremst beim
Zurücksetzen von selbst, bevor das Gelenk anschlägt; fahr dann ein Stück vorwärts.

Im Stand nennt eine Zeile am unteren Bildrand immer den nächsten Handgriff. Größe der Fahranzeige,
Karte, Haltehilfe und Hinweise stellst du in den Einstellungen unter „Anzeige“ ein; dort liegen auch
alle Belegungen, Totzonen, Empfindlichkeit und Glättung. Wie lange die Räder nach dem Loslassen von
A oder D zurücklaufen, regelt dort „Rücklauf mit Tasten“; bei höherem Tempo geht es von selbst
schneller. Die Standardbelegung:

| Taste | Funktion |
|---|---|
| W / S oder ↑ / ↓ | Fahrpedal / Bremse |
| A / D oder ← / → | Lenken; losgelassen laufen die Räder langsam gerade |
| Leertaste | Feststellbremse |
| B | Haltestellenbremse (greift bei offenen Türen von selbst) |
| F / N / R | Vorwärts / Neutral / Rückwärts |
| Q / E / H | Blinker links / rechts / Warnblinker |
| L / I | Abblendlicht / Innenlicht |
| V | Scheibenwischer: Automatik, aus, Intervall, langsam, schnell |
| K | Absenken an der Haltestelle |
| G | Hupe |
| T, 1–5 | Alle Türen, einzelne Tür |
| C | Fahrersicht / Außenansicht |
| M | Karte vergrößern |
| + | Aussteigen und wieder einsteigen |
| Maus, Mausrad | Umsehen, Zoom |
| Rücktaste | Bus auf die Straße stellen |
| Esc | Pause, Hauptmenü |
| F1 | Hilfe mit allen Belegungen |
| Num 4 / 6 / 8 / 2, Num 5 | Umsehen, geradeaus sehen |
| F5 | Freie Kamera (W A S D, rechte Maustaste, Umschalt) |
| F3 | Leistungsanzeige |
| F4 | Nächstes Grafikprofil |
| F11 | Vollbild |
| F12 | Bildschirmfoto |

| Gamepad (Xbox-Namen) | Funktion |
|---|---|
| RT / LT | Fahrpedal / Bremse |
| Linker Stick | Lenken |
| Rechter Stick, gedrückt | Umsehen, geradeaus sehen |
| Steuerkreuz hoch / links / runter | Vorwärts / Neutral / Rückwärts |
| Steuerkreuz rechts | Absenken |
| A / B / X / Y | Alle Türen / Feststellbremse / Haltestellenbremse / Ansicht |
| LB / RB / Ansicht-Taste | Blinker links / rechts / Warnblinker |
| Linker Stick gedrückt | Abblendlicht |
| Menü-Taste | Pause |

## Prüfen

```powershell
$env:GODOT = "C:\Pfad\zu\Godot_v4.8-stable_win64_console.exe"

.\run_tests.ps1                                              # alle Tests, Gruppen parallel
& $env:GODOT --path . -- --benchmark                         # Leistung aller Grafikprofile
& $env:GODOT --path . -- --capture-views --quality=high      # feste Prüfansichten als PNG
```

Die Testgruppe `rendering` prüft Texturen und Shader auf der Grafikkarte und öffnet dafür kurz ein
Fenster auf dem ersten Bildschirm. Alle anderen Gruppen laufen ohne Bildausgabe.

Weitere Argumente nach `--`: `--views=street,stop` nimmt nur einzelne Ansichten auf,
`--scene=lookdev` startet den Render-Prüfstand für Material, Licht und Schatten.
`--bus=solo|gelenk|doppelgelenk|reise` fährt ohne Menü los, `solo2`, `gelenk3` und `doppelgelenk4` sind die
Busse ohne die hinterste Tür. Mit `--start=plaidter` beginnt eine freie
Fahrt an dieser Haltestelle (ein Teil des Namens genügt), mit `--line=350 --direction=koblenz` eine Fahrt
nach Fahrplan. Mit `--benchmark --bus=gelenk` fährt ein Autopilot die Messstrecke im Cockpit.

`--weather=sonnig|heiter|bedeckt|regen|starkregen|nebel|schnee`, `--time=22:30` und
`--season=fruehling|sommer|herbst|winter` legen die Bedingungen für jeden Start fest.

Den Benchmark immer allein laufen lassen, sonst sind die Werte nicht vergleichbar.
Ergebnisse, Bilder und Einstellungen liegen unter `%APPDATA%\BusSimulatorGodot`.

## Spielwelt neu erzeugen

Die fertige Welt liegt in `data/world` und muss zum Spielen nicht neu erzeugt werden.

```powershell
.\tools\download_sources.ps1                                                    # Quelldaten laden
& $env:GODOT --headless --path . res://tools/world_import/import_world.tscn     # importieren
& $env:GODOT --headless --path . res://tools/world_import/build_lines.tscn      # nur Linien und Karte
& $env:GODOT --headless --path . res://tools/world_import/build_surroundings.tscn   # nur das Umland
```

## Geodaten und Lizenzen

- **Kartendaten:** © OpenStreetMap-Mitwirkende, [ODbL 1.0](https://www.openstreetmap.org/copyright).
  Die Dateien in `data/world` (Spielwelt, Umland, Karte und Linien) sind daraus abgeleitete
  Datenbanken. Wer sie weitergibt, muss sie ebenfalls unter der ODbL bereitstellen.
- **Höhendaten:** Copernicus DEM GLO-30, © DLR e.V. 2010–2014 und © Airbus Defence and Space
  GmbH 2014–2018, bereitgestellt im Rahmen von COPERNICUS durch die Europäische Union und die
  ESA; alle Rechte vorbehalten.

Das Spiel nennt beide Quellen auf dem Ladebildschirm.

Aufbau und technische Entscheidungen: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md)
