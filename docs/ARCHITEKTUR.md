# Architektur

## Verzeichnisse

| Pfad | Inhalt |
|---|---|
| `config/graphics` | Grafikprofile als bearbeitbare Ressourcen |
| `src/app` | Programmstart, Kommandozeile |
| `src/core` | Dienste ohne Spielbezug: Einstellungen, Laden, Hintergrundaufträge, Eingabe, Protokoll |
| `src/atmosphere` | Sonnenstand, Jahreszeit, Wetter, Bodenzustand; kennt keine Darstellung |
| `src/rendering` | Grafikprofile, Umgebung, Himmel, Niederschlag, Materialien |
| `src/audio` | Mischpult, Klangvorrat und Sprachausgabe, in `synth` die Rezepte aller Klänge |
| `src/world` | Spielwelt: Daten, Gelände, Straßen, Gebäude, Bewuchs, Ausstattung, Wasser |
| `src/world/streaming` | Laden und Entladen der Kacheln, vorgefertigte Teile |
| `src/world/interiors` | Begehbare Räume der Geschäfte; `designs` richtet sie ein, `furniture` baut die Möbel |
| `src/world/collision` | Kollision der Umgebung, aus denselben Flächen wie das Bild |
| `src/world/surroundings` | Umland jenseits des Spielgebiets bis zum Horizont |
| `src/world/ambience` | Klang der Landschaft: Wetter, Tiere, Glocken, Bäche, Autobahn |
| `src/vehicle/sound` | Klang des Busses |
| `src/vehicle` | Bus: Daten, Fahrphysik, Modell, Bordausrüstung, Kamera |
| `src/people` | Menschen: Körper, Kleidung, Skelett und Bewegungen; kennt weder Bus noch Linie |
| `src/gameplay` | Auswahl und Ablauf einer Fahrt |
| `src/gameplay/walking` | Der Fahrer zu Fuß: Körper, Figur, Kamera, Anzeige, Aus- und Einsteigen |
| `src/gameplay/line` | Linien, Haltestellen und Fahrplan |
| `src/gameplay/service` | Dienst auf einer Linie: Fortschritt, Fahrgastaufkommen, Bewertung |
| `src/gameplay/passengers` | Ein- und Ausstieg, Plätze im Bus, Wartende an der Haltestelle |
| `src/gameplay/voices` | Haltestellenansagen, Gespräche und Schritte der Fahrgäste |
| `src/menu` | Hauptmenü mit Betriebshof, je Auswahl eine Seite in `pages` |
| `src/ui` | Oberfläche: `hud`, `map`, `report`, `settings`, gemeinsame Bausteine in `widgets` |
| `src/debug` | Leistungsanzeige, Benchmark, Prüfansichten, Autopilot, Linienfahrer, Render-Prüfstand |
| `tools/world_import` | Erzeugt `data/world` aus OpenStreetMap und Höhenmodell, das Umland in `surroundings` |
| `tests` | Testgerüst, `unit`, `integration`, `driving` und `rendering` |

`core` und `rendering` dürfen von `vehicle`, `people`, `gameplay` und `menu` nichts wissen.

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

Der Import läuft einmalig außerhalb des Spiels und dauert rund zehn Minuten. Gleiche Quelldaten ergeben
immer dieselbe Welt. `import_world.gd` geht so vor:

| Schritt | Ergebnis |
|---|---|
| `_clean_elevation` | Höhenmodell ohne Hallen, Hausdächer und Baumkronen |
| `_build_roads` | Gebäude, Läden und Betriebe, Straßen und Kreuzungen |
| `_shape_land` | Gelände, angepasst an Straßen, Höfe und Gewässer, dazu die Äcker |
| `_place_things` | Gegenstände, Schilder, Sperren und Haltestellen |
| Speichern | `ochtendung_bassenheim.res` (`WorldData`), daraus `lines.res`, `map.res` und `surroundings.res` |

`GroundBuilder` hält Bodenarten und Höhen im Raster von 4 m. Nur der sichtbare Teil eines Wegs formt das
Gelände, nicht das Stück unter der Straße. Schmale Waldstreifen gelten als Gebüsch (`Ground.SCRUB`), sonst
läge Laub auf jeder Böschung im Ort.

Zur Laufzeit ordnet `WorldIndex` alles Kacheln von 256 m zu, und `WorldStreamer` lädt je
`TileLayer` die Kacheln im Umkreis der Kamera:

- `build(tile)` läuft auf einem Arbeitsthread und darf Weltdaten nur lesen.
- `instantiate(data)` läuft im Hauptthread und erzeugt nur Knoten.
- `replaces` blendet die gröbere Ebene aus, sobald die feinere geladen ist.
- `MergedLayer` fasst ferne Kacheln zu größeren Stücken zusammen (`span`). Steht über einer davon schon die
  feinere Ebene, klappt der Shader ihre Dreiecke zusammen (`merged.gdshaderinc`).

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
| Straßen weiten sich allmählich auf, Kreuzungen sind quer zur Hauptstraße eben, Unterführungen lang genug | `test_road_network.gd` |
| Brücken verlaufen gestreckt, Einmündungen beginnen eben, Fahrbahnen nebeneinander haben keine Wellen, Kuppen sind ausgerundet | `test_road_heights.gd` |
| Straßen halten Abstand zu Häusern und Ufern, Zäune und Mauern lassen sie frei | `test_road_space.gd` |
| Der Bus wird auf seiner eigenen Straße abgesetzt, auch unter einer Brücke | `test_bus_placement.gd` |
| Ein 12-m-Bus fährt jede Linie ganz ab und bleibt mit allen Rädern auf der Fahrbahn | `test_lanes.gd` |
| Haltestellen liegen am rechten Bordstein, Fahrpläne sind realistisch | `test_lines.gd` |
| Auf jedem Linienweg ist Platz für einen Bus | `test_line_ways.gd` |
| Jeder Sitz ist erreichbar, Füße rutschen beim Gehen nicht, Wartende stehen auf dem Warteplatz | `test_people.gd` |
| Grundstücke überlappen nicht, Zufahrten bleiben frei, Linienwege sind lückenlos, kein Auto parkt darauf | `test_plots.gd` |
| Straßenseiten haben Fenster, Öffnungen überschneiden sich nicht, Läden haben Platz | `test_facades.gd` |
| Jeder Acker trägt eine Frucht, Blüte und Ernte fallen in die richtige Jahreszeit | `test_fields.gd` |
| Höfe lassen Straßen und Wohnhäuser frei, schließen ohne Stufe an und bleiben befahrbar flach | `test_yards.gd` |
| Bäche fließen bergab, liegen offen im Bett und unter jeder Straße hindurch | `test_streams.gd` |
| Teiche stehen voll Wasser zwischen ihren Ufern und nicht hinter hohen Dämmen, Klärbecken auf ebenem Boden | `test_basins.gd` |
| Jede Straße aus dem Spielgebiet hinaus ist gesperrt, keine Linie trifft auf eine Sperre | `test_border.gd` |
| Das Umland schließt lückenlos an und ragt nirgends hinein | `test_surroundings.gd` |
| Schutzplanken laufen im Mittelstreifen durch und lassen jede Fahrbahn frei | `test_guard_rail.gd` |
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
nur wenige Aufrufe je Material, gleich wie viele verschiedene Teile in ihr stehen.

- `PartCorners` packt die Eckpunkte, `parts.gdshaderinc` liest sie. Große Teile werden in gleich große
  Stücke zerlegt, damit kleine nicht deren Eckenzahl mitschleppen.
