#[compute]
#version 450
// Senkrechte Holzschalung, neutral hell zum Einfärben.
// values[0].xy: Bretter je Kachel, Länge der Stöße
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[0].x);
	float x = uv.x * float(count);
	ivec2 board = wrap(ivec2(floor(x), 0), ivec2(count, 1));
	float width = settings.tile / float(count);
	float across = fract(x) * width;
	float edge = min(across, width - across);
	float drift = rnd(board, seed + 1u);
	vec2 grain_uv = vec2(uv.x, uv.y + drift);
	// Äste drängen die Maserung zur Seite.
	vec2 knot_p = vec2(x, (uv.y + drift) * 5.0);
	ivec2 knot_id = wrap(ivec2(floor(knot_p)), ivec2(count, 5));
	vec2 knot = (fract(knot_p) - 0.5 - (rnd2(knot_id, seed + 2u) - 0.5) * vec2(0.4, 0.7))
		* vec2(width, settings.tile / 5.0);
	float has_knot = step(0.62, rnd(knot_id, seed + 3u));
	float ring = length(knot * vec2(1.0, 0.45));
	float push = has_knot * exp(-ring * ring * 1800.0);
	float wave = fbm(grain_uv, ivec2(count * 2, 3), 3, 0.5, seed + 4u);
	float fibre = fbm(grain_uv + vec2(0.006 * wave + 0.012 * push, 0.0), ivec2(count * 14, 5), 3, 0.6, seed + 5u);
	float vein = 0.5 + 0.5 * sin((across / width * 9.0 + wave * 3.0 + push * 7.0 + drift * 30.0) * TAU * 0.6);
	float hub = has_knot * (1.0 - smoothstep(0.005, 0.012, ring));
	float gap = smoothstep(0.0015, 0.005, edge);
	float tone = 0.62 * mix(0.8, 1.15, drift) * (1.0 + 0.16 * fibre + 0.1 * (vein - 0.5));
	tone *= mix(1.0, 0.45, hub) * mix(0.12, 1.0, gap);
	s.albedo = vec3(tone) * mix(vec3(1.0), vec3(1.05, 1.0, 0.94), rnd(board, seed + 6u));
	float cup = across / width - 0.5;
	s.height = gap * (0.012 - 0.004 * cup * cup + 0.0007 * fibre + 0.0004 * vein + 0.003 * rnd(board, seed + 7u));
	s.roughness = 0.84 + 0.06 * fibre;
}
