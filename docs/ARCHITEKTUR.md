# Architektur

## Verzeichnisse

| Pfad | Inhalt |
|---|---|
| `config/graphics` | Grafikprofile als bearbeitbare Ressourcen |
| `src/app` | Programmstart, Kommandozeile |
| `src/core` | Dienste ohne Spielbezug: Einstellungen, Laden, Hintergrundaufträge, Eingabe, Protokoll |
| `src/atmosphere` | Sonnenstand, Jahreszeit, Wetter, Bodenzustand; kennt keine Darstellung |
| `src/rendering` | Grafikprofile, Umgebung, Himmel, Niederschlag, Materialien |
| `src/world` | Spielwelt: Daten, Gelände, Straßen, Gebäude, Bewuchs, Ausstattung, Wasser |
| `src/world/collision` | Kollision der Umgebung, aus denselben Flächen wie das Bild |
| `src/vehicle` | Bus: Daten, Fahrphysik, Modell, Bordausrüstung, Kamera |
| `src/gameplay` | Auswahl, Startpunkte, Ablauf einer Fahrt |
| `src/menu` | Hauptmenü mit Betriebshof |
| `src/ui` | Oberfläche |
| `src/debug` | Leistungsanzeige, Benchmark, Autopilot, Render-Prüfstand |
| `tools/world_import` | Erzeugt `data/world` aus OpenStreetMap und Höhenmodell |
| `tests` | Testgerüst, `unit`, `integration`, `driving` und `rendering` |

`core` und `rendering` dürfen von `vehicle`, `gameplay` und `menu` nichts wissen.

## Autoloads

| Name | Aufgabe |
|---|---|
| `Settings` | Einstellungen mit Typ- und Bereichsprüfung, gespeichert in `user://settings.cfg` |
| `Bindings` | Tasten- und Gamepadbelegung, zuletzt benutztes Gerät |
| `Display` | Fenstermodus, VSync, Bildratenlimit |
| `Graphics` | Auswahl und Anwendung des Grafikprofils |
| `Atmosphere` | Datum, Uhrzeit, Wetter und Bodenzustand, einzige Quelle für Licht, Haftung und Anzeigen |
| `Jobs` | Rechenarbeit auf Threads, Ergebnisse mit Zeitbudget im Hauptthread |
| `SceneLoader` | Szenenwechsel mit Ladebildschirm |

Eine Hauptszene erbt von `GameScene` und erzeugt ihre Inhalte in `prepare()`, also hinter
dem Ladebildschirm.

## Spielwelt

Der Import läuft einmalig außerhalb des Spiels. Er glättet Straßenhöhen, baut Kreuzungen,
passt das Gelände an und plant Schilder; das Ergebnis ist eine `WorldData`-Ressource.
Nur der sichtbare Teil eines Wegs formt das Gelände, nicht das Stück unter der Straße. Schmale
Waldstreifen gelten als Gebüsch (`Ground.SCRUB`), sonst läge Laub auf jeder Böschung im Ort.
Zur Laufzeit ordnet `WorldIndex` alles Kacheln von 256 m zu, und `WorldStreamer` lädt je
`TileLayer` die Kacheln im Umkreis der Kamera:

- `build(tile)` läuft auf einem Arbeitsthread und darf Weltdaten nur lesen.
- `instantiate(data)` läuft im Hauptthread und erzeugt nur Knoten.
- `replaces` blendet die gröbere Ebene aus, sobald die feinere geladen ist.

Neue Inhalte sind eine weitere `TileLayer` in `GameWorld._create_layers()`. Die Fahrt beginnt, sobald
alles im Umkreis von 900 m steht; der Rest folgt im Hintergrund. Unterwegs bewertet der Streamer je
Bild höchstens eine Ebene neu.

Orte sucht `WorldIndex` in zwei feinen Rastern: `RoadGrid` findet die nächste Straße, `CellGrid` alle
Gebäude in einem Ausschnitt. Beide lesen nur Zahlenfelder.

