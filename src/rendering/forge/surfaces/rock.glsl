#[compute]
#version 450
// Angewitterter Basalt: Klüfte, Bänke und Schutt.
// values[0..2]: dunkle, mittlere und helle Partien
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 warp = 0.05 * vec2(fbm(uv, ivec2(5), 4, 0.55, seed), fbm(uv, ivec2(5), 4, 0.55, seed + 9u));
	float bulk = fbm(uv + warp, ivec2(4), 6, 0.55, seed + 1u);
	// Bänke liegen waagerecht und brechen senkrecht.
	Cell block = cells((uv + warp) * vec2(6.0, 11.0), ivec2(6, 11), 0.95, seed + 2u);
	Cell piece = cells((uv + warp * 1.6) * vec2(23.0, 31.0), ivec2(23, 31), 0.95, seed + 3u);
	float cleft = smoothstep(0.0, 0.16, block.edge + 0.05 * fbm(uv, ivec2(30), 3, 0.6, seed + 8u));
	float split = mix(1.0, smoothstep(0.0, 0.1, piece.edge), smoothstep(-0.2, 0.5, bulk));
	float grain = fbm(uv, ivec2(110), 4, 0.65, seed + 4u);
	float tone = clamp(0.45 + 0.4 * bulk + 0.2 * (rnd(block.id, 5u) - 0.5) + 0.2 * grain, 0.0, 1.0);
	s.albedo = tone < 0.5 ? mix(settings.values[0].rgb, settings.values[1].rgb, tone * 2.0)
		: mix(settings.values[1].rgb, settings.values[2].rgb, tone * 2.0 - 1.0);
	s.albedo *= mix(0.45, 1.0, cleft) * mix(0.75, 1.0, split);
	vec2 tilt = (rnd2(block.id, seed + 6u) - 0.5) * 0.9;
	s.height = 0.2 * bulk + 0.12 * cleft + 0.035 * split + 0.016 * grain + dot(block.away, tilt) * 0.3;
	s.height += dot(piece.away, rnd2(piece.id, seed + 7u) - 0.5) * 0.05;
	s.roughness = 0.9;
}
