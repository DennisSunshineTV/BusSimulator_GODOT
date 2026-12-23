class_name MeshLodBuilder
extends RefCounted
## Erzeugt automatische Detailstufen für prozedurale Meshes.
##
## Godot berechnet LODs sonst nur beim Import von Dateien. Da dieses Projekt keine
## Modelldateien verwendet, läuft jedes detailreiche Mesh durch diese Funktion.

const _NORMAL_MERGE_ANGLE: float = 60.0
## Veralteter Parameter der Engine-API, wird dort ignoriert.
const _NORMAL_SPLIT_ANGLE: float = 0.0


## Liefert eine Kopie von [param source] mit LOD-Stufen.
static func with_lods(source: Mesh) -> ArrayMesh:
	return _build(source).get_mesh()


## Zahl der erzeugten Stufen einer Oberfläche, ohne das Original.
static func lod_count(source: Mesh, surface: int = 0) -> int:
	return _build(source).get_surface_lod_count(surface)


static func _build(source: Mesh) -> ImporterMesh:
	var importer: ImporterMesh = ImporterMesh.from_mesh(source)
	importer.generate_lods(_NORMAL_MERGE_ANGLE, _NORMAL_SPLIT_ANGLE, [])
	return importer
