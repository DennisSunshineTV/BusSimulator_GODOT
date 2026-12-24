shader_type spatial;
render_mode cull_disabled;
// Zweigkarten. COLOR: r = Blattflattern, g = Schwingung, b = Kronenlicht, a = Zufallswert.
// INSTANCE_CUSTOM: rgb = Farbabweichung des Baums.

#include "wind.gdshaderinc"
#include "tree_fade.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normals : hint_normal, filter_linear_mipmap, repeat_disable;
// r = Verdeckung, g = Rauheit, b = Holz.
uniform sampler2D leaf_details : filter_linear_mipmap, repeat_disable;
// Derselbe Zweig ohne Laub; Laubgehölze tauschen im Herbst Karte für Karte.
uniform sampler2D twigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool is_deciduous = true;

varying vec3 crown_normal;
varying vec3 variation;
varying flat vec2 presence;
varying flat float sunlit;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	presence = tree_presence(
		root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz, is_shadow_view(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX)
	);
	vec3 moved = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	moved += wind_offset(root, VERTEX, COLOR.g, COLOR.r, TIME);
	// Ganz ausgeblendete Bäume fallen in einem Punkt zusammen.
	moved = min(presence.x, presence.y) > 0.0 ? moved : root;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
	crown_normal = MODEL_NORMAL_MATRIX * NORMAL;
	variation = INSTANCE_CUSTOM.rgb;
	sunlit = cloud_light(root, 0.5);
}

void fragment() {
	if (min(presence.x, presence.y) < 1.0 && is_faded_out(presence, FRAGCOORD.xy)) {
		discard;
	}
	// Je Karte ein eigener Zeitpunkt für Blattfall und Verfärbung.
	bool is_bare = is_deciduous && COLOR.a * 0.98 + 0.01 > season_state.x;
	// Etwas schärfer als üblich, damit Blätter und Lücken länger getrennt bleiben.
	vec4 leaf = is_bare ? texture(twigs, UV, -0.5) : texture(leaves, UV, -0.5);
	vec3 detail = texture(leaf_details, UV).rgb;
	float wood = is_bare ? 1.0 : detail.b;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaves, 0));

	vec3 color = is_bare ? leaf.rgb * 0.8 : leaf.rgb;
	if (is_deciduous && !is_bare) {
		float turned = clamp(season_state.y * 1.5 - COLOR.a * 0.5, 0.0, 1.0);
		vec3 autumn = mix(vec3(0.62, 0.38, 0.05), vec3(0.5, 0.15, 0.03), fract(COLOR.a * 7.0 + variation.r * 5.0));
		float tone = dot(leaf.rgb, vec3(0.3, 0.6, 0.1)) * 6.5;
		color = mix(color, autumn * tone, turned * (1.0 - wood));
	}
	color *= mix(variation, vec3(1.0), wood) * sunlit;
	color *= mix(1.0, 0.72, ground_weather.x);

	vec3 shape = normalize(crown_normal);
	float cover = snow_cover(0.45 + shape.y * 0.5, fract(COLOR.a * 3.0) * 0.5 + (1.0 - detail.r) * 0.4, ground_weather.z);
	cover *= is_bare ? 0.55 : 0.85;
	float light = COLOR.b * mix(0.75, 1.0, detail.r);
	ALBEDO = mix(color * mix(0.72, 1.05, COLOR.b), SNOW_COLOR, cover);
	// Gegenlicht scheint durch dünne Blätter, nicht durch Holz.
	BACKLIGHT = color * vec3(1.0, 1.05, 0.5) * 1.3 * mix(0.5, 1.0, light) * (1.0 - wood) * (1.0 - cover);
	AO = mix(0.45, 1.0, light);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(detail.g, 0.4, ground_weather.x * (1.0 - cover));
	SPECULAR = 0.3 * light;
	// Blattneigung aus der Textur auf der ruhigen Kronenrichtung.
	vec2 bump = texture(leaf_normals, UV).xy * 2.0 - 1.0;
	vec3 view_shape = normalize((VIEW_MATRIX * vec4(shape, 0.0)).xyz);
	NORMAL = normalize(view_shape + (normalize(TANGENT) * bump.x + normalize(BINORMAL) * bump.y) * 0.75);
}
