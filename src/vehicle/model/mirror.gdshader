shader_type spatial;
render_mode unshaded;
// Spiegelglas: seitenverkehrtes Kamerabild mit abgerundeten Ecken und dunklem Rand.

const float CORNER = 0.03;

uniform sampler2D image : filter_linear_mipmap;
uniform bool has_image = false;
uniform vec2 size = vec2(0.24, 0.42);

void fragment() {
	vec2 inset = max(abs(UV - 0.5) * size - (size * 0.5 - CORNER), 0.0);
	float reach = length(inset);
	if (reach > CORNER) {
		discard;
	}
	vec3 color = has_image ? texture(image, vec2(1.0 - UV.x, UV.y)).rgb : vec3(0.35, 0.4, 0.45);
	ALBEDO = mix(color * 0.92, vec3(0.01), smoothstep(CORNER - 0.008, CORNER - 0.004, reach));
}
