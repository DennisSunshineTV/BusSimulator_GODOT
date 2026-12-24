shader_type spatial;
// Leuchtscheibe der Straßenlaternen; brennt, sobald es dämmert.

global uniform vec4 town_lights;

void fragment() {
	ALBEDO = vec3(0.8, 0.79, 0.74);
	ROUGHNESS = 0.25;
	EMISSION = vec3(1.0, 0.8, 0.56) * town_lights.x * 5.0;
}
