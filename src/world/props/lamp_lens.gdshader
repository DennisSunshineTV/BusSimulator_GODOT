shader_type spatial;
// Leuchtscheiben von Laternen und Ladenschildern; sie brennen, sobald es dämmert.
// COLOR: Farbe (sRGB), a = Leuchtstärke.

#include "res://src/world/streaming/parts.gdshaderinc"

global uniform vec4 town_lights;

void vertex() {
	TAKE_RIGID_PART
}

void fragment() {
	vec3 tone = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = vec3(0.8, 0.79, 0.74) * tone;
	ROUGHNESS = 0.25;
	EMISSION = vec3(1.0, 0.8, 0.56) * tone * town_lights.x * 5.0 * COLOR.a;
}