- `PartAtlas.Role`: `SOLID` wirft Schatten, `FLAT` nicht, `FINE` erscheint nur bis 90 m.
- Jedes Teil gibt es genau und schlicht. Die schlichte Form entsteht aus denselben Bauanweisungen, nur nimmt
  sie statt eines `SurfaceBuilder` ein `CoarseBuilder` entgegen; er lässt weg, was ab 90 m unter einem
  Bildpunkt bliebe. `PartSorter` verteilt beide auf Zeichenaufrufe.
- **Shader für Teile:** `parts.gdshaderinc` einbinden und `TAKE_PART` als erste Anweisung in `vertex()`.
  Ohne `FROM_PARTS` ändert das nichts; die Fassung mit dieser Weiche erzeugt `ShaderVariant`.

### Sparsam zeichnen

In den Orten bremst die Zahl der Zeichenaufrufe, im Wald die Zahl der Bildpunkte. Jede Oberfläche kostet
zwei Aufrufe im Bild und einen je Schattenkarte und Spiegel. Deshalb gilt:

- `TileMesh` trennt die Oberflächen einer Kachel: Was flach liegt, wirft keinen Schatten; Feinheiten
  erscheinen nur bis 60 m. `DetailCanvas` teilt Bauteile an Fassaden ebenso auf.
- `TreePatch` zeichnet Bild, Spiegel und Schatten vereinfachter Bäume getrennt, jedes bis in seine eigene
  Entfernung.
- Nichts im Freien darf sich mit `TIME` bewegen. Godot hielte es für ständig bewegt und zeichnete die
  Schatten aller Lampen daneben in jedem Bild neu. Der Wind hat deshalb eine eigene Uhr im Shaderwert
  `wind`.
- Bei Mondlicht genügt eine kleinere Schattenkarte (`Graphics.set_moonlit()`).
- Anzeigen stehen in `DrawLayer` und zeichnen sich nur neu, wenn sich ihr Inhalt ändert.

`RenderLayers` trennt, was welche Ansicht zeigt:

| Ebene | Inhalt |
|---|---|
| `WORLD` | Alles ohne besondere Zuordnung |
| `INTERIOR`, `CAB` | Innenraum mit Fahrgästen; Umgebung des Fahrerplatzes, die im Außenspiegel immer zu sehen ist |
| `DETAIL` | Feinheiten, die in keinem Spiegel auffallen |
| `SUN`, `MIRROR` | Sonne des Hauptbilds; für die Spiegel eine zweite mit halb so vielen Schattenkarten und eine lichte Wiese |
| `DISTANT_SHADOW` | Schatten schlichter Formen, zusammengefasst für ganze Kacheln; Lampen lassen sie aus |

Muss ein Shader wissen, wofür gerade gezeichnet wird (Bild, Spiegel oder Schatten), hilft `views.gdshaderinc`.

### Regeln für Arbeitsthreads

Godot sperrt ein Objekt bei jedem Aufruf kurz. Rufen vier Threads Methoden desselben Objekts auf, wird
jeder etwa viermal langsamer, und auch der Hauptthread wartet. In oft durchlaufenen Schleifen gilt:

- Zahlenfelder vorher in lokale Variablen holen, dann nur noch darin lesen.
- Schreiben mehrere Threads in dasselbe Zahlenfeld, darf es seinen Speicher mit keinem anderen teilen.
  `duplicate()` kopiert erst beim ersten Schreiben; geschieht das in den Threads, gehen Werte verloren.
  Deshalb vorher im Hauptthread einmal hineinschreiben, wie in `FieldPlanner.divide()`.
- Hilfsfunktionen als `static func` schreiben.
- Weltdaten über `WorldData.local()` lesen; das gibt jedem Thread sein eigenes Objekt.
- Keine Dateien mit `load()` in Aufträgen laden; Godot lässt dabei Ladeaufträge zurück.
- Gemeinsame statische Felder schon beim Laden der Klasse füllen (`static var _all = _create_all()`) oder
  mit einem `Mutex` schützen. Füllen zwei Threads dieselbe Liste beim ersten Zugriff, stürzt Godot ab.

**Texturfelder** (`Texture2DArray`) nie anlegen und gleich wieder verwerfen. Godot 4.8 merkt sich beim
Hochladen nur die letzte Ebene. Die Aufträge der übrigen zeigen dann auf ein gelöschtes Bild, und der
Grafiktreiber stürzt ab, allerdings nur bei etwa jedem zwölften Ladevorgang. `test_project` sucht im
Quelltext nach solchen Stellen.

### Speicher freigeben

Ein `RefCounted` verschwindet, sobald niemand mehr darauf verweist. Zeigen zwei Objekte aufeinander, bleiben
beide für immer. Ein einziger solcher Ring um `WorldIndex` hielt nach jeder Fahrt die ganze Welt fest,
rund 120 MB. Deshalb gilt:

- Rückverweise schwach halten wie `PlotIndex` auf `WorldIndex` oder beim Abbau lösen wie `CabinMap`.
- Ein Lambda, das `self` benutzt, hält `self` fest. In Feldern von Datenobjekten stehen deshalb Methoden,
  etwa `TileCache.new(_create_level, …)`.
- Statische Felder nur für Vorräte, die jede Fahrt braucht und die nicht wachsen: Texturen, Bäume, Autos.

`test_line_play` prüft nach der Rückkehr ins Hauptmenü, dass von der Welt nichts übrig ist.

## Straßen

Beim Import, in dieser Reihenfolge:

| Teil | Aufgabe |
|---|---|
| `RoadNetworkBuilder`, `RoadCurve`, `RoadAttributes` | Abschnitte zwischen Knoten mit weichen Kurven; Breite, Fahrstreifen, Pfeile und Tempolimit aus den OSM-Angaben |
| `ShoreTrimmer` | Lässt Stichwege vor dem Ufer enden, statt im See |
| `UnderpassOpener` | Baut kurze Unterführungen offen: Die obere Straße erhält eine Brücke, bei schräger Lage eine längere |
| `RoadProfile` | Höhenverlauf aller Straßen, siehe unten |
| `RoadFitter`, `RoadCenterer` | Rückt Straßen in die Mitte zwischen den Häusern; Ortslage, Tempolimit, Fahrbahnbreite und Gehwege je nach Bebauung. Auf Buslinien bleibt eine Straße nur an der Engstelle selbst schmal (`RoadSegment.extra_width`) |
| `JunctionBuilder`, `CornerFitter` | Kreuzungen, scharfe Knicke und Wendeplätze mit Kreisbögen; kürzt die Straßen passend. Wo Buslinien abbiegen, werden die Bögen so weit, wie es die Häuser zulassen |
| `TaperPlanner` | Weitet die Fahrbahn allmählich auf, etwa vor einem Abbiegestreifen. Auffahrten, die in OpenStreetMap bis zur Achse der Autobahn reichen, enden am äußeren Fahrstreifen |
| `JunctionShaper`, `JunctionRelief`, `TriangleNet` | Form der Kreuzungsflächen: Die Hauptstraße läuft ruhig hindurch, die übrigen schließen weich an |
| `PathTrimmer`, `PavementIndex` | Lässt Wege genau am Gehweg oder Fahrbahnrand münden |
| `RoadGrader` | Dämme und Einschnitte im Gelände entlang der Straßen |
| `RoadsideIndex` | Sucht Masten, Bäumen und Schildern einen Platz neben allen Fahrbahnen; auch Zäune und Mauern weichen aus |
| `StopCollector`, `StopPlacer` | Haltestellen und Linienwege; rückt Halte aus Kreuzungen heraus auf ein Stück, an dem ein Bus Platz hat und hinter dem Bord kein Haus steht; kennt OSM nur einen Mast für beide Richtungen, kommt gegenüber einer hinzu |
| `LineBuilder`, `RouteTracer` | Linienwege, Haltepunkte und Fahrplan (siehe Linienbetrieb) |
| `SweepClearer` | Rückt Schilder, Laternen und Bänke aus dem Bereich, über den die Busse in Kurven schwenken |
| `HouseShifter` | Rückt Häuser zurück, deren Ecken in engen Gassen auf der Fahrbahn stünden |
| `MapBuilder` | Vereinfachte Karte für Hauptmenü und Fahranzeige |