| Regel | Geprüft durch |
|---|---|
| Kein Gelände auf Fahrbahnen und Brücken, Brücken hängen nicht durch | `test_world_data.gd` |
| Pflanzen, Schilder und Wege lassen die Fahrbahn frei | `test_scenery.gd` |
| Nahe und ferne Bäume stehen an derselben Stelle | `test_scenery.gd` |
| Grundstücke überlappen nicht, Zufahrten bleiben frei, kein Auto parkt auf einer Buslinie | `test_plots.gd` |
| Linienwege sind lückenlos | `test_plots.gd` |
| Straßenseiten haben Fenster, Öffnungen überschneiden sich nicht, Läden haben Platz | `test_facades.gd` |
| Jeder Acker trägt eine Frucht, Blüte und Ernte fallen in die richtige Jahreszeit | `test_fields.gd` |
| Höfe lassen Straßen und Wohnhäuser frei, schließen ohne Stufe an und bleiben befahrbar flach | `test_yards.gd` |
| Bäche fließen bergab, liegen offen im Bett und unter jeder Straße hindurch | `test_streams.gd` |
| Jede Haltestelle hat einen freien Warteplatz, Bordsteine keine Sprünge, Wege reichen bis an die Straße, das Gelände hat keine Gruben | `test_roadside.gd` |

Was mehrere Ebenen brauchen, aber teuer zu berechnen ist, liegt in einem `TileCache`: Der erste
Thread rechnet, die anderen warten. Das gilt für die Grundstücke (`PlotIndex`), die Bordsteinhöhen
(`KerbPlan`), die Straßenflächen (`RoadSurfaces`) und für `GroundLevel`, die sichtbare Höhe von
Boden und Fahrbahn. In dieser Reihenfolge bauen sie aufeinander auf; ein Rückgriff wäre ein Kreis
und würde blockieren.

### Vorgefertigte Teile

Zaunfelder, Fensterläden, Grabsteine oder vereinfachte Bäume stehen zu Hunderten in einer Kachel. Je
Teil ein eigenes Mesh ergab über 3000 Zeichenaufrufe. `PartAtlas` legt deshalb alle Teile eines
Bausatzes in eine Datentextur; der Vertexshader liest die Eckpunkte von dort. Eine Kachel braucht so
nur einen Aufruf je Material, gleich wie viele verschiedene Teile in ihr stehen.

- `PartCorners` packt die Eckpunkte, `parts.gdshaderinc` liest sie. Große Teile werden in gleich große
  Stücke zerlegt, damit kleine nicht deren Eckenzahl mitschleppen.
- `PartAtlas.Role`: `SOLID` wirft Schatten, `FLAT` nicht, `FINE` erscheint nur bis 90 m.
- **Shader für Teile:** `parts.gdshaderinc` einbinden und `TAKE_PART` als erste Anweisung in `vertex()`.
  Ohne `FROM_PARTS` ändert das nichts; die Variante erzeugt `PartAtlas.variant_of()`.

### Regeln für Arbeitsthreads

Godot sperrt ein Objekt bei jedem Aufruf kurz. Rufen vier Threads Methoden desselben Objekts auf, wird
jeder etwa viermal langsamer, und auch der Hauptthread wartet. In oft durchlaufenen Schleifen gilt:

- Zahlenfelder vorher in lokale Variablen holen, dann nur noch darin lesen.
- Hilfsfunktionen als `static func` schreiben.
- Weltdaten über `WorldData.local()` lesen; das gibt jedem Thread sein eigenes Objekt.
- Keine Dateien mit `load()` in Aufträgen laden; Godot lässt dabei Ladeaufträge zurück.

## Straßen

