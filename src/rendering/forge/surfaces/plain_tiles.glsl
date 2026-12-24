#[compute]
#version 450
// Biberschwanzdeckung: flache Ziegel mit rund geschnittener Unterkante, Halbversatz.
// Neutral hell, die Farbe gibt das Gebäude vor. values[0].xy: Ziegel je Kachel
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[0].xy;
	vec2 cell = settings.tile / grid;
	vec2 p = uv * grid;
	ivec2 id = ivec2(0);
	vec2 at = vec2(0.0);
	float edge = -1.0;
	float depth = 0.0;
	for (int k = 0; k < 2 && edge < 0.0; k++) {
		int row = int(floor(p.y)) + k;
		float x = p.x + 0.5 * float(row & 1);
		id = wrap(ivec2(int(floor(x)), row), ivec2(grid));
		at = vec2(fract(x), p.y - float(row)) * cell;
		float side = abs(at.x / cell.x - 0.5) * 2.0;
		float lower = cell.y * (1.0 - 0.34 * side * side);
		edge = k == 0 ? min(lower - at.y, min(at.x, cell.x - at.x) + step(at.y, 0.0)) : 1.0;
		depth = float(k);
	}
	float grain = fbm(uv, ivec2(160), 3, 0.6, seed + 1u);
	float stain = fbm(uv, ivec2(5), 4, 0.55, seed + 2u);
	float gap = 1.0 - smoothstep(0.0, 0.004, min(at.x, cell.x - at.x));
	float tone = mix(0.8, 1.12, rnd(id, seed + 3u));
	s.albedo = vec3(0.6 * tone * (1.0 + 0.07 * grain + 0.1 * stain)) * mix(1.0, 0.6, gap);
	float bow = at.x / cell.x - 0.5;
	s.height = 0.012 * (at.y / cell.y - depth) - 0.006 * bow * bow + 0.0006 * grain - 0.003 * gap;
	s.height += dot(at - cell * 0.5, (rnd2(id, seed + 4u) - 0.5) * 0.03);
	s.light = mix(0.5, 1.0, smoothstep(0.0, 0.02, at.y + depth * 0.02));
	s.roughness = 0.82 + 0.05 * grain;
}
