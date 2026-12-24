#[compute]
#version 450
// Faltenwurf von Kleidung: lange weiche Falten, die sich verzweigen, und kleine Stauchfalten.
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 bend = 0.07 * vec2(
		fbm(uv, ivec2(3), 2, 0.5, seed + 1u), fbm(uv, ivec2(3), 2, 0.5, seed + 2u)
	);
	// Schräge Zugfalten in zwei Richtungen; der Kamm ist rund, das Tal eng.
	float a = ridge(uv + bend, ivec2(3, 5), 2, 0.42, seed + 3u);
	float b = ridge(uv.yx + bend.yx + 0.31, ivec2(4, 6), 2, 0.42, seed + 4u);
	float where = smoothstep(-0.35, 0.45, fbm(uv, ivec2(2), 2, 0.5, seed + 5u));
	float large = mix(pow(clamp(a, 0.0, 1.0), 4.0), pow(clamp(b, 0.0, 1.0), 4.0), where);
	float small = pow(clamp(ridge(uv + bend * 1.6, ivec2(9, 15), 2, 0.5, seed + 6u), 0.0, 1.0), 3.0);
	float busy = smoothstep(0.0, 0.6, fbm(uv, ivec2(4), 2, 0.5, seed + 7u));
	s.albedo = vec3(0.5);
	s.height = 0.0085 * large + 0.0026 * small * busy + 0.002 * fbm(uv, ivec2(5), 2, 0.5, seed + 8u);
	s.roughness = 0.9;
}
