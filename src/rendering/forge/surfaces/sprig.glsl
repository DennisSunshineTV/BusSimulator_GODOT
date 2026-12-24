#[compute]
#version 450
// Freigestelltes Pflanzenbild. Die Teile planen SprigPlan und HerbPlan, hier werden sie gezeichnet.
// values[0], values[1]: dunkles und helles Laub, values[2]: Rinde, values[3]: Blüten,
// values[4]: vertrocknete Teile
#include "../noise.glslinc"
#include "../surface.glslinc"

const int TWIG = 0;
const int OVAL = 1;
const int LOBED = 2;
const int SERRATED = 3;
const int HEART = 4;
const int NEEDLES = 5;
const int BLOSSOM = 6;
const int SCALES = 7;
const int BLADE = 8;
const int PINNA = 9;

struct Part {
	vec4 axis;    // Fuß und Spitze in Metern
	vec4 form;    // halbe Breite, Höhe über der Kachel, Art, Zufallswert
	vec4 look;    // Neigung längs und quer, Helligkeit, Mischung dunkel/hell (2 = trocken)
};
// Abweichend: BLADE hat in look.xy Bogen und halbe Breite, BLOSSOM Blütenblätter und Mitte.

layout(set = 0, binding = 4, std430) restrict readonly buffer Parts { Part parts[]; };

// Halbe Blattbreite von Stiel (0) bis Spitze (1), als Anteil der größten Breite.
float outline(int kind, float t) {
	if (kind == LOBED) {
		float body = pow(max(sin(PI * pow(t, 1.3)), 0.0), 0.75);
		return body * (0.8 + 0.2 * cos(TAU * 3.4 * t + 0.9));
	}
	if (kind == SERRATED) {
		float body = t < 0.28 ? sqrt(t / 0.28) : pow(1.0 - (t - 0.28) / 0.72, 0.85);
		return body * (1.0 - 0.13 * fract(t * 11.0));
	}
	if (kind == HEART) {
		return t < 0.27 ? pow(t / 0.27, 0.4) : pow(1.0 - (t - 0.27) / 0.73, 0.62);
	}
	return pow(4.0 * t * (1.0 - t), 0.72) * mix(1.1, 0.86, t);
}

// Zufallswert der getroffenen Nadel, -1 zwischen den Nadeln.
float needle_at(float along, float across, float len, float reach, int part) {
	const float SPACING = 0.0042;
	for (int row = 0; row < 2; row++) {
		float base = along - abs(across) * 0.68 + float(row) * SPACING * 0.5;
		float number = floor(base / SPACING);
		float pick = rnd(ivec2(int(number), (across > 0.0 ? 1 : 0) + row * 2), uint(part) + 77u);
		float size = reach * mix(0.68, 1.0, pick) * mix(0.55, 1.0, smoothstep(len, len - reach * 1.4, base));
		float off = abs(base / SPACING - number - 0.5 + (pick - 0.5) * 0.4) * SPACING;
		float width = 0.00125 * (1.0 - 0.6 * abs(across) / size);
		if (number >= 0.0 && base < len && abs(across) < size && off < width) {
			return pick;
		}
	}
	return -1.0;
}

