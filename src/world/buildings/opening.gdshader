shader_type spatial;
// Fenster, Türen, Tore und Dachaufbauten auf ebenen Rechtecken. Laibung, Rahmen und Zimmer
// entstehen durch Strahlverfolgung in die Öffnung, ohne zusätzliche Geometrie.
// UV: Meter ab linker unterer Ecke. COLOR: Wandfarbe (sRGB), a = Rahmenfarbe (0 bis 7) / 7.
// CUSTOM0: Breite, Höhe, Art (BuildingModel.Opening) + 16 * Merkmale, Zufallswert.

#include "res://src/world/buildings/room.gdshaderinc"
#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/interiors/doorways.gdshaderinc"

const int WINDOW = 0;
const int DOOR = 1;
const int GARAGE_DOOR = 2;
const int GATE = 3;
const int SHOP = 4;
const int ARCHED = 5;
const int SKYLIGHT = 6;
const int SOLAR = 7;
const int LOUVER = 8;
const int CLOCK = 9;

// Merkmale eines Fensters; Türen und Tore zählen dort ihre Bauart.
const int MUNTINS = 1;
const int ROLLER = 2;
const int NARROW_SASH = 4;

// Weiß, Braun, Anthrazit, Creme, Eiche, Grün, Grau, Dunkelrot.
const vec3 FRAMES[8] = {
	vec3(0.7, 0.7, 0.68), vec3(0.1, 0.05, 0.028), vec3(0.042, 0.045, 0.05), vec3(0.6, 0.55, 0.44),
	vec3(0.27, 0.145, 0.065), vec3(0.03, 0.075, 0.045), vec3(0.27, 0.28, 0.29), vec3(0.15, 0.025, 0.02)
};

// Helligkeit der Laternen, Anteil beleuchteter Räume, Uhrzeit in Stunden.
global uniform vec4 town_lights;

varying vec3 world_position;
varying vec3 world_normal;
varying flat vec4 opening;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	opening = CUSTOM0;
}

// Abstand zum Rand eines Rechtecks, innen positiv.
float inside_box(vec2 p, vec2 low, vec2 high) {
	vec2 d = min(p - low, high - p);
	return min(d.x, d.y);
}

// Abstand zum Rand eines Rundbogenfensters, innen positiv.
float inside_arch(vec2 p, vec2 size) {
	float radius = size.x * 0.5;
	float spring = size.y - radius;
	if (p.y > spring) {
		return radius - length(p - vec2(radius, spring));
	}
	return min(min(p.x, size.x - p.x), p.y);
}

// Schmale Fuge: 1 auf der Linie, in der Ferne verblassend.
float seam(float d, float width, float soft) {
	return (1.0 - smoothstep(width, width + max(soft, 0.002), abs(d))) * (1.0 - smoothstep(0.01, 0.05, soft));
}

// Rahmen, Flügel und Sprossen. Liefert den Glasanteil.
float window_sash(vec2 p, vec2 size, float sash, float width, bool muntins, float soft, inout vec3 paint, out float pane) {
	float count = max(1.0, floor(size.x / sash + 0.5));
	vec2 cell = vec2(size.x / count, size.y);
	pane = floor(p.x / cell.x);
	vec2 within = vec2(p.x - pane * cell.x, p.y);
	float rim = inside_box(within, vec2(0.0), cell);
	float glass = smoothstep(-soft, soft, rim - width);
	paint *= 1.0 - 0.55 * seam(rim - width * 0.45, 0.003, soft);
	paint *= mix(0.8, 1.0, smoothstep(0.0, 0.014, abs(rim - width)));
	if (muntins) {
		vec2 parts = max(vec2(1.0), floor((cell - 2.0 * width) / vec2(0.62, 0.4) + 0.4));
		vec2 step_size = (cell - 2.0 * width) / parts;
		vec2 to_bar = abs(fract((within - width) / step_size + 0.5) - 0.5) * step_size;
		float bar = min(to_bar.x, to_bar.y);
		glass *= smoothstep(-soft, soft, bar - 0.013);
	}
	return glass;
}

