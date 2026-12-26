shader_type spatial;
// Fahrbahndecke mit analytisch gezeichneten, stufenlos geglätteten Markierungen.
// UV: x = Abstand zur Mitte, y = Strecke (Meter); auf Kreuzungen und Höfen (halbe Breite 0)
// stattdessen die Richtung, an der sich Ausbesserungen ausrichten.
// UV2: Lage der inneren Linien links und rechts der Achse.
// CUSTOM0: halbe Breite, Markierungsart, Abstand zur Wartelinie am Anfang / Ende.
// COLOR: Staub am linken (r) und rechten (g) Rand, Alter (b), Zufallsbasis (a).

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/interiors/doorways.gdshaderinc"
#include "res://src/world/roads/pattern.gdshaderinc"

const int STYLE_NONE = 0;
const int STYLE_TOWN = 1;
const int STYLE_RURAL = 2;
const int STYLE_MOTORWAY = 3;
// Stellplätze: UV.y läuft entlang der Reihe, CUSTOM0.z ist die Breite eines Platzes und
// CUSTOM0.w der Winkel, an dem sich Ausbesserungen des Hofs ausrichten.
const int STYLE_BAYS = 4;
// Ab hier: Band, das eine Hauptstraße über eine Kreuzung führt, sonst wie STYLE_TOWN und
// STYLE_RURAL. CUSTOM0.zw ist 1, wo links und rechts eine Straße einmündet.
const float STYLE_THROUGH = 5.0;
const int STYLE_RAMP = 7;
// Band mit einer Randlinie, das wie die Bänder der Hauptstraßen auf der Decke liegt.
const int STYLE_RAMP_EDGE = 8;
// Autobahnähnliche Bundesstraße: wie STYLE_MOTORWAY, aber ohne Standstreifen.
const int STYLE_TRUNK = 9;
// Steht als Vielfaches von MIDDLE_STEP im selben Wert: was zwischen den inneren Linien liegt.
const float MIDDLE_STEP = 16.0;
const int MIDDLE_CLOSED = 0;
const int MIDDLE_FORWARD = 1;
const int MIDDLE_BACKWARD = 2;
const int MIDDLE_OPEN = 3;

// Randstreifen, Fahrstreifen und rechter Rand wie in RoadLanes.
const vec3 MOTORWAY = vec3(1.0, 3.75, 2.5);
const vec3 TRUNK = vec3(0.35, 3.5, 0.5);
// Schmalere Rampen haben nur einen Fahrstreifen.
const float TWO_LANE_RAMP = 7.0;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float tile_size = 2.0;
uniform bool is_asphalt = true;
uniform vec3 tint : source_color = vec3(1.0);

#include "res://src/world/roads/asphalt.gdshaderinc"

varying vec3 world_position;
varying vec3 world_normal;
varying vec4 road;
varying vec2 mouths;
varying vec2 inner;
varying flat int middle;
varying flat vec3 section;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	road = CUSTOM0;
	middle = int(road.y / MIDDLE_STEP + 0.01);
	road.y -= float(middle) * MIDDLE_STEP;
	inner = UV2;
	section = MOTORWAY;
	if (road.y > float(STYLE_TRUNK) - 0.5) {
		road.y = float(STYLE_MOTORWAY);
		section = TRUNK;
	}
	if ((road.y > 3.5 && road.y < float(STYLE_RAMP) - 0.5) || road.y > float(STYLE_RAMP_EDGE) - 0.5) {
		// Stellplätze und Bänder liegen auf der Decke; etwas näher am Betrachter flimmern sie nicht.
		vec3 toward = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - world_position;
		VERTEX += normalize(toward) * (0.012 + length(toward) * 0.0006);
	}
	road.y = min(road.y, float(STYLE_RAMP));
	mouths = vec2(0.0);
	if (road.y > STYLE_THROUGH - 0.5 && road.y < float(STYLE_RAMP) - 0.5) {
		mouths = road.zw;
		road = vec4(road.x, road.y - STYLE_THROUGH + 1.0, 1000.0, 1000.0);
	}
}

