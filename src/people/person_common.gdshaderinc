// Gemeinsame Hilfen für Haut, Stoff und Haar.

#include "res://src/rendering/emboss.gdshaderinc"

float grain_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(grain_hash(cell), grain_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(grain_hash(cell + vec2(0.0, 1.0)), grain_hash(cell + vec2(1.0, 1.0)), f.x), f.y
	);
}

// Weiche Fläche: 1 innerhalb, 0 außerhalb, mit Bildpunktbreite geglättet.
float inside(float distance_in, float blur) {
	return smoothstep(-blur, blur, distance_in);
}

float bump(float x, float width) {
	return exp(-x * x / (width * width));
}
