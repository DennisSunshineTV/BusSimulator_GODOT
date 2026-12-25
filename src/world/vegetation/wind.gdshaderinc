// Gemeinsame Windbewegung aller Pflanzen, damit Stamm und Laub zusammen schwingen.
// x und z: Richtung und Stärke, y: Uhr der Bewegung in Sekunden. Mit TIME hielte Godot die Pflanzen
// für ständig bewegt und zeichnete den Schatten jeder Lampe daneben in jedem Bild neu.
global uniform vec3 wind;

// weight: 0 am Boden bis 1 an der Krone; flutter: Anteil feiner Blattbewegung.
// Alle Frequenzen sind Vielfache von 0,01, so läuft die Uhr nahtlos um.
vec3 wind_offset(vec3 root, vec3 vertex, float weight, float flutter) {
	float strength = length(wind.xz);
	vec3 direction = strength > 0.001 ? vec3(wind.x, 0.0, wind.z) / strength : vec3(1.0, 0.0, 0.0);
	float phase = dot(root.xz, vec2(0.071, 0.113));
	float gust = 0.6 + 0.4 * sin(wind.y * 0.37 + dot(root.xz, direction.xz) * -0.02);
	float sway = sin(wind.y * 1.15 + phase * 6.0) * 0.5 + sin(wind.y * 2.7 + phase * 11.0) * 0.18 + 0.45;
	vec3 offset = direction * sway * gust * strength * 0.055 * weight * weight;
	float leaf = sin(wind.y * 5.3 + dot(vertex, vec3(3.1, 4.7, 2.3)) + phase * 20.0);
	offset += vec3(leaf, leaf * 0.6, -leaf) * 0.011 * flutter * strength * gust;
	return offset;
}
