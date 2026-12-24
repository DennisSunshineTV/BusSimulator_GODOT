shader_type spatial;
// Klare Scheiben an Geländern, Wartehallen und Gewächshäusern.

#include "res://src/world/streaming/parts.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.55, 0.62, 0.62, 0.22);

void vertex() {
	TAKE_PART
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
	ROUGHNESS = 0.05;
}
