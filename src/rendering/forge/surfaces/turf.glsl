#[compute]
#version 450
// Gras, Rasen und Getreide von oben: einzeln gezeichnete Halme in mehreren Lagen.
// values[0]: Boden, values[1..3]: dunkle, mittlere und helle Halme,
// values[4]: Büschel je Kachelkante, Halmbreite (m), Länge in Zellen, Anteil trockener Halme
// values[5]: Farbe trockener Halme
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	int count = int(settings.values[4].x);
	float width = settings.values[4].y;
	float reach = settings.values[4].z;
	float cell = settings.tile / float(count);
	float broad = fbm(uv, ivec2(4), 4, 0.55, seed + 1u);
	float crumb = fbm(uv, ivec2(110), 3, 0.65, seed + 2u);
	s.albedo = settings.values[0].rgb * (1.0 + 0.35 * crumb);
	s.height = 0.002 * crumb;
	s.roughness = 0.95;
	s.light = 0.55;
	float top = -1.0;
	const int LAYERS = 5;
	const int BLADES = 7;
	for (int layer = 0; layer < LAYERS; layer++) {
		uint salt = seed + 100u * uint(layer + 1);
		vec2 p = uv * float(count) + vec2(0.31, 0.57) * float(layer);
		ivec2 base = ivec2(floor(p));
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				ivec2 id = wrap(base + ivec2(x, y), ivec2(count));
				for (int blade = 0; blade < BLADES; blade++) {
					uint key = salt + uint(blade) * 17u;
					vec2 root = vec2(base + ivec2(x, y)) + rnd2(id, key);
					float angle = TAU * rnd(id, key + 1u);
					float length_cells = reach * mix(0.5, 1.0, rnd(id, key + 2u));
					vec2 heading = vec2(cos(angle), sin(angle));
					vec2 to = p - root;
					// Halme biegen sich zur Spitze hin.
					float along = dot(to, heading) / length_cells;
					if (along < 0.0 || along > 1.0) {
						continue;
					}
					float bend = (rnd(id, key + 3u) - 0.5) * 0.7 * along * along * length_cells;
					float across = (dot(to, vec2(-heading.y, heading.x)) - bend) * cell;
					float half_width = width * 0.5 * (1.0 - pow(along, 2.2)) * mix(0.7, 1.3, rnd(id, key + 4u));
					if (abs(across) > half_width) {
						continue;
					}
					float level = rnd(id, key + 5u) * 0.6 + 0.4 * float(layer) / float(LAYERS) + 0.25 * sin(along * PI);
					if (level < top) {
						continue;
					}
					top = level;
					float tone = rnd(id, key + 6u) + 0.22 * broad;
					vec3 green = tone < 0.5 ? mix(settings.values[1].rgb, settings.values[2].rgb, tone * 2.0)
						: mix(settings.values[2].rgb, settings.values[3].rgb, clamp(tone * 2.0 - 1.0, 0.0, 1.0));
					if (rnd(id, key + 7u) < settings.values[4].w) {
						green = settings.values[5].rgb * mix(0.7, 1.15, rnd(id, key + 8u));
					}
					float rib = 1.0 - 0.22 * (1.0 - smoothstep(0.0, half_width * 0.4, abs(across)));
					s.albedo = green * mix(0.66, 1.14, along) * mix(0.72, 1.06, clamp(level, 0.0, 1.0)) * rib;
					s.height = 0.004 + 0.016 * level * sin(min(along * 1.4, 1.0) * PI * 0.5);
					s.height -= 0.3 * abs(across);
					s.light = mix(0.72, 1.0, clamp(level, 0.0, 1.0));
					s.roughness = 0.72;
				}
			}
		}
	}
}
