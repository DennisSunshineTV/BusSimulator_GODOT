shader_type spatial;
// Matrixanzeige: Jeder Bildpunkt der Textvorlage wird eine runde Leuchtdiode.

uniform sampler2D content : filter_nearest, repeat_disable;
uniform vec2 dots = vec2(160.0, 20.0);
uniform vec3 light : source_color = vec3(1.0, 0.5, 0.05);
uniform float glow = 2.6;

void fragment() {
	vec2 cell = UV * dots;
	float lit = texture(content, (floor(cell) + 0.5) / dots).r;
	float radius = length(fract(cell) - 0.5);
	float blur = max(fwidth(cell.x), fwidth(cell.y));
	float disc = 1.0 - smoothstep(0.36, 0.44, radius);
	// Aus der Ferne verschmelzen die Punkte zu einer gleichmäßigen Fläche.
	disc = mix(disc, 0.5, smoothstep(0.45, 1.1, blur));
	ALBEDO = vec3(0.012) + 0.02 * disc;
	ROUGHNESS = 0.5;
	EMISSION = light * glow * lit * disc;
}
