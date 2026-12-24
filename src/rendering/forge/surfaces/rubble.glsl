#[compute]
#version 450
// Bruchsteinmauerwerk aus Basalt, lagerhaft geschichtet: Reihen verschiedener Höhe, darin
// Steine verschiedener Länge, manche in zwei flache Steine geteilt, Mörtel fast bündig.
// values[0..3]: Gesteinsfarben, values[4]: Mörtel, values[5]: Reihen, Steine je Reihe
#include "../noise.glslinc"
#include "../surface.glslinc"

// Lage einer Fuge zwischen zwei Reihen oder Steinen, in Zellen.
float joint_at(int number, int count, int row, uint salt, float jitter) {
	return float(number) + (rnd(ivec2((number + count) % count, row), salt) - 0.5) * jitter;
}

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int rows = int(settings.values[5].x);
	int columns = int(settings.values[5].y);
	vec2 warp = vec2(fbm(uv, ivec2(9), 3, 0.5, seed), fbm(uv, ivec2(9), 3, 0.5, seed + 31u));
	vec2 fine_warp = vec2(fbm(uv, ivec2(42), 3, 0.55, seed + 3u), fbm(uv, ivec2(42), 3, 0.55, seed + 33u));
	vec2 p = uv * vec2(columns, rows) + warp * vec2(0.06, 0.13) + fine_warp * vec2(0.05, 0.07);

	int row = int(floor(p.y));
	if (p.y < joint_at(row, rows, 0, seed + 41u, 0.55)) { row -= 1; }
	if (p.y >= joint_at(row + 1, rows, 0, seed + 41u, 0.55)) { row += 1; }
	float low = joint_at(row, rows, 0, seed + 41u, 0.55);
	float high = joint_at(row + 1, rows, 0, seed + 41u, 0.55);
	int line = (row + rows) % rows;
	float x = p.x + rnd(ivec2(line, 5), seed + 43u) * float(columns);
	int column = int(floor(x));
	if (x < joint_at(column, columns, line, seed + 47u, 0.7)) { column -= 1; }
	if (x >= joint_at(column + 1, columns, line, seed + 47u, 0.7)) { column += 1; }
	float left = joint_at(column, columns, line, seed + 47u, 0.7);
	float right = joint_at(column + 1, columns, line, seed + 47u, 0.7);
	ivec2 id = ivec2((column + 2 * columns) % columns, line);
	// Jeder vierte Platz ist mit zwei flachen Steinen gefüllt.
	int half_stone = 0;
	if (rnd(id, seed + 53u) < 0.27) {
		float middle = mix(low, high, mix(0.4, 0.6, rnd(id, seed + 59u)));
		if (p.y < middle) { high = middle; } else { low = middle; half_stone = 1; }
	}
	id += ivec2(half_stone * 61, 0);
	vec2 cell = settings.tile / vec2(columns, rows);
	vec2 to = min(vec2(x - left, p.y - low), vec2(right - x, high - p.y)) * cell;
	// Abgerundete Ecken.
	float corner = mix(0.012, 0.035, rnd(id, seed + 61u));
	vec2 inner = max(corner - to, vec2(0.0));
	float edge = min(min(to.x, to.y), corner - length(inner));

	float chip = 0.0035 * fbm(uv, ivec2(70), 3, 0.6, seed + 2u);
	float joint = mix(0.004, 0.009, rnd(id, seed + 5u));
	float face = smoothstep(joint, joint + 0.006, edge + chip);
	float bulge = smoothstep(joint, joint + 0.05, edge);

	float pick = rnd(id, seed + 4u);
	vec3 rock = pick < 0.46 ? settings.values[0].rgb
		: (pick < 0.8 ? settings.values[1].rgb : (pick < 0.94 ? settings.values[2].rgb : settings.values[3].rgb));
	rock *= mix(0.8, 1.2, rnd(id, seed + 6u));
	float body = fbm(uv + rnd2(id, 9u), ivec2(24), 5, 0.62, seed + 7u);
	float fine = fbm(uv, ivec2(170), 3, 0.65, seed + 8u);
	rock *= 1.0 + 0.24 * body + 0.13 * fine;
	Cell pore = cells(uv * 130.0, ivec2(130), 0.95, seed + 9u);
	float hole = (1.0 - smoothstep(0.08, 0.26, pore.near)) * step(0.72, rnd(pore.id, 3u));
	rock *= mix(1.0, 0.6, hole);
	float sand = fbm(uv, ivec2(240), 2, 0.6, seed + 10u);
	vec3 mortar = settings.values[4].rgb * (1.0 + 0.16 * sand + 0.12 * body);
	s.albedo = mix(mortar, rock, face);
	vec2 tilt = (rnd2(id, seed + 11u) - 0.5) * 0.1;
	vec2 away = (vec2(x, p.y) - 0.5 * vec2(left + right, low + high)) * cell;
	s.height = mix(
		0.0009 * sand - 0.002,
		0.008 * bulge + dot(away, tilt) + 0.0042 * body + 0.001 * fine - 0.0015 * hole, face
	);
	s.roughness = mix(0.95, 0.84, face);
}
