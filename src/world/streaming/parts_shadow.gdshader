shader_type spatial;
render_mode cull_disabled;
// Schatten aller festen Bauteile eines Stücks Kachel, gleich aus welchem Material.

#include "res://src/world/streaming/parts.gdshaderinc"

void vertex() {
#ifdef FROM_PARTS
	VERTEX = load_part(COLOR.a, VERTEX_ID).place;
	// Für Lampen gilt in jeder Entfernung die genaue Form, die schlichten lassen sie aus.
	bool is_lamp = PROJECTION_MATRIX[3][3] < 0.5;
	VERTEX *= is_lamp ? 1.0 : part_size(COLOR.a, MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX, PROJECTION_MATRIX);
#endif
}
