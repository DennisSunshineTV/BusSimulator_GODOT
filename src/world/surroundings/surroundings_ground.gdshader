shader_type spatial;
// Umland des Spielgebiets: Bodenarten und Äcker aus groben Karten, in denselben Farben wie das
// Gelände der Spielwelt aus der Ferne.

// Kantenlänge der Quadrate, aus denen die Schläge bestehen, siehe SurroundingsData.field_band.
#define FIELD_BAND 36.0

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/terrain/ground_tone.gdshaderinc"
#include "res://src/world/fields/fields.gdshaderinc"

const int GROUND_COUNT = 10;
const int GROUND_WATER = 9;
const vec3 BROADLEAF = vec3(0.046, 0.08, 0.016);
const vec3 CONIFER = vec3(0.02, 0.036, 0.012);
const vec3 BARE_TREES = vec3(0.031, 0.024, 0.017);
const vec3 WATER = vec3(0.016, 0.028, 0.03);
// Ziegelrot, Braun, Schiefer, Anthrazit.
const vec3 ROOFS[4] = {
	vec3(0.17, 0.068, 0.044), vec3(0.095, 0.05, 0.036), vec3(0.052, 0.056, 0.066), vec3(0.06, 0.058, 0.058)
};

uniform sampler2D ground_map : filter_nearest, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Mittlere Farbe je Bodenart, linear.
uniform vec3 ground_colors[GROUND_COUNT];
// In diesem Rechteck (Anfang, Ende) stehen Häuser als Körper; dahinter zeichnet der Boden Dächer.
uniform vec4 house_area;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

int ground_at(vec2 place) {
	ivec2 cell = ivec2(floor((place - map_origin) / map_step + 0.5));
	float value = texelFetch(ground_map, clamp(cell, ivec2(0), textureSize(ground_map, 0) - 1), 0).r;
	return int(value * 255.0 + 0.5);
}

vec3 field_color(vec2 place, vec2 broad, vec2 medium) {
	Field field = field_at(place);
	if (field.row == 0) {
		return wither(ground_colors[GROUND_MEADOW] * ground_tone(GROUND_MEADOW, broad, medium), season_state.z);
	}
	Crop crop = crop_of(field.row);
	vec3 leaves = crop.color * mix(0.84, 1.14, broad.r) * mix(0.9, 1.1, medium.r);
	return mix(ground_colors[crop.soil] * ground_tone(crop.soil, broad, medium), leaves, crop.cover);
}

vec3 forest_color(vec2 place) {
	vec2 crowns = texture(macro_noise, place / 58.0).rg;
	float stand = smoothstep(0.42, 0.6, texture(macro_noise, place / 310.0).g) * 0.75;
	float bare = 1.0 - season_state.x;
	vec3 leaf = mix(BROADLEAF, vec3(0.26, 0.12, 0.025), season_state.y * (1.0 - bare));
	vec3 color = mix(mix(leaf, BARE_TREES, bare), CONIFER, stand);
	return color * mix(0.45, 1.3, smoothstep(0.3, 0.7, crowns.r));
}

// Dächer auf versetzten Plätzen; blur ist die Breite eines Bildpunkts am Boden.
vec3 with_roofs(vec3 garden, vec2 place, float spacing, vec2 size, float density, float blur) {
	vec2 cell = floor(place / spacing);
	float chance = weather_hash(cell);
	float angle = weather_hash(cell + 31.0) * 3.0;
	vec2 away = place - (cell + 0.5 + 0.3 * (vec2(weather_hash(cell + 7.0), weather_hash(cell + 13.0)) - 0.5)) * spacing;
	away = vec2(dot(away, vec2(cos(angle), sin(angle))), dot(away, vec2(-sin(angle), cos(angle))));
	vec2 inside = smoothstep(size + blur, size - blur, abs(away) * 2.0);
	float share = chance < density ? inside.x * inside.y : 0.0;
	float vague = smoothstep(spacing * 0.35, spacing * 1.4, blur);
	share = mix(share, density * size.x * size.y / (spacing * spacing), vague);
	vec3 roof = mix(ROOFS[int(chance / max(density, 0.01) * 3.99) & 3], ROOFS[1] * 1.15, vague);
	return mix(garden, roof, share);
}

