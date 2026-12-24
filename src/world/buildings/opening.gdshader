shader_type spatial;
// Fenster, Türen, Tore und Dachaufbauten auf ebenen Rechtecken. Laibung und Innenraum
// entstehen durch Strahlverfolgung in die Öffnung, ohne zusätzliche Geometrie.
// UV: Meter ab linker unterer Ecke. COLOR: Wandfarbe (sRGB), a = Rahmenart.
// CUSTOM0: Breite, Höhe, Art (BuildingModel.Opening), Zufallswert.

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

#include "res://src/rendering/weather/surface.gdshaderinc"
// Helligkeit der Laternen, Anteil beleuchteter Räume, Uhrzeit in Stunden.
global uniform vec4 town_lights;

varying vec3 world_position;
varying vec3 world_normal;
varying flat vec4 opening;

float hash(float value) {
	return fract(sin(value * 91.345 + 3.7) * 47453.5453);
}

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

vec3 door_color(float seed) {
	if (seed < 0.3) { return vec3(0.62, 0.62, 0.6); }
	if (seed < 0.55) { return vec3(0.055, 0.06, 0.065); }
	if (seed < 0.75) { return vec3(0.12, 0.06, 0.03); }
	if (seed < 0.88) { return vec3(0.03, 0.07, 0.05); }
	return vec3(0.2, 0.035, 0.03);
}

