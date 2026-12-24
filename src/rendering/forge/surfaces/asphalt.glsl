#[compute]
#version 450
// Splittmastixasphalt: flach gefahrene Körner bis 8 mm in dunklem Bindemittel.
// values[0]: Grundton des Bindemittels, a = Anteil sichtbarer Körner
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	float sand = fbm(uv, ivec2(300), 2, 0.6, seed + 1u);
	float cloud = fbm(uv, ivec2(5), 4, 0.55, seed + 2u);
	Cell stone = cells(uv * 270.0 + 0.25 * sand, ivec2(270), 0.9, seed);
	float worth = rnd(stone.id, 5u);
	float shown = step(1.0 - settings.values[0].a, worth);
	float top = smoothstep(0.03, 0.2, stone.edge) * shown;
	float tone = rnd(stone.id, 6u);
	vec3 rock = mix(vec3(0.075), vec3(0.26), tone * tone);
	rock *= mix(vec3(0.94, 0.98, 1.04), vec3(1.1, 1.0, 0.87), rnd(stone.id, 7u));
	vec3 binder = settings.values[0].rgb * (1.0 + 0.35 * sand);
	s.albedo = mix(binder, rock, top * 0.85) * (1.0 + 0.1 * cloud);
	s.height = 0.0013 * top * mix(0.7, 1.0, rnd(stone.id, 8u)) + 0.00035 * sand;
	s.roughness = mix(0.93, 0.8, top) - 0.03 * sand;
}