`RoadSegment.rank()` ordnet Straßen nach ihrer Klasse. An jeder Kreuzung entscheidet dieser Rang, wer
durchläuft und wer sich in Höhe, Rand und Markierung anpasst; bei Gleichstand die breitere Straße.

### Höhenverlauf

`RoadProfile` rechnet auf Stützpunkten im Abstand von etwa 3 m. Erst glättet es das Gelände, dann gleichen
sich diese Teile reihum an, bis alle zufrieden sind:

| Teil | Regel |
|---|---|
| `BridgeSpans` | Brücken verlaufen gestreckt von Widerlager zu Widerlager |
| `_part` | Unter Brücken bleiben 5 m lichte Höhe, über Wegen etwas weniger; die unwichtigere Straße weicht weiter aus |
| `GradientLimiter` | Größte Steigung je Straßenklasse |
| `RoadEntries` | Die durchgehende Straße gibt an einer Kreuzung die Höhe vor. Die einmündende bleibt neben ihr eben, dahinter wächst ihre Steigung allmählich, auch über Gabelungen hinweg |
| `RoadNeighbors` | Fahrbahnen dicht nebeneinander liegen gleich hoch; je breiter die Lücke, desto mehr Höhe trägt die Böschung dazwischen |
| `_round_off` | Rundet Kuppen und Wannen aus |
| `RoadIroner` | Bügelt zuletzt aus, was zwischen dicht aufeinanderfolgenden Einmündungen an Knicken übrig ist |

- Je Nachbarstraße zählt nur der nächste Fußpunkt, und gleich wichtige Straßen kommen einander alle
  gleichzeitig entgegen. Sonst schaukeln sich beide Fahrbahnen zu Wellen auf.
- Eine Verbindung verschiebt nur Kreuzungen, die nicht wichtiger sind als sie selbst: Ein Fußweg am Hang darf
  die obere Straße nicht herunterziehen.
- Welche Straße durchläuft, legt `RoadProfile` fest. `JunctionRelief` übernimmt das für die Kreuzungsfläche,
  sonst passten beide nicht zusammen.
- Den letzten Knick zwischen zwei Stützpunkten rundet `RoadGeometry` mit einer Parabel.

### Zur Laufzeit

| Teil | Aufgabe |
|---|---|
| `RoadGeometry` | Sichtbare Mittellinie eines Abschnitts mit Querrichtung und Strecke; rundet Kurven, Kuppen und Wannen nach, bis kein Knick mehr zu sehen oder zu spüren ist. Endet in derselben Richtung, mit der die Kreuzung gerechnet wurde, damit Bordstein und Gehweg bündig anschließen |
| `RoadGrid` | Nächste Straße, Fahrspur und Höhe an einem Ort; unterscheidet Fahrbahnen übereinander |
| `RoadLanes`, `LaneArrows` | Einteilung in Fahrstreifen, Sperrflächen und Abbiegestreifen; Richtungspfeile vor Kreuzungen |
| `StreetCharacter` | Alter der Decke, Rinne und Gehwegbelag; gilt für die ganze Straße gleichen Namens |
| `KerbPlan` | Bordstein abgesenkt vor Einfahrten und Überwegen, erhöht an Haltestellen |
| `StopPlatform` | Warteplatz: Bord, Tür, Mast und Wartehalle in Fahrtrichtung |
| `RoadMesher`, `JunctionMesher`, `BridgeMesher` | Fahrbahnen, Kreuzungsflächen und Brücken einer Kachel als `RoadSurfaces` |
| `RoadEdge`, `RoadsideMesher` | Rinne, Bordstein, Gehweg, Einfassung und Bankett entlang eines Randes |
| `JunctionArms`, `ThroughMesher` | Führt Decke und Mittellinie der Hauptstraße über die Kreuzung hinweg |
| `Ironwork` | Schachtdeckel, Straßenabläufe, Schieber und Hydranten als dünne Flächen |
| `GuardRail` | Schutzplanken im Mittelstreifen der Autobahn und an steilen Böschungen, mit abgesenkten Enden |
| `RoadLayer`, `RoadsideLayer` | Fahrbahn in jeder Entfernung, Straßenrand im Umkreis von 900 m |
| `LanePath`, `LaneFitter`, `CornerSwinger`, `RoadBed` | Fahrlinie für einen Bus: Mitte der rechten Spur, Abbiegestreifen, Bögen über Kreuzungen; seitlich verschoben, bis alle Räder auf der Fahrbahn bleiben. An engen Ecken holt sie für die hinteren Wagen der Gelenkbusse weiter aus; deren Weg berechnet `SweptPath` |
| `RouteFinder` | Schnellster Weg über das Straßennetz als solche Fahrlinie |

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

## Gewässer

Das Höhenmodell kennt weder schmale Bäche noch kleine Teiche. Der Import formt das Gelände deshalb selbst:

| Teil | Aufgabe |
|---|---|
| `StreamBuilder` (Import) | Gibt jedem Bach ein stetes Gefälle, rückt ihn von Wegen ab und gräbt sein Bett; die Punkte des `LinearFeature` liegen danach auf dem Wasserspiegel |
| `BasinPlanner`, `BasinDigger` (Import) | Teiche mit Ufer und Damm, Klärbecken auf ebenem Platz, Rückhaltebecken als trockene Mulde (`BasinData.Kind`) |
| `WaterSurfaces` | Alle Gewässer einer Kachel: Wasser, Ufer, Steine und Beton |
| `StreamMesher`, `PondMesher`, `TankMesher` | Bäche mit Durchlässen, Teiche, Becken einer Kläranlage |
| `BankMesher`, `BoulderMesher` | Böschungen und Steine, für Bach und Teich gemeinsam |
| `WaterChannels` | Öffnet das Ufer, wo zwei Gewässer zusammentreffen |

Das Ufer liegt über dem groben Gelände und zählt in `GroundLevel`, `GroundDetail` und Kollision zum Boden.
Kiesgrund, Tiefe und Schaum rechnet `water.gdshader` aus der Lage quer zum Ufer und dem Gefälle.

## Gebäude

OpenStreetMap liefert Grundriss, Art und Geschosse. Alles Übrige leitet `BuildingStyle` daraus ab,
und zwar unveränderlich je Gebäude.

