shader_type spatial;
// Gelände: mischt Bodenarten aus einer Weltkarte mit unregelmäßigen Rändern.
// COLOR.r erzwingt Schotter, COLOR.g bewächst das Bankett auch neben Äckern mit Gras,
// COLOR.b hebt das Gelände in der Ferne auf die Höhe des Getreides, zum Feldrand hin weniger,
// COLOR.a unter 1 hält Ufer feucht.
// UV.y nennt auf Banketten den Abstand entlang der Straße, für Stützmauern.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/streaming/merged.gdshaderinc"
#include "ground_tone.gdshaderinc"
#include "res://src/world/fields/fields.gdshaderinc"
#include "res://src/world/interiors/doorways.gdshaderinc"

const int GROUND_COUNT = 10;
// Bruchstein der Stützmauern, im Texturfeld hinter allen Bodenarten.
const int WALL_LAYER = GROUND_COUNT;
const int OCCUPIED = 128;

uniform sampler2DArray albedo_maps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_maps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_map : filter_nearest, repeat_disable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float tile_sizes[GROUND_COUNT + 1];
// Mittlere Farbe je Bodenart, linear.
uniform vec3 ground_colors[GROUND_COUNT];

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	TAKE_TILE
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (COLOR.b > 0.0) {
		// Auch die Schattenkarte misst ab dem Betrachter, sonst läge das Feld im eigenen Schatten.
		float away = distance(world_position.xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz);
		float raised = COLOR.b * smoothstep(plant_reach * 0.55, plant_reach * 0.85, away);
		float height = crop_height(world_position.xz) * 0.94;
		VERTEX.y += height * raised;
		world_position.y += height * raised;
	}
}

// Eintrag der Bodenkarte: die Bodenart und OCCUPIED für Straßen, Höfe und Häuser darüber.
int entry_at(ivec2 cell) {
	float value = texelFetch(ground_map, clamp(cell, ivec2(0), textureSize(ground_map, 0) - 1), 0).r;
	return int(value * 255.0 + 0.5);
}

int ground_at(ivec2 cell, bool is_verge) {
	int kind = entry_at(cell) & ~OCCUPIED;
	kind = kind == GROUND_SCRUB ? GROUND_MEADOW : min(kind, GROUND_COUNT - 1);
	return is_verge && kind >= GROUND_CROP && kind <= GROUND_FOREST ? GROUND_MEADOW : kind;
}

// Anteil des offenen Landes rund um eine Stelle im Wald, auch Straßen lassen Licht herein.
float open_land_at(ivec2 cell) {
	float open = 0.0;
	for (int k = 0; k < 4; k++) {
		open += entry_at(cell + ivec2(k & 1, k >> 1) * 5 - 2) == GROUND_FOREST ? 0.0 : 0.25;
	}
	return open;
}

