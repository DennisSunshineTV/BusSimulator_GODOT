#[compute]
#version 450
// Geschnittene Hecke: dicht an dicht liegende kleine Blätter.
// values[0]: Tiefe, values[1..3]: dunkle, mittlere und helle Blätter,
// values[4]: Blätter je Kante, Schlankheit, Anteil brauner Blätter
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[4].x);
	float slim = settings.values[4].y;
	float broad = fbm(uv, ivec2(4), 4, 0.55, seed + 1u);
	s.albedo = settings.values[0].rgb;
	s.height = -0.03;
	s.roughness = 0.95;
	s.light = 0.25;
	float top = -1.0;
	const int LAYERS = 5;
	for (int layer = 0; layer < LAYERS; layer++) {
		uint salt = seed + 90u * uint(layer + 1);
		vec2 p = uv * float(count) + vec2(0.41, 0.23) * float(layer);
		ivec2 base = ivec2(floor(p));
		for (int k = 0; k < 9; k++) {
			ivec2 near = base + ivec2(k % 3 - 1, k / 3 - 1);
			ivec2 id = wrap(near, ivec2(count));
			vec2 center = vec2(near) + rnd2(id, salt);
			vec2 to = turn(-TAU * rnd(id, salt + 1u)) * (p - center);
			float size = mix(0.5, 0.85, rnd(id, salt + 2u));
			float along = to.x / size;
			float side = to.y / size;
			if (abs(along) > 1.0 || abs(side) > slim * (1.0 - along * along) * (1.0 - 0.25 * along)) {
				continue;
			}
			float level = 0.55 * rnd(id, salt + 3u) + 0.55 * float(layer) / float(LAYERS) + 0.12 * broad;
			if (level < top) {
				continue;
			}
			top = level;
			float tone = clamp(rnd(id, salt + 4u) * 0.6 + level * 0.5, 0.0, 1.0);
			vec3 leaf = tone < 0.5 ? mix(settings.values[1].rgb, settings.values[2].rgb, tone * 2.0)
				: mix(settings.values[2].rgb, settings.values[3].rgb, tone * 2.0 - 1.0);
			if (rnd(id, salt + 5u) < settings.values[4].z) {
				leaf = srgb(0.42, 0.33, 0.17);
			}
			float rib = 1.0 - smoothstep(0.02, 0.06, abs(side));
			s.albedo = leaf * (1.0 + 0.22 * rib) * mix(0.55, 1.05, level);
			vec2 tilt = (rnd2(id, salt + 6u) - 0.5) * 1.6;
			float unit = settings.tile / float(count);
			s.height = 0.03 * level + unit * 0.35 * dot(vec2(along, side), tilt) * size;
			s.roughness = 0.58;
			s.light = mix(0.35, 1.0, clamp(level * 1.1, 0.0, 1.0));
		}
	}
}
