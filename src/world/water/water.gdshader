shader_type spatial;
render_mode cull_back;
// Bäche, Teiche und Klärbecken: trübes Wasser mit bewegter Oberfläche.
// COLOR.r = 1 für Bäche; dann ist COLOR.g das Gefälle, COLOR.b die halbe Breite / 4 m und
// UV = (Lage quer, ±1 an der Uferlinie; Strecke entlang des Bachs).
// Sonst steht das Wasser: UV.x nennt den Abstand vom Ufer in Metern, COLOR.b = 1 ein Klärbecken.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/world/roads/pattern.gdshaderinc"

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Kieselbett: Farbe der Steine, dazwischen dunkler Schlamm.
vec3 pebbles(vec2 place, float size, float pixel) {
	vec2 p = place / size;
	vec2 cell = floor(p);
	float nearest = 9.0;
	float second = 9.0;
	vec3 stone = vec3(0.5);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 other = cell + vec2(float(x), float(y));
			vec3 roll = dice(other);
			float away = distance(p, other + 0.5 + (roll.xy - 0.5) * 0.75);
			if (away < nearest) {
				second = nearest;
				nearest = away;
				stone = roll;
			} else {
				second = min(second, away);
			}
		}
	}
	float body = smoothstep(0.02, 0.32, second - nearest);
	vec3 tone = mix(vec3(0.13, 0.115, 0.09), vec3(0.3, 0.285, 0.25), stone.z);
	tone = mix(tone, vec3(0.2, 0.13, 0.085), step(0.82, stone.x));
	vec3 calm = vec3(0.13, 0.12, 0.095);
	return mix(tone * mix(0.22, 1.0, body), calm, smoothstep(0.25, 1.0, pixel / size));
}

void fragment() {
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float away = length(VERTEX);
	float pixel = length(fwidth(world_position.xz));
	vec2 tilt;
	if (COLOR.r > 0.5) {
		float edge = max(COLOR.b * 4.0, 0.3);
		float rush = clamp(COLOR.g, 0.0, 1.0);
		vec2 flow = vec2(UV.x * edge, UV.y);
		vec2 drift = vec2(0.0, -TIME * mix(0.35, 1.1, rush));
		// Über Steinen kräuselt sich das Wasser an festen Stellen, dazwischen treibt es.
		vec2 a = texture(macro_noise, (flow * vec2(1.0, 0.45) + drift) / 1.7).rg;
		vec2 b = texture(macro_noise, (flow * vec2(1.6, 0.8) + drift * 1.5 + 3.1) / 1.1).rg;
		vec2 still = texture(macro_noise, world_position.xz / 1.3).rg;
		tilt = (a + b - 1.0) * mix(0.32, 0.75, rush) + (still - 0.5) * 0.22;
		float shore = 1.0 - UV.x * UV.x;
		float depth = clamp(shore * min(edge * 0.42, 0.5) + (still.r - 0.5) * 0.16, 0.0, 0.6);
		// Der Blick knickt an der Oberfläche ab; der Grund erscheint gehoben.
		vec2 ground = world_position.xz + eye.xz / max(-eye.y, 0.3) * depth * 0.6 + tilt * depth * 0.5;
		vec3 bed = mix(
			pebbles(ground, 0.13, pixel), pebbles(ground + 5.3, 0.34, pixel), step(0.56, still.g)
		);
		float path = depth / max(-eye.y, 0.35);
		vec3 color = mix(bed * 0.72, vec3(0.034, 0.036, 0.022), 1.0 - exp(-path * 2.6));
		float foam = smoothstep(0.66, 0.84, a.r * 0.6 + b.g * 0.5) * smoothstep(0.12, 0.6, rush + (still.r - 0.5) * 0.6);
		color = mix(color, vec3(0.5, 0.52, 0.5), foam * 0.75);
		// Am Rand liegt der Kies nur noch nass.
		float wet = smoothstep(0.0, 0.035, depth);
		ALBEDO = color;
		ROUGHNESS = mix(0.42, mix(0.07, 0.5, foam), wet);
		SPECULAR = mix(0.3, 0.5, wet);
		tilt *= wet;
		// Ufer und Bewuchs verdecken über schmalen Bächen einen Teil des Himmels.
		AO = 0.55;
		AO_LIGHT_AFFECT = 0.2;
	} else {
		vec2 drift = vec2(TIME * 0.05, TIME * 0.03);
		vec2 a = texture(macro_noise, (world_position.xz + drift) / 2.6).rg;
		vec2 b = texture(macro_noise, (world_position.xz * 1.7 + drift * 1.4 + 3.1) / 1.9).rg;
		vec2 still = texture(macro_noise, world_position.xz / 4.3).rg;
		tilt = (a + b - 1.0) * 0.16;
		vec3 color = mix(vec3(0.028, 0.036, 0.026), vec3(0.05, 0.05, 0.034), a.r);
		float rough = 0.07;
		if (COLOR.b > 0.5) {
			// Belebtschlamm: braun und undurchsichtig, mit dünnen Schaumschlieren.
			vec2 curl = world_position.xz + (still - 0.5) * 3.0;
			float foam = 1.0 - smoothstep(0.0, 0.09, abs(texture(macro_noise, curl / 7.0 + drift * 0.2).r - 0.5));
			foam *= smoothstep(0.42, 0.62, texture(macro_noise, world_position.xz / 19.0).g) * smoothstep(0.35, 0.6, a.g);
			color = mix(vec3(0.052, 0.044, 0.026), vec3(0.2, 0.185, 0.15), foam * 0.6);
			rough = mix(0.1, 0.5, foam);
		} else {
			// Zum Ufer hin wird es flach: Schlamm und Kiesel scheinen durch.
			float depth = clamp(UV.x * 0.34 + (still.r - 0.5) * 0.22, 0.0, 1.8);
			vec2 ground = world_position.xz + eye.xz / max(-eye.y, 0.3) * depth * 0.6 + tilt * depth;
			vec3 mud = mix(vec3(0.085, 0.07, 0.045), vec3(0.05, 0.052, 0.028), still.g);
			vec3 bed = mix(mud, pebbles(ground, 0.2, pixel), smoothstep(0.52, 0.66, still.g) * 0.8);
			color = mix(bed * 0.75, color, 1.0 - exp(-depth / max(-eye.y, 0.35) * 2.4));
			// In stillen Winkeln treiben Wasserlinsen.
			float calm = smoothstep(2.9, 0.3, UV.x) * smoothstep(0.54, 0.62, texture(macro_noise, world_position.xz / 27.0).r);
			float leaves = calm * smoothstep(0.5, 0.56, still.r * 0.55 + texture(macro_noise, world_position.xz / 0.9).g * 0.5);
			color = mix(color, vec3(0.075, 0.12, 0.022), leaves * 0.85);
			rough = mix(rough, 0.55, leaves);
			tilt *= smoothstep(0.0, 0.05, depth) * (1.0 - leaves);
		}
		ALBEDO = color;
		AO = 0.9;
		ROUGHNESS = rough;
		SPECULAR = 0.5;
	}
	tilt += rain_ripples(world_position.xz, TIME, 1.0 - smoothstep(14.0, 38.0, away));
	tilt *= 1.0 / (1.0 + away * 0.03);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(tilt.x, 1.0, tilt.y)), 0.0)).xyz);
}