void fragment() {
	vec2 size = opening.xy;
	int kind = int(opening.z + 0.5);
	float seed = opening.w;
	vec3 normal = normalize(world_normal);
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
	vec3 wall = pow(COLOR.rgb, vec3(2.2));
	vec3 albedo = wall * 0.85;
	vec3 emission = vec3(0.0);
	float roughness = 0.9;
	float metallic = 0.0;
	float occlusion = 1.0;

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
		float frame_width = 0.065;
		vec3 frame = vec3(0.68, 0.68, 0.66);
		if (COLOR.a > 0.25) { frame = vec3(0.11, 0.055, 0.03); }
		if (COLOR.a > 0.75) { frame = vec3(0.045, 0.048, 0.052); }
		albedo = frame;
		roughness = 0.4;
		occlusion = mix(0.55, 1.0, smoothstep(0.0, 0.25, size.y - hit.y));

		if (kind == WINDOW || kind == SHOP || kind == SKYLIGHT) {
			float pane = kind == SHOP ? 1.2 : 1.25;
			float panes = kind == SKYLIGHT ? 1.0 : max(1.0, floor(size.x / pane + 0.55));
			vec2 cell = vec2(size.x / panes, size.y);
			vec2 within = vec2(mod(hit.x, cell.x), hit.y);
			if (kind == SKYLIGHT) { albedo = vec3(0.06, 0.062, 0.065); }
			if (kind == SHOP) { albedo = vec3(0.05, 0.053, 0.058); }
			glass = smoothstep(-soft, soft, inside_box(within, vec2(frame_width), cell - frame_width));
			// Rollladen, teils heruntergelassen.
			float shutter = 0.0;
			if (kind == WINDOW) {
				float mood = hash(seed * 13.0);
				shutter = mood < 0.05 ? 1.0 : (mood < 0.3 ? hash(seed * 5.0) * 0.45 : 0.0);
			}
			if (hit.y > size.y * (1.0 - shutter)) {
				float slat = fract(hit.y / 0.055);
				float visible = 1.0 - smoothstep(0.01, 0.04, pixel.y);
				albedo = vec3(0.5, 0.49, 0.46) * mix(1.0, 0.6 + 0.4 * smoothstep(0.0, 0.3, slat), visible);
				roughness = 0.55;
				glass = 0.0;
			}
		} else if (kind == ARCHED) {
			float edge = inside_arch(hit, size);
			albedo = vec3(0.4, 0.37, 0.32);
			glass = smoothstep(-soft, soft, edge - 0.08);
			vec2 lead = abs(fract(hit / vec2(0.28, 0.4)) - 0.5) * vec2(0.28, 0.4);
			float bars = smoothstep(0.125, 0.135, lead.x) + smoothstep(0.185, 0.195, lead.y);
			glass *= 1.0 - clamp(bars, 0.0, 1.0) * (1.0 - smoothstep(0.02, 0.08, soft)) * 0.8;
		} else if (kind == DOOR) {
			float leaf = size.x > 1.3 ? size.x - 0.5 : size.x;
			vec3 paint = door_color(hash(seed * 3.0));
			bool side_pane = hit.x > leaf;
			float edge = side_pane
				? inside_box(hit, vec2(leaf + 0.05, 0.08), size - 0.08)
				: inside_box(hit, vec2(leaf * 0.36, 0.95), vec2(leaf * 0.64, size.y - 0.25));
			albedo = paint;
			glass = smoothstep(-soft, soft, edge);
			float groove = inside_box(hit, vec2(0.06), vec2(leaf - 0.06, size.y - 0.06));
			albedo *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.012 + soft, abs(groove)));
			vec2 handle = abs(hit - vec2(leaf - 0.13, 1.05));
			if (handle.x < 0.012 && handle.y < 0.22) {
				albedo = vec3(0.6);
				metallic = 0.9;
				roughness = 0.3;
			}
		} else if (kind == GARAGE_DOOR || kind == GATE) {
			float tone = hash(seed * 7.0);
			albedo = tone < 0.5 ? vec3(0.6, 0.6, 0.58) : (tone < 0.75 ? vec3(0.16, 0.09, 0.05) : vec3(0.1, 0.11, 0.12));
			if (kind == GATE) {
				albedo = tone < 0.4 ? vec3(0.13, 0.08, 0.05) : (tone < 0.7 ? vec3(0.05, 0.1, 0.07) : vec3(0.3, 0.31, 0.32));
			}
			float board = kind == GATE && tone < 0.7 ? hit.x / 0.16 : hit.y / 0.5;
			float joint = abs(fract(board) - 0.5);
			float width = kind == GATE && tone < 0.7 ? 0.42 : 0.475;
			albedo *= 1.0 - 0.55 * smoothstep(width, 0.5, joint) * (1.0 - smoothstep(0.02, 0.1, soft));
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
			vec2 p = (hit - size * 0.5) / (size.x * 0.5);
			float radius = length(p);
			float angle = atan(p.x, p.y);
			albedo = vec3(0.75, 0.74, 0.7);
			float tick = abs(fract(angle / TAU * 12.0 + 0.5) - 0.5) / 12.0 * TAU * radius;
			if (radius > 0.72 && radius < 0.88 && tick < 0.035) { albedo = vec3(0.03); }
			if (radius > 0.93) { albedo = vec3(0.35, 0.25, 0.08); }
			float hour = town_lights.z / 12.0 * TAU;
			float minute = fract(town_lights.z) * TAU;
			vec2 hour_hand = vec2(sin(hour), cos(hour));
			vec2 minute_hand = vec2(sin(minute), cos(minute));
			float along = dot(p, hour_hand);
			if (along > -0.1 && along < 0.5 && length(p - hour_hand * along) < 0.05) { albedo = vec3(0.03); }
			along = dot(p, minute_hand);
			if (along > -0.12 && along < 0.78 && length(p - minute_hand * along) < 0.035) { albedo = vec3(0.03); }
			roughness = 0.6;
			occlusion = 1.0;
		}

		if (glass > 0.001) {
			// Raum hinter der Scheibe: Gardinen nah am Fenster, dahinter Dunkelheit.
			vec2 behind = UV + local.xy / local.z * (depth + 0.18);
			vec3 room = vec3(0.022, 0.021, 0.02);
			room *= mix(0.5, 1.5, smoothstep(0.0, size.y, size.y - behind.y));
			if (kind == WINDOW) {
				float drape = hash(seed * 29.0);
				float side = abs(behind.x / size.x - 0.5) * 2.0;
				float folds = 0.8 + 0.2 * sin(behind.x * 55.0 + sin(behind.x * 17.0) * 2.0);
				float cloth = drape < 0.4 ? smoothstep(0.62, 0.68, side) : (drape < 0.62 ? 0.75 : 0.0);
				if (drape > 0.62 && drape < 0.75) { cloth = step(behind.y, size.y * 0.45) * 0.8; }
				room = mix(room, vec3(0.26, 0.25, 0.23) * folds, cloth);
			} else if (kind == SHOP) {
				room = mix(room, vec3(0.1, 0.09, 0.08), smoothstep(0.55, 0.0, hash(floor(behind.x * 1.6) + seed)));
			} else if (kind == ARCHED) {
				room *= 0.8 + 0.8 * vec3(hash(floor(hit.x / 0.28) + seed), hash(floor(hit.y / 0.4) + 5.0), hash(floor(hit.y / 0.4) * 3.0 + floor(hit.x / 0.28)));
			}
			albedo = mix(albedo, room, glass);
			roughness = mix(roughness, kind == ARCHED ? 0.18 : 0.04, glass);
			// Läden bleiben abends länger hell, Kirchenfenster schimmern nur.
			float share = kind == SHOP ? min(town_lights.y * 1.8, 1.0) : (kind == ARCHED ? town_lights.y * 0.4 : town_lights.y);
			float lit = smoothstep(0.0, 0.02, share - hash(seed * 41.0));
			float tone = hash(seed * 53.0);
			vec3 lamp = tone < 0.7 ? vec3(1.0, 0.66, 0.34) : (tone < 0.92 ? vec3(1.0, 0.83, 0.62) : vec3(0.45, 0.6, 1.0));
			float level = mix(0.55, 1.25, hash(seed * 67.0)) * mix(0.75, 1.15, behind.y / size.y);
			emission = lamp * lit * glass * level * 1.4 * (0.05 + room * 0.95);
		}
	}
	if (normal.y > 0.2) {
		float cover = snow_cover(normal.y + 0.1, hash(floor(UV.x * 3.0) + opening.w), ground_weather.z);
		lay_snow(albedo, roughness, metallic, cover);
		emission *= 1.0 - cover;
	}
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	AO = occlusion;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
