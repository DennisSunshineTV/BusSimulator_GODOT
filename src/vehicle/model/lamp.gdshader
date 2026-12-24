shader_type spatial;
// Leuchte mit Prismenscheibe; glow wird vom Bus gesteuert.

uniform vec3 lens : source_color = vec3(0.5);
uniform vec3 light : source_color = vec3(1.0);
uniform float glow = 0.0;
varying vec2 place;

void vertex() {
	place = VERTEX.xy;
}

void fragment() {
	vec2 cell = abs(fract(place / 0.011) - 0.5);
	float detail = 1.0 - clamp(fwidth(place.x) / 0.006, 0.0, 1.0);
	float prism = mix(0.8, 0.62 + 0.55 * max(cell.x, cell.y), detail);
	ALBEDO = lens * prism;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.05;
	EMISSION = light * glow * prism;
}
