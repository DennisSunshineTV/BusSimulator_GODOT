shader_type spatial;
// Landschaft außerhalb des Spielgebiets: Feld-, Wiesen- und Waldflächen aus der Ferne.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Farben der Feldfrüchte, siehe CropTable.
uniform sampler2D crop_table : filter_nearest, repeat_disable;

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
	bool is_forest = kind < 0.3;
	bool is_field = kind > 0.48;
	vec3 color = is_forest ? vec3(0.045, 0.07, 0.025) : vec3(0.075, 0.09, 0.03);
	if (is_field) {
		// Untere drei Bit: Frucht 1 bis 7, darüber die Variante.
		int crop = 1 + int(hash2(owner + 2.9).x * 6.99);
		vec4 look = texelFetch(crop_table, ivec2(0, crop + int(kind * 40.0) % 4 * 8), 0);
		color = mix(vec3(0.13, 0.09, 0.057), look.rgb, look.a);
	} else if (!is_forest) {
		color = wither(color, season_state.z);
	}
	color *= mix(0.75, 1.2, texture(macro_noise, world_position.xz / 700.0).r);
	color *= mix(1.0, 0.7, ground_weather.x);
	ALBEDO = mix(color, SNOW_COLOR, ground_weather.z * (is_forest ? 0.25 : 0.92));
	ALBEDO *= cloud_light(world_position, cloud_sun.y);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
