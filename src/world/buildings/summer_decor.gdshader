shader_type spatial;
render_mode cull_disabled;
// Blumen und Markisen; nur in der warmen Jahreszeit zu sehen.

#include "res://src/rendering/weather/surface.gdshaderinc"

void vertex() {
	VERTEX *= step(0.55, season_state.x);
}

void fragment() {
	vec3 albedo = pow(COLOR.rgb, vec3(2.2));
	float roughness = 0.75;
	soak(albedo, roughness, 0.4, ground_weather.x * 0.7);
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	BACKLIGHT = albedo * 0.5;
}