| Teil | Aufgabe |
|---|---|
| `BuildingCollector` (Import) | Liest die Gebäude mit Art und Dachform und stellt jedes auf seinen Boden |
| `DwellingStyle` | Bauzeit eines Wohnhauses: alt rund um die Kirche, neu am Ortsrand; Baustoffe, Farben, Läden, Fachwerk |
| `BuildingModel` | Planung ohne Geometrie: Wände, Öffnungen, Gauben, Schornsteine, Turm |
| `RoofOutline` | Grundriss, wie ihn das Dach sieht: ohne Strebepfeiler, mit erkannter Apsis, die Traufe gerade über kleine Rücksprünge |
| `RoofPlan`, `RoofSplitter`, `RoofGables` | Zerlegt den Grundriss in Flügel (`RoofWing`) mit First, legt die Dachflächen (`RoofPiece`) darüber und schließt die Giebel |
| `OpeningPlanner`, `DwellingOpenings` | Fenster, Türen und Tore; bei Wohnhäusern stehen sie in jedem Geschoss auf denselben Achsen |
| `RoofDetailPlanner` | Schornsteine, Gauben, Dachfenster und Solarflächen |
| `BuildingMesher`, `BuildingRoofMesher` | Grundkörper und Dach für alle Entfernungen |
| `BuildingDetailMesher`, `TimberFrame` | Gewände, Stufen, Vordächer, Rinnen und Fachwerk in der Nähe |
| `DoorSteps` | Podest und Stufen vor einer Tür, für Darstellung und Kollision dieselben: am Hang bis zum Boden, an Straßen und Fußwegen seitlich, in engen Gassen nur als schmale Trittstufe |
| `BuildingKit`, `BuildingFittings` | Vorgefertigte Teile und ihre Plätze; die Formen stehen in `FacadeParts` und `RoofParts` |
| `PartCanvas`, `PartBatches` | Oberflächen je Material und Exemplarlisten; auch für Grundstücke |
| `opening.gdshader`, `room.gdshaderinc` | Fenster, Türen und Tore auf einem Rechteck, dahinter ein Zimmer ohne Geometrie |

- **Neue Bauzeit:** Eintrag in `BuildingStyle.Era`, Zweig in `DwellingStyle`.
- **Neues Fassadenteil:** Eintrag in `BuildingKit.Part`, Form in `FacadeParts` oder `RoofParts`, Platz in
  `BuildingFittings`.

## Grundstücke und Autos

| Teil | Aufgabe |
|---|---|
| `PlotPlanner`, `PlotBorder` | Teilt Bauland in Grundstücke; beide Nachbarn berechnen dieselbe Grenze, auch über Kacheln hinweg |
| `Household`, `PlotSite` | Haus mit Nebengebäuden; ausgemessenes Grundstück mit freien Plätzen |
| `PlotDesigner` | Gestaltet ein Grundstück; der Zufall hängt nur vom Haus ab |
| `AccessPlanner`, `GardenPlanner`, `FencePlanner` | Zufahrt und Wege; Beete, Pflanzen und Geräte; Zäune, Hecken und Mauern |
| `PlotKit` | Vorgefertigte Heckenstücke, Zaunfelder, Pfosten und Gartengeräte |
| `PlotLayer` | Setzt die Teile als Exemplare; nur Mauern, Tore und Pflaster entstehen je Kachel |
| `CarPlacer`, `CarLibrary` | Parkende Autos auf Zufahrten, Stellplätzen und am Straßenrand, vier Bauformen |

- **Neues Gartengerät:** Eintrag in `Plot.Thing`, Zweig in `GardenMesher`, Platz in `GardenPlanner`.
- **Neue Zaunart:** Eintrag in `Plot.Fence`, Feld in `FencePanels`, Zweig in `FenceMesher`.

## Höfe und Parkplätze

Der Import plant alle befestigten Flächen abseits der Straßen, zur Laufzeit werden sie nur gezeichnet.

| Teil | Aufgabe |
|---|---|
| `YardSiteFinder` (Import) | Findet Flächen, die befestigt gehören: Parkplätze aus der Karte, Höfe um Hallen, Bauernhöfe und Kirchen |
| `YardPlanner`, `OutlineCutter` (Import) | Schneidet sie genau am Straßenrand zu und benennt jede Kante: frei, Naht, Straße, Wand |
| `BayPlanner`, `YardDesigner` (Import) | Stellplätze entlang der Fahrgassen, Lagergut, Zäune, Laternen und Bäume je Art des Hofs |
| `EntranceClearer` (Import) | Entfernt Lagergut vor Ladentüren und öffnet dort die Zäune |
| `PathSettler` (Import) | Senkt Fußwege neben Teichen auf das Ufer ab |
| `YardLeveler` (Import) | Ebnet das Gelände ein; auf dem Hof höchstens 7,5 % Neigung, daneben eine Böschung. Sportplätze liegen in einer Ebene |
| `YardData`, `BayRow` | Gespeichertes Ergebnis |
| `YardDeck` | Höhe der Decke; gleicht sich auf 4,5 m an Fahrbahn oder Gehweg an. `GroundLevel` hält eine je Kachel |
| `PavedLots` | Fasst angrenzende Höfe und Fahrgassen zu einem Platz mit gemeinsamem Alter und Belag zusammen |
| `YardLayer`, `YardMesher`, `YardRimMesher` | Decke und Markierung, Bordstein und Böschung; ist sie für Erde zu steil, zeigt `terrain.gdshader` dort eine Stützmauer |
| `YardDetailLayer`, `YardKit` | Zäune und vorgefertigtes Lagergut in der Nähe |

Das Höhenmodell zeigt große Hallen als Hügel. `ElevationModel.remove_halls()` entfernt sie, bevor die
Straßen ihre Höhe bekommen; sonst kletterten Zufahrten bis auf Dachhöhe.

- **Neues Lagergut:** Eintrag in `YardData.Goods`, Form in `GoodsMesher`, Hindernis in
  `YardDetailLayer`, Größe und Auswahl in `YardDesigner`; danach die Welt neu importieren.

## Gegenstände, Sportplätze und Läden

| Teil | Aufgabe |
|---|---|
| `PointBuilder`, `SignPlanner` (Import) | Bäume, Laternen und Masten; Verkehrs- und Namensschilder aus dem fertigen Straßennetz |
| `FixturePlanner` (Import) | Übernimmt einzelne Gegenstände aus der Karte und richtet Spielplätze ein |
| `GravePlanner` (Import) | Grabreihen zwischen den Wegen eines Friedhofs, Hecke und Bäume |
| `SportsPlanner` (Import) | Belag, Spielfelder, Tore, Netze und Flutlicht je Sportart |
| `TradeCatalog` (Import) | Übersetzt Einträge der Karte in Branche und Aufschrift; Läden tragen ihren Namen, Praxen und Handwerker nur die Branche |
| `TradePlanner` (Import) | Ordnet Läden und Betriebe einem Gebäude zu |
| `ShowHomes` (Import) | Macht die Musterhäuser der Fertighausausstellung zu Wohnhäusern mit Gärten statt Hallen auf Asphalt |
| `TenantSplitter` (Import) | Teilt ein Gebäude mit mehreren Läden in Abschnitte mit eigener Front, eigenem Schild und eigener Tür |
| `Fixture` | Arten, Hindernisse und Lage; in `WorldData` stehen nur Ort, Drehung und Art |
| `FixtureKit`, `FixtureLayer` | Vier Ausführungen je Art als vorgefertigte Teile |
| `StreetThings`, `PlayThings`, `GraveMesher` | Bauen die Formen mit den Werkzeugen aus `ThingMesher` |
| `CourtMesher`, `court.gdshader` | Linien der Spielfelder als dünne Fläche über Rasen oder Belag |
| `TradeSign` | Ladenschild und Markisen; Schaufenster setzt `OpeningPlanner` |
| `PropLayer`, `SignMesher`, `StopMesher` | Laternen, Schilder nach StVO, Haltestellen und Sperren |

`RoadsideIndex` kennt beim Import alle Fahrbahnen und findet für jedes Teil den Platz daneben.

- **Neuer Gegenstand:** Eintrag in `Fixture.Kind`, Hindernis in `Fixture.OBSTACLES`, Form in einem der
  Mesher, Zuordnung in `FixturePlanner`; danach die Welt neu importieren.
- **Neue Branche:** Eintrag in `TradeCatalog`, danach die Welt neu importieren. Firmenzeichen werden nicht nachgebaut, Namen stehen in eigener Schrift.

## Bewuchs und Boden

