shader_type spatial;
render_mode cull_disabled;
// Laubkarten. COLOR: r = Blattflattern, g = Schwingung, b = Verschattung im Kroneninneren.
// INSTANCE_CUSTOM: rgb = Farbabweichung.

#include "wind.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.3, 0.4, 0.15);
uniform float texture_size = 256.0;

varying vec3 crown_normal;
varying vec3 variation;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 moved = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	moved += wind_offset(root, VERTEX, COLOR.g, COLOR.r, TIME);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
	crown_normal = MODEL_NORMAL_MATRIX * NORMAL;
	variation = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	// Kleinere Mipstufen verlieren Deckung; ausgleichen, sonst wirken ferne Kronen kahl.
	vec2 texel = UV * texture_size;
	float level = max(0.0, 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
	ALPHA = leaf.a * (1.0 + level * 0.28);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = texel;
	vec3 color = tint * variation * leaf.rgb * 1.9;
	ALBEDO = color * mix(0.45, 1.0, COLOR.b);
	BACKLIGHT = color * 0.55 * COLOR.b;
	AO = mix(0.35, 1.0, COLOR.b);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.68;
	SPECULAR = 0.22;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(crown_normal), 0.0)).xyz);
}
