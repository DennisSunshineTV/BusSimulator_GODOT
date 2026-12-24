#[compute]
#version 450
// Bruchsteinmauerwerk aus Basalt und Tuff. Lagerhaft geschichtet, Steine verschieden groß,
// Mörtel fast bündig. values[0..3]: Gesteinsfarben, values[4]: Mörtel,
// values[5].xy: Steine je Kachel
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[5].xy;
	vec2 warp = vec2(fbm(uv, ivec2(11), 4, 0.55, seed), fbm(uv, ivec2(11), 4, 0.55, seed + 31u));
	vec2 p = uv * grid + warp * vec2(0.17, 0.11);
	Cell stone = cells(p, ivec2(grid), 0.62, seed + 1u);
	vec2 cell = settings.tile / grid;
	float edge = stone.edge * min(cell.x, cell.y);
	float chip = 0.0035 * fbm(uv, ivec2(70), 3, 0.6, seed + 2u);
	float joint = mix(0.0025, 0.007, rnd(stone.id, seed + 3u));
	float face = smoothstep(joint, joint + 0.007, edge + chip);
	float bulge = smoothstep(joint, joint + 0.055, edge);

	float pick = rnd(stone.id, seed + 4u);
	vec3 rock = pick < 0.34 ? settings.values[0].rgb
		: (pick < 0.6 ? settings.values[1].rgb : (pick < 0.86 ? settings.values[2].rgb : settings.values[3].rgb));
	rock *= mix(0.78, 1.22, rnd(stone.id, seed + 5u));
	float body = fbm(uv + rnd2(stone.id, 9u), ivec2(24), 5, 0.62, seed + 6u);
	float fine = fbm(uv, ivec2(170), 3, 0.65, seed + 7u);
	rock *= 1.0 + 0.24 * body + 0.13 * fine;
	Cell pore = cells(uv * 130.0, ivec2(130), 0.95, seed + 8u);
	float hole = (1.0 - smoothstep(0.08, 0.26, pore.near)) * step(0.72, rnd(pore.id, 3u));
	rock *= mix(1.0, 0.6, hole);
	float sand = fbm(uv, ivec2(240), 2, 0.6, seed + 10u);
	vec3 mortar = settings.values[4].rgb * (1.0 + 0.16 * sand + 0.1 * body);
	s.albedo = mix(mortar, rock, face);
	vec2 tilt = (rnd2(stone.id, seed + 11u) - 0.5) * 0.11;
	float plane = dot(stone.away * cell, tilt);
	s.height = mix(0.0009 * sand - 0.002, 0.008 * bulge + plane + 0.0042 * body + 0.001 * fine - 0.0015 * hole, face);
	s.roughness = mix(0.95, 0.84, face);
}
