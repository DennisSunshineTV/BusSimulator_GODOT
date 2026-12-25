shader_type canvas_item;
render_mode unshaded;
// Straßen, Bäche, Gebäudekanten und Linienwege der Karte. Das Mesh liegt auf der Mittellinie;
// die Breite entsteht hier aus Metern und Mindestmaß, der Rand ist geglättet.

#include "res://src/ui/map/map_window.gdshaderinc"

uniform float zoom = 1.0; // Bildpunkte je Meter
uniform float casing = 0.0; // dunkler Saum in Bildpunkten
uniform vec4 colors[12] : source_color;
uniform float least[12]; // halbe Mindestbreite in Bildpunkten
uniform float passed = -1.0; // bis hier ist ein Linienweg gefahren
uniform vec4 passed_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);

varying flat vec4 tint;
varying flat float reach;
varying float across;
varying float along;
varying vec2 place;

void vertex() {
	int kind = int(CUSTOM0.w + 0.5);
	reach = max(CUSTOM0.x * zoom, least[kind]) + casing;
	tint = colors[kind];
	across = CUSTOM0.y * (reach + 1.0);
	along = CUSTOM0.z;
	VERTEX += UV * (reach + 1.0) / zoom;
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 color = mix(tint, passed_color, step(along, passed));
	COLOR = vec4(color.rgb, color.a * clamp(reach + 0.5 - abs(across), 0.0, 1.0) * in_window(place));
}
