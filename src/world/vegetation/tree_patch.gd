class_name TreePatch
extends Node3D
## Vereinfachte Bäume einer Kachel. Hauptbild, Spiegel und Schatten brauchen sie bis in verschiedene
## Entfernungen; je Ansicht steht deshalb ein eigener Knoten auf denselben Daten. Ein gemeinsamer
## Knoten schickte im Wald jeden Baum durch alle Schattenkarten.

enum View { MAIN, MIRROR, SHADOW }

const _LAYERS: Dictionary[View, int] = {
	View.MAIN: RenderLayers.DETAIL, View.MIRROR: RenderLayers.MIRROR, View.SHADOW: RenderLayers.WORLD
}

var _library: VegetationLibrary
var _nodes: Dictionary[View, Array] = { View.MAIN: [], View.MIRROR: [], View.SHADOW: [] }


func _init(library: VegetationLibrary, batches: Array[PartSorter.Batch]) -> void:
	_library = library
	for batch: PartSorter.Batch in batches:
		for view: View in _nodes:
			_add_node(batch, view)
	library.detail_changed.connect(_set_ranges)
	_set_ranges()


func _add_node(batch: PartSorter.Batch, view: View) -> void:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = batch.instances
	node.material_override = batch.material
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.layers = _LAYERS[view]
	node.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if view == View.SHADOW
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_nodes[view].append(node)
	add_child(node)


## Die Reichweiten folgen der Grafikstufe.
func _set_ranges() -> void:
	for view: View in _nodes:
		var reach: float = _library.reduced_range() if view == View.MAIN else _library.plain_range()
		for node: MultiMeshInstance3D in _nodes[view]:
			# Gemessen wird bis zur Mitte des Teilstücks.
			var half: float = node.multimesh.custom_aabb.size.length() * 0.5
			node.visibility_range_end = reach + VegetationLibrary.FADE + half
