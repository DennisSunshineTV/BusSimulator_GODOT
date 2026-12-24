#[compute]
#version 450
// Glatt geschalter Beton mit Lunkern, Schlieren und Stößen der Schaltafeln.
// values[0]: Farbton
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	float cloud = fbm(uv, ivec2(4), 5, 0.55, seed + 1u);
	float grain = fbm(uv, ivec2(190), 3, 0.6, seed + 2u);
	float streak = fbm(uv, ivec2(40, 3), 3, 0.5, seed + 3u);
	Cell hole = cells(uv * 46.0, ivec2(46), 0.95, seed + 4u);
	float radius = mix(0.03, 0.15, pow(rnd(hole.id, 5u), 3.0)) * step(0.5, rnd(hole.id, 6u));
	float pore = 1.0 - smoothstep(radius * 0.55, radius + 0.001, hole.near);
	// Schaltafeln 1 × 0,5 m: feiner Grat an den Stößen, jede Tafel etwas anders im Ton.
	vec2 panel = uv * settings.tile / vec2(1.0, 0.5);
	ivec2 board = wrap(ivec2(floor(panel)), ivec2(settings.tile / vec2(1.0, 0.5)));
	vec2 rim = min(fract(panel), 1.0 - fract(panel)) * vec2(1.0, 0.5);
	float crack = 1.0 - smoothstep(0.001, 0.004, min(rim.x, rim.y) + 0.0008 * grain);
	cloud += 0.5 * (rnd(board, seed + 7u) - 0.5);
	s.albedo = settings.values[0].rgb * (1.0 + 0.13 * cloud + 0.06 * grain + 0.07 * streak);
	s.albedo *= mix(1.0, 0.5, pore) * mix(1.0, 0.82, crack);
	s.height = 0.0005 * grain + 0.0006 * cloud - 0.003 * pore + 0.0008 * crack;
	s.roughness = 0.86 - 0.05 * cloud;
}
