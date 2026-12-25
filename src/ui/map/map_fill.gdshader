shader_type canvas_item;
render_mode unshaded;
// Einfarbige Flächen der Karte.

#include "res://src/ui/map/map_window.gdshaderinc"

uniform vec4 tint : source_color;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	COLOR *= vec4(tint.rgb, tint.a * in_window(place));
}
