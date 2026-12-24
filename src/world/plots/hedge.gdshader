shader_type spatial;
render_mode cull_disabled;
// Zweige auf Hecken. COLOR: r = Zufallswert, g = Höhe innerhalb der Hecke, b = Wind.

#include "res://src/world/vegetation/wind.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normals : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_details : filter_linear_mipmap, repeat_disable;
// Hainbuche behält im Winter trockenes Laub.
uniform bool is_deciduous = false;
// Bis hierher sind Zweige zu sehen; davor lösen sie sich allmählich auf.
uniform float reach = 55.0;

varying vec3 hull_normal;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world += wind_offset(world, vec3(0.0, COLOR.g * 1.4, 0.0), 0.35, COLOR.b, TIME);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	hull_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec4 leaf = texture(leaves, UV, -0.4);
	vec3 detail = texture(leaf_details, UV).rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.45, 1.01, smoothstep(reach * 0.7, reach, length(VERTEX)));
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaves, 0));
	vec3 color = leaf.rgb * mix(0.82, 1.18, COLOR.r);
	if (is_deciduous) {
		float turned = clamp(season_state.y * 1.4 - COLOR.r * 0.4 + season_state.z, 0.0, 1.0);
		float tone = dot(leaf.rgb, vec3(0.3, 0.6, 0.1)) * 5.0;
		vec3 dry = mix(vec3(0.55, 0.36, 0.1), vec3(0.34, 0.2, 0.09), season_state.z);
		color = mix(color, dry * tone, turned * (1.0 - detail.b));
	}
	float light = mix(0.55, 1.0, COLOR.g) * mix(0.7, 1.0, detail.r);
	color *= mix(1.0, 0.72, ground_weather.x);
	vec3 shape = normalize(hull_normal);
	float cover = snow_cover(0.4 + shape.y * 0.6, COLOR.r * 0.5 + (1.0 - detail.r) * 0.4, ground_weather.z) * 0.85;
	ALBEDO = mix(color * light, SNOW_COLOR, cover);
	BACKLIGHT = color * vec3(0.9, 1.0, 0.45) * 0.7 * light * (1.0 - cover);
	AO = light;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(detail.g, 0.4, ground_weather.x * (1.0 - cover));
	SPECULAR = 0.3 * light;
	vec2 bump = texture(leaf_normals, UV).xy * 2.0 - 1.0;
	vec3 view_shape = normalize((VIEW_MATRIX * vec4(shape, 0.0)).xyz);
	NORMAL = normalize(view_shape + (normalize(TANGENT) * bump.x + normalize(BINORMAL) * bump.y) * 0.75);
}
