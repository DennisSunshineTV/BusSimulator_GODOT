# Bus-Simulator Ochtendung – Bassenheim

Realistischer 3D-Bus-Simulator mit Godot 4.8. Die Spielwelt wird aus OpenStreetMap-Daten
der Orte Ochtendung und Bassenheim erzeugt. Alle Modelle, Texturen und Klänge erzeugt
das Projekt selbst; es enthält keine fremden Assets oder Plugins.

## Stand

| Phase | Inhalt | Status |
|---|---|---|
| 1 | Projektgrundlage, Rendering, Leistung | fertig |
| 2 | Spielwelt aus OpenStreetMap | fertig |
| 3 | Bus und Fahrphysik | offen |
| 4 | Steuerung | offen |
| 5 | Tageszeit und Wetter | offen |
| 6 | Gameplay und Oberfläche | offen |
| 7 | Qualitätssicherung | offen |

Das Projekt startet in der Spielwelt mit freier Kamera: rund 9 × 5 km mit 5442 Gebäuden,
45 Haltestellen, Gelände nach echtem Höhenmodell, Beschilderung und Bewuchs. Der Bus
folgt in Phase 3.

## Starten

`project.godot` mit Godot 4.8 öffnen und F5 drücken. Voraussetzung ist eine
Vulkan-fähige Grafikkarte.

| Taste | Funktion |
|---|---|
| Rechte Maustaste halten | Umsehen |
| W A S D, Q / E | Bewegen, ab / auf |
| Umschalt, Mausrad | Schneller, Grundgeschwindigkeit |
| ← / → | Sonnenstand (nur im Render-Prüfstand) |
| F3 | Leistungsanzeige |
| F4 | Nächstes Grafikprofil |
| F11 | Vollbild |
| F12 | Bildschirmfoto |

## Prüfen

```powershell
$env:GODOT = "C:\Pfad\zu\Godot_v4.8-stable_win64_console.exe"

.\run_tests.ps1                                              # alle Tests, Gruppen parallel
& $env:GODOT --path . -- --benchmark                         # Leistung aller Grafikprofile
& $env:GODOT --path . -- --capture-views --quality=high      # feste Prüfansichten als PNG
```

Weitere Argumente nach `--`: `--views=street,stop` nimmt nur einzelne Ansichten auf,
`--scene=lookdev` startet den Render-Prüfstand für Material, Licht und Schatten.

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