// Wie weit das Gelände hier unter Straßen, Höfen und Häusern liegt.
float covered_at(vec2 position) {
	vec2 cell = (position - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec4 found;
	for (int k = 0; k < 4; k++) {
		found[k] = (entry_at(corner + ivec2(k & 1, k >> 1)) & OCCUPIED) != 0 ? 1.0 : 0.0;
	}
	vec2 part = fract(cell);
	return mix(mix(found.x, found.y, part.x), mix(found.z, found.w, part.x), part.y);
}

// Die Ableitungen kommen von außen: Benachbarte Bildpunkte können verschiedene Böden zeigen,
// aus der Kachelgröße abgeleitete Mipstufen würden an der Grenze springen.
void add_ground(
	int kind, float weight, vec2 position, vec2 step_x, vec2 step_y, float mix_noise, float away,
	float calm, vec3 tone, inout vec3 albedo, inout vec2 bump, inout vec3 orm
) {
	if (weight < 0.004) {
		return;
	}
	// Eine zweite, gedrehte Kachel verbirgt die Wiederholung. Vor der Kamera ist sie kaum größer als
	// die erste, sonst wüchsen dort Riesenblätter; in der Ferne viel gröber. Wo sie wechselt, steht
	// die erste allein.
	const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	const float CHANGE = 42.0;
	bool is_near = away < CHANGE;
	float share = smoothstep(0.35, 0.65, mix_noise);
	share = is_near ? share * smoothstep(CHANGE, 26.0, away)
		: max(share * smoothstep(CHANGE, 70.0, away), smoothstep(CHANGE, 180.0, away));
	float tile = tile_sizes[kind];
	mat2 turn = TURN / (tile * (is_near ? 1.3 : 3.3));
	vec3 uv_a = vec3(position / tile, float(kind));
	vec3 uv_b = vec3(turn * position, float(kind));
	vec2 a_x = step_x / tile;
	vec2 a_y = step_y / tile;
	vec3 color = vec3(0.0);
	vec3 surface = vec3(0.0);
	if (share < 0.99) {
		color = textureGrad(albedo_maps, uv_a, a_x, a_y).rgb * (1.0 - share);
		surface = textureGrad(orm_maps, uv_a, a_x, a_y).rgb * (1.0 - share);
		bump += weight * (1.0 - share) * (textureGrad(normal_maps, uv_a, a_x, a_y).xy * 2.0 - 1.0);
	}
	if (share > 0.01) {
		vec2 b_x = turn * step_x;
		vec2 b_y = turn * step_y;
		color += textureGrad(albedo_maps, uv_b, b_x, b_y).rgb * share;
		surface += textureGrad(orm_maps, uv_b, b_x, b_y).rgb * share;
		if (is_near) {
			vec2 tilt = textureGrad(normal_maps, uv_b, b_x, b_y).xy * 2.0 - 1.0;
			tilt = vec2(tilt.x, -tilt.y) * TURN;
			bump += weight * share * vec2(tilt.x, -tilt.y);
		}
	}
	if (calm > 0.0) {
		color = mix(color, textureLod(albedo_maps, uv_b, 7.0).rgb, calm);
	}
	albedo += weight * color * tone;
	orm += weight * surface;
}

// Lichtdurchlass zwischen Reihen und Fahrgassen: Anteil des Bodens unter Blättern.
float crop_cover(Crop crop, vec2 frame, vec2 fine, float blur) {
	float cover = crop.cover;
	if (cover > 0.0 && cover < 0.99 || crop.spacing > 0.4) {
		// Abstand zur Reihe, 0 auf der Reihe und 1 in der Mitte dazwischen.
		float off = abs(fract(frame.y / crop.spacing) - 0.5) * 2.0;
		off = 1.0 - off + (fine.r - 0.5) * 0.5;
		float soft = 0.08 + blur / crop.spacing;
		float rows = 1.0 - smoothstep(cover - soft, cover + soft, off);
		cover = mix(rows, cover, smoothstep(0.2, 0.55, soft));
	}
	float track = 1.0 - smoothstep(0.16, 0.26 + blur, track_distance(frame.y) + (fine.g - 0.5) * 0.12);
	return cover * (1.0 - track * crop.tracks * 0.9 / (1.0 + blur * 2.2));
}

// Acker: bearbeiteter Boden oder Stoppel, darüber der Bestand. Wo er am Rand abfällt, sieht man
// von der Seite Stängel im Schatten; stems nennt, wie stark.
void add_field(
	float weight, vec2 position, vec2 step_x, vec2 step_y, vec2 broad, vec2 medium, vec2 fine,
	float depth, float calm, float away, float stems, inout vec3 albedo, inout vec2 bump, inout vec3 orm
) {
	if (weight < 0.004) {
		return;
	}
	Field field = field_at(position);
	if (field.row == 0) {
		add_ground(
			GROUND_MEADOW, weight, position, step_x, step_y, medium.g, depth, calm,
			ground_tone(GROUND_MEADOW, broad, medium), albedo, bump, orm
		);
		return;
	}
	Crop crop = crop_of(field.row);
	// Furchen und Stoppelreihen der Texturen laufen entlang ihrer zweiten Achse.
	vec2 across = vec2(-field.along.y, field.along.x);
	mat2 turn = mat2(vec2(across.x, field.along.x), vec2(across.y, field.along.y));
	vec2 relief = vec2(0.0);
	vec3 color = vec3(0.0);
	vec3 surface = vec3(0.0);
	add_ground(
		crop.soil, 1.0, field.frame.yx, turn * step_x, turn * step_y, medium.g, depth, calm,
		ground_tone(crop.soil, broad, medium), color, relief, surface
	);
	float blur = max(length(vec2(dot(step_x, across), dot(step_y, across))), 0.001);
	float cover = crop_cover(crop, field.frame, fine, blur);
	if (cover > 0.002) {
		vec3 leaves = vec3(0.0);
		vec3 leaf_surface = vec3(0.0);
		vec2 leaf_relief = vec2(0.0);
		add_ground(
			GROUND_CROP, 1.0, field.frame.yx, turn * step_x, turn * step_y, medium.g, depth, calm,
			vec3(1.0), leaves, leaf_relief, leaf_surface
		);
		float texture_tone = dot(leaves, vec3(0.3, 0.6, 0.1)) / dot(ground_colors[GROUND_CROP], vec3(0.3, 0.6, 0.1));
		leaves = crop.color * mix(1.0, texture_tone, 0.8) * mix(0.84, 1.14, broad.r) * mix(0.9, 1.1, medium.r);
		// Unter echten Halmen liegt der Boden im Schatten.
		float standing = 1.0 - smoothstep(plant_reach * 0.5, plant_reach * 0.8, away);
		leaves *= mix(1.0, 0.5, standing * clamp(crop.height * 1.3, 0.0, 1.0));
		leaves *= 1.0 - 0.45 * stems * clamp(crop.height, 0.0, 1.0) * (1.0 - standing);
		color = mix(color, leaves, cover);
		surface = mix(surface, vec3(1.0, 0.86, 0.0), cover);
		relief = mix(relief, leaf_relief, cover);
	}
	albedo += weight * color;
	orm += weight * surface;
	vec2 slope = across * relief.x - field.along * relief.y;
	bump += weight * vec2(slope.x, -slope.y);
}

// Böschungen, die für Erde zu steil sind, hält eine Mauer aus Bruchstein.
void add_wall(
	float amount, vec2 at, vec3 up, vec2 medium, vec2 fine, inout vec3 albedo, inout vec3 orm, inout vec3 normal
) {
	float tile = tile_sizes[WALL_LAYER];
	vec2 step_x = dFdx(at);
	vec2 step_y = dFdy(at);
	vec3 uv = vec3(at / tile, float(WALL_LAYER));
	vec3 stone = textureGrad(albedo_maps, uv, step_x / tile, step_y / tile).rgb;
	vec3 surface = textureGrad(orm_maps, uv, step_x / tile, step_y / tile).rgb;
	vec2 relief = textureGrad(normal_maps, uv, step_x / tile, step_y / tile).xy * 2.0 - 1.0;
	// Moos in den schattigen Fugen und nach unten hin.
	float moss = smoothstep(0.45, 0.8, medium.g * 0.6 + fine.r * 0.5 + (1.0 - surface.r) * 0.35);
	stone = mix(stone * mix(0.72, 1.0, medium.r), vec3(0.045, 0.06, 0.02), moss * 0.55);
	vec3 along = dFdx(world_position) * step_y.y - dFdy(world_position) * step_x.y;
	along = normalize(along * sign(step_x.x * step_y.y - step_y.x * step_x.y) + vec3(1e-6, 0.0, 0.0));
	vec3 down = cross(along, up);
	albedo = mix(albedo, stone, amount);
	orm = mix(orm, surface, amount);
	normal = normalize(mix(normal, normalize(up + along * relief.x + down * relief.y), amount));
}

// Fels an steilen Hängen. Er ist von den Seiten her aufgetragen; von oben gesehen zöge sich jede
// Textur dort in die Länge.
void add_cliff(
	float amount, vec3 step_x, vec3 step_y, vec3 face, vec3 up, vec2 medium, vec2 fine, inout vec3 albedo,
	inout vec3 orm, inout vec3 normal
) {
	float tile = tile_sizes[GROUND_ROCK] * 1.6;
	vec2 facing = pow(abs(face.xz), vec2(4.0));
	facing /= max(facing.x + facing.y, 1e-5);
	vec3 stone = vec3(0.0);
	vec3 surface = vec3(0.0);
	vec3 relief = vec3(0.0);
	for (int side = 0; side < 2; side++) {
		if (facing[side] < 0.02) {
			continue;
		}
		int along = side == 0 ? 2 : 0;
		vec3 uv = vec3(vec2(world_position[along], -world_position.y) / tile, float(GROUND_ROCK));
		vec2 a = vec2(step_x[along], -step_x.y) / tile;
		vec2 b = vec2(step_y[along], -step_y.y) / tile;
		stone += facing[side] * textureGrad(albedo_maps, uv, a, b).rgb;
		surface += facing[side] * textureGrad(orm_maps, uv, a, b).rgb;
		vec2 tilt = textureGrad(normal_maps, uv, a, b).xy * 2.0 - 1.0;
		relief[along] += facing[side] * tilt.x;
		relief.y -= facing[side] * tilt.y;
	}
	// Moos und Erde sammeln sich in den Fugen und auf Absätzen.
	float moss = smoothstep(0.5, 0.85, medium.g * 0.55 + fine.r * 0.45 + (1.0 - surface.r) * 0.45);
	stone = mix(stone * mix(0.7, 1.05, medium.r), vec3(0.05, 0.062, 0.022), moss * 0.6);
	albedo = mix(albedo, stone, amount);
	orm = mix(orm, surface, amount);
	normal = normalize(mix(normal, normalize(up + relief * 1.2), amount));
}

void fragment() {
#ifdef DOORWAYS
	if (in_room(world_position.xz) || in_doorway(world_position)) {
		discard;
	}
#endif
	vec2 position = world_position.xz;
	vec3 across = dFdx(world_position);
	vec3 down = dFdy(world_position);
	vec2 step_x = across.xz;
	vec2 step_y = down.xz;
	vec2 broad = texture(macro_noise, position / BROAD_SCALE).rg;
	vec2 medium = texture(macro_noise, position / MEDIUM_SCALE).rg;
	vec2 fine = texture(macro_noise, position / 3.1).rg;
	float depth = length(VERTEX);
	// Weit weg zählt nur noch der mittlere Farbton, sonst wird die Kachelung sichtbar.
	float calm = smoothstep(70.0, 320.0, depth) * 0.9;

	vec2 jitter = (medium - 0.5) * 5.0 + (fine - 0.5) * 1.6;
	vec2 cell = (position + jitter - map_origin) / map_step;
	ivec2 corner = ivec2(floor(cell));
	vec2 part = smoothstep(0.25, 0.75, fract(cell));
	bool is_verge = COLOR.g > 0.5;
	int g00 = ground_at(corner, is_verge);
	int g10 = ground_at(corner + ivec2(1, 0), is_verge);
	int g01 = ground_at(corner + ivec2(0, 1), is_verge);
	int g11 = ground_at(corner + ivec2(1, 1), is_verge);

	vec3 albedo = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec2 bump = vec2(0.0);
	// Schotter und Gras greifen unregelmäßig ineinander.
	float stones = smoothstep(0.35, 0.65, COLOR.r + (fine.r - 0.5) * 0.7 + (medium.g - 0.5) * 0.5);
	stones *= step(0.001, COLOR.r);
	float soil = 1.0 - stones;
	// Im Bankett steckt der Schotter voller Erde.
	add_ground(
		GROUND_GRAVEL, stones, position, step_x, step_y, medium.g, depth, calm,
		ground_tone(GROUND_GRAVEL, broad, medium) * vec3(0.76, 0.7, 0.62), albedo, bump, orm
	);
	// Gleiche Böden zusammenfassen: Fast überall genügt dann ein einziger.
	vec4 weights = soil * vec4(
		(1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y
	);
	if (g10 == g00) {
		weights.x += weights.y;
		weights.y = 0.0;
	}
	if (g01 == g00) {
		weights.x += weights.z;
		weights.z = 0.0;
	} else if (g01 == g10) {
		weights.y += weights.z;
		weights.z = 0.0;
	}
	if (g11 == g00) {
		weights.x += weights.w;
		weights.w = 0.0;
	} else if (g11 == g10) {
		weights.y += weights.w;
		weights.w = 0.0;
	} else if (g11 == g01) {
		weights.z += weights.w;
		weights.w = 0.0;
	}
	ivec4 kinds = ivec4(g00, g10, g01, g11);
	float away = distance(position, CAMERA_POSITION_WORLD.xz);
	float stems = smoothstep(0.0, 0.12, COLOR.b) * (1.0 - smoothstep(0.12, 0.5, COLOR.b));
	stems *= 1.0 - smoothstep(0.08, 0.35, abs(CAMERA_POSITION_WORLD.y - world_position.y) / max(away, 1.0));
	for (int k = 0; k < 4; k++) {
		if (kinds[k] == GROUND_CROP) {
			add_field(
				weights[k], position, step_x, step_y, broad, medium, fine, depth, calm, away, stems, albedo, bump,
				orm
			);
			continue;
		}
		if (kinds[k] == GROUND_ROCK) {
			// Auf dem Grund von Steinbrüchen liegen Geröll und Erde; Fels steht nur an den Stufen an.
			float earth = smoothstep(0.4, 0.62, medium.g * 0.65 + broad.r * 0.35);
			add_ground(
				GROUND_GRAVEL, weights[k] * (1.0 - earth), position, step_x, step_y, medium.r, depth, calm,
				ground_tone(GROUND_GRAVEL, broad, medium) * vec3(0.6, 0.52, 0.46), albedo, bump, orm
			);
			add_ground(
				GROUND_SOIL, weights[k] * earth, position, step_x, step_y, medium.r, depth, calm,
				ground_tone(GROUND_SOIL, broad, medium), albedo, bump, orm
			);
			continue;
		}
		if (kinds[k] == GROUND_FOREST && weights[k] > 0.0) {
			float grown = weights[k] * undergrowth(open_land_at(corner), medium, fine);
			weights[k] -= grown;
			add_ground(
				GROUND_MEADOW, grown, position, step_x, step_y, medium.g, depth, calm,
				ground_tone(GROUND_MEADOW, broad, medium) * UNDERGROWTH, albedo, bump, orm
			);
		}
		add_ground(
			kinds[k], weights[k], position, step_x, step_y, medium.g, depth, calm,
			ground_tone(kinds[k], broad, medium), albedo, bump, orm
		);
	}

	// Äcker folgen dem Anbaukalender, nur Wiesen und Rasen welken im Winter.
	float grassy = soil * (g00 == GROUND_CROP ? 0.0 : 1.0);
	vec3 up = unit_normal(world_normal);
	vec3 normal = normalize(up + vec3(bump.x, 0.0, -bump.y));
	float wall = is_verge ? 1.0 - smoothstep(0.45, 0.52, up.y + (medium.r - 0.5) * 0.08) : 0.0;
	// Wahre Lage der Dreiecke: Geglättet wirken Zacken am Hang flacher, als sie sind.
	vec3 face = cross(across, down);
	face /= max(length(face), 1e-9);
	float steep = min(up.y + 0.08, mix(up.y, abs(face.y), 0.6)) + (medium.r - 0.5) * 0.14 + (fine.g - 0.5) * 0.06;
	steep -= g00 == GROUND_ROCK ? 0.12 : 0.0;
	float cliff = is_verge ? 0.0 : 1.0 - smoothstep(0.68, 0.76, steep);
	grassy *= 1.0 - max(wall, cliff);
	vec3 color = wither(albedo, season_state.z * grassy);
	if (wall > 0.0) {
		add_wall(wall, vec2(UV.y, -world_position.y), up, medium, fine, color, orm, normal);
	}
	if (cliff > 0.0) {
		add_cliff(cliff, across, down, face, up, medium, fine, color, orm, normal);
	}
	float roughness = orm.g;
	float dry_roughness = roughness;
	float metallic = 0.0;
	soak(color, roughness, 0.7, max(ground_weather.x * 0.85, 1.0 - COLOR.a));
	// Halme und Krume streuen auch nass; nur offener Boden glänzt etwas.
	roughness = max(roughness, dry_roughness * 0.78);
	// Am Fels hält sich Schnee nur auf Absätzen; nach der Neigung der Dreiecke läge er dort in Zacken.
	float perch = clamp(0.5 + (normal.y - up.y) * 1.4 + (medium.g - 0.5) * 0.25, 0.0, 1.0);
	// Zuletzt ragen Schollen und Halme aus der Decke.
	float cover = snow_cover(mix(up.y, perch, max(cliff, wall)), clamp(medium.r * 0.45 + fine.g * 0.35 + (1.0 - orm.r) * 0.6, 0.0, 1.0), ground_weather.z);
	lay_snow(color, roughness, metallic, cover);
	vec3 drift = vec3(fine.r - 0.5, 0.0, fine.g - 0.5) * 0.3 * smoothstep(140.0, 30.0, depth);
	normal = normalize(mix(normal, normalize(up + drift), cover * 0.9));
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		// Aufnahme ohne Perspektive für das indirekte Licht: Dort teilt sich das Gelände seine Zelle mit
		// dem Belag darüber. Sonst strahlte jede Straße grün wie eine Wiese zurück.
		color = mix(color, ground_colors[GROUND_PAVED], smoothstep(0.2, 0.7, covered_at(position)));
	}
	ALBEDO = color * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	// Himmelslicht fällt vor allem von oben ein: Halme und Krume verdecken davon weniger als vom Horizont.
	AO = mix(orm.r * (2.0 - orm.r), 1.0, cover);
	ROUGHNESS = roughness;
	SPECULAR = mix(0.25, mix(0.4, 0.12, grassy), ground_weather.x);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