// Innere Linien. Wo sie auseinanderlaufen, liegt dazwischen eine Sperrfläche mit Schrägstrichen,
// die den Verkehr nach rechts zurückführen, oder ein Abbiegestreifen: zum Gegenverkehr hin mit
// durchgezogener, zum eigenen Fahrstreifen mit unterbrochener Linie.
float inner_lines(vec2 uv, vec2 pixel, float dash, vec2 slant) {
	float spread = inner.y - inner.x;
	if (middle == MIDDLE_OPEN) {
		return 0.0;
	}
	float left = line(uv.x - inner.x, 0.12, pixel.x);
	float right = line(uv.x - inner.y, 0.12, pixel.x);
	if (spread < 0.02) {
		return left * dashes(uv.y, dash, dash * 2.0, pixel.y);
	}
	if (middle == MIDDLE_CLOSED) {
		float across = dot(uv, slant);
		float room = smoothstep(0.4, 0.8, spread) * step(inner.x, uv.x) * step(uv.x, inner.y);
		return max(max(left, right), room * dashes(across, 0.5, 1.0, dot(pixel, abs(slant))));
	}
	float own = dashes(uv.y, 3.0, 3.0, pixel.y);
	return max(left * (middle == MIDDLE_BACKWARD ? own : 1.0), right * (middle == MIDDLE_FORWARD ? own : 1.0));
}

// Fahrstreifen zählen vom linken Rand; was rechts übrig bleibt, ist der Standstreifen.
float motorway_lanes() {
	return max(1.0, floor((road.x * 2.0 - section.x - section.z) / section.y + 0.5));
}

float motorway_lines(vec2 uv, vec2 pixel) {
	float left_edge = section.x - road.x;
	float right_edge = road.x - section.z;
	float paint = max(line(uv.x - right_edge, 0.3, pixel.x), line(uv.x - left_edge, 0.15, pixel.x));
	float position = (uv.x - left_edge) / section.y;
	float nearest = round(position);
	if (nearest > 0.5 && nearest < motorway_lanes() - 0.5) {
		// Ein- und Ausfädelungsstreifen trennt ein kurzer Breitstrich ab.
		bool is_outer = nearest > 1.5;
		float strokes = is_outer ? dashes(uv.y, 6.0, 6.0, pixel.y) : dashes(uv.y, 6.0, 12.0, pixel.y);
		paint = max(paint, line((position - nearest) * section.y, is_outer ? 0.3 : 0.15, pixel.x) * strokes);
	}
	return paint;
}

float markings(vec2 uv, vec2 pixel) {
	int style = int(road.x > 0.0 ? road.y + 0.5 : 0.0);
	float half_width = road.x;
	float paint = 0.0;
	if (style == STYLE_BAYS) {
		return line(uv.y - round(uv.y / road.z) * road.z, 0.1, pixel.y);
	}
	if (style == STYLE_TOWN) {
		paint = inner_lines(uv, pixel, 3.0, vec2(0.7071, -0.7071));
	} else if (style == STYLE_RURAL) {
		paint = inner_lines(uv, pixel, 4.0, vec2(0.8944, -0.4472));
		// An Einmündungen läuft die Randlinie als unterbrochener Breitstrich weiter.
		bool is_mouth = (uv.x < 0.0 ? mouths.x : mouths.y) > 0.5;
		float border = line(abs(uv.x) - half_width + 0.3, is_mouth ? 0.25 : 0.12, pixel.x);
		paint = max(paint, border * (is_mouth ? dashes(uv.y, 1.5, 1.5, pixel.y) : 1.0));
	} else if (style == STYLE_MOTORWAY) {
		paint = motorway_lines(uv, pixel);
	} else if (style == STYLE_RAMP) {
		paint = line(abs(uv.x) - half_width + 0.3, 0.12, pixel.x);
		if (half_width * 2.0 > TWO_LANE_RAMP) {
			paint = max(paint, line(uv.x, 0.12, pixel.x) * dashes(uv.y, 4.0, 8.0, pixel.y));
		}
	}
	// Wartelinie auf der Seite des ankommenden Verkehrs.
	float yield_dash = dashes(uv.x, 0.5, 0.25, pixel.x);
	if (uv.x < (middle == MIDDLE_BACKWARD ? inner.y : inner.x)) {
		paint = max(paint, line(road.z - 0.35, 0.5, pixel.y) * yield_dash);
	} else if (uv.x > (middle == MIDDLE_FORWARD ? inner.x : inner.y)) {
		paint = max(paint, line(road.w - 0.35, 0.5, pixel.y) * yield_dash);
	}
	return paint;
}

