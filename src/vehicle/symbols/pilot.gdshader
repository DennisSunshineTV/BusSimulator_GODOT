shader_type spatial;
// Kontrollleuchten im Fahrerplatz. UV.x ist die Nummer der Leuchte, COLOR ihre Farbe.

const int COUNT = 24;
uniform float levels[COUNT];
varying flat float level;

void vertex() {
	level = levels[clamp(int(UV.x + 0.5), 0, COUNT - 1)];
}

void fragment() {
	vec3 light = max(COLOR.rgb, vec3(0.0));
	ALBEDO = light * 0.18 + 0.01;
	ROUGHNESS = 0.25;
	EMISSION = light * light * level;
}
