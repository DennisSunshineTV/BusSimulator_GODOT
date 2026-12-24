#[compute]
#version 450
// Fassadenputz: Reibeputz mit 2 bis 3 mm Korn und den Rillen, die es beim Abziehen zieht.
// values[0]: Farbton
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 bent = uv + 0.004 * vec2(fbm(uv, ivec2(9), 3, 0.5, seed), fbm(uv, ivec2(9), 3, 0.5, seed + 9u));
	Cell grain = cells(bent * 190.0, ivec2(190), 0.95, seed + 1u);
	float bead = smoothstep(0.55, 0.05, grain.near) * mix(0.5, 1.0, rnd(grain.id, 2u));
	float groove = smoothstep(0.86, 1.0, ridge(bent, ivec2(70, 90), 2, 0.5, seed + 3u));
	float trowel = fbm(uv, ivec2(5), 4, 0.5, seed + 4u);
	float dust = fbm(uv, ivec2(240), 2, 0.6, seed + 5u);
	s.albedo = settings.values[0].rgb * (1.0 + 0.035 * trowel + 0.03 * dust + 0.05 * (bead - 0.5));
	s.albedo *= mix(1.0, 0.87, groove);
	s.height = 0.0011 * bead - 0.0013 * groove + 0.0012 * trowel + 0.0002 * dust;
	s.roughness = 0.92 + 0.04 * dust;
}
