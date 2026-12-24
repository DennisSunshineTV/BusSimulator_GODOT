#[compute]
#version 450
// Klinker im Läuferverband, 25 × 8,3 cm Rastermaß.
// values[0..2]: Brandfarben, values[3]: Mörtel, values[4].xy: Spalten und Reihen je Kachel
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[4].xy;
	vec2 cell = settings.tile / grid;
	vec2 p = uv * grid;
	int row = int(floor(p.y));
	p.x += 0.5 * float(row & 1);
	ivec2 id = wrap(ivec2(floor(p)), ivec2(grid));
	vec2 inside = fract(p) * cell;
	float rough = fbm(uv, ivec2(110), 3, 0.6, seed + 1u);
	float ragged = 0.0016 * fbm(uv, ivec2(60), 3, 0.55, seed + 2u);
	// Kein Stein liegt genau im Raster.
	vec2 shift = (rnd2(id, seed + 3u) - 0.5) * 0.003;
	vec2 half_size = cell * 0.5 - 0.0052;
	vec2 q = abs(inside - cell * 0.5 - shift) - half_size + 0.004;
	float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.004 + ragged;
	float face = smoothstep(0.0012, -0.0028, outside);

	float pick = rnd(id, seed + 4u);
	vec3 burnt = pick < 0.5 ? mix(settings.values[0].rgb, settings.values[1].rgb, pick * 2.0)
		: mix(settings.values[1].rgb, settings.values[2].rgb, (pick - 0.5) * 2.0);
	float scorch = smoothstep(0.1, 0.8, fbm(uv + rnd(id, 7u), ivec2(9, 22), 3, 0.5, seed + 5u));
	burnt *= mix(1.0, 0.68, scorch) * (1.0 + 0.14 * rough);
	Cell pit = cells(uv * 170.0, ivec2(170), 0.9, seed + 6u);
	float hole = (1.0 - smoothstep(0.1, 0.24, pit.near)) * step(0.8, rnd(pit.id, 8u));
	burnt *= mix(1.0, 0.55, hole);
	float sand = fbm(uv, ivec2(260), 2, 0.6, seed + 9u);
	vec3 mortar = settings.values[3].rgb * (1.0 + 0.2 * sand + 0.12 * rough);
	s.albedo = mix(mortar, burnt, face);
	vec2 tilt = (rnd2(id, seed + 10u) - 0.5) * 0.02;
	s.height = mix(0.0006 * sand, 0.0045 + 0.0006 * rough - 0.0016 * hole + dot(inside - cell * 0.5, tilt), face);
	s.roughness = mix(0.95, 0.78, face);
}
