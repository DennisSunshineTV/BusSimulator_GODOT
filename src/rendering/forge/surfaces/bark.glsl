#[compute]
#version 450
// Baumrinde, neutral getönt durch values[0] (Grund) und values[1] (Furchen oder Flecken).
// values[2].x: Art (0 rissig, 1 schuppig, 2 glatt, 3 Birke), .y: Furchentiefe in Metern
// u läuft um den Stamm, v aufwärts.
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int kind = int(settings.values[2].x + 0.5);
	float depth = settings.values[2].y;
	float fine = fbm(uv, ivec2(90, 60), 4, 0.65, seed + 1u);
	float cloud = fbm(uv, ivec2(4), 5, 0.55, seed + 2u);
	float face = 1.0;
	float height = 0.0;
	vec3 color = settings.values[0].rgb;
	if (kind == 0) {
		// Eiche und Obstbaum: lange, sich verzweigende Furchen.
		vec2 warp = 0.02 * vec2(fbm(uv, ivec2(7, 5), 4, 0.55, seed + 3u), 0.0);
		Cell plate = cells((uv + warp) * vec2(17.0, 5.0) + vec2(0.0, 0.0), ivec2(17, 5), 0.95, seed + 4u);
		float groove = ridge(uv + warp, ivec2(14, 4), 4, 0.55, seed + 5u);
		face = smoothstep(0.02, 0.24, plate.edge) * (1.0 - 0.75 * smoothstep(0.82, 1.0, groove));
		height = face * (0.7 + 0.3 * rnd(plate.id, 6u)) + 0.2 * fine;
	} else if (kind == 1) {
		// Fichte: kleine, abstehende Schuppen.
		vec2 warp = 0.03 * vec2(fbm(uv, ivec2(12), 4, 0.6, seed + 3u), fbm(uv, ivec2(12), 4, 0.6, seed + 13u));
		Cell scale = cells((uv + warp) * vec2(15.0, 19.0), ivec2(15, 19), 0.95, seed + 4u);
		Cell flake = cells((uv + warp * 1.7) * vec2(41.0, 47.0), ivec2(41, 47), 0.95, seed + 14u);
		face = smoothstep(0.0, 0.13, scale.edge) * mix(0.7, 1.0, smoothstep(0.0, 0.2, flake.edge));
		height = face * (0.4 + 0.6 * rnd(scale.id, 5u)) - 0.4 * scale.away.y + 0.18 * rnd(flake.id, 7u) + 0.15 * fine;
		color *= mix(0.72, 1.2, rnd(scale.id, 6u)) * mix(0.85, 1.15, rnd(flake.id, 8u));
	} else if (kind == 2) {
		// Buche: glatt mit flachen Querfalten und Flechten.
		float fold = fbm(uv, ivec2(4, 26), 3, 0.5, seed + 3u);
		height = 0.5 + 0.35 * fold + 0.12 * fine;
		float lichen = smoothstep(0.25, 0.6, fbm(uv, ivec2(9), 4, 0.55, seed + 4u));
		color = mix(color, settings.values[1].rgb, lichen * 0.55);
	} else {
		// Birke: weiß mit dunklen, waagerechten Korkporen und rissigen Flecken.
		vec2 p = uv * vec2(9.0, 34.0);
		Cell pore = cells(p, ivec2(9, 34), 0.95, seed + 3u);
		vec2 half_size = vec2(mix(0.12, 0.42, rnd(pore.id, 4u)), 0.09);
		float mark = smoothstep(1.0, 0.75, length(pore.away / half_size)) * step(0.35, rnd(pore.id, 5u));
		float scar = smoothstep(0.42, 0.62, fbm(uv, ivec2(5, 6), 5, 0.6, seed + 6u));
		float dark = max(mark * 0.85, scar);
		color = mix(color, settings.values[1].rgb, dark);
		height = 0.6 - 0.35 * mark + scar * (0.5 * fine) + 0.06 * fine;
	}
	s.albedo = color * (1.0 + 0.18 * fine + 0.14 * cloud);
	if (kind < 2) {
		s.albedo = mix(settings.values[1].rgb * (1.0 + 0.2 * fine), s.albedo, face);
	}
	s.height = depth * height;
	s.roughness = kind == 3 ? 0.72 : 0.93;
}
