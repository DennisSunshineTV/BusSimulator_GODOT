// Großflächige Farbunterschiede des Bodens. Gelände und Bodenpflanzen rechnen gleich, damit
// Halme nicht vor ihrer eigenen Wiese auffallen. Braucht season_state aus surface.gdshaderinc.

const int GROUND_MEADOW = 0;
const int GROUND_LAWN = 1;
const int GROUND_CROP = 2;
const int GROUND_SOIL = 3;
const int GROUND_STUBBLE = 4;
const int GROUND_FOREST = 5;
const int GROUND_GRAVEL = 6;
const int GROUND_PAVED = 7;
const int GROUND_ROCK = 8;
const int GROUND_SCRUB = 10;

const float BROAD_SCALE = 190.0;
const float MEDIUM_SCALE = 23.0;

// broad und medium: Rauschwerte der beiden Maßstäbe an dieser Stelle.
vec3 ground_tone(int kind, vec2 broad, vec2 medium) {
	float shade = mix(0.78, 1.18, broad.r) * mix(0.88, 1.12, medium.r);
	vec3 tone = shade * mix(vec3(1.0), vec3(1.07, 1.0, 0.86), broad.g * 0.7);
	if (kind == GROUND_MEADOW || kind == GROUND_LAWN) {
		// Trockene, gelbliche Stellen wechseln mit sattem Grün.
		float dry = smoothstep(0.44, 0.76, medium.g * 0.6 + broad.g * 0.4);
		vec3 patchy = mix(vec3(0.76, 1.0, 0.7), vec3(1.14, 1.12, 0.84), dry);
		tone *= mix(vec3(1.0), patchy, kind == GROUND_MEADOW ? 0.9 : 0.5);
		// Frisches Maigrün.
		tone *= mix(vec3(1.0), vec3(0.76, 1.1, 0.66), season_state.w);
	}
	return tone;
}

// Farbton von Kraut und Moos im Schatten der Bäume, bezogen auf die Wiese.
const vec3 UNDERGROWTH = vec3(0.7, 0.78, 0.66);

// Wie weit Kraut und Gras die Laubstreu überwachsen: am Waldrand fast überall, im Inneren nur in
// Flecken. open ist der Anteil des offenen Landes ringsum, fine das Rauschen mit 3 m Maßstab.
float undergrowth(float open, vec2 medium, vec2 fine) {
	return smoothstep(0.55, 0.63, medium.r * 0.6 + fine.g * 0.4 + open * 0.34);
}
