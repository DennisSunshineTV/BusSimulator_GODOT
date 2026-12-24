shader_type spatial;
// Gelände: mischt Bodenarten aus einer Weltkarte mit unregelmäßigen Rändern.
// COLOR.r erzwingt Schotter (Bankette am Straßenrand).

#include "res://src/rendering/weather/surface.gdshaderinc"

const int GROUND_COUNT = 10;
const int GRAVEL = 6;

uniform sampler2DArray albedo_maps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_maps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_map : filter_nearest, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec2 map_origin;
uniform float map_step = 4.0;
uniform float tile_sizes[GROUND_COUNT];

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

int ground_at(ivec2 cell) {
	ivec2 size = textureSize(ground_map, 0);
	float value = texelFetch(ground_map, clamp(cell, ivec2(0), size - 1), 0).r;
	return min(int(value * 255.0 + 0.5) & 127, GROUND_COUNT - 1);
}

void add_ground(
	int kind, float weight, vec2 position, float mix_noise, float far, float calm,
	inout vec3 albedo, inout vec2 bump, inout vec3 orm
) {
	// Zwei verschieden große, gedrehte Kacheln verbergen die Wiederholung.
	float tile = tile_sizes[kind];
	vec3 uv_a = vec3(position / tile, float(kind));
	vec3 uv_b = vec3(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * position / (tile * 3.3), float(kind));
	float share = max(smoothstep(0.35, 0.65, mix_noise), far);
	vec3 color = mix(texture(albedo_maps, uv_a).rgb, texture(albedo_maps, uv_b).rgb, share);
	if (calm > 0.0) {
		color = mix(color, textureLod(albedo_maps, uv_b, 7.0).rgb, calm);
	}
	albedo += weight * color;
	orm += weight * mix(texture(orm_maps, uv_a).rgb, texture(orm_maps, uv_b).rgb, share);
	vec2 normal_a = texture(normal_maps, uv_a).xy * 2.0 - 1.0;
	bump += weight * normal_a * (1.0 - share * 0.7);
}

void fragment() {
	vec2 position = world_position.xz;
	vec2 broad = texture(macro_noise, position / 190.0).rg;
	vec2 medium = texture(macro_noise, position / 23.0).rg;
	vec2 fine = texture(macro_noise, position / 3.1).rg;
	float far = smoothstep(40.0, 220.0, length(VERTEX));
	// Weit weg zählt nur noch der mittlere Farbton, sonst wird die Kachelung sichtbar.
	float calm = smoothstep(70.0, 320.0, length(VERTEX)) * 0.9;

	vec2 jitter = (medium - 0.5) * 5.0 + (fine - 0.5) * 1.6;
	vec2 cell = (position + jitter - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec2 part = smoothstep(0.25, 0.75, fract(cell));
	int g00 = ground_at(corner);
	int g10 = ground_at(corner + ivec2(1, 0));
	int g01 = ground_at(corner + ivec2(0, 1));
	int g11 = ground_at(corner + ivec2(1, 1));

	vec3 albedo = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec2 bump = vec2(0.0);
	float soil = 1.0 - COLOR.r;
	if (COLOR.r > 0.004) {
		add_ground(GRAVEL, COLOR.r, position, medium.g, far, calm, albedo, bump, orm);
	}
	if (g00 == g10 && g00 == g01 && g00 == g11) {
		add_ground(g00, soil, position, medium.g, far, calm, albedo, bump, orm);
	} else {
		add_ground(g00, soil * (1.0 - part.x) * (1.0 - part.y), position, medium.g, far, calm, albedo, bump, orm);
		add_ground(g10, soil * part.x * (1.0 - part.y), position, medium.g, far, calm, albedo, bump, orm);
		add_ground(g01, soil * (1.0 - part.x) * part.y, position, medium.g, far, calm, albedo, bump, orm);
		add_ground(g11, soil * part.x * part.y, position, medium.g, far, calm, albedo, bump, orm);
	}

	float shade = mix(0.78, 1.18, broad.r) * mix(0.88, 1.12, medium.r);
	vec3 color = albedo * shade * mix(vec3(1.0), vec3(1.07, 1.0, 0.86), broad.g * 0.7);
	color = wither(color, season_state.z * 0.75 * (1.0 - COLOR.r));
	float roughness = orm.g;
	float dry_roughness = roughness;
	float metallic = 0.0;
	vec3 up = normalize(world_normal);
	vec3 normal = normalize(up + vec3(bump.x, 0.0, -bump.y));
	soak(color, roughness, 0.7, ground_weather.x * 0.85);
	// Halme und Krume streuen auch nass; nur offener Boden glänzt etwas.
	roughness = max(roughness, dry_roughness * 0.78);
	// Zuletzt ragen Schollen und Halme aus der Decke.
	float cover = snow_cover(up.y, clamp(medium.r * 0.45 + fine.g * 0.35 + (1.0 - orm.r) * 0.6, 0.0, 1.0), ground_weather.z);
	lay_snow(color, roughness, metallic, cover);
	vec3 drift = vec3(fine.r - 0.5, 0.0, fine.g - 0.5) * 0.3 * (1.0 - far);
	normal = normalize(mix(normal, normalize(up + drift), cover * 0.9));
	ALBEDO = color;
	AO = mix(orm.r, 1.0, cover);
	ROUGHNESS = roughness;
	SPECULAR = mix(0.25, 0.4, ground_weather.x);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
