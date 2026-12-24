shader_type spatial;
// Lack mit Linienkleid. UV: Station und Höhe in Metern; Dachflächen liegen über roof + 1.

// Nässe, Pfützen, Schnee im Gelände, Schnee auf Fahrbahnen.
global uniform vec4 ground_weather;
uniform vec3 paint : source_color;
uniform vec3 accent : source_color;
uniform float bus_length = 12.0;
uniform float roof = 2.86;
uniform vec2 window_band = vec2(1.02, 2.46);
// Lage des Farbschwungs als Anteil der Länge.
uniform float swoosh = 0.62;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;
uniform float dirt = 0.25;
// Oberkante und Breite der Klappen unter den Fenstern.
uniform vec2 flaps = vec2(0.6, 1.45);

float covered(float distance_to_edge) {
	float blur = max(fwidth(distance_to_edge), 0.0005);
	return smoothstep(-blur, blur, distance_to_edge);
}

float groove(float value, float width) {
	float blur = max(fwidth(value), 0.0005);
	return (1.0 - smoothstep(width, width + blur, abs(value))) * min(1.0, width / blur * 2.0);
}

void fragment() {
	float station = UV.x;
	float y = min(UV.y, roof);
	bool is_roof = UV.y > roof + 0.5;
	float rise = clamp((y - 0.3) / (roof - 0.3), 0.0, 1.0);
	float edge = station - bus_length * swoosh + 2.6 * rise * rise + 0.5 * rise;
	vec3 color = mix(paint, accent, covered(edge));
	vec3 light_accent = mix(accent, vec3(1.0), 0.45);
	color = mix(color, light_accent, covered(edge + 0.34) * covered(-0.2 - edge));
	color = mix(color, accent, covered(edge + 0.52) * covered(-0.42 - edge));

	float gloss = 0.24;
	if (!is_roof) {
		// Schwarzes Fensterband verbindet die Scheiben.
		float band = covered(y - window_band.x + 0.055) * covered(window_band.y + 0.055 - y);
		color = mix(color, vec3(0.012), band);
		float below = 1.0 - band;
		// Klappen und Beplankung unterhalb der Fenster, nur an den Seitenwänden (COLOR.r).
		float seams = groove(y - flaps.x, 0.003);
		seams = max(seams, groove(abs(fract(station / flaps.y) - 0.5) * flaps.y, 0.003) * step(y, flaps.x));
		seams = max(seams, groove(y - window_band.x + 0.09, 0.002));
		color *= 1.0 - 0.85 * seams * below * step(0.5, COLOR.r);
	}
	float noise = texture(grime, vec2(station * 0.21, y * 0.35)).r;
	float spray = dirt * (1.0 + ground_weather.x * 0.9) * smoothstep(1.3, 0.3, y) * smoothstep(0.25, 0.8, noise + 0.25 * (1.0 - rise));
	color = mix(color, vec3(0.13, 0.115, 0.095), is_roof ? dirt * 0.3 * noise : spray);
	// Auf dem Dach bleibt etwas Schnee liegen.
	float snow = is_roof ? smoothstep(0.25, 0.75, ground_weather.z * 1.1 - noise * 0.5) : 0.0;
	color = mix(color, vec3(0.8, 0.84, 0.9), snow);
	spray = max(min(spray, 1.0), snow);
	ALBEDO = color;
	ROUGHNESS = mix(gloss, 0.8, spray);
	SPECULAR = 0.5;
	CLEARCOAT = 1.0 - spray;
	CLEARCOAT_ROUGHNESS = 0.03;
}
