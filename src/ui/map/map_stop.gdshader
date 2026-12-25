shader_type canvas_item;
render_mode unshaded;
// Haltestellen der Karte: weiße Punkte mit dunklem Saum, in jedem Maßstab gleich groß. Endpunkte
// und der hervorgehobene Halt tragen die Farbe der Linie.

#include "res://src/ui/map/map_window.gdshaderinc"

const float RIM = 1.6;

uniform float next = -1.0; // Nummer des hervorgehobenen Halts
uniform vec4 tint : source_color;
uniform vec4 rim_color : source_color;

varying flat float radius;
varying flat float core;
varying vec2 offset;
varying vec2 place;

// UV: Ecke des Quadrats, CUSTOM0: Nummer des Halts und 1 für einen Endpunkt.
void vertex() {
	bool is_next = abs(CUSTOM0.x - next) < 0.5;
	bool is_end = CUSTOM0.y > 0.5;
	radius = is_next ? 8.0 : is_end ? 6.0 : 4.6;
	core = is_next || is_end ? radius - 3.0 : -1.0;
	offset = UV * (radius + RIM + 1.0);
	VERTEX += offset / zoom_of(MODEL_MATRIX);
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float away = length(offset);
	vec3 color = mix(vec3(1.0), tint.rgb, clamp(core + 0.5 - away, 0.0, 1.0));
	color = mix(rim_color.rgb, color, clamp(radius + 0.5 - away, 0.0, 1.0));
	COLOR *= vec4(color, clamp(radius + RIM + 0.5 - away, 0.0, 1.0) * in_window(place));
}