// Unterschiedlich gepflegte Gärten mit Hecken dazwischen und einzelnen Büschen.
vec3 with_gardens(vec3 lawn, vec2 place, float blur) {
	const vec2 PLOT = vec2(19.0, 27.0);
	const float HEDGE = 0.7;
	float turn = weather_hash(floor(place / 640.0)) * 1.57;
	vec2 turned = vec2(dot(place, vec2(cos(turn), sin(turn))), dot(place, vec2(-sin(turn), cos(turn))));
	vec2 cell = floor(turned / PLOT);
	vec2 inside = (0.5 - abs(turned / PLOT - cell - 0.5)) * PLOT;
	float care = weather_hash(cell);
	vec3 leaves = mix(mix(lawn, BARE_TREES, 0.45), BROADLEAF * 1.25, season_state.x);
	vec3 color = lawn * mix(0.86, 1.12, care);
	color = mix(color, ground_colors[GROUND_SOIL], step(0.88, care) * 0.45);
	color = mix(color, leaves, smoothstep(0.58, 0.7, texture(macro_noise, place / 13.0).g) * 0.55);
	float hedge = smoothstep(HEDGE + blur, max(HEDGE - blur, 0.0), min(inside.x, inside.y));
	hedge = mix(hedge * step(0.3, care), 0.09, smoothstep(2.0, 9.0, blur));
	return mix(color, leaves * 0.9, hedge * 0.8);
}

vec3 color_at(vec2 place, float blur, out float gloss) {
	vec2 broad = texture(macro_noise, place / BROAD_SCALE).rg;
	vec2 medium = texture(macro_noise, place / MEDIUM_SCALE).rg;
	int kind = ground_at(place + (medium - 0.5) * 16.0);
	gloss = 0.0;
	if (kind == GROUND_CROP) {
		return field_color(place, broad, medium);
	}
	if (kind == GROUND_FOREST) {
		return forest_color(place);
	}
	if (kind == GROUND_WATER) {
		gloss = 1.0;
		return WATER;
	}
	bool is_built = kind == GROUND_LAWN || kind == GROUND_PAVED;
	vec2 off = max(house_area.xy - place, place - house_area.zw);
	bool draws_roofs = max(off.x, off.y) > 0.0;
	kind = kind == GROUND_SCRUB ? GROUND_MEADOW : min(kind, GROUND_COUNT - 1);
	vec3 color = ground_colors[kind] * ground_tone(kind, broad, medium);
	if (kind == GROUND_ROCK) {
		// Geröll und Erde, wie in terrain.gdshader.
		float earth = smoothstep(0.4, 0.62, medium.g * 0.65 + broad.r * 0.35);
		color = mix(
			ground_colors[GROUND_GRAVEL] * ground_tone(GROUND_GRAVEL, broad, medium) * vec3(0.6, 0.52, 0.46),
			ground_colors[GROUND_SOIL] * ground_tone(GROUND_SOIL, broad, medium), earth
		);
	}
	if (kind == GROUND_MEADOW || kind == GROUND_LAWN) {
		color = wither(color, season_state.z);
	}
	if (kind == GROUND_LAWN) {
		color = with_gardens(color, place, blur);
	}
	if (is_built && draws_roofs) {
		color = kind == GROUND_LAWN
			? with_roofs(color, place, 23.0, vec2(12.0, 9.5), 0.72, blur)
			: with_roofs(color, place, 74.0, vec2(52.0, 34.0), 0.6, blur) * vec3(1.25, 1.35, 1.4);
	}
	return color;
}

void fragment() {
	vec2 position = world_position.xz;
	// Flach gesehen überspannt ein Bildpunkt viele Felder; Zwischenwerte verhindern Flimmern.
	vec2 step_x = dFdx(position);
	vec2 step_y = dFdy(position);
	vec2 longer = dot(step_x, step_x) > dot(step_y, step_y) ? step_x : step_y;
	float blur = min(length(step_x), length(step_y));
	int taps = clamp(int(length(longer) / map_step) + 1, 1, 5);
	vec3 color = vec3(0.0);
	float gloss = 0.0;
	for (int k = 0; k < taps; k++) {
		float shine;
		color += color_at(position + longer * ((float(k) + 0.5) / float(taps) - 0.5), blur, shine);
		gloss += shine;
	}
	color /= float(taps);
	gloss /= float(taps);
	float roughness = mix(1.0, 0.12, gloss);
	soak(color, roughness, 0.7, ground_weather.x * 0.85 * (1.0 - gloss));
	vec3 up = unit_normal(world_normal);
	float cover = snow_cover(up.y, 0.3 + 0.4 * texture(macro_noise, position / 41.0).r, ground_weather.z) * (1.0 - gloss);
	color = mix(color, SNOW_COLOR, cover);
	ALBEDO = color * cloud_light(world_position, dot(up, cloud_sun.xyz));
	ROUGHNESS = roughness;
	SPECULAR = mix(0.12, 0.5, gloss);
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
}
