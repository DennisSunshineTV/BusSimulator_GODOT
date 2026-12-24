shader_type spatial;
// Rinde; schwingt mit derselben Windfunktion wie das Laub.

#include "wind.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 color : source_color = vec3(0.3, 0.26, 0.22);
// Birkenrinde: dunkle Querstreifen auf Weiß.
uniform float bands = 0.0;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 moved = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	moved += wind_offset(root, VERTEX, COLOR.g, 0.0, TIME);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
}

void fragment() {
	float furrow = texture(macro_noise, vec2(UV.x * 0.9, UV.y * 0.09)).r;
	float band = texture(macro_noise, vec2(UV.x * 0.12, UV.y * 1.3)).g;
	vec3 albedo = color * mix(0.55, 1.35, smoothstep(0.3, 0.7, furrow));
	albedo = mix(albedo, color * mix(1.0, 0.12, smoothstep(0.58, 0.66, band)), bands);
	float roughness = 0.95;
	soak(albedo, roughness, 0.7, ground_weather.x * 0.8);
	vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float cover = smoothstep(0.35, 0.7, up.y + (furrow - 0.5) * 0.4) * smoothstep(0.2, 0.7, ground_weather.z);
	ALBEDO = mix(albedo * mix(0.6, 1.0, COLOR.b), SNOW_COLOR, cover);
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
}
