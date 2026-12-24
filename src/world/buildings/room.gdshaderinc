// Zimmer hinter einer Fensterscheibe, ohne Geometrie: Der Blickstrahl trifft einen gedachten
// Raum, davor hängen Gardinen und stehen Pflanzen auf der Fensterbank.

float hash(float value) {
	return fract(sin(value * 91.345 + 3.7) * 47453.5453);
}

// Raumfarbe am Ende des Strahls. "daylight" fällt durchs Fenster ein, "lamplight" von der Decke.
vec3 room_surface(vec3 from, vec3 dir, vec2 size, float seed, out float daylight, out float lamplight) {
	float wide = mix(0.4, 1.4, hash(seed * 17.0));
	float deep = mix(2.6, 4.4, hash(seed * 19.0));
	vec3 low = vec3(-wide, size.y > 1.9 ? -0.05 : -0.9, 0.0);
	vec3 high = vec3(size.x + wide, size.y + 0.25, deep);
	vec3 safe = mix(vec3(-1e-4), vec3(1e-4), step(0.0, dir)) + dir;
	vec3 t = (mix(low, high, step(0.0, safe)) - from) / safe;
	float reach = min(t.x, min(t.y, t.z));
	vec3 at = from + safe * reach;

	float tone = hash(seed * 23.0);
	vec3 color = tone < 0.5 ? vec3(0.62, 0.59, 0.53) : (tone < 0.75 ? vec3(0.6, 0.5, 0.34) : vec3(0.42, 0.5, 0.5));
	if (reach == t.y) {
		color = safe.y > 0.0 ? vec3(0.7) : vec3(0.22, 0.13, 0.075);
	} else if (reach == t.z) {
		// Rückwand mit Türöffnung, Schrank oder Bild.
		vec2 wall = vec2(at.x - low.x, at.y - low.y);
		float width = high.x - low.x;
		float door = width * mix(0.1, 0.55, hash(seed * 31.0));
		if (wall.x > door && wall.x < door + 0.85 && wall.y < 2.0) {
			color = hash(seed * 37.0) < 0.5 ? vec3(0.03) : vec3(0.35, 0.24, 0.14);
		}
		float shelf = width * mix(0.55, 0.8, hash(seed * 43.0));
		if (wall.x > shelf && wall.x < shelf + 1.1 && wall.y < 1.9) {
			float board = fract(wall.y / 0.36);
			color = board < 0.1 ? vec3(0.3, 0.18, 0.09)
				: mix(vec3(0.12), vec3(0.5, 0.3, 0.2), hash(floor(wall.x / 0.07) + floor(wall.y / 0.36) * 7.0));
		}
	}
	vec3 lamp = vec3(size.x * 0.5, high.y - 0.4, deep * 0.45);
	float away = length(at - lamp);
	lamplight = 0.16 + 0.85 / (0.7 + away * away);
	daylight = 0.012 + 0.1 / (1.0 + 0.8 * at.z * at.z);
	return color;
}