| Teil | Aufgabe |
|---|---|
| `JunctionBuilder`, `CornerFitter` (Import) | Kreuzungen, scharfe Knicke und Wendeplätze mit Kreisbögen; kürzt die Straßen passend |
| `PathTrimmer`, `PavementIndex` (Import) | Lässt Wege genau am Gehweg oder Fahrbahnrand münden |
| `StopPlacer` (Import) | Rückt Haltestellen aus Kreuzungen heraus auf ein Stück, an dem ein Bus Platz hat |
| `RoadGeometry` | Sichtbare Mittellinie eines Abschnitts mit Querrichtung und Strecke; rundet Kurven nach, bis kein Knick mehr zu sehen ist |
| `StreetCharacter` | Alter der Decke, Rinne und Gehwegbelag; gilt für die ganze Straße gleichen Namens |
| `KerbPlan` | Bordstein abgesenkt vor Einfahrten und Überwegen, erhöht an Haltestellen |
| `StopPlatform` | Warteplatz: Bord, Tür, Mast und Wartehalle in Fahrtrichtung |
| `RoadMesher`, `JunctionMesher`, `BridgeMesher` | Fahrbahnen, Kreuzungsflächen und Brücken einer Kachel als `RoadSurfaces` |
| `RoadEdge`, `RoadsideMesher` | Rinne, Bordstein, Gehweg, Einfassung und Bankett entlang eines Randes |
| `JunctionArms`, `ThroughMesher` | Führt Decke und Mittellinie der Hauptstraße über die Kreuzung hinweg |
| `Ironwork` | Schachtdeckel, Straßenabläufe, Schieber und Hydranten als dünne Flächen |
| `RoadLayer`, `RoadsideLayer` | Fahrbahn in jeder Entfernung, Straßenrand im Umkreis von 900 m |

`RoadSurfaces` speist Bild und Kollision aus denselben Flächen. Nur das durchlaufende Band auf
Kreuzungen (`through`) und die Deckel gibt es allein im Bild.

Risse, Flicken, Fugen, Pflastermuster und Markierungen rechnen die Shader aus Metern, nicht aus
Texturen. Dafür gilt:

| Shader | `UV` | `COLOR` | `CUSTOM0` |
|---|---|---|---|
| `road`, auf Straßen | Abstand zur Mitte, Strecke | Staub links und rechts, Alter, Zufall | halbe Breite, `RoadMarkings.Style`, Strecke bis zur Wartelinie am Anfang und Ende |
| `road`, auf Kreuzungen und Höfen | Richtung der Ausbesserungen | wie oben | halbe Breite 0 |
| `road`, Band über Kreuzungen | wie auf Straßen | wie oben | wie auf Straßen, zuletzt 1 je Seite mit Einmündung |
| `stonework` | quer, längs über das Bauteil | `RoadsideMesher.Stone` / 10, Zufall, Alter | – |
| `ironwork` | Meter ab der Mitte | `Ironwork.Kind` / 10, Zufall | – |

- **Neuer Gehwegbelag:** Eintrag in `StreetCharacter.Walk` und `RoadSurfaces.WALKS`, Material in `WorldMaterials.walks`.
- **Neues Bordsteinteil:** Eintrag am Ende von `RoadsideMesher.Stone`, Zweig in `stonework.gdshader`.

## Bäche

`StreamBuilder` (Import) gibt jedem Bach ein stetes Gefälle, rückt ihn von Wegen ab und gräbt sein Bett
ins Gelände; die Punkte des `LinearFeature` liegen danach auf dem Wasserspiegel. `StreamMesher` baut
daraus je Kachel `StreamSurfaces`: Wasser, Ufer, Steine und Rohrmündungen. Das Ufer liegt über dem
groben Gelände und zählt in `GroundLevel`, `GroundDetail` und Kollision zum Boden. Kiesgrund, Tiefe
und Schaum rechnet `water.gdshader` aus der Lage quer zum Ufer und dem Gefälle.

## Gebäude

OpenStreetMap liefert Grundriss, Art und Geschosse. Alles Übrige leitet `BuildingStyle` daraus ab,
und zwar unveränderlich je Gebäude.

| Teil | Aufgabe |
|---|---|
| `DwellingStyle` | Bauzeit eines Wohnhauses: alt rund um die Kirche, neu am Ortsrand; Baustoffe, Farben, Läden, Fachwerk |
| `BuildingModel` | Planung ohne Geometrie: Wände, Öffnungen, Gauben, Schornsteine, Turm |
| `RoofOutline` | Grundriss, wie ihn das Dach sieht: ohne Strebepfeiler, mit erkannter Apsis, die Traufe gerade über kleine Rücksprünge |
| `RoofPlan`, `RoofSplitter` | Zerlegt den Grundriss in Flügel (`RoofWing`) mit First und legt die Dachflächen (`RoofPiece`) darüber |
| `OpeningPlanner`, `RoofDetailPlanner` | Verteilen Fenster, Türen und Tore sowie Dachaufbauten |
| `BuildingMesher` | Grundkörper für alle Entfernungen |
| `BuildingDetailMesher`, `TimberFrame` | Gewände, Stufen, Vordächer, Rinnen und Fachwerk in der Nähe |
| `BuildingKit`, `BuildingFittings` | Vorgefertigte Läden, Geländer, Firstziegel, Schüsseln und ihre Plätze |
| `PartCanvas`, `PartBatches` | Oberflächen je Material und Exemplarlisten; auch für Grundstücke |
| `opening.gdshader`, `room.gdshaderinc` | Fenster, Türen und Tore auf einem Rechteck, dahinter ein Zimmer ohne Geometrie |