// Abstand zur Mitte des Fahrstreifens, in dem "side" liegt.
float from_lane_center(float side) {
	int style = int(road.y + 0.5);
	if (style == STYLE_MOTORWAY) {
		float place = (side + road.x - section.x) / section.y;
		return (place - clamp(floor(place), 0.0, motorway_lanes() - 1.0) - 0.5) * section.y;
	}
	if (style == STYLE_RAMP && road.x * 2.0 > TWO_LANE_RAMP) {
		return abs(side) - road.x * 0.5;
	}
	if (side > inner.x && side < inner.y) {
		return side - (inner.x + inner.y) * 0.5;
	}
	return side - (side <= inner.x ? inner.x - road.x : inner.y + road.x) * 0.5;
}

Asphalt describe(vec2 uv, vec2 position, bool is_lane, float age, float seed) {
	Asphalt result;
	if (is_lane) {
		result.place = vec2(clamp(uv.x + road.x, 0.001, road.x * 2.0 - 0.001), uv.y);
	} else {
		vec2 axis = road.x > 0.0 ? vec2(cos(road.w), sin(road.w)) : uv;
		result.place = vec2(dot(position, vec2(-axis.y, axis.x)), dot(position, axis));
	}
	result.pixel = max(fwidth(result.place), vec2(0.001));
	result.width = is_lane ? road.x * 2.0 : 0.0;
	result.age = clamp(age, 0.0, 1.0);
	result.seed = clamp(seed, 0.0, 1.0);
	result.in_town = road.y < 1.5;
	int style = int(road.y + 0.5);
	result.is_patched = style != STYLE_MOTORWAY && style != STYLE_RAMP;
	return result;
}

