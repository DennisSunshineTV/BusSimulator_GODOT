#[compute]
#version 450
// Schotter und Kies: große Steine liegen auf kleineren, dazwischen Sand.
// values[0..2]: Gesteinsfarben, values[3].x: große Steine je Kachel
#include "../noise.glslinc"
#include "../surface.glslinc"

void layer(vec2 uv, int count, float share, float lift, uint salt, inout Surface s) {
	vec2 warp = 0.12 * vec2(
		gradient_noise(uv * float(count), ivec2(count), salt + 1u),
		gradient_noise(uv * float(count), ivec2(count), salt + 2u)
	);
	Cell stone = cells(uv * float(count) + warp, ivec2(count), 0.95, salt);
	if (rnd(stone.id, salt + 3u) > share) {
		return;
	}
	float size = settings.tile / float(count);
	float inner = stone.edge - mix(0.03, 0.12, rnd(stone.id, salt + 4u));
	if (inner <= 0.0) {
		return;
	}
	float dome = 1.0 - pow(1.0 - clamp(inner * 3.4, 0.0, 1.0), 2.0);
	vec2 tilt = (rnd2(stone.id, salt + 5u) - 0.5) * 0.5;
	float height = lift + size * (0.26 * dome + dot(stone.away, tilt) * 0.3);
	if (height < s.height) {
		return;
	}
	float pick = rnd(stone.id, salt + 6u);
	vec3 rock = pick < 0.45 ? settings.values[0].rgb : (pick < 0.8 ? settings.values[1].rgb : settings.values[2].rgb);
	float speckle = fbm(uv, ivec2(150), 3, 0.65, salt + 7u);
	s.albedo = rock * mix(0.72, 1.25, rnd(stone.id, salt + 8u)) * (1.0 + 0.2 * speckle);
	s.height = height + 0.0006 * speckle;
	s.roughness = 0.86;
}

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[3].x);
	float sand = fbm(uv, ivec2(230), 3, 0.65, seed + 1u);
	float cloud = fbm(uv, ivec2(5), 4, 0.5, seed + 2u);
	s.albedo = mix(settings.values[1].rgb, settings.values[0].rgb, 0.4) * 0.72 * (1.0 + 0.25 * sand);
	s.height = 0.0012 * sand + 0.003 * cloud;
	s.roughness = 0.96;
	float base = 0.003 * cloud;
	layer(uv, count * 4, 0.85, base - 0.001, seed + 100u, s);
	layer(uv, count * 2, 0.6, base, seed + 200u, s);
	layer(uv, count, 0.42, base + 0.001, seed + 300u, s);
	s.albedo *= 1.0 + 0.08 * cloud;
}