- **Neue Bauzeit:** Eintrag in `BuildingStyle.Era`, Zweig in `DwellingStyle`.
- **Neues Fassadenteil:** Eintrag in `BuildingKit.Part`, Form in `_shape()`, Platz in `BuildingFittings`.

## Grundstücke und Autos

| Teil | Aufgabe |
|---|---|
| `PlotPlanner` | Teilt Bauland in Grundstücke; beide Nachbarn berechnen dieselbe Grenze |
| `PlotDesigner`, `FencePlanner` | Zufahrt, Wege, Terrasse, Beete, Geräte und Einfriedung; der Zufall hängt nur vom Haus ab |
| `PlotKit` | Vorgefertigte Heckenstücke, Zaunfelder, Pfosten und Gartengeräte |
| `PlotLayer` | Setzt die Teile als Exemplare; nur Mauern, Tore und Pflaster entstehen je Kachel |
| `CarPlacer`, `CarLibrary` | Parkende Autos auf Zufahrten, Stellplätzen und am Straßenrand, vier Bauformen |

- **Neues Gartengerät:** Eintrag in `Plot.Thing`, Zweig in `GardenMesher`, Platz in `PlotDesigner`.
- **Neue Zaunart:** Eintrag in `Plot.Fence`, Feld in `FencePanels`, Zweig in `FenceMesher`.

## Höfe und Parkplätze

Der Import plant alle befestigten Flächen abseits der Straßen, zur Laufzeit werden sie nur gezeichnet.

| Teil | Aufgabe |
|---|---|
| `YardPlanner` (Import) | Schneidet Parkplätze, Betriebshöfe und Vorplätze genau am Straßenrand zu und benennt jede Kante: frei, Naht, Straße, Wand |
| `BayPlanner`, `YardDesigner` (Import) | Stellplätze entlang der Fahrgassen, Lagergut, Zäune, Laternen und Bäume je Art des Hofs |
| `YardLeveler` (Import) | Ebnet das Gelände ein; auf dem Hof höchstens 7,5 % Neigung, daneben eine Böschung. Sportplätze liegen in einer Ebene |
| `YardData`, `BayRow` | Gespeichertes Ergebnis |
| `YardDeck` | Höhe der Decke; gleicht sich auf 4,5 m an Fahrbahn oder Gehweg an. `GroundLevel` hält eine je Kachel |
| `YardLayer`, `YardMesher` | Decke, Markierung, Bordstein und Böschung; ist sie für Erde zu steil, zeigt `terrain.gdshader` dort eine Stützmauer |
| `YardDetailLayer`, `YardKit` | Zäune und vorgefertigtes Lagergut in der Nähe |

Das Höhenmodell zeigt große Hallen als Hügel. `ElevationModel.remove_halls()` entfernt sie, bevor die
Straßen ihre Höhe bekommen; sonst kletterten Zufahrten bis auf Dachhöhe.

- **Neues Lagergut:** Eintrag in `YardData.Goods`, Form in `GoodsMesher`, Hindernis in
  `YardDetailLayer`, Größe und Auswahl in `YardDesigner`; danach die Welt neu importieren.

## Gegenstände, Sportplätze und Läden

| Teil | Aufgabe |
|---|---|
| `FixturePlanner` (Import) | Übernimmt einzelne Gegenstände aus der Karte und richtet Spielplätze ein |
| `GravePlanner` (Import) | Grabreihen zwischen den Wegen eines Friedhofs, Hecke und Bäume |
| `SportsPlanner` (Import) | Belag, Spielfelder, Tore, Netze und Flutlicht je Sportart |
| `TradePlanner` (Import) | Ordnet Läden und Betriebe einem Gebäude zu; auf dem Schild steht nur die Branche |
| `Fixture` | Arten, Hindernisse und Lage; in `WorldData` stehen nur Ort, Drehung und Art |
| `FixtureKit`, `FixtureLayer` | Vier Ausführungen je Art als vorgefertigte Teile |
| `StreetThings`, `PlayThings`, `GraveMesher` | Bauen die Formen mit den Werkzeugen aus `ThingMesher` |
| `CourtMesher`, `court.gdshader` | Linien der Spielfelder als dünne Fläche über Rasen oder Belag |
| `TradeSign` | Ladenschild und Markisen; Schaufenster setzt `OpeningPlanner` |