| Teil | Aufgabe |
|---|---|
| `TreePlacer` | Welche Pflanze wo steht: im Wald, im Gebüsch, auf offenem Land, in Gärten und am Wasser |
| `SprigPlan`, `HerbPlan` | Setzen Zweige und Kräuter aus Blättern, Nadeln, Halmen und Blüten zusammen; `sprig.glsl` malt sie |
| `TreeSpecies`, `TreeSkeleton` | Merkmale einer Art und das daraus gewachsene Astwerk |
| `TreeMeshBuilder` | Ganze und vereinfachte Pflanze aus demselben Astwerk |
| `TreeImageBaker` | Fotografiert jede Pflanze aus 16 Richtungen für die Ferne |
| `TreeLayer`, `TreePatch`, `CanopyLayer` | Ganze Pflanzen um die Kamera, vereinfachte und Bilder je Kachel, Kronendach am Horizont |
| `NearInstances` | Zeichnet die Exemplare einer Kachel nur im Umkreis der Kamera; auch für Heckenzweige |
| `GroundDetail` | Raster von 0,5 m um die Kamera: offen, Bankett oder befestigt, dazu die Höhe über dem Gelände |
| `GrassField` | Zwei Ringe aus Büscheln, für die Spiegel eine lichte Wiese; der Shader wählt die Pflanze nach Bodenart und Jahreszeit |
| `ground_tone.gdshaderinc` | Farbflecken sowie Kraut und Moos auf dem Waldboden; Gelände und Gras rechnen damit gleich |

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
| `CropTable` | Derselbe Kalender für den aktuellen Tag als Textur; Gelände, Bodenpflanzen und Umland lesen sie |
| `fields.gdshaderinc` | Findet Schlag, Reihe und Fahrgasse zu einer Stelle |

Nahe Halme zeichnet `GrassField`. Dahinter hebt der Geländeshader den Boden auf Bestandshöhe an, vom
Feldrand nach innen ansteigend (`COLOR.b`); sonst stünde ein Wall an der Straße.

- **Neue Frucht:** Eintrag in `CropCalendar.Crop` (höchstens sieben), Stadien im Kalender, Anteil in
  `FieldPlanner`, bei Bedarf Pflanze in `CropPlan`; danach die Welt neu importieren.

## Weltrand und Umland

Hinter dem Spielgebiet geht die Landschaft bis zum Horizont weiter, ebenfalls nach OpenStreetMap und
Höhenmodell. Befahrbar ist sie nicht.

| Teil | Aufgabe |
|---|---|
| `ClosurePlanner` (Import), `ClosureMesher` | Vollsperrung auf jeder Straße, die hinausführt, möglichst gleich hinter der letzten Kreuzung |
| `WorldBorder` | Unsichtbare Wände am Rand; dahinter gibt es keinen festen Boden |
| `BorderWatch` | Sagt dem Fahrer vor einer Sperre Bescheid und kennt den Platz davor, auf den ein verirrter Bus zurückkommt |
| `SurroundingsBuilder` (Import) | Baut Gelände, Äcker, Wälder, Hauptstraßen, Häuser und Laternen bis rund 10 km hinter dem Rand |
| `SurroundingsRelief` (Import) | Gelände in drei Ringen, die nach außen gröber werden; der innerste schließt genau an den Weltrand an |
| `Surroundings` | Zeigt die fertigen Meshes; jede Laterne ist nachts ein Lichtpunkt |
| `OutskirtsBuilder` (Import), `Outskirts` | Streifen von 1 km um das Spielgebiet mit einzelnen Bäumen und Häusern, die ein zweiter `WorldStreamer` nachlädt |

Nur das Umland neu erzeugen: `tools/world_import/build_surroundings.tscn`.

## Bus

`BusSpec` beschreibt einen Bus vollständig: Maße, Achsen, Türen, Massen, Antrieb, Farben.
Physik, Modell, Sitzplan und Menü lesen nur daraus. `BusFleet` legt die Daten aller Busse an.

- **Neuer Bus:** Funktion in `bus_fleet.gd`, Eintrag in `create()`, `BusSpec.Id` und `KEYS`.
- **Weitere Ausführung eines Busses:** ebenso, aber mit dem `type` der Grundausführung. Das Menü zeigt sie auf
  derselben Karte. Die Busse ohne hinterste Tür entstehen so: Tür streichen, Plätze und Masse anpassen;
  Fenster, Sitze, Laufwege, Schalter und Bordrechner richten sich nach der Türliste.

| Teil | Aufgabe |
|---|---|
| `Bus` | Fasst Wagenteile, Antrieb, Lenkung und Ausrüstung zusammen |
| `BusSection`, `BusWheel` | Wagenteil als Starrkörper, Räder als Strahlen mit Federung und Reifenkräften |
| `Powertrain`, `BusSteering` | Motor, Getriebe und Dauerbremse; Lenkanlage |
| `BusMirror` | Spiegel mit eigener Kamera, die vom gespiegelten Auge des Fahrers durch das Glas blickt |
| `BusControls` | Bedienwünsche; Tastatur, Test und Autopilot schreiben sie gleichberechtigt |
| `BusEquipment` | Türen, Blinker, Licht, Absenkung samt Verriegelungen |
| `BusModel` | Sichtbares Modell; `draft()` rechnet auf einem Arbeitsthread, `create()` baut die Knoten |
| `BusPlacement` | Stützpunkte, mit denen ein Bus gerade in seiner Spur oder mit der Tür am Haltepunkt steht |
| `RouteInfo`, `OnboardScreen`, `PassengerScreen` | Fahrtdaten für Bordrechner und Fahrgastbildschirme; beide zeichnen nur neu, wenn sich etwas ändert |
| `BusDrive` | Ablauf in der Welt: Kollision, Kamera, Anzeigen, Liniendienst, Pause |

Längsmaße heißen `station` und zählen in Metern ab der vorderen Stoßstange nach hinten.
`SeatPlan` liefert die Sitzplätze für Modell und Fahrgäste.

Beim Aufstellen richtet `Bus.place()` die Wagenteile erst gerade hintereinander aus und verbindet sie
dann: Jolt zählt Gelenkwinkel ab der Lage beim Verbinden, ein geknickt verbundener Bus stünde schief.

Was das Fahrverhalten ausmacht:

- **Fahrgäste wiegen mit.** `Bus.set_payload()` verteilt ihr Gewicht auf die Wagenteile. Der volle Bus fährt
  träger an und sinkt ein, bis ihn die Luftfederung wieder anhebt.
- **Fehlender Boden:** Die Kollision lädt anderthalb Sekunden voraus. Kommt sie auf einem langsamen Rechner
  trotzdem zu spät, hält `BusDrive` den Bus fest, bis der Boden steht, und lässt ihn mit seinem alten Tempo
  weiterfahren. Ohne das fiele er durch die Welt.
- **Bordsteine:** Jedes Rad tastet mit fünf Strahlen und sucht die Kante dazwischen, damit es abrollt statt
  zu springen.
- **Gelenke** dämpfen das Knicken und geben federnd nach, wenn sich die Wagenteile gegeneinander verdrehen.
  Beim Zurücksetzen bremst der Knickschutz bei 50°, bevor sie anschlagen; Vorwärtsfahren löst ihn.
- **Bergab** hält das Getriebe den Gang, damit der Motor bremst. Der Reisebus hat zusätzlich eine Dauerbremse;
  sie hält das Tempo, bei dem der Fahrer vom Fahrpedal gegangen ist.
- **Haftung** kommt aus `Atmosphere`, getrennt für Fahrbahn und Gelände.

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

## Linienbetrieb

