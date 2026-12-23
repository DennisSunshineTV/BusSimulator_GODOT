# Bus-Simulator Ochtendung – Bassenheim

Realistischer 3D-Bus-Simulator mit Godot 4.8. Die Spielwelt wird aus OpenStreetMap-Daten
der Orte Ochtendung und Bassenheim entstehen. Alle Modelle, Texturen und Klänge erzeugt
das Projekt selbst; es enthält keine fremden Assets oder Plugins.

## Stand

| Phase | Inhalt | Status |
|---|---|---|
| 1 | Projektgrundlage, Rendering, Leistung | fertig |
| 2 | Spielwelt aus OpenStreetMap | offen |
| 3 | Bus und Fahrphysik | offen |
| 4 | Steuerung | offen |
| 5 | Tageszeit und Wetter | offen |
| 6 | Gameplay und Oberfläche | offen |
| 7 | Qualitätssicherung | offen |

Bis es eine Spielwelt gibt, startet das Projekt in den **Render-Prüfstand**: eine Szene
zur Beurteilung von Material, Licht, Schatten und Leistung.

## Starten

`project.godot` mit Godot 4.8 öffnen und F5 drücken. Voraussetzung ist eine
Vulkan-fähige Grafikkarte.

| Taste | Funktion |
|---|---|
| Rechte Maustaste halten | Umsehen |
| W A S D, Q / E | Bewegen, ab / auf |
| Umschalt, Mausrad | Schneller, Grundgeschwindigkeit |
| ← / → | Sonnenstand |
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

Den Benchmark immer allein laufen lassen, sonst sind die Werte nicht vergleichbar.
Ergebnisse, Bilder und Einstellungen liegen unter `%APPDATA%\BusSimulatorGodot`.

Aufbau und technische Entscheidungen: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md)
