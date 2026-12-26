class_name RenderLayers
extends RefCounted
## Darstellungsebenen. Kameras wählen damit aus, was sie zeigen, und Lampen, was sie beleuchten.

const WORLD: int = 1 << 0
## Innenräume der Busse mit ihren Fahrgästen.
const INTERIOR: int = 1 << 1
## Innenraum rund um den Fahrerplatz; am Rand der Außenspiegel ist er immer zu sehen.
const CAB: int = 1 << 2
## Feinheiten wie einzelne Zweige, die in einem Spiegel niemand erkennt.
const DETAIL: int = 1 << 3
## Sonne des Hauptbilds.
const SUN: int = 1 << 4
## Schatten schlichter Formen, zusammengefasst für ganze Kacheln. Lampen reichen nicht so weit und
## lassen sie aus.
const DISTANT_SHADOW: int = 1 << 5
## Menschen in begehbaren Räumen; nur sie werden von deren Lampen beleuchtet.
const ROOM: int = 1 << 6
## Sparsame Fassungen nur für die Spiegel: eine Sonne mit einfachen Schatten, lichtes Gras. Andere
## Kameras sehen diese Ebene nicht, denn von sich aus zeigen sie die ersten zwanzig.
const MIRROR: int = 1 << 20
