# Architektur

## Verzeichnisse

| Pfad | Inhalt |
|---|---|
| `config/graphics` | Grafikprofile als bearbeitbare Ressourcen |
| `src/app` | Programmstart, Kommandozeile |
| `src/core` | Dienste ohne Spielbezug: Einstellungen, Laden, Hintergrundaufträge, Eingabe, Protokoll |
| `src/rendering` | Grafikprofile, Umgebung und Sonne, Materialien |
| `src/ui` | Oberfläche |
| `src/debug` | Leistungsanzeige, Benchmark, Render-Prüfstand |
| `tests` | Testgerüst, `unit` und `integration` |

Spätere Phasen ergänzen `src/world`, `src/vehicle` und `src/gameplay`. `core` und
`rendering` dürfen von diesen Bereichen nichts wissen.

## Autoloads

| Name | Aufgabe |
|---|---|
| `Settings` | Einstellungen mit Typ- und Bereichsprüfung, gespeichert in `user://settings.cfg` |
| `Display` | Fenstermodus, VSync, Bildratenlimit |
| `Graphics` | Auswahl und Anwendung des Grafikprofils |
| `Jobs` | Rechenarbeit auf Threads, Ergebnisse mit Zeitbudget im Hauptthread |
| `SceneLoader` | Szenenwechsel mit Ladebildschirm |

Eine Hauptszene erbt von `GameScene` und erzeugt ihre Inhalte in `prepare()`, also hinter
dem Ladebildschirm.

## Regeln

- **Typisierung:** Fehlende Typen und unsichere Zugriffe sind Compilerfehler (`project.godot`).
- **Keine fremden Assets:** `tests/unit/test_project.gd` schlägt bei Modell-, Bild-, Klang-
  und Schriftdateien sowie Plugins fehl.
- **Einheiten:** 1 Einheit = 1 Meter. Norden ist -Z, Osten ist +X.
- **UVs in Metern:** Die Materialien rechnen selbst auf die Kachelgröße um.
- **Neue Einstellung:** Schlüssel und Definition in `setting_keys.gd` ergänzen.
- **Neue Oberfläche:** Rezept in `surface_recipes.gd` ergänzen. Ändert sich der Algorithmus
  des Generators, `_GENERATOR_VERSION` in `surface_cache.gd` erhöhen.

## Entscheidungen

| Thema | Wahl | Grund |
|---|---|---|
| Renderer | Forward+ | Viele Lichtquellen, SSAO, SSR, SDFGI, volumetrischer Nebel |
| Tonwertkurve | AgX | Helle, gesättigte Farben (Lack, Scheinwerfer) kippen nicht ins Grelle |
| Kantenglättung | MSAA, kein TAA | TAA zieht bei Fahrt Schlieren |
| Physik | Jolt, 120 Hz, Interpolation | Stabile Federung; Darstellung bleibt bei jeder Bildrate flüssig |
| Dämpfung | global 0 | Fahrwiderstände berechnet das Fahrzeugmodell in Phase 3 |
| Ursprung | fest, kein Verschieben | Die Welt misst wenige Kilometer; dort reicht einfache Genauigkeit |
| Texturen | auf der CPU berechnet, auf Platte zwischengespeichert | Funktioniert auch ohne GPU in Tests; Laden rund 0,2 s statt 5 s |
| LOD | `MeshLodBuilder` | Godot erzeugt LODs sonst nur für importierte Dateien |

## Bekannte Grenzen

- Die Sonnenscheibe wirkt am Abendhimmel blass, weil Godots `PhysicalSkyMaterial` sie so
  stark komprimiert. Phase 5 ersetzt den Himmel durch einen eigenen Shader.
- Texturen wiederholen sich auf großen Flächen sichtbar. Die Boden-Shader der Phase 2
  mischen großflächige Variation ein.
