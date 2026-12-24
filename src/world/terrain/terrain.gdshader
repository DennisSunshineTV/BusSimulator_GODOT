shader_type spatial;
// Gelände: mischt Bodenarten aus einer Weltkarte mit unregelmäßigen Rändern.
// COLOR.r erzwingt Schotter, COLOR.g bewächst das Bankett auch neben Äckern mit Gras.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "ground_tone.gdshaderinc"

const int GROUND_COUNT = 10;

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

int ground_at(ivec2 cell, bool is_verge) {
	ivec2 size = textureSize(ground_map, 0);
	float value = texelFetch(ground_map, clamp(cell, ivec2(0), size - 1), 0).r;
	int kind = min(int(value * 255.0 + 0.5) & 127, GROUND_COUNT - 1);
	return is_verge && kind >= GROUND_CROP && kind <= GROUND_FOREST ? GROUND_MEADOW : kind;
}

// Die Ableitungen kommen von außen: Benachbarte Bildpunkte können verschiedene Böden zeigen,
// aus der Kachelgröße abgeleitete Mipstufen würden an der Grenze springen.
void add_ground(
	int kind, float weight, vec2 position, vec2 step_x, vec2 step_y, float mix_noise, float far,
	float calm, vec3 tone, inout vec3 albedo, inout vec2 bump, inout vec3 orm
) {
	if (weight < 0.004) {
		return;
	}
	// Zwei verschieden große, gedrehte Kacheln verbergen die Wiederholung.
	float tile = tile_sizes[kind];
	vec3 uv_a = vec3(position / tile, float(kind));
	// Bei Schotter bliebe die Steingröße sonst nicht glaubhaft.
	float coarser = kind == GROUND_GRAVEL ? 1.3 : 3.3;
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) / (tile * coarser);
	vec3 uv_b = vec3(turn * position, float(kind));
	vec2 a_x = step_x / tile;
	vec2 a_y = step_y / tile;
	float share = max(smoothstep(0.35, 0.65, mix_noise), far);
	vec3 color = vec3(0.0);
	vec3 surface = vec3(0.0);
	if (share < 0.99) {
		color = textureGrad(albedo_maps, uv_a, a_x, a_y).rgb * (1.0 - share);
		surface = textureGrad(orm_maps, uv_a, a_x, a_y).rgb * (1.0 - share);
		vec2 relief = textureGrad(normal_maps, uv_a, a_x, a_y).xy * 2.0 - 1.0;
		bump += weight * relief * (1.0 - share * 0.7);
	}
	if (share > 0.01) {
		vec2 b_x = turn * step_x;
		vec2 b_y = turn * step_y;
		color += textureGrad(albedo_maps, uv_b, b_x, b_y).rgb * share;
		surface += textureGrad(orm_maps, uv_b, b_x, b_y).rgb * share;
	}
	if (calm > 0.0) {
		color = mix(color, textureLod(albedo_maps, uv_b, 7.0).rgb, calm);
	}
	albedo += weight * color * tone;
	orm += weight * surface;
}

void fragment() {
	vec2 position = world_position.xz;
	vec2 step_x = dFdx(position);
	vec2 step_y = dFdy(position);
	vec2 broad = texture(macro_noise, position / BROAD_SCALE).rg;
	vec2 medium = texture(macro_noise, position / MEDIUM_SCALE).rg;
	vec2 fine = texture(macro_noise, position / 3.1).rg;
	float far = smoothstep(40.0, 220.0, length(VERTEX));
	// Weit weg zählt nur noch der mittlere Farbton, sonst wird die Kachelung sichtbar.
	float calm = smoothstep(70.0, 320.0, length(VERTEX)) * 0.9;

	vec2 jitter = (medium - 0.5) * 5.0 + (fine - 0.5) * 1.6;
	vec2 cell = (position + jitter - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec2 part = smoothstep(0.25, 0.75, fract(cell));
	bool is_verge = COLOR.g > 0.5;
	int g00 = ground_at(corner, is_verge);
	int g10 = ground_at(corner + ivec2(1, 0), is_verge);
	int g01 = ground_at(corner + ivec2(0, 1), is_verge);
	int g11 = ground_at(corner + ivec2(1, 1), is_verge);

	vec3 albedo = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec2 bump = vec2(0.0);
	// Schotter und Gras greifen unregelmäßig ineinander.
	float stones = smoothstep(0.35, 0.65, COLOR.r + (fine.r - 0.5) * 0.7 + (medium.g - 0.5) * 0.5);
	stones *= step(0.001, COLOR.r);
	float soil = 1.0 - stones;
	add_ground(
		GROUND_GRAVEL, stones, position, step_x, step_y, medium.g, far, calm,
		ground_tone(GROUND_GRAVEL, broad, medium), albedo, bump, orm
	);
	// Gleiche Böden zusammenfassen: Fast überall genügt dann ein einziger.
	vec4 weights = soil * vec4(
		(1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y
	);
	if (g10 == g00) {
		weights.x += weights.y;
		weights.y = 0.0;
	}
	if (g01 == g00) {
		weights.x += weights.z;
		weights.z = 0.0;
	} else if (g01 == g10) {
		weights.y += weights.z;
		weights.z = 0.0;
	}
	if (g11 == g00) {
		weights.x += weights.w;
		weights.w = 0.0;
	} else if (g11 == g10) {
		weights.y += weights.w;
		weights.w = 0.0;
	} else if (g11 == g01) {
		weights.z += weights.w;
		weights.w = 0.0;
	}
	ivec4 kinds = ivec4(g00, g10, g01, g11);
	for (int k = 0; k < 4; k++) {
		add_ground(
			kinds[k], weights[k], position, step_x, step_y, medium.g, far, calm,
			ground_tone(kinds[k], broad, medium), albedo, bump, orm
		);
	}

	vec3 color = wither(albedo, season_state.z * soil);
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