- **Neuer Gegenstand:** Eintrag in `Fixture.Kind`, Hindernis in `Fixture.OBSTACLES`, Form in einem der
  Mesher, Zuordnung in `FixturePlanner`; danach die Welt neu importieren.
- **Neue Branche:** Eintrag in `TradePlanner`. Echte Firmennamen werden nicht übernommen.

## Bewuchs und Boden

| Teil | Aufgabe |
|---|---|
| `SprigPlan`, `HerbPlan` | Setzen Zweige und Kräuter aus Blättern, Nadeln, Halmen und Blüten zusammen; `sprig.glsl` malt sie |
| `TreeSpecies`, `TreeSkeleton` | Merkmale einer Art und das daraus gewachsene Astwerk |
| `TreeMeshBuilder` | Ganze und vereinfachte Pflanze aus demselben Astwerk |
| `TreeImageBaker` | Fotografiert jede Pflanze aus 16 Richtungen für die Ferne |
| `TreeLayer`, `CanopyLayer` | Ganze Pflanzen um die Kamera, vereinfachte und Bilder je Kachel, Kronendach am Horizont |
| `NearInstances` | Zeichnet die Exemplare einer Kachel nur im Umkreis der Kamera; auch für Heckenzweige |
| `GroundDetail` | Raster von 0,5 m um die Kamera: offen, Bankett oder befestigt, dazu die Höhe über dem Gelände |
| `GrassField` | Zwei Ringe aus Büscheln; der Shader wählt die Pflanze nach Bodenart und Jahreszeit |
| `ground_tone.gdshaderinc` | Farbflecken, die Gelände und Gras gemeinsam benutzen |

- **Neue Baumart:** Eintrag in `TreeSpecies.Id` und `of()`, Zweig in `SprigPlan`.
- **Neue Bodenpflanze:** Eintrag in `HerbPlan.Kind` und Auswahl in `grass.gdshader`.
- **Freigestellte Bilder** behalten in jeder Mipstufe ihre Deckung (`coverage.glsl`). Shader schneiden
  deshalb überall beim selben Wert `TextureForge.CUTOUT_THRESHOLD` ab.
- **Reichweiten** stehen in den Grafikprofilen (`tree_detail`, `grass_distance`, `grass_spacing`).

## Felder

| Teil | Aufgabe |
|---|---|
| `FieldPlanner` (Import) | Teilt Ackerland zwischen Straßen, Wegen und Bächen in Schläge mit Reihenrichtung und Vorgewende |
| `FieldCode` | Zwei Byte je Rasterpunkt: Reihenrichtung, Frucht und Variante |
| `CropCalendar` | Wuchshöhe, Deckung, Farbe und Pflanze jeder Frucht über das Jahr, von der Saat bis zur Stoppel |
| `CropTable` | Derselbe Kalender für den aktuellen Tag als Textur; Gelände, Bodenpflanzen und Horizont lesen sie |
| `fields.gdshaderinc` | Findet Schlag, Reihe und Fahrgasse zu einer Stelle |

Nahe Halme zeichnet `GrassField`. Dahinter hebt der Geländeshader den Boden auf Bestandshöhe an,
aber nur, wo ringsum Acker liegt (`COLOR.b`); sonst stünde ein Wall an der Straße.

- **Neue Frucht:** Eintrag in `CropCalendar.Crop` (höchstens sieben), Stadien im Kalender, Anteil in
  `FieldPlanner`, bei Bedarf Pflanze in `CropPlan`; danach die Welt neu importieren.

## Bus

`BusSpec` beschreibt einen Bus vollständig: Maße, Achsen, Türen, Massen, Antrieb, Farben.
Physik, Modell, Sitzplan und Menü lesen nur daraus. **Neuer Bus:** Funktion in `bus_spec.gd`,
Eintrag in `Id`, `KEYS` und `all()`.