vec3 door_leaf(vec2 p, vec2 leaf, int look, vec3 paint, float soft, out float glass) {
	glass = 0.0;
	float shade = 1.0;
	if (look == 0) {
		// Kassetten wie an alten Holztüren, die oberen verglast.
		vec2 cell = vec2(leaf.x * 0.5, leaf.y / 3.0);
		vec2 within = mod(p, cell);
		float edge = inside_box(within, vec2(0.09), cell - 0.09);
		shade = mix(0.72, 1.0, smoothstep(0.0, 0.03 + soft, abs(edge)));
		glass = p.y > cell.y * 2.0 ? smoothstep(-soft, soft, edge) : 0.0;
	} else if (look == 1) {
		// Glatte Tür mit senkrechtem Glasstreifen.
		glass = smoothstep(-soft, soft, inside_box(p, vec2(leaf.x * 0.58, 0.3), vec2(leaf.x * 0.8, leaf.y - 0.2)));
	} else if (look == 2) {
		// Drei liegende Glasfelder.
		float row = mod(p.y - 0.62, 0.48);
		float edge = min(inside_box(vec2(p.x, row), vec2(leaf.x * 0.25, 0.1), vec2(leaf.x * 0.75, 0.38)), min(p.y - 0.62, 2.04 - p.y));
		glass = smoothstep(-soft, soft, edge);
	} else {
		// Rahmentür mit großem Glasfeld.
		glass = smoothstep(-soft, soft, inside_box(p, vec2(0.14, 0.3), leaf - vec2(0.14, 0.16)));
	}
	return paint * shade * (1.0 - 0.5 * seam(inside_box(p, vec2(0.05), leaf - 0.05), 0.004, soft));
}

vec3 door_color(int frame, float seed) {
	if (seed < 0.6) { return FRAMES[frame]; }
	if (seed < 0.75) { return FRAMES[2]; }
	return seed < 0.9 ? FRAMES[1] : FRAMES[5];
}

void clock_face(vec2 p, vec2 size, float hours, inout vec3 albedo) {
	p = (p - size * 0.5) / (size.x * 0.5);
	float radius = length(p);
	float angle = atan(p.x, p.y);
	albedo = vec3(0.75, 0.74, 0.7);
	float tick = abs(fract(angle / TAU * 12.0 + 0.5) - 0.5) / 12.0 * TAU * radius;
	if (radius > 0.72 && radius < 0.88 && tick < 0.035) { albedo = vec3(0.03); }
	if (radius > 0.93) { albedo = vec3(0.35, 0.25, 0.08); }
	float hour = hours / 12.0 * TAU;
	float minute = fract(hours) * TAU;
	vec2 hour_hand = vec2(sin(hour), cos(hour));
	vec2 minute_hand = vec2(sin(minute), cos(minute));
	float along = dot(p, hour_hand);
	if (along > -0.1 && along < 0.5 && length(p - hour_hand * along) < 0.05) { albedo = vec3(0.03); }
	along = dot(p, minute_hand);
	if (along > -0.12 && along < 0.78 && length(p - minute_hand * along) < 0.035) { albedo = vec3(0.03); }
}

