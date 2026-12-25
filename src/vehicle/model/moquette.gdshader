shader_type spatial;
// Sitzbezug: gewebtes Muster aus kleinen Rauten in den Farben der Lackierung.

uniform vec3 base : source_color = vec3(0.05, 0.07, 0.13);
uniform vec3 accent : source_color = vec3(0.1, 0.35, 0.6);
uniform float openness = 0.45;

#include "cabin_light.gdshaderinc"

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = abs(NORMAL);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

void fragment() {
	vec2 uv = facing.y > 0.6 ? place.xz : (facing.x > facing.z ? place.zy : place.xy);
	vec2 cell = uv / 0.045;
	cell = vec2(cell.x + cell.y, cell.x - cell.y);
	float pick = hash(floor(cell));
	vec2 local = abs(fract(cell) - 0.5);
	float blur = clamp(length(fwidth(cell)), 0.02, 1.0);
	float diamond = 1.0 - smoothstep(0.3 - blur * 0.5, 0.3 + blur * 0.5, max(local.x, local.y));
	vec3 thread = mix(mix(base, accent, 0.55), mix(base, vec3(0.5), 0.5), step(0.9, pick));
	vec3 color = mix(base, thread, diamond * step(0.45, pick));
	float weave = sin(uv.x * 2600.0) * sin(uv.y * 2600.0);
	color *= 1.0 + 0.12 * weave * (1.0 - clamp(fwidth(uv.x) * 1300.0, 0.0, 1.0));
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	RIM = 0.3;
	AO = openness;
	EMISSION = color * cabin_glow(place.z) * 0.8;
}
