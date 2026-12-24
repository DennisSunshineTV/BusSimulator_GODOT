shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Leiterseil: Band, das sich zur Kamera dreht. NORMAL = Leitungsrichtung, UV.x = Seite.

const float RADIUS = 0.016;

varying float cover;

void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - center;
	vec3 side = normalize(cross(NORMAL, to_eye));
	float pixel = length(to_eye) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float half_width = max(RADIUS, pixel * 0.6);
	cover = clamp(RADIUS / half_width, 0.0, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(center + side * UV.x * half_width, 1.0)).xyz;
	NORMAL = normalize(to_eye);
}

void fragment() {
	ALBEDO = vec3(0.05, 0.052, 0.055);
	ALPHA = max(cover, 0.12);
	ROUGHNESS = 0.7;
}
