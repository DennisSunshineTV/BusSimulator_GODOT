shader_type spatial;
render_mode depth_draw_never;
// Linien eines Spielfelds, stufenlos geglättet. UV: Meter ab der Feldmitte, x längs, y quer.
// CUSTOM0: halbe Länge, halbe Breite, Art (CourtData.Kind).

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

const int SOCCER = 0;
const int TENNIS = 1;

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 world_position;
varying vec3 world_normal;
varying flat vec3 court;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	court = CUSTOM0.xyz;
	// Etwas näher am Betrachter flimmert die Farbe nicht mit dem Boden darunter.
	vec3 toward = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - world_position;
	VERTEX += normalize(toward) * (0.015 + length(toward) * 0.0008);
}

// Abstand zum Rand eines Rechtecks um den Ursprung.
float frame(vec2 p, vec2 size) {
	vec2 d = abs(p) - size;
	return abs(length(max(d, 0.0)) + min(max(d.x, d.y), 0.0));
}

// Abstand zu einer Strecke entlang y bei x = 0 mit der halben Länge "reach".
float bar(vec2 p, float reach) {
	return length(vec2(p.x, max(abs(p.y) - reach, 0.0)));
}

float soccer(vec2 p, vec2 size) {
	// Kleinere Plätze haben kleinere Strafräume.
	float scale = clamp(size.x / 52.5, 0.5, 1.0);
	vec2 end = vec2(size.x - abs(p.x), p.y);
	float d = min(frame(p, size), bar(p, size.y));
	d = min(d, abs(length(p) - 9.15 * scale));
	d = min(d, max(length(p) - 0.12, 0.0));
	d = min(d, frame(vec2(end.x - 8.25 * scale, end.y), vec2(8.25, 20.16) * scale));
	d = min(d, frame(vec2(end.x - 2.75 * scale, end.y), vec2(2.75, 9.16) * scale));
	vec2 spot = end - vec2(11.0 * scale, 0.0);
	d = min(d, max(length(spot) - 0.12, 0.0));
	if (end.x > 16.5 * scale) {
		d = min(d, abs(length(spot) - 9.15 * scale));
	}
	vec2 corner = size - abs(p);
	if (min(corner.x, corner.y) > 0.0) {
		d = min(d, abs(length(corner) - 1.0));
	}
	return d;
}

float tennis(vec2 p, vec2 size) {
	float d = min(frame(p, size), length(vec2(max(abs(p.x) - size.x, 0.0), abs(p.y) - 4.115)));
	d = min(d, bar(vec2(abs(p.x) - 6.4, p.y), 4.115));
	d = min(d, length(vec2(max(abs(p.x) - 6.4, 0.0), p.y)));
	return min(d, length(vec2(max(abs(abs(p.x) - size.x + 0.05) - 0.05, 0.0), p.y)));
}

void fragment() {
	int kind = int(court.z + 0.5);
	float d;
	float width = 0.12;
	if (kind == SOCCER) {
		d = soccer(UV, court.xy);
	} else if (kind == TENNIS) {
		d = tennis(UV, court.xy);
		width = 0.06;
	} else {
		d = min(frame(UV, court.xy), bar(vec2(abs(UV.x) - 3.0, UV.y), court.y));
		width = 0.07;
	}
	float pixel = max(max(fwidth(UV.x), fwidth(UV.y)), 0.001);
	float paint = clamp((width * 0.5 - d) / pixel + 0.5, 0.0, 1.0) * min(1.0, width / pixel);
	float worn = texture(macro_noise, world_position.xz / 5.3).g;
	vec3 albedo = vec3(0.72, 0.72, 0.7);
	float roughness = 0.85;
	soak(albedo, roughness, 0.4, ground_weather.x);
	ALBEDO = albedo * cloud_light(world_position, dot(world_normal, cloud_sun.xyz));
	ROUGHNESS = roughness;
	ALPHA = paint * mix(0.45, 0.95, smoothstep(0.25, 0.55, worn)) * (1.0 - smoothstep(0.02, 0.3, ground_weather.z));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
}
