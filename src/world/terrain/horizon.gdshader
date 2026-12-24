shader_type spatial;
// Landschaft außerhalb des Spielgebiets: Feld-, Wiesen- und Waldflächen aus der Ferne.

#include "res://src/rendering/weather/surface.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void fragment() {
	vec2 position = world_position.xz / 320.0;
	vec2 cell = floor(position);
	float nearest = 9.0;
	vec2 owner = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 point = offset + hash2(cell + offset) - fract(position);
			float distance_to_point = dot(point, point);
			if (distance_to_point < nearest) {
				nearest = distance_to_point;
				owner = cell + offset;
			}
		}
	}
	float kind = hash2(owner + 7.3).x;
	vec3 color = vec3(0.13, 0.16, 0.05);
	if (kind < 0.3) {
		color = vec3(0.045, 0.07, 0.025);
	} else if (kind < 0.55) {
		color = vec3(0.3, 0.24, 0.11);
	} else if (kind < 0.72) {
		color = vec3(0.15, 0.1, 0.06);
	}
	bool is_forest = kind < 0.3;
	color = wither(color, season_state.z * 0.75);
	color *= mix(0.75, 1.2, texture(macro_noise, world_position.xz / 700.0).r);
	color *= mix(1.0, 0.7, ground_weather.x);
	ALBEDO = mix(color, SNOW_COLOR, ground_weather.z * (is_forest ? 0.25 : 0.92));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
