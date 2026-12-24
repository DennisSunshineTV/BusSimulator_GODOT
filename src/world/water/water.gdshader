shader_type spatial;
render_mode cull_back;
// Bäche und Teiche: trübes Wasser mit bewegter Oberfläche.
// COLOR.r = Fließgeschwindigkeit, UV.y = Strecke entlang des Bachs.

#include "res://src/rendering/weather/surface.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 flow = COLOR.r > 0.1 ? UV : world_position.xz;
	vec2 drift = COLOR.r > 0.1 ? vec2(0.0, -TIME * COLOR.r * 0.55) : vec2(TIME * 0.05, TIME * 0.03);
	vec2 a = texture(macro_noise, (flow + drift) / 2.6).rg;
	vec2 b = texture(macro_noise, (flow * 1.7 + drift * 1.4 + 3.1) / 1.9).rg;
	vec2 tilt = (a + b - 1.0) * (COLOR.r > 0.1 ? 0.5 : 0.16);
	tilt += rain_ripples(world_position.xz, TIME, 1.0 - smoothstep(14.0, 38.0, length(VERTEX)));
	ALBEDO = mix(vec3(0.028, 0.036, 0.026), vec3(0.05, 0.05, 0.034), a.r);
	// Ufer und Bewuchs verdecken über schmalen Bächen den größten Teil des Himmels.
	AO = COLOR.r > 0.1 ? 0.22 : 0.9;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = COLOR.r > 0.1 ? 0.16 : 0.07;
	SPECULAR = COLOR.r > 0.1 ? 0.18 : 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(tilt.x, 1.0, tilt.y)), 0.0)).xyz);
}
