shader_type spatial;
render_mode cull_disabled;
// Büschel rund um die Kamera. Jede Instanz steht auf einer festen Weltrasterzelle; Höhe, Bodenart
// und befestigte Flächen kommen aus Karten, daher ist je Pflanze kein Nachladen nötig.

#include "wind.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/terrain/ground_tone.gdshaderinc"
#include "res://src/world/fields/fields.gdshaderinc"

const int KINDS = 10;
const int PLANTS = 14;
// Reihenfolge wie HerbPlan.Kind.
const int MEADOW = 0;
const int LAWN = 1;
const int WHEAT = 2;
const int DAISY = 3;
const int DANDELION = 4;
const int POPPY = 5;
const int FERN = 6;
const int RAPESEED = 9;
const int MAIZE = 11;
// Werte wie GroundDetail.
const int COVER_VERGE = 1;
const int COVER_PAVED = 2;
const int COVER_SHORE = 3;
const float DETAIL_STEP = 0.5;
const float TILE_SIZE = 256.0;
const float LIFT_SCALE = 2.55;

// Niederes und höheres Byte der Höhe in Zentimetern über "height_base".
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform float height_base = 0.0;
uniform sampler2D ground_map : filter_nearest, repeat_disable;
uniform sampler2DArray detail_map : filter_nearest, repeat_disable;
// Dieselbe Textur, zwischen den Feldern gemittelt: Böschungen sind schräg, nicht gestuft.
uniform sampler2DArray lift_map : filter_linear, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// b = eigene Farbe (Blüten).
uniform sampler2DArray plant_details : filter_linear_mipmap, repeat_disable;
uniform vec3 plant_colors[PLANTS];
uniform vec3 ground_colors[KINDS];
// Kantenlänge des Bildes in Metern und genutzter Anteil seiner Höhe.
uniform float plant_sizes[PLANTS];
uniform float plant_crops[PLANTS];
uniform float spacing = 0.3;
// Der Ring beginnt bei "inner" und endet bei "reach".
uniform float inner = 0.0;
uniform float reach = 40.0;
// Größe der Büschel; je lockerer sie stehen, desto größer. Feldfrüchte werden nur breiter.
uniform float growth = 1.0;

varying flat vec3 tint;
varying flat float plant;
varying flat vec3 ground_normal;
varying flat float brightness;
varying float height_share;
// Winterruhe; Feldfrüchte folgen stattdessen dem Anbaukalender.
varying flat float rests;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float height_at(ivec2 cell) {
	vec2 bytes = texelFetch(height_map, cell, 0).rg * 255.0;
	return height_base + (bytes.r + bytes.g * 256.0) * 0.01;
}

