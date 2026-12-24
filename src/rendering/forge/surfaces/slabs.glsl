#[compute]
#version 450
// Gehwegplatten aus Beton im Halbversatz, Fugen mit Sand, Schmutz und etwas Moos.
// values[0]: Betonton, values[1].xy: Platten je Kachel, .z: Fugenbreite in Metern
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[1].xy;
	float joint = settings.values[1].z;
	vec2 cell = settings.tile / grid;
	vec2 p = uv * grid;
	p.x += 0.5 * float(int(floor(p.y)) & 1);
	ivec2 id = wrap(ivec2(floor(p)), ivec2(grid));
	vec2 inside = fract(p) * cell;
	float grit = fbm(uv, ivec2(230), 3, 0.65, seed + 1u);
	float cloud = fbm(uv, ivec2(5), 5, 0.55, seed + 2u);
	float ragged = 0.0009 * fbm(uv, ivec2(80), 2, 0.6, seed + 3u);
	float edge = box_edge(inside, cell) + ragged;
	float face = smoothstep(joint * 0.5, joint * 0.5 + 0.0028, edge);
	float worn = smoothstep(joint * 0.5, joint * 0.5 + 0.02, edge);
	float tone = mix(0.86, 1.1, rnd(id, seed + 4u));
	vec3 beton = settings.values[0].rgb * tone * (1.0 + 0.12 * grit + 0.1 * cloud);
	beton *= mix(0.82, 1.0, worn);
	Cell pit = cells(uv * 210.0, ivec2(210), 0.95, seed + 5u);
	float speck = (1.0 - smoothstep(0.15, 0.4, pit.near)) * step(0.66, rnd(pit.id, 6u));
	beton *= mix(1.0, rnd(pit.id, 7u) < 0.5 ? 0.66 : 1.24, speck);
	// Dunkle Flecken: Kaugummi, Öl, alte Tropfen.
	Cell spot = cells(uv * 9.0, ivec2(9), 0.95, seed + 8u);
	float blot = (1.0 - smoothstep(0.05, 0.085, spot.near + 0.03 * grit)) * step(0.72, rnd(spot.id, 9u));
	beton *= mix(1.0, 0.7, blot);
	float moss = smoothstep(0.05, 0.5, fbm(uv, ivec2(7), 3, 0.5, seed + 10u));
	vec3 filling = mix(srgb(0.3, 0.27, 0.22), srgb(0.24, 0.27, 0.15), moss) * (1.0 + 0.25 * grit);
	s.albedo = mix(filling, beton, face);
	vec2 tilt = (rnd2(id, seed + 11u) - 0.5) * 0.012;
	s.height = mix(-0.0035 + 0.0008 * grit, dot(inside - cell * 0.5, tilt) + 0.0004 * grit - 0.0004 * speck, face);
	s.height -= 0.0012 * (1.0 - worn);
	s.roughness = mix(0.96, 0.83, face);
}