`build_lines.tscn` erzeugt `data/world/lines.res` (`LineNetwork`): `RouteTracer` überträgt die Linienwege aus
OpenStreetMap auf die Straßen der Spielwelt, `LanePath`, `LaneFitter` und `CornerSwinger` machen daraus eine Fahrlinie,
`Timetable` rechnet Fahrzeiten und Abfahrten. Das Hauptmenü lädt nur diese Datei und die Karte.

| Teil | Aufgabe |
|---|---|
| `LineRoute`, `LineStop`, `Trip` | Fahrtrichtung mit Fahrweg und Tempolimits, Haltepunkt der vorderen Tür, bestimmte Abfahrt |
| `LineDuty` | Verbindet während der Fahrt Fahrplan, Fahrgäste, Uhr und Anzeigen im Bus |
| `LineService` | Verfolgt den Bus von Halt zu Halt; meldet Halt, Durchfahrt und Ende |
| `Demand`, `Rider` | Wer wo ein- und aussteigt, abhängig von Uhrzeit, Lage und Wetter |
| `RoadWatch` | Straße und Tempolimit, auf der der Bus gerade fährt |
| `RideMonitor`, `TripReport` | Misst Beschleunigung und Tempo aus Sicht der Fahrgäste; bewertet die Fahrt |
| `Passengers` | Lässt Menschen rechtzeitig entstehen und räumt sie außer Sicht wieder weg |
| `Boarding`, `Alighting` | Schlange, Kasse und Platzwahl; Haltewunsch, Weg zur Tür und Fortgehen |
| `Cabin`, `CabinMap`, `WaitingArea` | Plätze und Wege im Bus über die Gelenke hinweg, Warteplätze an der Haltestelle |
| `StandingRoom`, `AisleManners` | Stehplätze an Wänden, unter Schlaufen und im Gang; Warten und Ausweichen im Gang |

Strecken zählen entlang des Fahrwegs bis zur vorderen Tür, Zeiten in Minuten nach Mitternacht.
Solange am Halt noch jemand ein- oder aussteigt, ist `LineService.is_exchange_done` falsch; das gilt
auch, wenn ein Mensch im Hintergrund erst entsteht.

Welchen Platz jemand nimmt, entscheidet `CabinMap.find_place()` nach Weg, Alter und
`Place.dislike`: erst die Sitze, dann die Wand, zuletzt dicht gedrängt im Gang. `test_cabin.gd` rechnet
jede Abfahrt des Fahrplans mit jedem Bus durch; bei trockenem Wetter darf niemand stehen bleiben.

### Menschen

`PersonShape` leitet aus einer Zahl Körpermaße, Alter, Frisur und Kleidung ab, `PersonMesher` baut daraus
das Netz, `PersonRig` das Skelett und `PersonClips` die Bewegungen für genau diesen Körper. Das geschieht
in Hintergrundaufträgen; `PeopleStock` hebt 72 verschiedene Menschen für spätere Fahrten auf.
`Walker` führt einen Menschen über Teilstrecken in wechselnden Bezugssystemen, vom Gehweg in einen
Wagenteil und von dort in den nächsten.

- **Neue Bewegung:** Funktion `_shape_…` in `person_clips.gd`, die eine `PersonPose` zu einer Zeit stellt, und
  eine Zeile `_bake(…)` in `build()`.
- **Neues Kleidungsstück:** Eintrag in `PersonShape`, Schnitt in `TopMesher` oder `LegMesher`.

## Oberfläche

Alle Maße gelten für 1920 × 1080 und wachsen mit dem Fenster. Farben, Schriften und Formen stehen in
`UiStyle`, Symbole zeichnet `Glyph` auf einem Raster von 24 × 24.

| Teil | Aufgabe |
|---|---|
| `MainMenu`, `MenuColumn`, `MenuPage` | Leiste mit Auswahlkarten, daneben die Seite zur gewählten Karte |
| `BusShowroom` | Busse auf dem Hof: Der gewählte entsteht vor dem Öffnen des Menüs, die übrigen danach im Hintergrund |
| `DrivingHud` | Verteilt die Fahranzeigen auf die Ecken und übernimmt Größe und Schalter aus den Einstellungen |
| `SpeedDial`, `TripCard`, `MiniMap`, `StopAssist` | Tempo und Leuchten, Fahrt nach Plan, Karte, Haltehilfe |
| `HintBar`, `NoticePill`, `HelpPanel` | Nächster Handgriff, kurze Meldungen, alle Belegungen |
| `MapData`, `MapView`, `MapMarks` | Karte aus `map.res`, auch über den Weltrand hinaus; `LineMesh` speichert Mittellinien, erst der Shader gibt ihnen Breite |
| `PauseMenu`, `SettingsMenu`, `ReportScreen` | Pause, Einstellungen, Auswertung |

- **Neue Seite im Hauptmenü:** Unterklasse von `MenuPage` in `src/menu/pages`, die ihre Auswahl in
  `GameSession` schreibt und `changed` meldet, dazu eine Karte in `MenuColumn`.
- **Neue Fahranzeige:** eigener Knoten in `src/ui/hud`, eingebunden in `DrivingHud`. Er liest `Bus` und
  `LineService`, verändert sie aber nie.
- **Neuer Hinweis:** Zeile in `HintBar.next_step()`; die Taste dazu kommt aus der aktuellen Belegung.
- **Eigener Shader für die Oberfläche:** `COLOR` multiplizieren, nicht überschreiben. Sonst blendet das Element
  nicht mit seinem Menü ein und aus.

## Ton

Es gibt keine Klangdateien. Jeder Klang ist ein Rezept in `src/audio/synth`, das Rauschen, Schwingungen,
Filter und Hüllkurven aus `Wave` und `Biquad` zu einem `AudioStreamWAV` verrechnet. `SoundLibrary` führt
alle Rezepte unter einer Kennung und hebt die Ergebnisse bis zum Programmende auf. Alle zusammen
kosten rund 22 s Rechenzeit; deshalb entstehen sie in Hintergrundaufträgen, die des gewählten Busses
schon im Hauptmenü.

| Teil | Aufgabe |
|---|---|
| `SoundStage` | Unter `Main`: richtet das Mischpult ein, blendet die Welt nach dem Laden ein, lässt Schaltflächen klicken |
| `SoundMixer` | Tonkanäle, Lautstärken aus den Einstellungen, Dämpfung durch die Buswand |
| `SoundSource` | Klangquelle im Raum: `hold()` führt eine Schleife, `strike()` spielt einen einzelnen Klang |
| `BusSounds` | Fasst `EngineVoice`, `MotorVoice`, `RollingVoice`, `AirVoice` und `CockpitVoice` zusammen |
| `Announcer`, `Speech` | Ansage zur rechten Zeit, gesprochen vom Betriebssystem |
| `CabinSounds` | Gemurmel nach Zahl der Fahrgäste, Schritte, Fahrscheindrucker |
| `RoomSounds` | Türen, Kühlregale, Lüftung und Kasse im Geschäft, in dem der Fahrer steht |
| `Ambience`, `Birdsong`, `BellRinger` | Landschaft rund um die Kamera, Vögel nach Jahres- und Tageszeit, Turmuhr |

Der Bus und die Welt wissen nichts vom Ton: Die Klangknoten lesen ihren Zustand und vergleichen ihn mit
dem vorigen Bild. Die zehn Motorschleifen (fünf Drehzahlen, je Last und Schub) enthalten gleich viele
Arbeitsspiele und laufen ständig mit. Nur so bleiben sie beim Überblenden im Takt.

