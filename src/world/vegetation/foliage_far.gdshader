shader_type spatial;
render_mode cull_back;
// Vereinfachte Kronen und das geschlossene Kronendach ferner Wälder.
// COLOR: b = Verschattung, a = 0 für Stämme.

#include "res://src/rendering/weather/surface.gdshaderinc"

uniform vec3 bark : source_color = vec3(0.3, 0.26, 0.22);
uniform float deciduous = 1.0;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.3, 0.4, 0.15);
// 1 für Einzelbäume mit ausgefransten Rändern.
uniform float ragged = 1.0;
// 1 für das Kronendach: Einzelkronen werden aus Rauschen angedeutet.
uniform float canopy = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 variation;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	variation = canopy > 0.5 ? vec3(1.0) : INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 p = world_position;
	vec2 side = vec2(p.x + p.z * 0.7, p.y * 1.3 + p.z * 0.4);
	vec2 fine = texture(macro_noise, side / 9.0).rg;
	vec2 coarse = texture(macro_noise, side / 33.0 + 0.4).rg;
	vec3 normal = normalize(world_normal);
	float bare = deciduous * (1.0 - season_state.x);
	if (ragged > 0.5 && COLOR.a > 0.5) {
		// Kahle Kronen sind aus der Ferne ein lichter Schleier aus Zweigen.
		vec2 grain = texture(macro_noise, side / 2.1).rg;
		if (grain.r * 0.6 + fine.g * 0.4 < bare * 0.5) {
			discard;
		}
		float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
		if (rim < 0.5 * smoothstep(0.35, 0.75, fine.r)) {
			discard;
		}
	}
	vec3 color = tint * variation;
	color = mix(color, mix(vec3(0.24, 0.13, 0.025), vec3(0.17, 0.06, 0.015), fine.g), season_state.y * deciduous * (1.0 - bare));
	color = mix(color, bark * 0.42, bare);
	if (canopy > 0.5) {
		// Laub- und Nadelholzgruppen.
		float stand = smoothstep(0.42, 0.6, texture(macro_noise, p.xz / 310.0).g);
		color = mix(color, vec3(0.022, 0.042, 0.018), stand * 0.75);
		vec2 crowns = texture(macro_noise, p.xz / 58.0).rg;
		color *= mix(0.45, 1.35, smoothstep(0.3, 0.7, crowns.r));
		normal = normalize(normal + vec3(crowns.r - 0.5, 0.0, crowns.g - 0.5) * 1.6);
	}
	normal = normalize(normal + vec3(fine.r - 0.5, fine.g - 0.4, coarse.r - 0.5) * 0.9);
	color *= mix(0.8, 1.75, fine.g) * mix(0.6, 1.0, COLOR.b);
	if (COLOR.a < 0.5) {
		color = vec3(0.06, 0.05, 0.04);
	}
	color *= mix(1.0, 0.72, ground_weather.x);
	float cover = snow_cover(0.4 + normal.y * 0.5, fine.r, ground_weather.z) * mix(0.8, 0.4, bare);
	ALBEDO = mix(color, SNOW_COLOR, cover);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
