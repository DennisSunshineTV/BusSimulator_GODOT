shader_type spatial;
render_mode cull_disabled;
// Ferne Bäume als aufgestellte Bilder. Jede Texturebene zeigt ein Exemplar aus acht
// Richtungen, oben belaubt, unten kahl. INSTANCE_CUSTOM: rgb = Farbabweichung, a = Ebene.

#include "res://src/world/vegetation/tree_fade.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

const int KINDS = 32;
const float VIEWS = 8.0;

uniform sampler2DArray images : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray image_normals : filter_linear_mipmap, repeat_disable;
// Kantenlänge des Bildausschnitts in Metern je Ebene, negativ für immergrüne Arten.
uniform float image_sizes[KINDS];

varying flat vec3 layer_and_views;
varying flat float share;
varying flat vec3 variation;
varying flat vec2 presence;
varying flat vec4 turning;
varying flat float chance;
varying flat float sunlit;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	bool is_shadow = is_shadow_view(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX);
	presence = tree_presence(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz, is_shadow, PROJECTION_MATRIX);
	int layer = int(INSTANCE_CUSTOM.a + 0.5);
	// Im Schattendurchgang zeigt das Bild zur Sonne, sonst zum Auge.
	vec3 toward = is_shadow && PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz - root;
	toward.y = 0.0;
	toward = normalize(toward);
	vec3 right = vec3(toward.z, 0.0, -toward.x);
	float width = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	float size = abs(image_sizes[layer]);
	vec3 place = root + right * VERTEX.x * size * width + vec3(0.0, (VERTEX.y - 0.02) * size * tall, 0.0);
	place = min(presence.x, presence.y) > 0.0 ? place : root;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(place, 1.0)).xyz;

	// Blickrichtung im Bezugssystem des gedrehten Baums.
	vec2 axis = normalize(MODEL_MATRIX[0].xz);
	vec2 local = vec2(dot(toward.xz, axis), dot(toward.xz, vec2(-axis.y, axis.x)));
	float view = fract(atan(local.x, local.y) / TAU) * VIEWS;
	layer_and_views = vec3(float(layer), mod(floor(view), VIEWS), mod(floor(view) + 1.0, VIEWS));
	share = is_shadow ? round(fract(view)) : fract(view);
	variation = INSTANCE_CUSTOM.rgb;
	turning = vec4(right, 0.0);
	chance = fract(root.x * 0.137 + root.z * 0.311);
	sunlit = cloud_light(root, 0.5);
}

// Mischt die beiden Ansichten; meist genügt eine davon.
#define LOOK(result, map) \
	if (blend < 1.0) { result = textureGrad(map, at_a, step_x, step_y); } \
	if (blend > 0.0) { result = mix(result, textureGrad(map, at_b, step_x, step_y), blend); }

vec2 cell_uv(vec2 uv, float view, float is_bare) {
	vec2 cell = vec2(mod(view, 4.0), floor(view / 4.0) + 2.0 * is_bare);
	return (cell + uv) * 0.25;
}

void fragment() {
	if (min(presence.x, presence.y) < 1.0 && is_faded_out(presence, FRAGCOORD.xy)) {
		discard;
	}
	bool is_deciduous = image_sizes[int(layer_and_views.x)] > 0.0;
	float is_bare = is_deciduous && fract(chance * 5.0 + UV.y * 0.35 + UV.x * 0.2) * 0.9 + 0.05 > season_state.x ? 1.0 : 0.0;
	vec3 at_a = vec3(cell_uv(UV, layer_and_views.y, is_bare), layer_and_views.x);
	vec3 at_b = vec3(cell_uv(UV, layer_and_views.z, is_bare), layer_and_views.x);
	// Ableitungen vor der Zellwahl, sonst springt an Zellgrenzen die Mipstufe.
	vec2 step_x = dFdx(UV) * 0.25;
	vec2 step_y = dFdy(UV) * 0.25;
	float blend = smoothstep(0.3, 0.7, share);
	vec4 image = vec4(0.0);
	LOOK(image, images)
	ALPHA = image.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * 256.0;

	vec4 facing = vec4(0.5);
	LOOK(facing, image_normals)
	vec3 bump = normalize(facing.rgb * 2.0 - 1.0);
	vec3 right = turning.xyz;
	vec3 toward = vec3(-right.z, 0.0, right.x);
	vec3 normal = normalize(right * bump.x + vec3(0.0, bump.y, 0.0) + toward * bump.z);

	vec3 color = image.rgb * variation * sunlit;
	if (is_deciduous && is_bare < 0.5) {
		float turned = clamp(season_state.y * 1.4 - chance * 0.4, 0.0, 1.0);
		vec3 autumn = mix(vec3(0.62, 0.38, 0.05), vec3(0.5, 0.15, 0.03), fract(chance * 7.0));
		color = mix(color, autumn * dot(image.rgb, vec3(0.3, 0.6, 0.1)) * 6.5, turned);
	}
	color *= mix(1.0, 0.72, ground_weather.x);
	float cover = 0.0;
	if (ground_weather.z > 0.0) {
		// Wie auf den Zweigen der nahen Bäume: überall in der Krone, wo sie heller ist als ringsum.
		const vec3 TONE = vec3(0.3, 0.6, 0.1);
		vec4 around = textureLod(images, at_a, 4.0);
		float bright = dot(image.rgb, TONE) / max(dot(around.rgb, TONE) / max(around.a, 0.1), 0.002);
		cover = snow_cover(0.56 + normal.y * 0.06, 1.35 - bright * 0.8, ground_weather.z) * mix(0.85, 0.5, is_bare);
	}
	ALBEDO = mix(color, SNOW_COLOR, cover);
	BACKLIGHT = color * vec3(0.9, 1.0, 0.55) * 0.55 * (1.0 - is_bare) * (1.0 - cover);
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