// Zimmerpflanze im Topf, der Fuß steht bei null. Liefert ihre Farbe und 1 innerhalb der Pflanze.
float sill_plant(vec2 p, float seed, out vec3 color) {
	float kind = hash(seed * 1.3);
	float height = p.y - 0.09;
	color = mix(vec3(0.012, 0.034, 0.008), vec3(0.03, 0.06, 0.014), hash(seed * 5.0));
	if (abs(p.x) < 0.05 + 0.015 * p.y / 0.1 && p.y < 0.1) {
		float glaze = hash(seed * 7.0);
		color = glaze < 0.4 ? vec3(0.3, 0.29, 0.27) : (glaze < 0.75 ? vec3(0.2, 0.08, 0.04) : vec3(0.05));
		return 1.0;
	}
	if (height < 0.0) {
		return 0.0;
	}
	float inside = 0.0;
	if (kind < 0.42) {
		// Buschig, aus vielen Blattbüscheln.
		for (int tuft = 0; tuft < 8; tuft++) {
			float n = float(tuft);
			vec2 at = vec2((hash(seed + n * 1.7) - 0.5) * 0.2, 0.03 + hash(seed + n * 2.3) * 0.2);
			vec2 off = (p - vec2(0.0, 0.09) - at) * vec2(1.0, 1.4 - 0.7 * hash(seed + n));
			inside = max(inside, step(length(off), 0.026 + 0.024 * hash(seed + n * 3.1)));
		}
		inside = max(inside, step(abs(p.x), 0.006) * step(height, 0.1));
	} else if (kind < 0.75) {
		// Lange Blätter, die sich nach außen neigen.
		for (int blade = 0; blade < 9; blade++) {
			float lean = float(blade) / 4.0 - 1.0 + (hash(seed + float(blade)) - 0.5) * 0.2;
			float reach = 0.3 - 0.13 * lean * lean + 0.06 * hash(seed * 3.0 + float(blade));
			float along = height / reach;
			if (along < 1.0) {
				float bend = lean * (0.012 + 0.17 * pow(along, 1.7));
				inside = max(inside, step(abs(p.x - bend), 0.012 * sqrt(1.0 - along)));
			}
		}
	} else {
		// Orchidee: zwei breite Blätter und ein geneigter Stiel mit Blüten.
		vec2 low = vec2(abs(p.x) - 0.055, height - 0.018 - 0.3 * abs(p.x));
		inside = step(length(low / vec2(0.06, 0.014)), 1.0);
		float along = height / 0.36;
		float sway = hash(seed * 9.0) < 0.5 ? 1.0 : -1.0;
		inside = max(inside, step(abs(p.x - sway * 0.11 * along * along), 0.003) * step(along, 1.0));
		for (int bloom = 0; bloom < 5; bloom++) {
			float t = 0.52 + float(bloom) * 0.12;
			vec2 at = vec2(sway * 0.11 * t * t + (bloom % 2 == 0 ? 0.016 : -0.016), t * 0.36);
			vec2 off = vec2(p.x, height) - at;
			if (length(off) < 0.017 + 0.007 * cos(atan(off.y, off.x) * 5.0)) {
				inside = 1.0;
				color = hash(seed * 11.0) < 0.5 ? vec3(0.42, 0.4, 0.4) : vec3(0.3, 0.05, 0.17);
			}
		}
	}
	return inside;
}

// Bunte Ware auf Regalbrettern. "at" in Metern, "blur" ist die Größe eines Bildpunkts.
vec3 shelf_goods(vec2 at, float seed, float blur) {
	const float BOARD = 0.42;
	float row = floor(at.y / BOARD);
	float up = at.y - row * BOARD;
	float wide = mix(0.1, 0.26, hash(seed + row * 3.1));
	float number = floor(at.x / wide);
	float pick = hash(number * 1.7 + row * 5.3 + seed);
	float tall = mix(0.17, 0.35, hash(number * 2.9 + row + seed));
	vec3 color = mix(vec3(0.55), 0.5 + 0.5 * cos(TAU * (vec3(0.0, 0.33, 0.67) + pick)), 0.6);
	color *= mix(0.3, 0.85, hash(pick * 9.0));
	bool is_gap = up > tall + 0.03 || abs(fract(at.x / wide) - 0.5) > 0.46;
	color = up < 0.03 ? vec3(0.42, 0.4, 0.36) : (is_gap ? vec3(0.06) : color);
	return mix(color, vec3(0.26, 0.25, 0.23), smoothstep(0.05, 0.2, blur));
}

