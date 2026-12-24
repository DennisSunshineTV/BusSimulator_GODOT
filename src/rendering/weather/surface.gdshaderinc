// Gemeinsame Wirkung von Regen und Schnee auf Oberflächen im Freien.

// Nässe, Pfützen, Schnee im Gelände, Schnee auf Fahrbahnen (je 0 bis 1).
global uniform vec4 ground_weather;
// Regenstärke, Schneefall.
global uniform vec4 falling_weather;
// Laubanteil, Herbstfärbung, Winterruhe von Gras und Kraut, frisches Grün im Frühjahr.
global uniform vec4 season_state;

const vec3 SNOW_COLOR = vec3(0.8, 0.84, 0.9);

float weather_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Einheitsnormale. In vereinfachten Meshes heben sich gegenläufige Normalen stellenweise auf;
// ohne Ersatz entstünden dort ungültige Bildpunkte, die beim Überstrahlen riesig werden.
vec3 unit_normal(vec3 normal) {
	float size = length(normal);
	return size > 0.01 ? normal / size : vec3(0.0, 1.0, 0.0);
}

// Eckpunktfarbe (sRGB) als lineare Farbe. An Kanten rechnet die Kantenglättung über das Dreieck
// hinaus; dort kann eine Farbe negativ werden, und die Potenz wäre keine Zahl mehr.
vec3 linear_color(vec3 color) {
	return pow(max(color, vec3(0.0)), vec3(2.2));
}

// Poröse Stoffe werden nass dunkler und satter, alle werden glatter.
void soak(inout vec3 albedo, inout float roughness, float porosity, float wet) {
	albedo *= mix(vec3(1.0), 0.42 + 0.35 * albedo, porosity * wet);
	roughness = mix(roughness, max(roughness * 0.38, 0.12), wet);
}

// Kreiswellen aufschlagender Tropfen als Neigung der Wasserfläche.
vec2 rain_ripples(vec2 place, float time, float detail) {
	vec2 slope = vec2(0.0);
	if (falling_weather.x < 0.01 || detail < 0.01) {
		return slope;
	}
	for (int layer = 0; layer < 3; layer++) {
		vec2 p = place * (3.4 + float(layer) * 0.9) + float(layer) * 7.3;
		vec2 cell = floor(p);
		float phase = time * 1.3 + weather_hash(cell + 3.0) * 7.0;
		float number = floor(phase);
		phase = fract(phase);
		vec2 seed = cell + number * 17.0;
		if (weather_hash(seed + 5.0) > falling_weather.x * 1.6) {
			continue;
		}
		vec2 center = 0.3 + 0.4 * vec2(weather_hash(seed), weather_hash(seed + 11.0));
		vec2 away = fract(p) - center;
		float radius = length(away);
		float ring = (radius - phase * 0.3) * 60.0;
		float wave = sin(ring) * exp(-ring * ring * 0.06) * (1.0 - phase) * (1.0 - phase);
		slope += away / max(radius, 0.01) * wave;
	}
	return slope * 0.35 * detail;
}

// Schneedecke je nach Neigung; "noise" (0 bis 1) lässt sie fleckig beginnen und enden.
float snow_cover(float up, float noise, float amount) {
	float lying = smoothstep(0.42, 0.78, up);
	return smoothstep(0.0, 0.22, amount * 1.22 * lying - noise * (1.0 - amount * 0.35) * 0.95) * lying;
}

void lay_snow(inout vec3 albedo, inout float roughness, inout float metallic, float cover) {
	albedo = mix(albedo, SNOW_COLOR, cover);
	roughness = mix(roughness, 0.62, cover);
	metallic *= 1.0 - cover;
}

// Gras wird in der Winterruhe stumpf und gelblich, aber nicht braun.
vec3 wither(vec3 albedo, float amount) {
	float tone = dot(albedo, vec3(0.35, 0.5, 0.15));
	return mix(albedo, tone * vec3(1.22, 1.1, 0.68), amount * 0.6);
}
