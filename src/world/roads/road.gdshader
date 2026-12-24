shader_type spatial;
// Fahrbahndecke mit analytisch gezeichneten, stufenlos geglätteten Markierungen.
// UV: x = Abstand zur Mitte, y = Strecke (Meter); auf Kreuzungen und Höfen (halbe Breite 0)
// stattdessen die Richtung, an der sich Ausbesserungen ausrichten.
// CUSTOM0: halbe Breite, Markierungsart, Abstand zur Wartelinie am Anfang / Ende.
// COLOR: Staub am linken (r) und rechten (g) Rand, Alter (b), Zufallsbasis (a).

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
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

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	road = CUSTOM0;
	if (road.y > 3.5) {
		// Stellplätze liegen auf der Decke; etwas näher am Betrachter flimmern sie nicht.
		vec3 toward = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - world_position;
		VERTEX += normalize(toward) * (0.012 + length(toward) * 0.0006);
	}
	mouths = vec2(0.0);
	if (road.y > STYLE_THROUGH - 0.5) {
		mouths = road.zw;
		road = vec4(road.x, road.y - STYLE_THROUGH + 1.0, 1000.0, 1000.0);
	}
}

float markings(vec2 uv, vec2 pixel) {
	int style = int(road.x > 0.0 ? road.y + 0.5 : 0.0);
	float half_width = road.x;
	float paint = 0.0;
	if (style == STYLE_BAYS) {
		return line(uv.y - round(uv.y / road.z) * road.z, 0.1, pixel.y);
	}
	if (style == STYLE_TOWN) {
		paint = line(uv.x, 0.12, pixel.x) * dashes(uv.y, 3.0, 6.0, pixel.y);
	} else if (style == STYLE_RURAL) {
		paint = line(uv.x, 0.12, pixel.x) * dashes(uv.y, 4.0, 8.0, pixel.y);
		// An Einmündungen läuft die Randlinie als unterbrochener Breitstrich weiter.
		bool is_mouth = (uv.x < 0.0 ? mouths.x : mouths.y) > 0.5;
		float border = line(abs(uv.x) - half_width + 0.3, is_mouth ? 0.25 : 0.12, pixel.x);
		paint = max(paint, border * (is_mouth ? dashes(uv.y, 1.5, 1.5, pixel.y) : 1.0));
	} else if (style == STYLE_MOTORWAY) {
		// Standstreifen rechts 2,5 m, Randstreifen links 1 m.
		float right_edge = half_width - 2.5;
		float left_edge = -half_width + 1.0;
		float lanes = max(1.0, floor((right_edge - left_edge) / 3.4));
		float lane = (right_edge - left_edge) / lanes;
		paint = max(line(uv.x - right_edge, 0.3, pixel.x), line(uv.x - left_edge, 0.15, pixel.x));
		float position = (uv.x - left_edge) / lane;
		float nearest = round(position);
		if (nearest > 0.5 && nearest < lanes - 0.5) {
			paint = max(paint,
				line((position - nearest) * lane, 0.15, pixel.x) * dashes(uv.y, 6.0, 12.0, pixel.y));
		}
	}
	// Wartelinie auf der Seite des ankommenden Verkehrs.
	float yield_dash = dashes(uv.x, 0.5, 0.25, pixel.x);
	if (uv.x < 0.0) {
		paint = max(paint, line(road.z - 0.35, 0.5, pixel.y) * yield_dash);
	} else {
		paint = max(paint, line(road.w - 0.35, 0.5, pixel.y) * yield_dash);
	}
	return paint;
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
	return result;
}

void fragment() {
	vec2 position = world_position.xz;
	vec2 broad = texture(macro_noise, position / 61.0).rg;
	vec2 medium = texture(macro_noise, position / 7.3).rg;
	vec3 surface = texture(albedo_map, position / tile_size).rgb * tint;
	vec3 orm = texture(orm_map, position / tile_size).rgb;
	vec2 bump = texture(normal_map, position / tile_size).xy * 2.0 - 1.0;

	surface *= mix(0.82, 1.16, broad.r) * mix(0.93, 1.07, medium.r);
	float roughness = orm.g;
	float lane_center = road.x * 0.5;
	// Rollspuren der Reifen: 1 in der Spurmitte des Rads.
	float track = exp(-pow((abs(abs(UV.x) - lane_center) - 0.85) / 0.32, 2.0)) * step(2.4, road.x);
	bool is_lane = road.x > 0.0 && road.y < 3.5;
	track = is_lane ? track : 0.0;
	if (is_asphalt) {
		// Rollspuren sind durch Reifenabrieb dunkler und glatter; dazwischen tropft Öl.
		float drip = is_lane ? exp(-pow((abs(UV.x) - lane_center) / 0.3, 2.0)) : 0.0;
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
		float rolled = is_lane ? track * 1.3 + 0.35 * exp(-pow((abs(UV.x) - lane_center) / 0.7, 2.0)) : 0.2;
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
