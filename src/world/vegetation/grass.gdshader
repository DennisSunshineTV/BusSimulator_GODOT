shader_type spatial;
render_mode cull_disabled;
// Halme rund um die Kamera. Jede Instanz steht auf einer festen Weltrasterzelle;
// Höhe und Bodenart kommen aus den Weltkarten, daher ist kein Nachladen nötig.

#include "wind.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"

const int MEADOW = 0;
const int LAWN = 1;
const int CROP = 2;
const int STUBBLE = 4;
const int FOREST = 5;
const int ROCK = 8;

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D ground_map : filter_nearest, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec2 map_origin;
uniform float map_step = 4.0;
uniform float spacing = 0.3;
uniform float reach = 40.0;

varying vec3 blade_color;
varying float blade_light;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Höhe auf denselben Dreiecken wie das Geländemesh.
float ground_height(vec2 place) {
	vec2 cell = (place - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec2 part = fract(cell);
	float h00 = texelFetch(height_map, corner, 0).r;
	float h11 = texelFetch(height_map, corner + ivec2(1, 1), 0).r;
	if (part.x > part.y) {
		float h10 = texelFetch(height_map, corner + ivec2(1, 0), 0).r;
		return h00 + (h10 - h00) * part.x + (h11 - h10) * part.y;
	}
	float h01 = texelFetch(height_map, corner + ivec2(0, 1), 0).r;
	return h00 + (h01 - h00) * part.y + (h11 - h01) * part.x;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 cell = floor(root.xz / spacing + 0.5);
	vec2 place = (cell + vec2(hash(cell), hash(cell + 57.0)) - 0.5) * spacing;
	float choice = hash(cell + 113.0);
	vec2 patches = textureLod(macro_noise, place / 23.0, 0.0).rg;
	ivec2 map_cell = ivec2(floor((place + (patches - 0.5) * 5.0 - map_origin) / map_step + 0.5));
	int ground = int(texelFetch(ground_map, map_cell, 0).r * 255.0 + 0.5);

	float size = 0.0;
	float width = 1.0;
	vec3 color = vec3(0.1);
	if (ground < 128) {
		if (ground == MEADOW) {
			size = mix(0.16, 0.42, patches.r);
			color = mix(vec3(0.085, 0.115, 0.03), vec3(0.19, 0.18, 0.07), smoothstep(0.4, 0.75, patches.g));
		} else if (ground == LAWN) {
			size = 0.075;
			color = vec3(0.075, 0.12, 0.03);
		} else if (ground == CROP) {
			// Im Winter steht nur die junge Saat.
			size = mix(0.62, 0.1, season_state.z);
			color = mix(vec3(0.2, 0.21, 0.06), vec3(0.09, 0.14, 0.035), season_state.z);
		} else if (ground == STUBBLE) {
			size = choice < 0.6 ? 0.13 : 0.0;
			color = vec3(0.36, 0.28, 0.13);
		} else if (ground == FOREST) {
			size = choice < 0.3 ? 0.28 : 0.0;
			width = 1.6;
			color = vec3(0.05, 0.085, 0.025);
		} else if (ground == ROCK) {
			size = choice < 0.08 ? 0.2 : 0.0;
			color = vec3(0.16, 0.15, 0.07);
		}
	}
	float distance_to_eye = distance(place, CAMERA_POSITION_WORLD.xz);
	size *= mix(0.65, 1.3, hash(cell + 211.0)) * (1.0 - smoothstep(reach * 0.65, reach, distance_to_eye));

	color = wither(color, ground == CROP ? 0.0 : season_state.z * 0.75);
	// Schnee drückt die Halme nieder, nur lange Spitzen schauen heraus.
	size = max(size - ground_weather.z * 0.2, 0.0) * (1.0 - 0.45 * ground_weather.z);
	color = mix(color * mix(1.0, 0.75, ground_weather.x), SNOW_COLOR, ground_weather.z * 0.35);

	float turn = choice * TAU;
	mat2 rotation = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	vec3 local = VERTEX;
	local.xz = rotation * local.xz * mix(0.7, 1.0, min(size * 3.0, 1.0)) * width;
	local.y *= size;
	vec3 world = vec3(place.x, ground_height(place) - 0.015, place.y);
	vec3 bend = wind_offset(world, local, 1.0, 0.0, TIME) * COLOR.r * size * 3.2;
	world += local + vec3(bend.x, -abs(bend.x + bend.z) * 0.3, bend.z);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + vec3(VERTEX - root) * 0.0001);
	blade_color = color * mix(0.75, 1.25, hash(cell + 307.0));
	blade_light = COLOR.r;
}

void fragment() {
	ALBEDO = blade_color * mix(0.55, 1.5, blade_light);
	BACKLIGHT = blade_color * 0.5 * blade_light;
	ROUGHNESS = mix(0.75, 0.45, ground_weather.x);
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
