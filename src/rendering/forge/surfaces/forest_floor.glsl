#[compute]
#version 450
// Waldboden: Buchen- und Eichenlaub in mehreren Lagen, Ästchen, Nadeln und Moos.
// values[0]: Humus, values[1..3]: Laubfarben, values[4]: Moos, values[5].x: Blätter je Kante
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	float crumb = fbm(uv, ivec2(120), 4, 0.66, seed + 1u);
	float broad = fbm(uv, ivec2(4), 4, 0.55, seed + 2u);
	s.albedo = settings.values[0].rgb * (1.0 + 0.45 * crumb);
	s.height = 0.004 * crumb;
	s.roughness = 0.97;
	s.light = 0.7;
	int count = int(settings.values[5].x);
	float top = -1.0;
	const int LAYERS = 5;
	for (int layer = 0; layer < LAYERS; layer++) {
		uint salt = seed + 80u * uint(layer + 1);
		vec2 p = uv * float(count) + vec2(0.37, 0.71) * float(layer);
		ivec2 base = ivec2(floor(p));
		for (int k = 0; k < 9; k++) {
			ivec2 near = base + ivec2(k % 3 - 1, k / 3 - 1);
			ivec2 id = wrap(near, ivec2(count));
			if (rnd(id, salt + 9u) < 0.12 + 0.2 * step(0.35, broad)) {
				continue;
			}
			vec2 center = vec2(near) + rnd2(id, salt);
			float angle = TAU * rnd(id, salt + 1u);
			vec2 to = turn(-angle) * (p - center);
			float size = mix(0.42, 0.72, rnd(id, salt + 2u));
			float along = to.x / size;
			if (abs(along) > 1.0) {
				continue;
			}
			bool oak = rnd(id, salt + 3u) < 0.3;
			float outline = (1.0 - along * along) * (oak ? 0.4 + 0.1 * sin(along * 17.0) : 0.52);
			float side = to.y / size;
			if (abs(side) > outline) {
				continue;
			}
			float level = rnd(id, salt + 4u) * 0.5 + float(layer) / float(LAYERS);
			if (level < top) {
				continue;
			}
			top = level;
			float pick = rnd(id, salt + 5u);
			vec3 leaf = pick < 0.5 ? mix(settings.values[1].rgb, settings.values[2].rgb, pick * 2.0)
				: mix(settings.values[2].rgb, settings.values[3].rgb, pick * 2.0 - 1.0);
			float rib = 1.0 - smoothstep(0.01, 0.035, abs(side));
			float vein = smoothstep(0.75, 1.0, abs(sin((along - abs(side) * 1.1) * 15.0)));
			leaf *= (1.0 + 0.3 * rib - 0.12 * vein) * (1.0 + 0.2 * crumb);
			float curl = mix(-0.6, 0.9, rnd(id, salt + 6u));
			s.albedo = leaf * mix(0.72, 1.0, level);
			s.height = 0.006 + 0.016 * level + settings.tile / float(count) * 0.12 * curl * (side * side * 3.0 + along * along * 0.5);
			s.height -= 0.0012 * rib;
			s.roughness = 0.68;
			s.light = mix(0.65, 1.0, level);
		}
	}
	for (int k = 0; k < 9; k++) {
		vec2 p = uv * 7.0;
		ivec2 near = ivec2(floor(p)) + ivec2(k % 3 - 1, k / 3 - 1);
		ivec2 id = wrap(near, ivec2(7));
		if (rnd(id, seed + 700u) > 0.55) {
			continue;
		}
		vec2 to = turn(-TAU * rnd(id, seed + 701u)) * (p - vec2(near) - rnd2(id, seed + 702u));
		float bend = 0.1 * sin(to.x * 5.0 + 6.0 * rnd(id, seed + 703u));
		float across = abs(to.y - bend) * settings.tile / 7.0;
		if (abs(to.x) < 0.75 && across < 0.005) {
			s.albedo = srgb(0.3, 0.25, 0.2) * (1.0 + 0.3 * crumb);
			s.height = 0.03 + sqrt(max(0.000025 - across * across, 0.0));
			s.roughness = 0.9;
			s.light = 1.0;
		}
	}
	float moss = smoothstep(0.35, 0.75, fbm(uv, ivec2(6), 5, 0.6, seed + 800u) + 0.12 * crumb);
	s.albedo = mix(s.albedo, settings.values[4].rgb * (1.0 + 0.5 * crumb), moss * 0.85);
	s.height = mix(s.height, 0.024 + 0.006 * crumb, moss);
	s.roughness = mix(s.roughness, 0.95, moss);
}
