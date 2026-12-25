shader_type spatial;
// Rinde; schwingt mit derselben Windfunktion wie das Laub.
// COLOR: g = Schwingung, b = Kronenlicht. UV in Metern.

#include "res://src/world/vegetation/wind.gdshaderinc"
#include "res://src/world/vegetation/tree_fade.gdshaderinc"
#include "res://src/world/streaming/parts.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"

#ifdef FROM_PARTS
// Alle Rinden in einem Material, je Rinde eine Ebene.
uniform sampler2DArray albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_map : filter_linear_mipmap, repeat_enable;
varying flat float layer;
#define BARK_UV vec3(UV, layer)
#else
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_enable;
#define BARK_UV UV
#endif
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying float height;
varying flat vec2 presence;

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
	presence = tree_presence(
		root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz, is_shadow_view(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX),
		PROJECTION_MATRIX
	);
	vec3 moved = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height = moved.y - root.y;
	moved += wind_offset(root, VERTEX, COLOR.g, 0.0);
	moved = min(presence.x, presence.y) > 0.0 ? moved : root;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
}

void fragment() {
	if (min(presence.x, presence.y) < 1.0 && is_faded_out(presence, FRAGCOORD.xy)) {
		discard;
	}
	vec3 albedo = texture(albedo_map, BARK_UV).rgb;
	vec3 orm = texture(orm_map, BARK_UV).rgb;
	vec2 patches = texture(macro_noise, UV * vec2(0.5, 0.22)).rg;
	albedo *= mix(0.78, 1.18, patches.r);
	// Algen und Moos am Fuß und auf der Nordseite.
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float moss = smoothstep(1.6, 0.0, height + patches.g * 1.2) * 0.55 + smoothstep(0.2, 0.9, -up.z) * 0.25;
	albedo = mix(albedo, vec3(0.09, 0.105, 0.045), moss * smoothstep(0.35, 0.65, patches.g));
	float roughness = orm.g;
	soak(albedo, roughness, 0.7, ground_weather.x * 0.8);
	float cover = smoothstep(0.35, 0.7, up.y + (patches.r - 0.5) * 0.4) * smoothstep(0.2, 0.7, ground_weather.z);
	ALBEDO = mix(albedo * mix(0.5, 1.0, COLOR.b), SNOW_COLOR, cover);
	ROUGHNESS = roughness;
	AO = orm.r * mix(0.4, 1.0, COLOR.b);
	SPECULAR = 0.25;
	NORMAL_MAP = texture(normal_map, BARK_UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
}
