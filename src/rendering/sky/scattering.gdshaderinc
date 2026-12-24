// Lichtstreuung in der Atmosphäre: Rayleigh, Mie und Ozon mit Einfachstreuung.
// Die Dicke zur Sonne kommt aus der Chapman-Näherung nach Schüler, dadurch entfällt die
// innere Schleife. scattering.gd rechnet auf der CPU mit denselben Formeln.

const float PLANET = 6371000.0;
const vec3 RAYLEIGH = vec3(6.6e-6, 13.5e-6, 31.0e-6);
const float MIE = 4.0e-6;
const float RAYLEIGH_HEIGHT = 8000.0;
const float MIE_HEIGHT = 1300.0;
// Ozon schluckt gelbes und rotes Licht; bei tiefer Sonne wird der Himmel dadurch blau.
const vec3 OZONE = vec3(0.042, 0.032, 0.0032);
const float ATMOSPHERE_TOP = 70000.0;
// In der Dämmerung beleuchtet die noch besonnte Luft in dieser Höhe alles, was darunter liegt.
const float AFTERGLOW_HEIGHT = 50000.0;
const float AFTERGLOW = 0.0003;

float chapman(float x, float cosine) {
	float k = sqrt(1.5707963 * x);
	if (cosine >= 0.0) {
		return k / ((k - 1.0) * cosine + 1.0);
	}
	float x0 = x * sqrt(max(1.0 - cosine * cosine, 0.0));
	float k0 = sqrt(1.5707963 * x0);
	return 2.0 * k0 * exp(min(x - x0, 60.0)) - k / ((k - 1.0) * -cosine + 1.0);
}

// Licht, das aus Richtung "cosine" in Höhe "height" ankommt.
vec3 light_transmittance(float height, float cosine, float turbidity) {
	float r = PLANET + height;
	float rayleigh = RAYLEIGH_HEIGHT * exp(-height / RAYLEIGH_HEIGHT) * chapman(r / RAYLEIGH_HEIGHT, cosine);
	float mie = MIE_HEIGHT * exp(-height / MIE_HEIGHT) * chapman(r / MIE_HEIGHT, cosine);
	float ozone_path = 1.0 / sqrt(1.0 - 0.9922 * max(1.0 - cosine * cosine, 0.0));
	ozone_path = cosine >= 0.0 ? ozone_path : 22.64 - ozone_path;
	return exp(-min(RAYLEIGH * rayleigh + MIE * turbidity * 1.1 * mie + OZONE * ozone_path, vec3(60.0)));
}

float henyey(float cosine, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (12.5663706 * pow(max(1.0 + g2 - 2.0 * g * cosine, 1e-4), 1.5));
}

// Himmelslicht je Einheit Sonnenlicht (rgb) und Durchlässigkeit des Sehstrahls (a).
vec4 scatter(vec3 view, vec3 sun, float turbidity, int steps) {
	// Unter dem Horizont setzt sich der Dunst fort, dort liegt fernes Gelände.
	float up = max(view.y, 0.0);
	float reach = sqrt(PLANET * PLANET * up * up + 2.0 * PLANET * ATMOSPHERE_TOP + ATMOSPHERE_TOP * ATMOSPHERE_TOP) - PLANET * up;
	// Nach Sonnenuntergang leuchtet nur noch hohe Luft; am Horizont ist sie weiter entfernt.
	reach = min(reach, mix(600000.0, 950000.0, smoothstep(0.02, -0.06, sun.y)));
	float cosine = dot(view, sun);
	float phase_r = 0.0596831 * (1.0 + cosine * cosine);
	float phase_m = mix(henyey(cosine, 0.76), henyey(cosine, 0.2), 0.25);
	vec3 depth = vec3(0.0);
	vec3 sum_r = vec3(0.0);
	vec3 sum_m = vec3(0.0);
	vec3 sum_glow = vec3(0.0);
	float previous = 0.0;
	for (int i = 1; i <= steps; i++) {
		float share = float(i) / float(steps);
		float next = reach * share * share;
		float at = (previous + next) * 0.5;
		float width = next - previous;
		previous = next;
		float height = max(200.0 + at * up + at * at / (2.0 * PLANET), 0.0);
		float density_r = exp(-height / RAYLEIGH_HEIGHT) * width;
		float density_m = exp(-height / MIE_HEIGHT) * width;
		vec3 extinction = RAYLEIGH * density_r + MIE * turbidity * 1.1 * density_m;
		float height_of_sun = dot(normalize(vec3(view.x * at, PLANET, view.z * at)), sun);
		vec3 through = exp(-(depth + extinction * 0.5));
		vec3 seen = light_transmittance(height, height_of_sun, turbidity) * through;
		sum_glow += light_transmittance(height + AFTERGLOW_HEIGHT, height_of_sun, turbidity) * through * density_r;
		// Mehrfachstreuung hellt den Dunst zusätzlich gleichmäßig auf.
		sum_r += seen * density_r;
		sum_m += seen * density_m;
		depth += extinction;
	}
	vec3 color = RAYLEIGH * (sum_r * (phase_r + 0.035) + sum_glow * AFTERGLOW)
		+ MIE * turbidity * sum_m * (phase_m + 0.03);
	return vec4(color, exp(-dot(depth, vec3(0.3333))));
}