void surface(vec2 uv, inout Surface s) {
	vec2 p = uv * settings.tile;
	float top = -1.0;
	int hit = -1;
	vec4 found = vec4(0.0);
	for (int i = 0; i < parts.length(); i++) {
		vec4 axis = parts[i].axis;
		vec4 form = parts[i].form;
		vec2 span = axis.zw - axis.xy;
		float len = length(span);
		vec2 heading = span / len;
		vec2 local = p - axis.xy;
		float along = dot(local, heading);
		float across = dot(local, vec2(-heading.y, heading.x));
		float reach = form.x;
		if (abs(across) > reach || along < -reach || along > len + reach) {
			continue;
		}
		int kind = int(form.z + 0.5);
		float t = along / len;
		float height = form.y;
		float extra = 0.0;
		if (kind == TWIG || kind == SCALES) {
			float radius = reach;
			if (kind == SCALES) {
				radius *= 0.72 + 0.28 * abs(sin(along * PI / 0.005));
			}
			float away = length(vec2(along - clamp(along, 0.0, len), across));
			if (away > radius) {
				continue;
			}
			height += sqrt(radius * radius - away * away) * 0.8;
			extra = across / radius;
		} else if (kind == NEEDLES) {
			extra = needle_at(along, across, len, reach, i);
			if (extra < 0.0) {
				continue;
			}
			height += extra * 0.004 - abs(across) * 0.15;
		} else if (kind == BLOSSOM) {
			float away = length(local);
			float petals = parts[i].look.x > 0.5 ? parts[i].look.x : 5.0;
			if (away > reach * (0.74 + 0.26 * cos(petals * atan(local.y, local.x) + form.w * TAU))) {
				continue;
			}
			extra = away / reach;
			height += 0.3 * away;
		} else if (kind == BLADE) {
			if (t <= 0.0 || t >= 1.0) {
				continue;
			}
			float width = parts[i].look.y * pow(1.0 - t, 0.55) * mix(0.75, 1.0, smoothstep(0.0, 0.3, t));
			float off = across - parts[i].look.x * 4.0 * t * (1.0 - t);
			if (abs(off) > width) {
				continue;
			}
			extra = off / max(width, 0.0001);
			// Zur Rinne gefaltet, zur Spitze hin nach vorn geneigt.
			height += 0.5 * abs(off) + 0.03 * t;
		} else if (kind == PINNA) {
			if (t <= 0.0 || t >= 1.0) {
				continue;
			}
			float width = reach * pow(1.0 - t, 0.75) * (0.55 + 0.45 * abs(sin(along * PI / 0.0075)));
			if (abs(across) > width) {
				continue;
			}
			extra = across / max(width, 0.0001);
			height += parts[i].look.y * across + 0.25 * abs(across);
		} else {
			if (t <= 0.0 || t >= 1.0) {
				continue;
			}
			float width = reach * outline(kind, t);
			if (abs(across) > width) {
				continue;
			}
			extra = across / max(width, 0.0001);
			// Blattspreite: an der Mittelrippe gefaltet, zur Spitze hin gebogen.
			height += parts[i].look.x * (along - len * 0.4) + parts[i].look.y * across
				+ 0.32 * abs(across) - 0.35 * (t - 0.4) * (t - 0.4) * len;
		}
		if (height > top) {
			top = height;
			hit = i;
			found = vec4(along, across, t, extra);
		}
	}
	s.alpha = 0.0;
	s.height = -0.015;
	s.albedo = settings.values[0].rgb;
	if (hit < 0) {
		return;
	}
	vec4 look = parts[hit].look;
	int kind = int(parts[hit].form.z + 0.5);
	uint salt = uint(hit) + 1000u;
	s.alpha = 1.0;
	s.height = top;
	s.roughness = 0.62;
	vec3 leaf = look.w > 1.5 ? settings.values[4].rgb : mix(settings.values[0].rgb, settings.values[1].rgb, look.w);
	leaf *= look.z;
	float mottle = fbm(uv, ivec2(90), 3, 0.6, 31u);
	if (kind == TWIG) {
		s.albedo = settings.values[2].rgb * look.z * (1.0 + 0.3 * mottle);
		s.roughness = 0.85;
		s.metallic = 1.0;    // in Laubtexturen: 1 = Holz, lässt kein Licht durch
	} else if (kind == NEEDLES) {
		s.albedo = leaf * mix(0.7, 1.3, found.w) * mix(0.85, 1.12, smoothstep(0.0, 1.0, found.z));
	} else if (kind == SCALES) {
		s.albedo = leaf * (1.0 + 0.25 * mottle) * mix(1.1, 0.8, abs(found.w));
	} else if (kind == BLOSSOM) {
		float middle = look.x > 0.5 ? look.y : 0.2;
		vec3 petal = settings.values[3].rgb * look.z * mix(0.8, 1.05, found.w);
		s.albedo = mix(vec3(0.62, 0.45, 0.08), petal, smoothstep(middle - 0.05, middle + 0.05, found.w));
		s.metallic = 0.5;    // Blüten behalten ihre eigene Farbe
	} else if (kind == BLADE) {
		// Unten bleicher, an der Rinne dunkler, längs fein gestreift.
		float ribs = 0.5 + 0.5 * cos(found.w * 9.0);
		s.albedo = leaf * mix(0.86, 1.1, abs(found.w)) * mix(0.94, 1.05, ribs) * mix(0.82, 1.1, smoothstep(0.0, 0.5, found.z));
		s.roughness = 0.58;
	} else if (kind == PINNA) {
		float rib = 1.0 - smoothstep(0.0003, 0.0011, abs(found.y));
		s.albedo = leaf * (1.0 + 0.12 * mottle) * mix(1.0, 1.3, rib) * mix(1.05, 0.88, abs(found.w));
	} else {
		float rib = 1.0 - smoothstep(0.0004, 0.0014, abs(found.y));
		float veins = abs(fract(found.z * 6.5 - abs(found.w) * 0.9) - 0.5) * 2.0;
		s.albedo = leaf * (1.0 + 0.14 * mottle) * mix(1.0, 1.35, rib) * mix(0.94, 1.1, smoothstep(0.75, 1.0, veins));
		// Blattränder bräunen leicht nach.
		s.albedo *= mix(1.0, 0.86, smoothstep(0.75, 1.0, abs(found.w)));
	}
}
