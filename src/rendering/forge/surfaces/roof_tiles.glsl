#[compute]
#version 450
// Frankfurter Pfannen: links die Wulst, daneben die flache Mulde mit Mittelsteg. Jede
// Reihe liegt auf der nächsten auf. Neutral hell, die Farbe gibt das Gebäude vor.
// values[0].xy: Pfannen je Kachel in Breite und Höhe
#include "../noise.glslinc"
#include "../surface.glslinc"

void surface(vec2 uv, inout Surface s) {
	uint seed = settings.seed;
	vec2 grid = settings.values[0].xy;
	vec2 cell = settings.tile / grid;
	vec2 p = uv * grid;
	ivec2 id = ivec2(floor(p));
	vec2 f = fract(p);
	// Die Unterkante ist leicht gerundet und jede Pfanne sitzt etwas anders.
	float lift = (rnd(id, seed + 1u) - 0.5) * 0.02;
	float u = f.x;
	float roll = u < 0.4 ? sin(u / 0.4 * PI) : 0.0;
	float valley = u >= 0.4 ? (u - 0.4) / 0.6 : 0.0;
	float shape = 0.036 * pow(max(roll, 0.0), 0.75);
	shape += 0.007 * exp(-pow((valley - 0.52) / 0.09, 2.0)) * step(0.4, u);
	shape += 0.012 * smoothstep(0.86, 1.0, valley);
	float seam = 1.0 - smoothstep(0.0, 0.018, abs(u - 0.4)) ;
	float lip_at = 1.0 - 0.018 * (1.0 - roll) + lift;
	float down = f.y;
	float over = step(lip_at, down);
	float slope = mix(down, down - 1.0, over);
	// Unterhalb der Kante beginnt schon die nächste Pfanne.
	float rise = 0.021 * slope;
	float round_edge = smoothstep(0.0, 0.05, abs(lip_at - down));
	float grain = fbm(uv, ivec2(150), 3, 0.6, seed + 2u);
	float stain = fbm(uv, ivec2(6, 3), 4, 0.55, seed + 3u);
	ivec2 owner = over > 0.5 ? wrap(id + ivec2(0, 1), ivec2(grid)) : id;
	float tone = mix(0.92, 1.05, rnd(owner, seed + 4u));
	s.albedo = vec3(0.62 * tone * (1.0 + 0.05 * grain + 0.07 * stain));
	// Regen spült die Wulst sauber, in der Mulde bleibt Schmutz.
	s.albedo *= mix(0.86, 1.03, smoothstep(0.0, 0.7, roll));
	s.albedo *= mix(1.0, 0.72, seam * 0.8);
	s.height = shape + rise + 0.0006 * grain - 0.004 * seam - 0.003 * (1.0 - round_edge) * (1.0 - over);
	s.light = mix(0.45, 1.0, smoothstep(0.0, 0.16, over > 0.5 ? 0.0 : f.y + (1.0 - lip_at)));
	s.roughness = 0.74 + 0.06 * grain - 0.05 * stain;
}
