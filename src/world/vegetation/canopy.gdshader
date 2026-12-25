shader_type spatial;
render_mode cull_back;
// Geschlossenes Kronendach der Wälder jenseits einzelner Bäume. COLOR.b = Verschattung.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/streaming/merged.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 broadleaf : source_color = vec3(0.25, 0.33, 0.14);
uniform vec3 conifer : source_color = vec3(0.16, 0.22, 0.12);
uniform vec3 bark : source_color = vec3(0.3, 0.26, 0.22);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	TAKE_TILE
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 p = world_position;
	vec2 side = vec2(p.x + p.z * 0.7, p.y * 1.3 + p.z * 0.4);
	vec2 fine = texture(macro_noise, side / 9.0).rg;
	vec2 crowns = texture(macro_noise, p.xz / 58.0).rg;
	float stand = smoothstep(0.42, 0.6, texture(macro_noise, p.xz / 310.0).g) * 0.75;
	float bare = 1.0 - season_state.x;
	vec3 leaf = mix(broadleaf, mix(vec3(0.3, 0.16, 0.03), vec3(0.22, 0.08, 0.02), fine.g), season_state.y * (1.0 - bare));
	leaf = mix(leaf, bark * 0.42, bare);
	vec3 color = mix(leaf, conifer, stand);
	color *= mix(0.45, 1.3, smoothstep(0.3, 0.7, crowns.r)) * mix(0.7, 1.5, fine.g) * mix(0.6, 1.0, COLOR.b);
	color *= mix(1.0, 0.72, ground_weather.x);
	vec3 normal = unit_normal(world_normal);
	normal = normalize(normal + vec3(crowns.r - 0.5, 0.0, crowns.g - 0.5) * 1.6);
	normal = normalize(normal + vec3(fine.r - 0.5, fine.g - 0.4, fine.r - fine.g) * 0.9);
	float cover = snow_cover(0.4 + normal.y * 0.5, fine.r, ground_weather.z) * mix(0.8, 0.4, bare * (1.0 - stand));
	ALBEDO = mix(color, SNOW_COLOR, cover) * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
