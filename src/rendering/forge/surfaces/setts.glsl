#[compute]
#version 450
// Kleinpflaster aus Basalt in Segmentbögen.
// values[0], values[1]: dunkler und heller Stein, values[2].xyz: Bögen je Kachel,
// Reihen je Kachel, Steine je Bogen
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	float arcs = settings.values[2].x;
	float rows = settings.values[2].y;
	float stones = settings.values[2].z;
	float warp = fbm(uv, ivec2(14), 3, 0.5, seed);
	float x = uv.x * arcs;
	float side = fract(x) * 2.0 - 1.0;
	float y = uv.y * rows + side * side * 2.3 + 0.16 * warp;
	int row = int(floor(y));
	float along = (fract(x) + 0.012 * warp) * stones + 0.5 * float(row & 1);
	ivec2 id = wrap(ivec2(int(floor(x)) * 64 + int(floor(along)), row), ivec2(int(arcs) * 64, int(rows)));
	vec2 cell = vec2(settings.tile / arcs / stones, settings.tile / rows);
	vec2 inside = vec2(fract(along), fract(y)) * cell;
	vec2 half_size = cell * 0.5 - mix(0.003, 0.0075, rnd(id, seed + 1u));
	float ragged = 0.003 * fbm(uv, ivec2(58), 3, 0.6, seed + 2u);
	vec2 q = abs(inside - cell * 0.5 - (rnd2(id, seed + 3u) - 0.5) * 0.006) - half_size + 0.016;
	float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.016 + ragged;
	float face = smoothstep(0.002, -0.004, outside);
	float dome = smoothstep(0.004, -0.03, outside);
	float grit = fbm(uv, ivec2(200), 3, 0.65, seed + 4u);
	vec3 stone = mix(settings.values[0].rgb, settings.values[1].rgb, pow(rnd(id, seed + 5u), 1.5));
	stone *= mix(vec3(0.94, 0.98, 1.08), vec3(1.08, 1.0, 0.92), rnd(id, seed + 6u));
	stone *= 1.0 + 0.2 * grit;
	vec3 filling = srgb(0.34, 0.31, 0.27) * (1.0 + 0.35 * grit);
	s.albedo = mix(filling, stone, face);
	vec2 tilt = (rnd2(id, seed + 7u) - 0.5) * 0.09;
	s.height = mix(-0.009 + 0.0015 * grit, 0.0075 * dome + dot(inside - cell * 0.5, tilt) + 0.0009 * grit, face);
	s.roughness = mix(0.96, 0.62, face * dome);
}