| Teil | Aufgabe |
|---|---|
| `Bus` | Fasst Wagenteile, Antrieb, Lenkung und Ausrüstung zusammen |
| `BusSection`, `BusWheel` | Wagenteil als Starrkörper, Räder als Strahlen mit Federung und Reifenkräften |
| `BusControls` | Bedienwünsche; Tastatur, Test und Autopilot schreiben sie gleichberechtigt |
| `BusEquipment` | Türen, Blinker, Licht, Absenkung samt Verriegelungen |
| `BusModel` | Sichtbares Modell; `draft()` rechnet auf einem Arbeitsthread, `create()` baut die Knoten |
| `BusDrive` | Ablauf in der Welt: Platzierung, Kollision, Kamera, Anzeigen, Pause |

Längsmaße heißen `station` und zählen in Metern ab der vorderen Stoßstange nach hinten.
`SeatPlan` liefert die Sitzplätze auch für spätere Fahrgäste.

Das Modell entsteht aus Formeln, nicht aus gespeicherten Meshes:

| Teil | Aufgabe |
|---|---|
| `BodyShape`, `BodyPanel` | Außenhaut als Funktion von Umfang `u` und Höhe `y`; Seiten, Front und Heck teilen sie |
| `BodyPlan` | Ausschnitte eines Wagenteils: Fenster, Türen, Radläufe, Anzeigen |
| `ReliefMesher` | Setzt Platten, Leisten, Wülste und Drehkörper auf die gewölbte Haut |
| `FrontMesher`, `RearMesher`, `SideMesher`, `RoofMesher` | Leuchten, Stoßfänger, Klappen, Zierleisten, Dachhauben |
| `InteriorMesher`, `InteriorFittings`, `CoachInterior` | Verkleidung, Böden, Stangen, Schilder, Entwerter, Treppen |
| `src/vehicle/cab` | Fahrerplatz: Armaturenbrett, Schalter, Lenkrad, Fahrersitz, Kasse. `CabKit` hält die Maße |
| `SymbolSheet`, `SymbolPainter` | Alle Schaltersymbole und Piktogramme, einmal gezeichnet, von allen Bussen geteilt |
| `SurfaceKit` | Freie glatte Flächen aus einem Punktraster, Kurven und weiche Körper |
| `PartSet` | Sammelt Flächen je Material; daraus werden die Meshes |

Kontrollleuchten der Schalter heißen `BusMaterials.Pilot`; `BusLights` schaltet sie nach dem
Zustand des Busses. Jedes Dreieck muss zu seiner Normalen gewickelt sein – `MeshCheck` prüft das in
`test_shapes.gd` und `test_bus.gd` für alle Bauteile.

## Zeit und Wetter

`Atmosphere` führt die Spielzeit und mischt beim Wetterwechsel zwei `Weather`-Zustände.
`publish()` schreibt das Ergebnis in globale Shaderwerte, die alle Oberflächen lesen:

| Shaderwert | Inhalt |
|---|---|
| `ground_weather` | Nässe, Pfützen, Schnee, Schnee auf der Fahrbahn |
| `falling_weather` | Aktueller Niederschlag |
| `season_state` | Laub, Färbung, Winterruhe, Frühlingsgrün |
| `town_lights` | Laternen, erleuchtete Fenster, Uhrzeit |

| Teil | Aufgabe |
|---|---|
| `SolarPosition` | Sonne, Mond und Sternhimmel über Ochtendung |
| `GroundCondition` | Durchnässen, Trocknen, Verschneien; liefert die Haftung |
| `Scattering` | Lichtstreuung der Luft samt Nachleuchten der Hochatmosphäre, in GDScript und Shader mit gleicher Formel |
| `CloudField` | Wolkenrauschen; die Sonne verdunkelt sich, wenn im Bild eine Wolke davorsteht |
| `CloudShadows` | Karte des Lichts, das die Wolken durchlassen; wandert mit ihnen über die Landschaft |
| `EnvironmentRig` | Überträgt alles auf Sonne, Himmel, Nebel, Farbabgleich und Belichtung |
| `Precipitation` | Regen und Schnee um die Kamera, ausgespart unter Dächern (`add_shelter`) |
| `LampLights` | Verteilt wenige echte Lichter auf die nächsten Laternen |
| `WiperDrive` | Wischerstellung und Regensensor |

