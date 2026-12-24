// Gemeinsame Windbewegung aller Pflanzen, damit Stamm und Laub zusammen schwingen.
global uniform vec3 wind;

// weight: 0 am Boden bis 1 an der Krone; flutter: Anteil feiner Blattbewegung.
vec3 wind_offset(vec3 root, vec3 vertex, float weight, float flutter, float time) {
	float strength = length(wind);
	vec3 direction = strength > 0.001 ? wind / strength : vec3(1.0, 0.0, 0.0);
	float phase = dot(root.xz, vec2(0.071, 0.113));
	float gust = 0.6 + 0.4 * sin(time * 0.37 + dot(root.xz, direction.xz) * -0.02);
	float sway = sin(time * 1.15 + phase * 6.0) * 0.5 + sin(time * 2.7 + phase * 11.0) * 0.18 + 0.45;
	vec3 offset = direction * sway * gust * strength * 0.055 * weight * weight;
	float leaf = sin(time * 5.3 + dot(vertex, vec3(3.1, 4.7, 2.3)) + phase * 20.0);
	offset += vec3(leaf, leaf * 0.6, -leaf) * 0.011 * flutter * strength * gust;
	return offset;
}
