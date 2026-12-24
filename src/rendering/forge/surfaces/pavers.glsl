#[compute]
#version 450
// Rechteckpflaster 20 × 10 cm im Fischgrätverband.
// values[0], values[1]: Steinfarben, values[2].x: Steinbreiten je Kachel (durch 4 teilbar)
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[2].x);
	float unit = settings.tile / float(count);
	vec2 p = uv * float(count);
	ivec2 c = ivec2(floor(p));
	vec2 f = p - vec2(c);
	int kind = ((c.x - c.y) % 4 + 4) % 4;
	vec2 at;
	vec2 size;
	ivec2 origin;
	if (kind < 2) {
		origin = c - ivec2(kind, 0);
		at = f + vec2(float(kind), 0.0);
		size = vec2(2.0, 1.0);
	} else {
		origin = c - ivec2(0, 3 - kind);
		at = f + vec2(0.0, float(3 - kind));
		size = vec2(1.0, 2.0);
	}
	ivec2 id = wrap(origin, ivec2(count));
	float grit = fbm(uv, ivec2(210), 3, 0.65, seed + 1u);
	float cloud = fbm(uv, ivec2(4), 5, 0.55, seed + 2u);
	float edge = box_edge(at, size) * unit + 0.0008 * fbm(uv, ivec2(90), 2, 0.6, seed + 3u);
	float face = smoothstep(0.0022, 0.0048, edge);
	float bevel = smoothstep(0.002, 0.011, edge);
	vec3 stone = mix(settings.values[0].rgb, settings.values[1].rgb, rnd(id, seed + 4u));
	stone *= mix(0.84, 1.14, rnd(id, seed + 5u)) * (1.0 + 0.15 * grit + 0.1 * cloud);
	float moss = smoothstep(0.1, 0.6, fbm(uv, ivec2(6), 3, 0.5, seed + 6u));
	vec3 filling = mix(srgb(0.33, 0.3, 0.25), srgb(0.24, 0.27, 0.15), moss) * (1.0 + 0.3 * grit);
	s.albedo = mix(filling, stone * mix(0.85, 1.0, bevel), face);
	vec2 tilt = (rnd2(id, seed + 7u) - 0.5) * 0.024;
	s.height = mix(-0.004 + 0.001 * grit, 0.0028 * bevel + dot((at - size * 0.5) * unit, tilt) + 0.0005 * grit, face);
	s.roughness = mix(0.96, 0.82, face);
}
