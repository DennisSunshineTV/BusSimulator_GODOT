shader_type spatial;
render_mode cull_disabled;
// Laubkarten. COLOR: r = Blattflattern, g = Schwingung, b = Verschattung im Kroneninneren,
// a = Zufallswert der Karte.
// INSTANCE_CUSTOM: rgb = Farbabweichung.

#include "wind.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Unbelaubte Zweige; Laubgehölze tauschen damit im Herbst ihre Blätter.
uniform sampler2D twigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 bark : source_color = vec3(0.3, 0.26, 0.22);
uniform float deciduous = 1.0;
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
	// Je Karte ein eigener Zeitpunkt für Blattfall und Verfärbung.
	bool is_bare = deciduous > 0.5 && COLOR.a * 0.98 + 0.01 > season_state.x;
	vec4 leaf = is_bare ? texture(twigs, UV) : texture(leaves, UV);
	// Kleinere Mipstufen verlieren Deckung; ausgleichen, sonst wirken ferne Kronen kahl.
	vec2 texel = UV * texture_size;
	float level = max(0.0, 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
	ALPHA = leaf.a * (1.0 + level * 0.28);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = texel;
	vec3 color = tint * variation * leaf.rgb * 1.9;
	if (is_bare) {
		color = bark * leaf.rgb * 1.5;
	} else if (deciduous > 0.5) {
		float turned = clamp(season_state.y * 1.5 - COLOR.a * 0.5, 0.0, 1.0);
		vec3 autumn = mix(vec3(0.5, 0.3, 0.05), vec3(0.42, 0.13, 0.03), fract(COLOR.a * 7.0 + variation.r * 5.0));
		color = mix(color, autumn * leaf.rgb * 1.5, turned);
	}
	color *= mix(1.0, 0.72, ground_weather.x);
	float cover = snow_cover(0.45 + normalize(crown_normal).y * 0.5, fract(COLOR.a * 3.0) * 0.5 + (1.0 - leaf.g) * 0.4, ground_weather.z);
	cover *= is_bare ? 0.55 : 0.85;
	ALBEDO = mix(color * mix(0.45, 1.0, COLOR.b), SNOW_COLOR, cover);
	BACKLIGHT = is_bare ? vec3(0.0) : color * 0.55 * COLOR.b * (1.0 - cover);
	AO = mix(0.35, 1.0, COLOR.b);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(0.68, 0.4, ground_weather.x * (1.0 - cover));
	SPECULAR = 0.22;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(crown_normal), 0.0)).xyz);
}