// Verkaufsraum: Regale an den Wänden, Leuchtfelder an der Decke, vorn die Auslage und Plakate.
void look_into_shop(vec3 p, vec3 dir, vec2 size, float seed, float blur, out vec3 day, out vec3 night) {
	const float DEEP = 5.5;
	bool is_door = size.y > 2.2;
	vec3 low = vec3(-2.2, is_door ? -0.02 : -0.4, 0.0);
	vec3 high = vec3(size.x + 2.2, low.y + 2.9, DEEP);
	vec3 safe = mix(vec3(-1e-4), vec3(1e-4), step(0.0, dir)) + dir;
	vec3 t = (mix(low, high, step(0.0, safe)) - p) / safe;
	float reach = min(t.x, min(t.y, t.z));
	vec3 at = p + safe * reach;
	vec3 color;
	float lamp = 0.0;
	if (reach == t.y) {
		vec2 tile = abs(fract(at.xz / vec2(1.8, 1.5)) - 0.5);
		lamp = safe.y > 0.0 && tile.x < 0.33 && tile.y < 0.1 ? 1.0 : 0.0;
		color = safe.y > 0.0 ? vec3(0.62) : vec3(0.32, 0.3, 0.27);
	} else {
		vec2 wall = vec2(reach == t.x ? at.z : at.x, at.y - low.y);
		vec3 accent = 0.45 + 0.35 * cos(TAU * (vec3(0.0, 0.3, 0.6) + hash(seed * 23.0)));
		color = wall.y > 2.15 ? accent : shelf_goods(wall, seed, blur * 2.0);
	}
	float away = 1.0 - 0.5 * at.z / DEEP;
	day = color * (0.05 + 0.1 / (1.0 + at.z * at.z)) + vec3(lamp * 0.5);
	night = color * 0.75 * away + vec3(lamp * 1.6);
	// Auslage gleich hinter der Scheibe, davor ein Plakat.
	vec2 near = p.xy + dir.xy / dir.z * 0.35;
	float shown = hash(seed * 61.0);
	if (!is_door && shown < 0.75 && near.y > 0.0) {
		float wide = mix(0.16, 0.34, hash(seed * 7.0));
		float number = floor(near.x / wide);
		float tall = 0.1 + 0.42 * hash(number * 1.9 + seed * 3.0);
		float side = abs(fract(near.x / wide) - 0.5);
		if (near.y < 0.07 || (near.y < tall && side < 0.34)) {
			vec3 ware = 0.5 + 0.5 * cos(TAU * (vec3(0.0, 0.33, 0.67) + hash(number * 5.1 + seed)));
			ware = near.y < 0.07 ? vec3(0.5, 0.47, 0.42) : mix(vec3(0.5), ware, 0.5) * mix(0.4, 0.9, hash(number + seed * 13.0));
			day = ware * 0.24;
			night = ware * 0.6;
		}
	}
	float slot = floor(p.x / 0.8);
	vec2 sheet = vec2(p.x - slot * 0.8 - 0.16, p.y - (is_door ? 1.15 : 0.75) - 0.35 * hash(slot + seed * 31.0));
	if (hash(slot * 3.0 + seed * 83.0) < 0.3 && sheet.x > 0.0 && sheet.x < 0.42 && sheet.y > 0.0 && sheet.y < 0.59) {
		vec3 paper = 0.55 + 0.4 * cos(TAU * (vec3(0.0, 0.25, 0.55) + hash(slot + seed * 19.0)));
		bool is_text = sheet.y < 0.26 && fract(sheet.y / 0.055) < 0.45 && sheet.x > 0.05 && sheet.x < 0.36;
		paper = sheet.y > 0.42 && sheet.y < 0.53 && sheet.x > 0.05 && sheet.x < 0.37 ? vec3(0.85) : paper;
		day = (is_text ? vec3(0.1) : paper) * 0.55;
		night = paper * 0.25;
	}
}

// Farbe bei Tag und Leuchten bei eingeschalteter Lampe. "p" liegt auf der Scheibe, z zeigt hinein.
void look_inside(vec3 p, vec3 dir, vec2 size, float seed, bool is_home, out vec3 day, out vec3 night) {
	float daylight;
	float lamplight;
	vec3 color = room_surface(p, dir, size, seed, daylight, lamplight);
	day = color * daylight;
	night = color * lamplight * 0.55;
	if (!is_home) {
		return;
	}
	vec2 near = p.xy + dir.xy / dir.z * 0.12;
	// Pflanzen und Zierrat auf der Fensterbank.
	if (hash(seed * 61.0) < 0.35 && size.y < 1.9) {
		float place = near.x / 0.36;
		float number = floor(place);
		if (hash(number * 3.0 + seed * 71.0) > 0.45 && near.y > 0.0 && near.y < 0.48) {
			vec3 color_of_plant;
			float inside = sill_plant(vec2((fract(place) - 0.5) * 0.36, near.y), number + seed * 97.0, color_of_plant);
			day = mix(day, color_of_plant, inside);
			night *= mix(1.0, 0.14, inside);
		}
	}
	// Stores vor dem ganzen Fenster, seitliche Vorhänge oder halbe Scheibengardinen.
	float drape = hash(seed * 29.0);
	float side = abs(near.x / size.x - 0.5) * 2.0;
	float folds = 0.78 + 0.22 * sin(near.x * 55.0 + sin(near.x * 17.0) * 2.0);
	float cloth = drape < 0.3 ? smoothstep(0.62, 0.68, side) : (drape < 0.55 ? 0.7 : 0.0);
	if (drape > 0.55 && drape < 0.7) {
		cloth = step(near.y, size.y * 0.45) * 0.75;
	}
	vec3 fabric = drape < 0.12 ? vec3(0.2, 0.13, 0.08) : vec3(0.3, 0.29, 0.27);
	day = mix(day, fabric * folds, cloth);
	night = mix(night, fabric * folds * 0.95, cloth);
}
