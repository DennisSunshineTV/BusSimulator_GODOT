# Bus-Simulator Ochtendung – Bassenheim

Realistischer 3D-Bus-Simulator mit Godot 4.8. Die Spielwelt wird aus OpenStreetMap-Daten
der Orte Ochtendung und Bassenheim erzeugt. Alle Modelle, Texturen und Klänge erzeugt
das Projekt selbst; es enthält keine fremden Assets oder Plugins.

## Stand

| Phase | Inhalt | Status |
|---|---|---|
| 1 | Projektgrundlage, Rendering, Leistung | fertig |
| 2 | Spielwelt aus OpenStreetMap | fertig |
| 3 | Busse, Cockpit, Fahrphysik, Hauptmenü | fertig |
| 4 | Steuerung mit Tastatur und Gamepad | fertig |
| 5 | Tageszeit und Wetter | fertig |
| 6 | Gameplay und Oberfläche | offen |
| 7 | Qualitätssicherung | offen |

Im Hauptmenü wählst du einen Bus und die Starthaltestelle:

| Bus | Länge | Besonderheit |
|---|---|---|
| Normalbus | 12,0 m | wendig, Diesel |
| Gelenkbus | 18,0 m | ein Gelenk, Diesel |
| Doppelgelenkbus | 24,0 m | zwei Gelenke, elektrisch, letzte Achse lenkt mit |
| Reisebus | 13,1 m | Hochdecker, drei Achsen, 100 km/h |

Die Welt umfasst rund 9 × 5 km mit 5442 Gebäuden, 45 Haltestellen mit Warteplatz, Gelände nach echtem
Höhenmodell, geflickten Straßen mit Bordsteinen und Gehwegen, Beschilderung, Bewuchs, Feldern im
Jahreslauf, eingefriedeten Gärten, Betriebshöfen, Parkplätzen, Läden, Spiel- und Sportplätzen und
Friedhöfen. Klänge, fahrenden Verkehr und Fahrgäste gibt es noch nicht.

## Zeit und Wetter

Haupt- und Pausenmenü bieten dieselbe Auswahl; im Pausenmenü zieht neues Wetter allmählich auf.

| Einstellung | Auswahl |
|---|---|
| Wetter | Wechselhaft, Sonnig, Wechselnd bewölkt, Bedeckt, Regen, Starkregen, Nebel, Schnee |
| Jahreszeit | Frühling, Sommer, Herbst, Winter; Schnee stellt auf Winter um |
| Uhrzeit | 0 bis 24 Uhr, Sonnenstand für Ochtendung |
| Zeitablauf | angehalten, Echtzeit, 5-, 15- oder 60-fach |

Straßen werden allmählich nass, bilden Pfützen, verschneien und trocknen wieder. Die Haftung
sinkt mit: trocken 100 %, nass 74 %, bei stehendem Wasser 62 %, verschneit 36 %. Abblendlicht und Scheibenwischer
arbeiten automatisch, bis du sie von Hand schaltest.

## Starten

`project.godot` mit Godot 4.8 öffnen und F5 drücken. Voraussetzung ist eine
Vulkan-fähige Grafikkarte.

Zum Losfahren: **F** legt die Fahrstufe ein, **Leertaste** löst die Feststellbremse, **W** gibt Gas.
Mit dem Gamepad: **Steuerkreuz hoch**, **B**, **RT**.

Alle Belegungen, Totzonen, Empfindlichkeit und Glättung ändert das Menü „Steuerung“ im Haupt-
und Pausenmenü. Die Standardbelegung:

| Taste | Funktion |
|---|---|
| W / S oder ↑ / ↓ | Fahrpedal / Bremse |
| A / D oder ← / → | Lenken |
| Leertaste | Feststellbremse |
| B | Haltestellenbremse (greift bei offenen Türen von selbst) |
| F / N / R | Vorwärts / Neutral / Rückwärts |
| Q / E / H | Blinker links / rechts / Warnblinker |
| L / I | Abblendlicht / Innenlicht |
| V | Scheibenwischer: Automatik, aus, Intervall, langsam, schnell |
| K | Absenken an der Haltestelle |
| T, 1–5 | Alle Türen, einzelne Tür |
| C | Fahrersicht / Außenansicht |
| Maus, Mausrad | Umsehen, Zoom |
| Rücktaste | Bus auf die Straße stellen |
| Esc | Pause, Hauptmenü |
| F1 | Hilfe ein und aus |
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
`--bus=solo|gelenk|doppelgelenk|reise` fährt ohne Menü los, `--start=plaidter|langenberg|bahnhof|saessel`
wählt die Haltestelle. Mit `--benchmark --bus=gelenk` fährt ein Autopilot die Messstrecke im Cockpit.

`--weather=sonnig|heiter|bedeckt|regen|starkregen|nebel|schnee`, `--time=22:30` und
`--season=fruehling|sommer|herbst|winter` legen die Bedingungen für jeden Start fest.

Den Benchmark immer allein laufen lassen, sonst sind die Werte nicht vergleichbar.
Ergebnisse, Bilder und Einstellungen liegen unter `%APPDATA%\BusSimulatorGodot`.

## Spielwelt neu erzeugen

Die fertige Welt liegt in `data/world` und muss zum Spielen nicht neu erzeugt werden.

```powershell
.\tools\download_sources.ps1                                                    # Quelldaten laden
& $env:GODOT --headless --path . res://tools/world_import/import_world.tscn     # importieren
```

## Geodaten und Lizenzen

- **Kartendaten:** © OpenStreetMap-Mitwirkende, [ODbL 1.0](https://www.openstreetmap.org/copyright).
  `data/world/ochtendung_bassenheim.res` ist eine daraus abgeleitete Datenbank. Wer sie
  weitergibt, muss sie ebenfalls unter der ODbL bereitstellen.
- **Höhendaten:** Copernicus DEM GLO-30, © DLR e.V. 2010–2014 und © Airbus Defence and Space
  GmbH 2014–2018, bereitgestellt im Rahmen von COPERNICUS durch die Europäische Union und die
  ESA; alle Rechte vorbehalten.

Das Spiel nennt beide Quellen auf dem Ladebildschirm.

Aufbau und technische Entscheidungen: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md)
