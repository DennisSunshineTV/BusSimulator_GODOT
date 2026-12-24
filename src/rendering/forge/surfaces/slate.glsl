#[compute]
#version 450
// Moselschiefer in Bogenschnittdeckung: rechts unten gerundete Steine im Halbversatz.
// values[0], values[1]: dunkler und heller Schiefer, values[2].xy: Steine je Kachel
#include "../noise.glslinc"
#include "../surface.glslinc"

float stone_edge(vec2 at, vec2 cell) {
	// Abstand zum Rand eines Steins, dessen Oberkante unter der Reihe darüber verschwindet.
	float radius = cell.y * 0.92;
	vec2 corner = vec2(cell.x - radius, cell.y - radius);
	float edge = min(min(at.x, cell.x - at.x), cell.y - at.y);
	if (at.x > corner.x && at.y > corner.y) {
		edge = radius - length(at - corner);
	}
	return edge;
}

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[2].xy;
	vec2 cell = settings.tile / grid;
	vec2 p = uv * grid;
	float ragged = 0.0022 * fbm(uv, ivec2(48), 3, 0.6, seed + 1u);
	ivec2 id = ivec2(0);
	vec2 at = vec2(0.0);
	float edge = -1.0;
	float depth = 0.0;
	// Oben liegt der Stein der eigenen Reihe; in seiner Rundung scheint der darunter durch.
	for (int k = 0; k < 3 && edge < 0.0; k++) {
		int row = int(floor(p.y)) + k;
		float x = p.x + 0.5 * float(row & 1) + 0.12 * (rnd(wrap(ivec2(0, row), ivec2(1, int(grid.y))), seed) - 0.5);
		id = wrap(ivec2(int(floor(x)), row), ivec2(grid));
		at = vec2(fract(x), p.y - float(row) + 0.0) * cell;
		edge = k == 0 ? stone_edge(at, cell) + ragged : 1.0;
		depth = float(k);
	}
	float along = at.y / cell.y;
	float cleave = fbm(uv, ivec2(13, 26), 5, 0.62, seed + 2u);
	float fine = fbm(uv, ivec2(120, 200), 2, 0.6, seed + 3u);
	float tone = rnd(id, seed + 4u);
	vec3 slate = mix(settings.values[0].rgb, settings.values[1].rgb, tone * tone);
	slate *= mix(vec3(0.96, 0.99, 1.06), vec3(1.04, 1.0, 0.96), rnd(id, seed + 5u));
	s.albedo = slate * (1.0 + 0.16 * cleave + 0.08 * fine);
	float chip = 1.0 - smoothstep(0.0, 0.004, edge);
	s.albedo *= mix(1.0, 1.25, chip * step(depth, 0.5));
	vec2 tilt = (rnd2(id, seed + 6u) - 0.5) * 0.035;
	s.height = 0.0065 * (along - depth) + dot(at - cell * 0.5, tilt) + 0.0011 * cleave + 0.0002 * fine;
	s.height -= 0.0018 * chip;
	s.light = mix(0.55, 1.0, smoothstep(0.0, 0.012, at.y + depth * 0.004));
	s.roughness = 0.52 + 0.1 * cleave + 0.12 * tone;
}
