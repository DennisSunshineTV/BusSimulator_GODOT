#[compute]
#version 450
// Abgeerntetes Getreidefeld: Stoppelreihen entlang y, dazwischen liegendes Stroh.
// values[0]: Boden, values[1], values[2]: dunkles und helles Stroh, values[3].x: Reihen
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int rows = int(settings.values[3].x);
	float crumb = fbm(uv, ivec2(100), 4, 0.65, seed + 1u);
	float broad = fbm(uv, ivec2(4), 4, 0.5, seed + 2u);
	s.albedo = settings.values[0].rgb * (1.0 + 0.4 * crumb + 0.15 * broad);
	s.height = 0.006 * crumb;
	s.roughness = 0.95;
	float top = -1.0;
	const int COUNT = 22;
	for (int layer = 0; layer < 5; layer++) {
		uint salt = seed + 60u * uint(layer + 1);
		vec2 p = uv * float(COUNT) + vec2(0.37, 0.61) * float(layer);
		ivec2 base = ivec2(floor(p));
		for (int k = 0; k < 9; k++) {
			ivec2 near = base + ivec2(k % 3 - 1, k / 3 - 1);
			ivec2 id = wrap(near, ivec2(COUNT));
			vec2 root = vec2(near) + rnd2(id, salt);
			float angle = TAU * rnd(id, salt + 1u);
			vec2 heading = vec2(cos(angle), sin(angle));
			vec2 to = p - root;
			float along = dot(to, heading);
			float span = mix(0.4, 1.0, rnd(id, salt + 2u));
			float across = abs(dot(to, vec2(-heading.y, heading.x))) * settings.tile / float(COUNT);
			float level = rnd(id, salt + 3u);
			if (abs(along) > span || across > 0.0022 || level < top) {
				continue;
			}
			top = level;
			s.albedo = mix(settings.values[1].rgb, settings.values[2].rgb, rnd(id, salt + 4u));
			s.height = 0.008 + 0.012 * level - across * 1.5;
			s.roughness = 0.6;
		}
	}
	// Stehende Halmstümpfe in dichten Reihen.
	vec2 q = uv * vec2(float(rows), float(rows) * 5.0);
	ivec2 id = wrap(ivec2(floor(q)), ivec2(rows, rows * 5));
	for (int k = 0; k < 5; k++) {
		uint salt = seed + 900u + uint(k) * 13u;
		vec2 at = vec2(0.5 + (rnd(id, salt) - 0.5) * 0.24, rnd(id, salt + 1u));
		vec2 away = (fract(q) - at) * settings.tile / vec2(float(rows), float(rows) * 5.0);
		float distance = length(away);
		if (distance < 0.0042) {
			s.albedo = mix(settings.values[1].rgb, settings.values[2].rgb, 0.4 + 0.6 * rnd(id, salt + 2u));
			s.albedo *= mix(0.4, 1.0, smoothstep(0.0012, 0.0024, distance));
			s.height = 0.05;
		}
	}
}