void fragment() {
#ifdef DOORWAYS
	if (in_doorway(world_position)) {
		discard;
	}
#endif
	vec2 size = opening.xy;
	int code = int(opening.z + 0.5);
	int kind = code & 15;
	int traits = code >> 4;
	int frame_index = int(COLOR.a * 7.0 + 0.5);
	float seed = opening.w;
	vec3 normal = unit_normal(world_normal);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), normal));
	vec3 upward = cross(normal, right);
	vec3 ray = normalize(world_position - CAMERA_POSITION_WORLD);
	vec3 local = vec3(dot(ray, right), dot(ray, upward), max(-dot(ray, normal), 0.05));
	vec2 pixel = max(fwidth(UV), vec2(0.0005));
	float soft = max(pixel.x, pixel.y);

	bool arched = kind == ARCHED || kind == LOUVER;
	if (arched && inside_arch(UV, size) < 0.0) {
		discard;
	}
	if (kind == CLOCK && length(UV - size * 0.5) > size.x * 0.5) {
		discard;
	}

	float depth = 0.12;
	if (kind == DOOR || kind == SHOP) { depth = 0.16; }
	if (arched) { depth = 0.28; }
	if (kind == SKYLIGHT || kind == SOLAR || kind == CLOCK) { depth = 0.0; }

	vec2 hit = UV + local.xy / local.z * depth;
	vec3 wall = linear_color(COLOR.rgb);
	vec3 albedo = wall * 0.85;
	vec3 emission = vec3(0.0);
	float roughness = 0.9;
	float metallic = 0.0;
	float occlusion = 1.0;
	float specular = 0.5;

	float margin = arched ? inside_arch(hit, size) : inside_box(hit, vec2(0.0), size);
	if (depth > 0.0 && margin < 0.0) {
		// Laibung: Seite, Sturz oder Fensterbank.
		vec2 outside = max(-hit, hit - size);
		if (outside.x > outside.y) {
			normal = hit.x < 0.0 ? right : -right;
		} else {
			normal = hit.y < 0.0 ? upward : -upward;
		}
		occlusion = 0.75;
	} else {
		float glass = 0.0;
		float pane = 0.0;
		albedo = FRAMES[frame_index];
		roughness = 0.4;
		occlusion = mix(0.55, 1.0, smoothstep(0.0, 0.25, size.y - hit.y));

		if (kind == WINDOW) {
			glass = window_sash(hit, size, (traits & NARROW_SASH) != 0 ? 0.62 : 1.25, 0.1, (traits & MUNTINS) != 0, soft, albedo, pane);
			// Rollladen, teils heruntergelassen.
			float mood = hash(seed * 13.0);
			float shutter = mood < 0.05 ? 1.0 : (mood < 0.3 ? hash(seed * 5.0) * 0.45 : 0.0);
			if ((traits & ROLLER) != 0 && hit.y > size.y * (1.0 - shutter)) {
				float slat = fract(hit.y / 0.052);
				float visible = 1.0 - smoothstep(0.01, 0.04, pixel.y);
				albedo = frame_index == 2 || frame_index == 6 ? vec3(0.2, 0.205, 0.21) : vec3(0.5, 0.49, 0.45);
				albedo *= mix(0.92, 0.6 + 0.4 * smoothstep(0.0, 0.3, slat), visible);
				normal = normalize(normal + upward * (slat - 0.5) * 0.5 * visible);
				roughness = 0.5;
				glass = 0.0;
			}
		} else if (kind == SHOP) {
			albedo = FRAMES[2];
			glass = window_sash(hit, size, 1.2, 0.07, false, soft, albedo, pane);
		} else if (kind == SKYLIGHT) {
			albedo = vec3(0.06, 0.062, 0.065);
			glass = window_sash(hit, size, 9.0, 0.09, false, soft, albedo, pane);
		} else if (kind == ARCHED) {
			float edge = inside_arch(hit, size);
			albedo = vec3(0.4, 0.37, 0.32);
			glass = smoothstep(-soft, soft, edge - 0.08);
			vec2 lead = abs(fract(hit / vec2(0.28, 0.4)) - 0.5) * vec2(0.28, 0.4);
			float bars = smoothstep(0.125, 0.135, lead.x) + smoothstep(0.185, 0.195, lead.y);
			glass *= 1.0 - clamp(bars, 0.0, 1.0) * (1.0 - smoothstep(0.02, 0.08, soft)) * 0.8;
		} else if (kind == DOOR) {
			vec2 leaf = vec2(size.x > 1.3 ? size.x - 0.5 : size.x, min(size.y, 2.12));
			vec3 paint = door_color(frame_index, hash(seed * 3.0));
			albedo = paint;
			if (hit.x > leaf.x || hit.y > leaf.y) {
				// Seitenteil oder Oberlicht.
				vec2 low = hit.y > leaf.y ? vec2(0.06, leaf.y + 0.05) : vec2(leaf.x + 0.05, 0.08);
				glass = smoothstep(-soft, soft, inside_box(hit, low, size - 0.07));
			} else {
				albedo = door_leaf(hit, leaf, traits & 3, paint, soft, glass);
				vec2 handle = abs(hit - vec2(leaf.x - 0.1, 1.05));
				bool is_bar = (traits & 3) == 1;
				if (handle.x < 0.014 && handle.y < (is_bar ? 0.6 : 0.11)) {
					albedo = vec3(0.6);
					metallic = 0.9;
					roughness = 0.3;
					glass = 0.0;
				}
			}
			if (hit.y < 0.05) { albedo = vec3(0.2); glass = 0.0; }
		} else if (kind == GARAGE_DOOR || kind == GATE) {
			// Merkmal 0: Bretter, 1: waagerechte Sicken, 2: senkrechte Sicken.
			float joint = traits == 1 ? abs(fract(hit.y / 0.5) - 0.5) : abs(fract(hit.x / (traits == 0 ? 0.16 : 0.1)) - 0.5);
			float width = traits == 1 ? 0.475 : 0.42;
			float detail = 1.0 - smoothstep(0.02, 0.1, soft);
			albedo *= 1.0 - 0.55 * smoothstep(width, 0.5, joint) * detail;
			if (traits == 0) {
				albedo *= mix(1.0, 0.8 + 0.4 * hash(floor(hit.x / 0.16) + seed), detail);
				// Zwei Flügel mit Querriegeln.
				float brace = min(abs(hit.y - size.y * 0.18), abs(hit.y - size.y * 0.8));
				albedo *= 1.0 - 0.35 * seam(brace - 0.07, 0.008, soft);
				albedo *= 1.0 - 0.7 * seam(hit.x - size.x * 0.5, 0.01, soft);
			}
			roughness = 0.6;
		} else if (kind == LOUVER) {
			float slat = fract(hit.y / 0.14);
			albedo = mix(vec3(0.02), vec3(0.14, 0.1, 0.07), smoothstep(0.25, 0.45, slat));
			roughness = 0.85;
		} else if (kind == SOLAR) {
			vec2 module = fract(hit / vec2(1.06, 1.72)) * vec2(1.06, 1.72);
			float rim = inside_box(module, vec2(0.0), vec2(1.06, 1.72));
			vec2 cells = abs(fract(module / vec2(0.175, 0.17)) - 0.5);
			float lines = smoothstep(0.47, 0.49, max(cells.x, cells.y)) * (1.0 - smoothstep(0.004, 0.02, soft));
			albedo = mix(vec3(0.008, 0.012, 0.028), vec3(0.05, 0.055, 0.07), lines);
			albedo = mix(vec3(0.1), albedo, smoothstep(0.0, 0.03 + soft, rim));
			roughness = 0.12;
			occlusion = 1.0;
		} else if (kind == CLOCK) {
			clock_face(hit, size, town_lights.z, albedo);
			roughness = 0.6;
			occlusion = 1.0;
		}

		if (glass > 0.001) {
			vec3 behind;
			vec3 glow;
			// Läden bleiben abends länger hell, Kirchenfenster schimmern nur.
			float share = town_lights.y;
			if (kind == ARCHED) {
				vec2 lead = floor(hit / vec2(0.28, 0.4));
				behind = vec3(0.02) * (0.8 + 0.8 * vec3(hash(lead.x + seed), hash(lead.y + 5.0), hash(lead.y * 3.0 + lead.x)));
				glow = behind * 9.0;
				share *= 0.4;
				roughness = mix(roughness, 0.18, glass);
			} else {
				share = kind == SHOP ? min(share * 1.8, 1.0) : share;
				if (kind == SHOP && traits > 0) {
					look_into_shop(vec3(hit, 0.0), local, size, seed, soft, behind, glow);
				} else {
					look_inside(vec3(hit, 0.0), local, size, seed, kind == WINDOW, behind, glow);
				}
				roughness = mix(roughness, 0.03, glass);
				specular = mix(specular, 0.62, glass);
				// Jede Scheibe steht etwas anders im Rahmen, das zerlegt die Spiegelung.
				vec2 tilt = vec2(hash(seed * 7.0 + pane), hash(seed * 11.0 + pane)) - 0.5;
				tilt = tilt * 0.022 + 0.004 * sin(hit.yx * vec2(2.1, 2.9) + seed * 40.0);
				normal = normalize(normal + (right * tilt.x + upward * tilt.y) * glass);
			}
			albedo = mix(albedo, behind, glass);
			float lit = smoothstep(0.0, 0.02, share - hash(seed * 41.0));
			float tone = hash(seed * 53.0);
			vec3 lamp = tone < 0.7 ? vec3(1.0, 0.66, 0.34) : (tone < 0.92 ? vec3(1.0, 0.83, 0.62) : vec3(0.45, 0.6, 1.0));
			emission = lamp * glow * lit * glass * mix(0.55, 1.2, hash(seed * 67.0));
		}
	}
	if (normal.y > 0.2) {
		float cover = snow_cover(normal.y + 0.1, hash(floor(UV.x * 3.0) + opening.w), ground_weather.z);
		lay_snow(albedo, roughness, metallic, cover);
		emission *= 1.0 - cover;
	}
	ALBEDO = albedo * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	EMISSION = emission;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	AO = occlusion;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