- **Neue Oberfläche im Freien:** `surface.gdshaderinc` einbinden oder `MaterialLibrary.create_weathered()`
  benutzen, sonst bleibt sie bei Regen trocken.
- **Wolkenschatten:** Die Sonne der Szene ist so weit gedämpft, wie es am Ort der Kamera nötig ist.
  Jeder Shader im Freien multipliziert seine Farbe mit `cloud_light(ort, einfall)` aus
  `cloud_light.gdshaderinc` und gleicht damit den Unterschied zu seinem eigenen Ort aus. Die Karte
  wird nur neu gezeichnet, wenn Sonnenstand oder Bewölkung sich ändern.
- **Belichtung:** richtet sich nach Sonne und Himmelslicht, halb am Ort der Kamera, halb im Mittel der
  Umgebung – sonst überstrahlen besonnte Flächen, sobald der Bus im Wolkenschatten steht. Trübes
  Wetter wird fast ganz ausgeglichen, die Nacht nur zum Teil. `_COLOR_ADAPTATION` nimmt dem warmen
  Abend- und dem blauen Schattenlicht einen Teil der Farbe, wie es das Auge tut.
- **Dämmerung:** Zwischen Sonnenuntergang und Nacht fällt das Tageslicht auf ein Tausendstel, das Auge
  merkt davon wenig. `_twilight_gain_for()` verstärkt deshalb Sonne und Himmel, nicht die Belichtung;
  Laternen und Scheinwerfer wirken dadurch erst, wenn es wirklich dunkel wird.
- **Neues Wetter:** Eintrag in `Weather.Kind`, `NAMES` und `create()`.

## Eingabe

`InputActions` nennt alle Aktionen mit Standardbelegung, `Bindings` überträgt die gespeicherte
Belegung in Godots `InputMap`. Stufenlose Aktionen gibt es dort dreifach: gesamt, nur Tasten
(`.digital`) und nur Achsen (`.axis`). `AxisFilter` rechnet daraus Totzone, Kennlinie und Glättung,
`ControlTuning` stellt ihn nach den Einstellungen ein. Die Vorschau im Menü benutzt denselben Filter.

- **Neue Aktion:** Konstante und Zeile in `input_actions.gd`; Menü, Speichern und Hilfe folgen von selbst.
- **Aktion auslösen:** immer über `InputActions.is_triggered()`. Achsen melden laufend Werte und
  würden mit `event.is_action_pressed()` mehrfach zählen.

## Regeln

- **Typisierung:** Fehlende Typen und unsichere Zugriffe sind Compilerfehler (`project.godot`).
- **Keine fremden Assets:** `tests/unit/test_project.gd` schlägt bei Modell-, Bild-, Klang-
  und Schriftdateien sowie Plugins fehl.
- **Einheiten:** 1 Einheit = 1 Meter. Norden ist -Z, Osten ist +X.
- **UVs in Metern:** Die Materialien rechnen selbst auf die Kachelgröße um.
- **Neue Einstellung:** Schlüssel und Definition in `setting_keys.gd` ergänzen.
- **Neue Oberfläche:** Programm in `src/rendering/forge/surfaces` schreiben (Farbe, Höhe in Metern,
  Rauheit) und Rezept in `surface_recipes.gd` ergänzen. Normalen, Verdeckung und Mipmaps
  berechnet die Forge. Der Zwischenspeicher erkennt geänderte Shader und Rezepte selbst.
- **Eingebundene Shaderdatei (`.glslinc`) geändert:** `.godot/imported/*.glsl-*` löschen und neu
  importieren. Godot bemerkt die Änderung nicht; `test_project.gd` weist darauf hin.

## Entscheidungen