// Höhe (w) und Senkrechte auf denselben Dreiecken wie das Geländemesh.
vec4 ground_plane(vec2 place) {
	vec2 cell = (place - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec2 part = fract(cell);
	float h00 = height_at(corner);
	float h11 = height_at(corner + ivec2(1, 1));
	vec2 slope;
	if (part.x > part.y) {
		float h10 = height_at(corner + ivec2(1, 0));
		slope = vec2(h10 - h00, h11 - h10);
	} else {
		float h01 = height_at(corner + ivec2(0, 1));
		slope = vec2(h11 - h01, h01 - h00);
	}
	return vec4(normalize(vec3(-slope.x, map_step, -slope.y)), h00 + dot(slope, part));
}

// Bedeutung des Felds und Höhe über dem Gelände.
vec2 detail_at(vec2 place) {
	ivec2 tile = ivec2(floor(place / TILE_SIZE));
	vec2 inside = place - vec2(tile) * TILE_SIZE;
	int slot = (tile.x & 3) + (tile.y & 3) * 4;
	return vec2(
		texelFetch(detail_map, ivec3(ivec2(floor(inside / DETAIL_STEP)), slot), 0).r,
		textureLod(lift_map, vec3(inside / TILE_SIZE, float(slot)), 0.0).g
	);
}

// Anteil des offenen Landes rund um eine Stelle im Wald, wie in terrain.gdshader.
float open_land_at(ivec2 cell) {
	float open = 0.0;
	for (int k = 0; k < 4; k++) {
		ivec2 beside = cell + ivec2(k & 1, k >> 1) * 5 - 3;
		open += int(texelFetch(ground_map, beside, 0).r * 255.0 + 0.5) == GROUND_FOREST ? 0.0 : 0.25;
	}
	return open;
}

// Ob ein Büschel neben oder hinter dem Bild steht. Das Gitter reicht rundum; drei Viertel davon
// brauchen dadurch keine weitere Berechnung.
bool is_beside_view(vec3 root, mat4 view, mat4 projection) {
	const float MARGIN = 3.0;
	ivec2 cell = ivec2(floor((root.xz - map_origin) / map_step + 0.5));
	vec3 at = (view * vec4(root.x, height_at(cell), root.z, 1.0)).xyz;
	vec2 right = vec2(projection[0][0], 1.0 + projection[2][0]);
	vec2 left = vec2(-projection[0][0], 1.0 - projection[2][0]);
	float beside = max(dot(at.xz, right) / length(right), dot(at.xz, left) / length(left));
	return max(beside, at.z) > MARGIN;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	if (is_beside_view(root, VIEW_MATRIX, PROJECTION_MATRIX)) {
		VERTEX = vec3(0.0, -1000.0, 0.0);
	} else {
		vec2 cell = floor(root.xz / spacing + 0.5);
		vec2 place = (cell + vec2(hash(cell), hash(cell + 57.0)) - 0.5) * spacing;
		float choice = hash(cell + 113.0);
		float second = hash(cell + 211.0);
		vec2 broad = textureLod(macro_noise, place / BROAD_SCALE, 0.0).rg;
		vec2 medium = textureLod(macro_noise, place / MEDIUM_SCALE, 0.0).rg;
		vec2 drifts = textureLod(macro_noise, place / 61.0 + 0.37, 0.0).rg;
		ivec2 map_cell = ivec2(floor((place + (medium - 0.5) * 5.0 - map_origin) / map_step + 0.5));
		int ground = int(texelFetch(ground_map, map_cell, 0).r * 255.0 + 0.5) & 127;
		ground = ground == GROUND_SCRUB ? GROUND_MEADOW : ground;
		vec2 detail = detail_at(place);
		int cover = int(detail.r * 255.0 + 0.5);

		float growing = (1.0 - season_state.z) * (1.0 - season_state.y);
		int kind = MEADOW;
		Crop crop;
		bool is_field = false;
		float size = 0.0;
		float lean = 0.18;
		float own_color = 0.0;
		vec3 shade = vec3(1.0);
		if (cover == COVER_VERGE && ground != GROUND_LAWN && ground != GROUND_PAVED && ground != GROUND_GRAVEL) {
			// Straßenränder werden gemäht.
			ground = GROUND_MEADOW;
			size = choice < 0.85 ? mix(0.35, 0.6, medium.r) : 0.0;
		} else if (cover == COVER_SHORE) {
			// Hohe Seggen und Stauden säumen das Wasser.
			ground = ground == GROUND_FOREST ? GROUND_FOREST : GROUND_MEADOW;
			kind = ground == GROUND_FOREST && choice < 0.3 ? FERN : MEADOW;
			size = choice < 0.8 ? mix(0.8, 1.7, smoothstep(0.35, 0.7, medium.r)) : 0.0;
			size *= ground == GROUND_FOREST && kind == MEADOW ? 0.6 : 1.0;
			own_color = kind == FERN ? 1.0 : 0.0;
			lean = 0.32;
		} else if (ground == GROUND_MEADOW) {
			size = mix(0.5, 1.1, smoothstep(0.3, 0.7, medium.r));
			if (choice < 0.34 * smoothstep(0.5, 0.68, drifts.r) * growing) {
				kind = second < 0.6 ? DAISY : DANDELION;
				size = kind == DAISY ? mix(0.85, 1.2, medium.r) : 0.9;
			}
		} else if (ground == GROUND_LAWN) {
			kind = LAWN;
			size = mix(0.65, 1.0, medium.r);
			if (choice < 0.05 * smoothstep(0.42, 0.66, drifts.g) * growing) {
				kind = second < 0.5 ? DAISY : DANDELION;
				size = kind == DAISY ? 0.3 : 0.4;
			}
		} else if (ground == GROUND_CROP) {
			Field field = field_at(place);
			crop = crop_of(field.row);
			if (field.row > 0) {
				if (crop.spacing > 0.4) {
					// Hackfrüchte stehen in Reihen.
					float to_row = (floor(field.frame.y / crop.spacing) + 0.5) * crop.spacing - field.frame.y;
					place += vec2(-field.along.y, field.along.x) * to_row;
				}
				kind = crop.plant;
				size = choice < crop.share ? crop.height / (plant_sizes[kind] * plant_crops[kind]) : 0.0;
				size *= crop.tracks > 0.4 && track_distance(field.frame.y) < 0.24 ? 0.0 : mix(0.92, 1.08, medium.r);
				lean = kind == LAWN ? 0.02 : 0.1;
				own_color = kind == RAPESEED ? 1.0 : 0.0;
				if (second < 0.05 * smoothstep(0.55, 0.7, drifts.r) * growing && kind == WHEAT) {
					kind = POPPY;
					size = 1.35;
				}
			}
		} else if (ground == GROUND_FOREST) {
			own_color = 1.0;
			if (choice < 0.3 * smoothstep(0.48, 0.62, drifts.g)) {
				kind = FERN;
				size = mix(0.6, 1.1, second);
				lean = 0.75;
			} else if (undergrowth(open_land_at(map_cell), medium, textureLod(macro_noise, place / 3.1, 0.0).rg) > 0.5) {
				ground = GROUND_MEADOW;
				own_color = 0.0;
				shade = UNDERGROWTH;
				size = choice < 0.8 ? mix(0.35, 0.75, second) : 0.0;
			} else {
				size = choice > 0.95 ? 0.6 : 0.0;
			}
		} else if (ground == GROUND_ROCK) {
			// Zwischen Geröll wächst gewöhnliches Gras.
			ground = GROUND_MEADOW;
			size = choice < 0.12 ? 0.6 : 0.0;
		}
		size = cover == COVER_PAVED ? 0.0 : size;
		// An steilen Hängen steht Fels an, siehe terrain.gdshader; dort halten sich nur einzelne Büschel.
		vec4 plane = ground_plane(place);
		size *= cover == COVER_VERGE ? 1.0 : smoothstep(0.66, 0.74, plane.y + (choice < 0.12 ? 0.2 : 0.0));
		is_field = ground == GROUND_CROP && size > 0.0 && kind != POPPY;
		size *= is_field ? mix(0.9, 1.1, hash(cell + 307.0)) : mix(0.75, 1.25, hash(cell + 307.0));
		float away = distance(place, CAMERA_POSITION_WORLD.xz);
		float share = 1.0 - smoothstep(reach * 0.7, reach, away);
		share *= inner > 0.0 ? smoothstep(inner * 0.7, inner, away) : 1.0;
		if (is_field) {
			// Im Bestand wechseln einzelne Büschel, sonst sänke er zwischen den Ringen ein.
			share = clamp((share * 1.25 - hash(cell + 401.0)) * 5.0, 0.0, 1.0);
		}
		size *= share * (is_field ? 1.0 : growth);
		// Winterruhe und Schnee drücken die Pflanzen nieder.
		size *= (is_field ? 1.0 : mix(1.0, 0.7, season_state.z)) * (1.0 - 0.25 * ground_weather.z);

		vec3 wanted = is_field ? crop.color : ground_colors[ground];
		vec3 color = mix(wanted / plant_colors[kind], vec3(1.0), own_color);
		if (is_field) {
			color *= mix(0.84, 1.14, broad.r) * mix(0.9, 1.1, medium.r) * mix(0.85, 1.15, second);
		} else {
			color *= ground_tone(ground, broad, medium) * shade * mix(0.85, 1.15, second);
		}
		rests = is_field ? 0.0 : season_state.z;
		if (kind == FERN) {
			color = mix(color, vec3(1.5, 0.62, 0.3), max(season_state.z, season_state.y * 0.7));
		}
		color *= cloud_light(vec3(place.x, root.y, place.y), cloud_sun.y);
		tint = color * mix(1.0, 0.75, ground_weather.x);
		brightness = mix(1.0, 0.75, ground_weather.x);
		plant = float(kind);
		height_share = COLOR.r;

		float card = plant_sizes[kind] * size;
		float tall = COLOR.r * plant_crops[kind] * card;
		float turn = choice * TAU * 7.0;
		mat2 rotation = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
		vec2 outward = rotation * NORMAL.xz;
		vec2 flat_offset = rotation * VERTEX.xz * card * (is_field ? growth : 1.0);
		flat_offset += outward * COLOR.b * spacing * 0.5;
		flat_offset += outward * lean * mix(0.5, 1.5, COLOR.g) * COLOR.r * COLOR.r * card;
		UV.y = 1.0 - COLOR.r * plant_crops[kind];

		ground_normal = plane.xyz;
		// Im Schnee schauen nur lange Spitzen heraus.
		float sunk = 0.012 + ground_weather.z * 0.13;
		vec3 world = vec3(place.x, plane.w + detail.g * LIFT_SCALE - sunk, place.y);
		vec3 local = vec3(flat_offset.x, tall * (1.0 - 0.3 * lean * COLOR.r), flat_offset.y);
		// Karten stehen auf dem Hang, nicht über ihm.
		local.y -= dot(flat_offset, plane.xz) / plane.y;
		vec3 bend = wind_offset(world, local, 1.0, 0.0) * COLOR.r * tall * 3.2;
		world += local + vec3(bend.x, -abs(bend.x + bend.z) * 0.3, bend.z);
		world = size > 0.02 ? world : vec3(place.x, plane.w - 1.0, place.y);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
}

void fragment() {
	vec4 leaf = texture(plants, vec3(UV, plant), -0.4);
	float own = texture(plant_details, vec3(UV, plant)).b;
	// Hart ausgeschnitten: Weiche Ränder sieht man zwischen den dichten Halmen nicht, sie kosten aber das
	// Vierfache, weil dann auch jeder verdeckte Halm voll beleuchtet wird.
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;

	vec3 color = leaf.rgb * mix(tint, vec3(brightness), clamp(own * 2.0, 0.0, 1.0));
	color = wither(color, rests);
	color = mix(color, SNOW_COLOR, ground_weather.z * mix(0.15, 0.5, height_share));
	// Zwischen den Halmen dringt wenig Licht zum Boden.
	float light = mix(0.45, 1.0, smoothstep(0.0, 0.6, height_share));
	ALBEDO = color * mix(0.75, 1.1, height_share);
	AO = light;
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = color * 0.55 * light;
	ROUGHNESS = mix(0.75, 0.45, ground_weather.x);
	SPECULAR = 0.2 * light;
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
}
