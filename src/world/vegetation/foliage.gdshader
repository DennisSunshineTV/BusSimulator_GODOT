shader_type spatial;
render_mode cull_disabled;
// Zweigkarten. COLOR: r = Blattflattern, g = Schwingung, b = Kronenlicht, a = Zufallswert.
// INSTANCE_CUSTOM: rgb = Farbabweichung des Baums, a = Splitter in der Fassung aus Bauteilen.

#include "res://src/world/vegetation/wind.gdshaderinc"
#include "res://src/world/vegetation/tree_fade.gdshaderinc"
#include "res://src/world/streaming/parts.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

// leaf_details: r = Verdeckung, g = Rauheit, b = Holz. twigs: derselbe Zweig ohne Laub;
// Laubgehölze tauschen im Herbst Karte für Karte.
#ifdef FROM_PARTS
// Alle Arten in einem Material, je Art eine Ebene.
uniform sampler2DArray leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray leaf_normals : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray leaf_details : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray twigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float deciduous_layers[16];
varying flat float layer;
#define SPRIG_UV vec3(UV, layer)
#else
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normals : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_details : filter_linear_mipmap, repeat_disable;
uniform sampler2D twigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool is_deciduous = true;
#define SPRIG_UV UV
#endif

// Anteil der Karten, die Schatten werfen. Warfen ihn alle, lag der Wald samt Kronen im Dunkeln.
const vec2 SHADOW_SHARE = vec2(0.3, 0.7);
// Bis zu dieser Breite einer Schattenkarte in Metern sind einzelne Zweige zu erkennen.
const float SHADOW_WIDTH = 30.0;

varying vec3 crown_normal;
varying vec3 variation;
varying flat vec2 presence;
varying flat float sunlit;

void vertex() {
#ifdef FROM_PARTS
	PartVertex part = load_part(INSTANCE_CUSTOM.a, VERTEX_ID);
	VERTEX = part.place;
	NORMAL = part.normal;
	UV = part.uv;
	COLOR = part.color;
	TANGENT = unpack_direction(part.extra.x);
	BINORMAL = cross(part.normal, TANGENT) * sign(part.extra.y);
	layer = abs(part.extra.y) - 1.0;
#endif
	vec3 root = MODEL_MATRIX[3].xyz;
	bool is_shadow = is_shadow_view(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX);
	presence = tree_presence(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz, is_shadow, PROJECTION_MATRIX);
	float share = clamp(SHADOW_WIDTH * 0.5 * PROJECTION_MATRIX[0][0], SHADOW_SHARE.x, SHADOW_SHARE.y);
	bool is_shown = min(presence.x, presence.y) > 0.0 && (!is_shadow || COLOR.a < share);
	vec3 moved = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	moved += wind_offset(root, VERTEX, COLOR.g, COLOR.r);
	// Was nicht erscheint, fällt in einem Punkt zusammen.
	moved = is_shown ? moved : root;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
	crown_normal = MODEL_NORMAL_MATRIX * NORMAL;
	variation = INSTANCE_CUSTOM.rgb;
	sunlit = cloud_light(root, 0.5);
}

void fragment() {
	if (min(presence.x, presence.y) < 1.0 && is_faded_out(presence, FRAGCOORD.xy)) {
		discard;
	}
#ifdef FROM_PARTS
	bool is_deciduous = deciduous_layers[int(layer + 0.5)] > 0.5;
#endif
	// Je Karte ein eigener Zeitpunkt für Blattfall und Verfärbung.
	bool is_bare = is_deciduous && COLOR.a * 0.98 + 0.01 > season_state.x;
	// Etwas schärfer als üblich, damit Blätter und Lücken länger getrennt bleiben.
	vec4 leaf = is_bare ? texture(twigs, SPRIG_UV, -0.5) : texture(leaves, SPRIG_UV, -0.5);
	vec3 detail = texture(leaf_details, SPRIG_UV).rgb;
	float wood = is_bare ? 1.0 : detail.b;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaves, 0).xy);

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
	float cover = 0.0;
	if (ground_weather.z > 0.0) {
		// Schnee bleibt in jeder Höhe auf flachen Zweigen hängen, außen mehr als innen; an ihrer
		// Unterseite sieht man wenig davon. Am Rand des Zweigs schauen die Spitzen heraus.
		vec3 card = normalize(cross(TANGENT, BINORMAL));
		float lying = dot(card, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		float perch = abs(lying) * (lying * dot(card, VIEW) > 0.0 ? 1.0 : 0.6);
		float rim = max(abs(UV.x - 0.5) * 2.0, 1.0 - UV.y * 1.6);
		cover = snow_cover(
			0.38 + perch * 0.42 + COLOR.b * 0.08,
			fract(COLOR.a * 3.0) * 0.4 + rim * rim * 0.4 + (1.0 - detail.r) * 0.45, ground_weather.z
		) * (is_bare ? 0.55 : 0.85);
	}
	float light = COLOR.b * mix(0.75, 1.0, detail.r);
	ALBEDO = mix(color * mix(0.72, 1.05, COLOR.b), SNOW_COLOR, cover);
	// Gegenlicht scheint durch dünne Blätter, nicht durch Holz.
	BACKLIGHT = color * vec3(1.0, 1.05, 0.5) * 1.3 * mix(0.5, 1.0, light) * (1.0 - wood) * (1.0 - cover);
	AO = mix(0.45, 1.0, light);
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(detail.g, 0.4, ground_weather.x * (1.0 - cover));
	// Blätter zeigen in alle Richtungen: Die Krone als Ganzes glänzt kaum.
	SPECULAR = 0.15 * light;
	// Blattneigung aus der Textur auf der ruhigen Kronenrichtung.
	vec2 bump = texture(leaf_normals, SPRIG_UV).xy * 2.0 - 1.0;
	vec3 view_shape = normalize((VIEW_MATRIX * vec4(shape, 0.0)).xyz);
	NORMAL = normalize(view_shape + (normalize(TANGENT) * bump.x + normalize(BINORMAL) * bump.y) * 0.75);
}
