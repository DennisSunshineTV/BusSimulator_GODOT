// Ackerparzellen: Welche Frucht wächst an einer Stelle, wie laufen ihre Reihen, wie weit ist sie?
// Aufbau der Karten siehe FieldCode und CropTable.

#ifndef FIELD_BAND
#define FIELD_BAND 9.0
#endif
const float BAND = FIELD_BAND;
const float TRAMLINE = 18.0;
const float HALF_GAUGE = 0.95;

uniform sampler2D field_map : filter_nearest, repeat_disable;
uniform sampler2D crop_table : filter_nearest, repeat_disable;
uniform vec2 map_origin;
uniform float map_step = 4.0;
// Bis hier stehen echte Halme; dahinter hebt sich das Gelände auf Bestandshöhe.
uniform float plant_reach = 40.0;

struct Field {
	int row;       // Zeile der Fruchttabelle, 0 = kein Acker
	vec2 along;    // Laufrichtung der Reihen
	vec2 frame;    // Meter längs und quer der Reihen
};

struct Crop {
	vec3 color;
	float cover;
	float height;
	float spacing;
	float tracks;
	int soil;
	int plant;
	float share;
};

vec2 field_code(vec2 place) {
	ivec2 cell = ivec2(floor((place - map_origin) / map_step + 0.5));
	return floor(texelFetch(field_map, clamp(cell, ivec2(0), textureSize(field_map, 0) - 1), 0).rg * 255.0 + 0.5);
}

Field field_at(vec2 place) {
	vec2 code = field_code(place);
	float angle = code.x * PI / 256.0;
	vec2 along = vec2(cos(angle), sin(angle));
	vec2 across = vec2(-along.y, along.x);
	vec2 frame = vec2(dot(place, along), dot(place, across));
	// Ein ganzes Quadrat gehört zum Feld seiner Mitte, dadurch sind Feldgrenzen gerade.
	vec2 middle = (floor(frame / BAND) + 0.5) * BAND;
	vec2 there = field_code(along * middle.x + across * middle.y);
	if (there.y > 0.5 && abs(mod(there.x - code.x + 64.0, 128.0) - 64.0) < 0.5) {
		code = there;
		angle = code.x * PI / 256.0;
		along = vec2(cos(angle), sin(angle));
		frame = vec2(dot(place, along), dot(place, vec2(-along.y, along.x)));
	}
	return Field(int(code.y), along, frame);
}

Crop crop_of(int row) {
	vec4 look = texelFetch(crop_table, ivec2(0, row), 0);
	vec4 body = texelFetch(crop_table, ivec2(1, row), 0);
	vec4 plant = texelFetch(crop_table, ivec2(2, row), 0);
	return Crop(look.rgb, look.a, body.x, body.y, body.z, int(body.w + 0.5), int(plant.x + 0.5), plant.y);
}

// Bestandshöhe, über die Nachbarpunkte gemittelt, damit Feldgrenzen nicht zacken.
float crop_height(vec2 place) {
	const vec2 AROUND[5] = {
		vec2(0.0), vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0)
	};
	float sum = 0.0;
	for (int k = 0; k < 5; k++) {
		int row = int(field_code(place + AROUND[k] * map_step).y);
		sum += texelFetch(crop_table, ivec2(1, row), 0).x;
	}
	return sum * 0.2;
}

// Abstand zur Mitte der nächsten Radspur einer Fahrgasse.
float track_distance(float across) {
	return abs(abs(mod(across, TRAMLINE) - BAND * 0.5) - HALF_GAUGE);
}
