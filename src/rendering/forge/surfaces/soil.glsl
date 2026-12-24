#[compute]
#version 450
// Bearbeiteter Lössboden: Schollen, Krümel und einzelne Steine.
// values[0], values[1]: feuchter und trockener Boden, values[2].x: Schollen je Kachel,
// .y: Höhe der Schollen in Metern
#include "../noise.glslinc"
#include "../surface.glslinc"

float clods(vec2 uv, int count, uint salt) {
	vec2 warp = 0.3 * vec2(
		fbm(uv, ivec2(count), 3, 0.55, salt + 1u), fbm(uv, ivec2(count), 3, 0.55, salt + 2u)
	);
	Cell clod = cells(uv * float(count) + warp, ivec2(count), 0.95, salt);
	float size = mix(0.25, 1.0, rnd(clod.id, salt + 3u));
	return size * (1.0 - pow(1.0 - clamp(clod.edge * 2.6, 0.0, 1.0), 2.0));
}

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[2].x);
	float depth = settings.values[2].y;
	float broad = fbm(uv, ivec2(4), 5, 0.55, seed + 1u);
	float crumb = fbm(uv, ivec2(130), 4, 0.68, seed + 2u);
	float big = clods(uv, count, seed + 10u);
	float middle = clods(uv, count * 3, seed + 20u);
	float small = clods(uv, count * 8, seed + 30u);
	float height = 0.5 * big * smoothstep(-0.9, 0.2, broad) + 0.3 * middle + 0.13 * small + 0.07 * crumb;
	float dry = clamp(0.25 + 0.75 * height + 0.12 * broad + 0.18 * crumb, 0.0, 1.0);
	s.albedo = mix(settings.values[0].rgb, settings.values[1].rgb, dry);
	s.height = depth * height;
	Cell pebble = cells(uv * 34.0, ivec2(34), 0.95, seed + 40u);
	float radius = mix(0.08, 0.24, rnd(pebble.id, 4u));
	float shown = step(0.86, rnd(pebble.id, 5u)) * smoothstep(radius, radius * 0.75, pebble.near);
	s.albedo = mix(s.albedo, vec3(0.2, 0.19, 0.17) * mix(0.6, 1.5, rnd(pebble.id, 6u)), shown);
	s.height += shown * 0.006;
	s.roughness = 0.97;
}