| Thema | Wahl | Grund |
|---|---|---|
| Renderer | Forward+ | Viele Lichtquellen, SSAO, SSR, SDFGI, volumetrischer Nebel |
| Tonwertkurve | AgX | Helle, gesättigte Farben (Lack, Scheinwerfer) kippen nicht ins Grelle |
| Kantenglättung | MSAA, kein TAA | TAA zieht bei Fahrt Schlieren |
| Physik | Jolt, 120 Hz, Interpolation | Stabile Federung; Darstellung bleibt bei jeder Bildrate flüssig |
| Dämpfung | global 0 | Fahrwiderstände berechnet das Fahrzeugmodell |
| Räder | eigene Strahlen statt `VehicleBody3D` | Zwillingsreifen, gelenkte Hinterachsen und Gelenkzüge brauchen eigene Reifenkräfte |
| Kollision | eigener Streamer, 90 m um den Bus, ein Teilstück je Bild | Einfügen ganzer Kacheln kostete bis zu 20 ms |
| Spiegel | zweite Kamera vom gespiegelten Auge, ein Spiegel je Bild | Echtes Spiegelbild, Kosten auf mehrere Bilder verteilt |
| Lenkeinschlag | bei Gelenkzügen begrenzt | Sonst erreicht das Gelenk seinen Anschlag |
| Ursprung | fest, kein Verschieben | Die Welt misst wenige Kilometer; dort reicht einfache Genauigkeit |
| Texturen | Compute-Shader auf eigenem Rendergerät, komprimiert auf Platte zwischengespeichert | Feine Muster in 1024² je Oberfläche in Millisekunden statt Sekunden; ohne GPU einfarbiger Ersatz |
| Grundstücke | vorgefertigte Teile statt eigener Geometrie | 135 000 statt 1,3 Millionen Eckpunkte je Kachel, ein Sechstel der Bauzeit |
| Vorgefertigte Teile | Eckpunkte aus einer Datentextur statt eines Meshes je Teil | 2030 statt 3590 Zeichenaufrufe in der Ortsmitte |
| Streaming | 6 Threads beim Laden, 2 während der Fahrt | Mehr bremsen sich über gemeinsame Objekte aus und halten den Hauptthread auf |
| Interpolation | für alle Kacheln aus | Sonst liest Godot jedes neue `MultiMesh` von der Grafikkarte zurück; das kostete 4 ms je Kachel |
| Bewuchs | `MultiMesh`, ganze Pflanze, vereinfachte und Bild, in der Ferne Kronendach | Zehntausende Bäume bei wenigen Zeichenaufrufen |
| Stufenwechsel | Pixelraster statt Halbtransparenz | Kein Aufblitzen, keine Sortierung; beide Stufen ergänzen sich genau |
| Schatten der nahen Bäume | von der vereinfachten Stufe | Kaum sichtbarer Unterschied, halbe Kosten |
| Himmel | eigener Shader statt `PhysicalSkyMaterial` | Wolken, Mond, Sterne und eine kräftige Sonnenscheibe |
| Bodenzustand | ein Wert für die ganze Welt | Das Gebiet ist klein; Haftung und Bild stimmen immer überein |
| Scheinwerfer | ein Kegel mit Lichtverteilung, am Tag gedimmt | Spart eine Schattenkarte; die Nacht ist im Bild stark aufgehellt |
| Kontaktschatten | aus | Erzeugten schwarze Punkte auf Gras |
| Vielecke | `Polygons` statt `Geometry2D` | Kilometer vom Ursprung entfernt reicht einfache Genauigkeit für kleine Stücke nicht; Decken bekamen Löcher |
| Eckpunktfarben | `linear_color()` statt `pow()` | Kantenglättung rechnet über Dreiecke hinaus; negative Farben ergaben riesige Leuchtflecken |
| LOD | `MeshLodBuilder` | Godot erzeugt LODs sonst nur für importierte Dateien |

## Bekannte Grenzen

- Die Mondbahn ist nicht geneigt; der Mond steht bis zu 5° neben seinem wahren Ort.
- Der Autopilot holt vor engen Kurven nicht aus. An zwei schmalen Abzweigungen (Kirchstraße in
  Bassenheim, Stichstraße an der Langenbergstraße) kommt er deshalb nicht durch.
- Bei (2404, -820) und (1905, -988) knickt die Fahrbahn spürbar ab, an der ersten Stelle von
  10 auf 3 % Steigung.
- Fassaden, Gärten und Laternen sind plausibel erzeugt, nicht nach Fotos: OpenStreetMap
  enthält Grundrisse, aber kaum Angaben zum Aussehen.