Kanäle enden auf `_OUTSIDE` oder `_INSIDE`, je nachdem, auf welcher Seite der Buswand ein Klang entsteht.
`SoundMixer.set_listener()` dämpft, was auf der anderen Seite liegt; offene Türen heben das zum Teil auf.
Zu Fuß übernimmt `SoundMixer.set_room()` diese Aufgabe für die Wände eines Geschäfts und seine Tür.
Die Sprachausgabe läuft am Mischpult vorbei und erhält ihre Lautstärke von `speech_level()`.

- **Neuer Klang:** Rezept in `synth`, dazu Kennung und Zeile in `SoundLibrary`. Die Tests prüfen Pegel und
  Übersteuerung von selbst. Schleifen brauchen `is_loop` in jedem Filter, sonst knackt die Naht.
- **Neues Geräusch am Bus:** Quelle in der passenden Stimme anlegen und die Kennung in `BusSounds.needed()`
  eintragen. Fehlt sie dort, rechnet der Hauptthread den Klang beim Losfahren und das Bild steht.
- Tests, Messungen und Aufnahmen laufen stumm.

## Zu Fuß und in den Geschäften

Geschäfte haben keinen gespeicherten Innenraum. Er entsteht aus Grundriss, Fenstern und Branche, sobald
der Fahrer zu Fuß in die Nähe kommt, und verschwindet wieder. Während der Fahrt kostet das nichts.

| Teil | Aufgabe |
|---|---|
| `DriverOuting` | Steigt aus und ein, verbindet Körper, Figur, Kamera und Räume |
| `WalkerBody` | Laufen, Stufen steigen, Kollision; innen gilt der Raum statt Gelände und Hauswand |
| `InteriorStage` | Hält den Raum des nächsten Geschäfts bereit: rechnet ihn im Hintergrund, tauscht ihn aus |
| `InteriorPlan` | Eingang, Innenwände, Durchbrüche, Höhe und Stufen eines Gebäudes |
| `Furnisher`, `designs` | Richten den Raum nach Branche ein; `RoomLayout` vergibt die Plätze und hält Wege frei |
| `InteriorCanvas`, `Goods` | Sammeln Möbel in einem Netz, Waren in Instanzen, dazu Hindernisse und Plätze für Menschen |
| `InteriorCuts` | Öffnet Fassade, Gelände und Höfe an der Stelle des Raums |
| `RoomDoor`, `RoomPeople` | Tür, die sich von selbst öffnet; Personal und Kundschaft |

Jeder Raum hat eigene Koordinaten: Ursprung in der Türmitte auf dem Fußboden, x nach rechts von außen
gesehen, z nach draußen. Im Grundriss steht dafür (x, Tiefe).

- **Öffnungen:** `InteriorCuts` gibt nur den Kacheln rund um das Gebäude eine Shader-Variante mit
  `DOORWAYS`, die Bildpunkte im Raum verwirft. Ein neuer Shader für Flächen am Boden oder an der Wand
  braucht dafür `doorways.gdshaderinc`, sein Knoten die Gruppe `doorway_hosts`.
- **Licht:** `room_light.gdshaderinc` rechnet Lampenraster, Wandschatten und Fensterlicht aus. Es gibt keine
  Lampen in der Szene; Menschen im Raum bekommen zwei schattenlose Lichter auf der Ebene `ROOM`.
- **Kollision:** Räume, Stufen und Geländer liegen auf der Ebene `RoomCollision.LAYER`. Nur wer zu Fuß geht,
  stößt dort an.
- **Neue Branche:** Zuordnung in `InteriorPlan`, Einrichtung in einem der `designs`. Die Tests prüfen von
  selbst, ob die Wege zu Theke und Regalen frei sind und der Fahrer durch die Tür kommt.
- Zäune und Hecken lassen vor jeder Ladentür einen Durchgang frei (`PlotSite.shop_ways()`).

## Zeit und Wetter

`Atmosphere` führt die Spielzeit und mischt beim Wetterwechsel zwei `Weather`-Zustände.
`publish()` schreibt das Ergebnis in globale Shaderwerte, die alle Oberflächen lesen:

| Shaderwert | Inhalt |
|---|---|
| `ground_weather` | Nässe, Pfützen, Schnee, Schnee auf der Fahrbahn |
| `falling_weather` | Aktueller Niederschlag |
| `season_state` | Laub, Färbung, Winterruhe, Frühlingsgrün |
| `town_lights` | Laternen, erleuchtete Fenster, Uhrzeit |
| `wind` | Richtung und Stärke, dazu die Uhr aller Windbewegungen |

| Teil | Aufgabe |
|---|---|
| `SolarPosition` | Sonne, Mond und Sternhimmel über Ochtendung |
| `GroundCondition` | Durchnässen, Trocknen, Verschneien; liefert die Haftung |
| `Scattering` | Lichtstreuung der Luft samt Nachleuchten der Hochatmosphäre, in GDScript und Shader mit gleicher Formel |
| `CloudField` | Wolkenrauschen; die Sonne verdunkelt sich, wenn im Bild eine Wolke davorsteht |
| `CloudShadows` | Karte des Lichts, das die Wolken durchlassen; wandert mit ihnen über die Landschaft |
| `EnvironmentRig` | Überträgt alles auf Sonne, Himmel, Nebel, Farbabgleich und Belichtung |
| `Precipitation` | Regen und Schnee um die Kamera, ausgespart unter Dächern (`add_shelter`) |
| `LampLights` | Verteilt wenige echte Lichter auf die nächsten Laternen; weit entfernte zeigt `Surroundings` als Lichtpunkte |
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
- **Dunst:** Tagsüber entsteht er nur aus dem Wetter. Nachts kommt so viel hinzu, dass Lichtkegel in der Luft
  zu sehen sind (`_LAMP_HAZE`).
- **Neues Wetter:** Eintrag in `Weather.Kind`, `NAMES` und `create()`.

## Eingabe

`InputActions` nennt alle Aktionen mit Standardbelegung, `Bindings` überträgt die gespeicherte
Belegung in Godots `InputMap`. Stufenlose Aktionen gibt es dort dreifach: gesamt, nur Tasten
(`.digital`) und nur Achsen (`.axis`). `AxisFilter` rechnet daraus Totzone, Kennlinie und Glättung,
`ControlTuning` stellt ihn nach den Einstellungen ein. Die Vorschau im Menü benutzt denselben Filter.

Lenktasten kennen drei Geschwindigkeiten: einschlagen, gegenlenken und der langsame Rücklauf nach dem
Loslassen. Der Rücklauf beginnt beim tatsächlichen Einschlag der Räder (`cap_keys`), nicht beim
Lenkwunsch, und wird mit dem Tempo schneller, wie es der Nachlauf der Vorderachse bewirkt
(`BusSteering.caster`). `BusSteering` begrenzt danach Drehgeschwindigkeit und Einschlag: Voller Lenkwunsch
ergibt höchstens 3,3 m/s² Querbeschleunigung, oberhalb von 50 km/h bis zu 4,3. Diese Zugabe hängt an der
Haftung, denn auf Schnee brächte sie den Bus ins Schleudern. Beim Wenden und Rangieren gibt es dafür 6°
mehr als den üblichen Anschlag: bis 5 km/h ganz, bis 12 km/h auslaufend. Knickt ein Gelenkzug weiter als
34°, läuft diese Zugabe ebenfalls aus.

Ohne Fahrer rollt kein Bus weiter: Verliert das Spiel das Fenster oder das Gamepad, hält `BusDrive` die
Fahrt an und lässt alle Pedale los. Automatische Läufe pausieren nicht.

- **Neue Aktion:** Konstante und Zeile in `input_actions.gd`; Menü, Speichern und Hilfe folgen von selbst.
- **Aktion auslösen:** immer über `InputActions.is_triggered()`. Achsen melden laufend Werte und
  würden mit `event.is_action_pressed()` mehrfach zählen.

