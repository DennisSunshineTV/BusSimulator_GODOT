// Licht der Deckenlampen in begehbaren Räumen. Sie hängen in einem Raster; gerechnet wird mit den
// neun nächsten. Alle Orte in Koordinaten des Raums.

const int MOST_PEOPLE = 16;

// Beginn (xy) und Abstand (zw) des Rasters.
uniform vec4 lamp_grid = vec4(0.0, 0.0, 2.5, 2.5);
// Halbe Kantenlängen, Höhe, Wärme der Farbe.
uniform vec4 lamp_panel = vec4(0.3, 0.3, 3.0, 0.0);
uniform float lamp_level = 1.0;
// Dunkle Stellen unter und neben den Möbeln.
uniform sampler2D floor_shade : filter_linear, repeat_disable, hint_default_white;
uniform vec4 shade_area = vec4(0.0, 0.0, 1.0, 1.0);
// Wo Menschen stehen: Ort und Stärke ihres Schattens.
uniform vec3 people[MOST_PEOPLE];

vec3 lamp_color() {
	return mix(vec3(1.0, 0.965, 0.92), vec3(1.0, 0.77, 0.52), lamp_panel.w);
}

// Anteil einer Lampe an der Decke über diesem Ort; "blur" verwischt sie für matte Spiegelungen.
float lamp_mask(vec2 at, float blur) {
	vec2 cell = abs(fract((at - lamp_grid.xy) / lamp_grid.zw) - 0.5) * lamp_grid.zw;
	vec2 inside = 1.0 - smoothstep(lamp_panel.xy - blur, lamp_panel.xy + blur, cell);
	return inside.x * inside.y;
}

float shade_at(vec3 place) {
	float shade = texture(floor_shade, (place.xz - shade_area.xy) * shade_area.zw).r;
	for (int index = 0; index < MOST_PEOPLE; index++) {
		vec2 way = place.xz - people[index].xy;
		shade *= 1.0 - people[index].z * exp(-dot(way, way) * 9.0);
	}
	return mix(1.0, shade, exp(-max(place.y, 0.0) * 2.2));
}

vec3 room_light(vec3 place, vec3 normal) {
	vec2 cell = floor((place.xz - lamp_grid.xy) / lamp_grid.zw);
	float direct = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 lamp = lamp_grid.xy + (cell + vec2(float(x), float(y)) + 0.5) * lamp_grid.zw;
			vec3 way = vec3(lamp.x, lamp_panel.z, lamp.y) - place;
			float squared = dot(way, way);
			vec3 toward = way / sqrt(max(squared, 0.0001));
			direct += max(dot(normal, toward), 0.0) * max(toward.y, 0.0) / (squared + 0.35);
		}
	}
	float bounced = 0.5 + 0.02 * normal.y;
	return lamp_color() * (bounced + direct * lamp_grid.z * lamp_grid.w * 0.24) * shade_at(place) * lamp_level;
}

// Spiegelung der Deckenlampen auf glatten Flächen.
vec3 lamp_gleam(vec3 place, vec3 normal, vec3 view, float gloss) {
	vec3 mirrored = reflect(-view, normal);
	float fresnel = 0.04 + 0.96 * pow(1.0 - max(dot(normal, view), 0.0), 5.0);
	float seen = 0.12;
	if (mirrored.y > 0.05) {
		vec2 hit = place.xz + mirrored.xz * (lamp_panel.z - place.y) / mirrored.y;
		seen += lamp_mask(hit, 0.06 + (1.0 - gloss) * 0.75) * 1.5;
	}
	return lamp_color() * min(fresnel, 0.5) * gloss * seen * shade_at(place) * lamp_level;
}
