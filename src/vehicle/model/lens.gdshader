shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never;
// Klare oder getönte Abdeckscheibe über Leuchten und Instrumenten: fast nur Spiegelung.
// COLOR.rgb ist die Tönung, COLOR.a ihre Deckkraft.

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	float cover = clamp(COLOR.a + fresnel * 0.6, 0.0, 1.0);
	ALBEDO = max(COLOR.rgb, vec3(0.0));
	ALPHA = cover;
	PREMUL_ALPHA_FACTOR = cover;
	ROUGHNESS = 0.04;
	SPECULAR = 0.6;
}