## Regeln

- **Typisierung:** Fehlende Typen und unsichere Zugriffe sind Compilerfehler (`project.godot`).
- **Keine fremden Assets:** `tests/unit/test_project.gd` schlägt bei Modell-, Bild-, Klang-
  und Schriftdateien sowie Plugins fehl.
- **Einheiten:** 1 Einheit = 1 Meter. Norden ist -Z, Osten ist +X.
- **UVs in Metern:** Die Materialien rechnen selbst auf die Kachelgröße um.
- **Neue Einstellung:** Schlüssel und Definition in `setting_keys.gd` ergänzen und in die Liste ihrer Seite
  aufnehmen (`GRAPHICS`, `INTERFACE`, `STEERING`, `PEDALS`, `LOOK`); die Zeile im Menü entsteht von selbst.
- **Neue Oberfläche:** Programm in `src/rendering/forge/surfaces` schreiben (Farbe, Höhe in Metern,
  Rauheit) und Rezept in `surface_recipes.gd` ergänzen. Normalen, Verdeckung und Mipmaps
  berechnet die Forge. Der Zwischenspeicher erkennt geänderte Shader und Rezepte selbst.
- **Eingebundene Shaderdatei (`.glslinc`) geändert:** `.godot/imported/*.glsl-*` löschen und neu
  importieren. Godot bemerkt die Änderung nicht; `test_project.gd` weist darauf hin.

## Tests

| Gruppe | Inhalt |
|---|---|
| `unit` | Daten, Weltaufbau, Modelle, Karte, Anzeigen und Bewertung ohne Fahrt |
| `integration` | Bedient das Spiel wie ein Spieler, vom Hauptmenü bis zur Auswertung (`PlayCase`) |
| `driving` | Fahrphysik auf einer Prüffläche (`DriveCase`), Fahrten in der echten Welt (`WorldCase`), eine ganze Linie mit Fahrgästen, Wege zu Fuß in jedes Geschäft (`WalkCase`) |
| `rendering` | Texturen, Shader und Baumbilder auf der Grafikkarte |

`run_tests.ps1` startet alle Teile gleichzeitig. Eine neue Datei in `integration` oder `driving` gehört dort
in die Liste, sonst bricht der Lauf mit einem Hinweis ab. Den Gang durch alle Geschäfte und die
Prüfung ihrer Räume teilen sich je zwölf Läufe (`SPLITS_ITSELF`), die Linienwege fünf; die übrigen Tests
teilt der Lauf nach Dateien auf. Jeder Teil hat 900 Sekunden. Eine beliebige Linie fährt der Test so ab:

```powershell
& $env:GODOT --headless --path . --fixed-fps 20 res://tests/test_runner.tscn -- --tests --suite=driving --only=test_line_trip --bus=solo --line=350 --direction=koblenz
```

## Entscheidungen

| Thema | Wahl | Grund |
|---|---|---|
| Renderer | Forward+ | Viele Lichtquellen, SSAO, SSR, SDFGI, volumetrischer Nebel |
| Tonwertkurve | AgX | Helle, gesättigte Farben (Lack, Scheinwerfer) kippen nicht ins Grelle |
| Kantenglättung | MSAA, kein TAA | TAA zieht bei Fahrt Schlieren |
| Physik | Jolt, 120 Hz, Interpolation | Stabile Federung; Darstellung bleibt bei jeder Bildrate flüssig |
| Dämpfung | global 0 | Fahrwiderstände berechnet das Fahrzeugmodell |
| Räder | eigene Strahlen statt `VehicleBody3D` | Zwillingsreifen, gelenkte Hinterachsen und Gelenkzüge brauchen eigene Reifenkräfte |
| Kollision | eigener Streamer, 90 m um eine Stelle vor dem Bus, ein Teilstück je Bild | Einfügen ganzer Kacheln kostete bis zu 20 ms |
| Spiegel | zweite Kamera vom gespiegelten Auge, ein Spiegel je Bild, eigene sparsame Sonne | Echtes Spiegelbild, Kosten auf mehrere Bilder verteilt |
| Umland | fertige Meshes aus echten Kartendaten statt einer Kulisse | Von jeder Höhe geht der Blick dorthin, wo er auch in Wirklichkeit hingeht |
| Weltrand | Vollsperrungen, dahinter unsichtbare Wände | Das Ende der Welt sieht aus wie eine Baustelle, nicht wie ein Fehler |
| Lenkeinschlag | 50° beim Normalbus, 42° und 38° bei Gelenkzügen, im Schritttempo je 6° mehr | Wendekreis wie beim Vorbild, 21 bis 23 m; dauernd mehr brächte die Gelenke an ihren Anschlag von 54° |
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
| Verdeckungsprüfung | aus | Zwischen niedrigen Häusern ist wenig ganz verdeckt: Sie sparte der Grafikkarte höchstens 0,5 ms und kostete den Prozessor bis zu 0,6 ms je Bild |
| Vielecke | `Polygons` statt `Geometry2D` | Kilometer vom Ursprung entfernt reicht einfache Genauigkeit für kleine Stücke nicht; Decken bekamen Löcher. `is_point_in_polygon` irrte sich dort bei jeder hundertsten Stelle |
| Bundesstraßen mit getrennten Fahrbahnen | wie Autobahnen, aber ohne Standstreifen (`RoadLanes.is_trunk`) | Die B 9 hat keinen; mit ihm überdeckten sich beide Richtungen |
| Größe der Welt | 13,3 × 9,3 km in einer Datei, Kacheln nur im Umkreis der Kamera | Bildrate und Speicher hängen von der Umgebung ab, nicht von der Größe; nur Laden und Import dauern länger |
| Eckpunktfarben | `linear_color()` statt `pow()` | Kantenglättung rechnet über Dreiecke hinaus; negative Farben ergaben riesige Leuchtflecken |
| LOD | `MeshLodBuilder` | Godot erzeugt LODs sonst nur für importierte Dateien |
| Fahrlinien | beim Import berechnet und mitgeliefert | Suche und Anpassung dauern Sekunden; Menü, Karte, Fahrplan und Prüffahrer lesen dieselbe Linie |
| Karte | Meshes in Weltmetern, Strichbreite im Shader | Bleibt beim Drehen und Vergrößern scharf und kostet einen Zeichenaufruf je Straßenart |
| Bewertung | misst Beschleunigung im Bus, nicht die Bedienung | Tastatur und Gamepad werden gleich behandelt |
| Menschen | je Mensch ein eigenes Netz statt Einheitsfigur mit Farben | Statur, Frisur und Kleidung unterscheiden sich in der Form, auch aus der Nähe |

## Bekannte Grenzen

- Die Mondbahn ist nicht geneigt; der Mond steht bis zu 5° neben seinem wahren Ort.
- Die Abfahrtszeiten sind aus Strecke und Tempolimits gerechnet; OpenStreetMap enthält keine Fahrpläne.
- Es fährt kein anderer Verkehr.
- Die Einrichtung der Geschäfte ist nach Branche erfunden. Begehbar ist nur das Erdgeschoss.
- Bei Starkregen donnert es, aber es blitzt nicht.
- Die Ansagen klingen so, wie die Stimme von Windows Ortsnamen ausspricht.
- Hinter den Sperren am Weltrand geht jede Straße im Umland weiter, aber nur als Bild.
- Fassaden, Gärten und Laternen sind plausibel erzeugt, nicht nach Fotos: OpenStreetMap
  enthält Grundrisse, aber kaum Angaben zum Aussehen.
