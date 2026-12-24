shader_type spatial;
render_mode cull_back;
// Geparkte Autos. COLOR: Farbe (sRGB), a = 0 nimmt die Wagenfarbe des Exemplars.
// CUSTOM0: Rauheit, Metallanteil, Leuchtenart (1 Scheinwerfer, 2 Rückleuchte); deren UV in Metern.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

const float HEADLAMP = 1.0;
const float TAIL_LAMP = 2.0;

instance uniform vec4 paint : source_color = vec4(0.4, 0.4, 0.42, 1.0);

varying vec3 gloss;
varying vec3 world_normal;
varying vec3 world_position;

void vertex() {
	gloss = CUSTOM0.xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float disc(vec2 at, vec2 center, float radius) {
	return 1.0 - smoothstep(radius * 0.86, radius, distance(at, center));
}

// Dunkles Gehäuse mit zwei Linsen und einer hellen Tagfahrlichtleiste.
vec3 headlamp(vec2 at) {
	vec3 color = vec3(0.045, 0.047, 0.05);
	color = mix(color, vec3(0.42, 0.44, 0.46), disc(at, vec2(0.07, 0.075), 0.052));
	color = mix(color, vec3(0.12, 0.13, 0.15), disc(at, vec2(0.07, 0.075), 0.036));
	color = mix(color, vec3(0.38, 0.4, 0.42), disc(at, vec2(0.2, 0.07), 0.045));
	color = mix(color, vec3(0.12, 0.13, 0.15), disc(at, vec2(0.2, 0.07), 0.03));
	return mix(color, vec3(0.75), step(0.012, at.y) * step(at.y, 0.026));
}

vec3 tail_lamp(vec2 at, vec3 red) {
	float bands = smoothstep(0.35, 0.5, abs(fract(at.y / 0.055) - 0.5));
	return mix(red, red * 2.2 + 0.02, bands * 0.6);
}

void fragment() {
	bool is_paint = COLOR.a < 0.5;
	vec3 albedo = is_paint ? paint.rgb : linear_color(COLOR.rgb);
	float roughness = gloss.x;
	float metallic = gloss.y;
	if (gloss.z > 1.5) {
		albedo = tail_lamp(UV, albedo);
	} else if (gloss.z > 0.5) {
		albedo = headlamp(UV);
	}
	vec3 up = unit_normal(world_normal);
	roughness = mix(roughness, 0.12, ground_weather.x * 0.6 * step(0.1, roughness));
	float cover = snow_cover(up.y + 0.1, weather_hash(floor(world_position.xz * 9.0)) * 0.3, ground_weather.z);
	lay_snow(albedo, roughness, metallic, cover);
	ALBEDO = albedo * cloud_light(world_position, 0.5);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	CLEARCOAT = is_paint ? 1.0 - cover : 0.0;
	CLEARCOAT_ROUGHNESS = 0.05;
}
