#[compute]
#version 450
// Kurzfloriger Velours. values[0], values[1]: dunkler und heller Faden
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 p = uv * 160.0;
	float weave = 0.5 + 0.5 * sin(p.x * TAU * 0.5) * sin(p.y * TAU * 0.5);
	float pile = fbm(uv, ivec2(170), 3, 0.65, seed + 1u);
	float worn = fbm(uv, ivec2(6), 4, 0.5, seed + 2u);
	s.albedo = mix(settings.values[0].rgb, settings.values[1].rgb, clamp(0.5 + 0.4 * pile + 0.25 * worn, 0.0, 1.0));
	s.height = 0.0004 * weave + 0.0005 * pile;
	s.roughness = 0.97;
}