void fragment() {
#ifdef DOORWAYS
	if (in_room(world_position.xz) || in_doorway(world_position)) {
		discard;
	}
#endif
	vec2 position = world_position.xz;
	vec2 broad = texture(macro_noise, position / 61.0).rg;
	vec2 medium = texture(macro_noise, position / 7.3).rg;
	vec3 surface = texture(albedo_map, position / tile_size).rgb * tint;
	vec3 orm = texture(orm_map, position / tile_size).rgb;
	vec2 bump = texture(normal_map, position / tile_size).xy * 2.0 - 1.0;

	surface *= mix(0.82, 1.16, broad.r) * mix(0.93, 1.07, medium.r);
	float roughness = orm.g;
	bool is_lane = road.x > 0.0 && (road.y < 3.5 || road.y > float(STYLE_RAMP) - 0.5);
	float beside = from_lane_center(UV.x);
	// Rollspuren der Reifen: 1 in der Spurmitte des Rads.
	float least_width = inner.x < 0.0 && inner.x == inner.y ? 1.9 : 2.4;
	float track = exp(-pow((abs(beside) - 0.85) / 0.32, 2.0)) * step(least_width, road.x);
	track = is_lane ? track : 0.0;
	if (is_asphalt) {
		// Rollspuren sind durch Reifenabrieb dunkler und glatter; dazwischen tropft Öl.
		float drip = is_lane ? exp(-pow(beside / 0.3, 2.0)) : 0.0;
		surface *= (1.0 - 0.1 * track) * (1.0 - 0.12 * drip * smoothstep(0.35, 0.65, broad.g));
		roughness -= 0.06 * track;
		age_asphalt(surface, roughness, describe(UV, position, is_lane, COLOR.b, COLOR.a), position, broad);
	}
	// Staub sammelt sich am Fahrbahnrand.
	if (is_lane) {
		float edge = smoothstep(0.7, 0.0, road.x - abs(UV.x)) * medium.g * (UV.x < 0.0 ? COLOR.r : COLOR.g);
		surface = mix(surface, vec3(0.19, 0.17, 0.14), edge * 0.5);
	}

	float paint = markings(UV, max(fwidth(UV), vec2(0.001)));
	paint *= mix(0.72, 1.0, smoothstep(0.2, 0.5, medium.g)) * mix(0.8, 1.0, orm.r);
	vec3 albedo = mix(surface, vec3(0.68, 0.68, 0.65), paint);
	roughness = mix(roughness, 0.62, paint);
	float occlusion = orm.r;
	vec3 up = unit_normal(world_normal);
	vec3 relief = vec3(bump.x, 0.0, -bump.y) * (1.0 - paint * 0.6);
	vec3 normal = normalize(up + relief);

	// Nässe: Wasser füllt erst das Korn, dann Mulden, Spurrinnen und den Rand.
	float wet = ground_weather.x;
	soak(albedo, roughness, mix(0.75, 0.25, paint), wet);
	normal = normalize(mix(normal, normalize(up + relief * 0.35), wet));
	float hollow = broad.g * 0.5 + medium.r * 0.42 + track * 0.09;
	if (is_lane) {
		hollow += 0.16 * smoothstep(0.9, 0.1, road.x - abs(UV.x));
	}
	float brim = 0.94 - ground_weather.y * 0.42;
	float puddle = smoothstep(brim, brim + 0.07, hollow) * smoothstep(0.9, 0.99, up.y);
	if (puddle > 0.0) {
		vec2 ripple = rain_ripples(position, TIME, 1.0 - smoothstep(14.0, 38.0, length(VERTEX)));
		albedo *= mix(1.0, 0.55, puddle);
		roughness = mix(roughness, 0.03, puddle);
		occlusion = mix(occlusion, 1.0, puddle);
		normal = normalize(mix(normal, normalize(up + vec3(ripple.x, 0.0, ripple.y)), puddle));
	}

	// Schnee: Reifen drücken die Spuren frei, dort bleibt grauer Matsch.
	float snow = ground_weather.w;
	if (snow > 0.0) {
		float rolled = is_lane ? track * 1.3 + 0.35 * exp(-pow(beside / 0.7, 2.0)) : 0.2;
		float cover = smoothstep(0.0, 0.3, snow * 1.7 - rolled - medium.g * 0.55 - broad.r * 0.25);
		float slush = smoothstep(0.02, 0.25, snow) * (1.0 - cover) * smoothstep(0.25, 0.6, medium.r);
		albedo = mix(albedo, vec3(0.3, 0.29, 0.28), slush * 0.6);
		roughness = mix(roughness, 0.35, slush);
		albedo = mix(albedo, SNOW_COLOR * mix(0.72, 1.0, cover), cover);
		roughness = mix(roughness, 0.6, cover);
		normal = normalize(mix(normal, normalize(up + vec3(medium.x - 0.5, 0.0, medium.y - 0.5) * 0.35 + relief * 0.3), cover));
		occlusion = mix(occlusion, 1.0, cover);
	}
	ALBEDO = albedo * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	AO = occlusion;
	ROUGHNESS = roughness;
	SPECULAR = mix(0.4, 0.5, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
