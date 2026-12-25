shader_type sky;
render_mode use_half_res_pass, use_quarter_res_pass;
// Himmel mit Streulicht, räumlichen Wolken, Mond und Sternen.
// Viertelauflösung: Streulicht. Halbe Auflösung: Wolken. Volle Auflösung: Gestirne.

#include "scattering.gdshaderinc"

uniform vec3 sun_direction = vec3(0.0, 0.7, 0.7);
uniform vec3 moon_direction = vec3(0.0, 0.7, -0.7);
// Bestrahlungsstärke außerhalb der Atmosphäre.
uniform float sun_light = 12.0;
uniform float moon_light = 0.03;
uniform float turbidity = 1.6;
// Anteil der Dämmerung am Licht, 0 bis 1.
uniform float twilight = 0.0;
uniform vec3 air_glow = vec3(0.0016, 0.0021, 0.0035);
uniform mat3 star_frame;

uniform sampler3D cloud_shape : filter_linear, repeat_enable;
uniform sampler3D cloud_detail : filter_linear, repeat_enable;
uniform int cloud_steps = 32;
uniform float cloud_cover = 0.4;
uniform float cloud_depth = 0.4;
uniform vec2 cloud_drift;
// Licht an der Wolkendecke: Richtung, Farbe und Helligkeit der stärkeren Lichtquelle.
uniform vec3 cloud_light_direction = vec3(0.0, 0.7, 0.7);
uniform vec3 cloud_light = vec3(10.0);
uniform vec3 cloud_ambient = vec3(0.5);
uniform vec3 cloud_floor = vec3(0.2);

// Weißabgleich; Nebel und Boden sind schon abgeglichen.
uniform vec3 balance = vec3(1.0);
uniform vec3 ground_color = vec3(0.1);
uniform vec3 fog_color = vec3(0.5);
// Trübung je Meter und Höhe der Dunstschicht.
uniform float fog_density = 0.0001;
uniform float fog_height = 900.0;

const float CLOUD_BASE = 1300.0;
const float CLOUD_SPAN = 9500.0;
const float CLOUD_EXTINCTION = 0.032;
const float CLOUD_BEND_FROM = 9000.0;
const float CLOUD_BEND = 90000.0;

float cloud_thickness() {
	return mix(500.0, 1900.0, cloud_depth);
}

float shell(float cosine, float height) {
	float b = PLANET * cosine;
	float c = 2.0 * PLANET * height + height * height;
	return c / (b + sqrt(b * b + c));
}

// Seitliche Verschiebung des Musters in der Ferne, siehe CloudField.bend().
vec2 cloud_bend(vec2 heading, float away) {
	float beyond = max(away - CLOUD_BEND_FROM, 0.0);
	return vec2(-heading.y, heading.x) * beyond * beyond / CLOUD_BEND;
}

// Grundform der Wolken, ohne feine Ränder.
float cloud_body(vec3 p, float height) {
	float profile = smoothstep(0.0, 0.12, height) * (1.0 - smoothstep(mix(0.25, 0.75, cloud_cover), 1.0, height));
	return clamp((texture(cloud_shape, p / CLOUD_SPAN).r - 1.0 + cloud_cover * profile) / 0.3, 0.0, 1.0);
}

// Dichte, nachdem feines Rauschen die Grundform angefressen hat.
float cloud_density(float body, vec3 p, float height, float away) {
	// Was in der Ferne kleiner als ein Bildpunkt ist, würde dort nur flimmern.
	float finest = 0.18 * (1.0 - smoothstep(3000.0, 11000.0, away));
	float cells = texture(cloud_detail, p / 1900.0).r * 0.5 + texture(cloud_detail, p / 700.0 + 0.3).r * 0.32
		+ 0.5 * (0.18 - finest);
	if (finest > 0.0) {
		cells += texture(cloud_detail, p / 240.0 + 0.7).r * finest;
	}
	// Unten zerfasert, oben blumenkohlartig.
	float erosion = mix(1.0 - cells, cells, smoothstep(0.05, 0.3, height));
	erosion = smoothstep(0.15, 0.85, erosion);
	return clamp((body - erosion * 0.62 * (1.0 - body * 0.5)) * 2.2, 0.0, 1.0);
}

float interleaved(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// Wolken entlang des Sehstrahls: vormultiplizierte Farbe, Deckung.
vec4 clouds(vec3 view, vec3 air, float jitter, int steps) {
	if (view.y < 0.005 || cloud_cover < 0.02) {
		return vec4(0.0);
	}
	float thickness = cloud_thickness();
	float from = shell(view.y, CLOUD_BASE);
	float to = shell(view.y, CLOUD_BASE + thickness);
	to = min(to, from + thickness * 16.0);
	// Grobe Schritte im Leeren, feine überall dort, wo eine Wolke sein könnte.
	float coarse = (to - from) / float(steps) * 1.8;
	float fine = coarse * 0.3;
	float at = from + jitter * fine;
	float stride = coarse;
	float extinction = CLOUD_EXTINCTION * mix(0.35, 1.0, cloud_depth);
	float cosine = dot(view, cloud_light_direction);
	vec3 drift = vec3(cloud_drift.x, CLOUD_BASE, cloud_drift.y);
	float light_stride = thickness * 0.13;
	float through = 1.0;
	vec3 color = vec3(0.0);
	float weighted = 0.0;
	float total = 0.0;
	for (int i = 0; i < steps * 2 && at < to; i++) {
		// Die Erdkrümmung hebt die Schicht am Horizont an.
		float height = at * view.y + at * at / (2.0 * PLANET) - CLOUD_BASE;
		vec2 place = view.xz * at + cloud_bend(view.xz, at);
		vec3 p = vec3(place.x, height + CLOUD_BASE, place.y) - drift;
		float level = height / thickness;
		float body = cloud_body(p, level);
		if (body <= 0.0) {
			stride = min(stride * 1.35, coarse);
			at += stride;
			continue;
		}
		if (stride > fine * 1.5) {
			at -= stride * 0.75;
			stride = fine;
			continue;
		}
		stride = fine;
		float density = cloud_density(body, p, level, at);
		if (density <= 0.002) {
			at += stride;
			continue;
		}
		float shade = 0.0;
		for (int j = 1; j <= 4; j++) {
			vec3 q = p + cloud_light_direction * light_stride * float(j * j) * 0.4;
			shade += cloud_body(q, q.y / thickness) * light_stride * float(2 * j - 1) * 0.4;
		}
		shade *= extinction;
		// Drei Ordnungen der Vielfachstreuung nach Wrenninge.
		float direct = exp(-shade) * mix(henyey(cosine, 0.75), henyey(cosine, -0.15), 0.35)
			+ 0.55 * exp(-shade * 0.35) * mix(henyey(cosine, 0.4), henyey(cosine, -0.1), 0.4)
			+ 0.4 * exp(-shade * 0.09) * 0.0796;
		vec3 ambient = mix(cloud_floor, cloud_ambient, clamp(level * 1.1, 0.0, 1.0));
		vec3 glow = cloud_light * direct * 1.7 + ambient * mix(0.55, 1.0, level);
		float part = through * (1.0 - exp(-density * extinction * stride));
		color += glow * part;
		weighted += at * part;
		total += part;
		through *= exp(-density * extinction * stride);
		at += stride;
		if (through < 0.015) {
			through = 0.0;
			break;
		}
	}
	float cover = 1.0 - through;
	if (total > 0.0) {
		// Ferne Wolken verschwinden im Dunst.
		float haze = exp(-weighted / total / 42000.0);
		color = mix(air * cover, color, haze);
	}
	return vec4(color, cover);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec3 direction, float pixel) {
	vec3 d = star_frame * direction;
	vec3 side = abs(d);
	float face = 0.0;
	vec2 uv;
	if (side.x > side.y && side.x > side.z) {
		uv = d.yz / side.x;
		face = d.x > 0.0 ? 1.0 : 2.0;
	} else if (side.y > side.z) {
		uv = d.xz / side.y;
		face = d.y > 0.0 ? 3.0 : 4.0;
	} else {
		uv = d.xy / side.z;
		face = d.z > 0.0 ? 5.0 : 6.0;
	}
	const float GRID = 58.0;
	vec2 cell = floor(uv * GRID);
	vec3 result = vec3(0.0);
	float chance = hash31(vec3(cell, face * 17.0));
	if (chance < 0.4) {
		vec2 spot = (cell + 0.2 + 0.6 * vec2(hash31(vec3(cell, face * 31.0)), hash31(vec3(cell, face * 43.0)))) / GRID;
		float brightness = pow(hash31(vec3(cell, face * 59.0)), 9.0) * 1.1 + 0.03;
		float size = max(pixel * 0.9, 0.0007);
		float away = length(uv - spot) / size;
		float tone = hash31(vec3(cell, face * 71.0));
		result = mix(vec3(1.0, 0.82, 0.66), vec3(0.72, 0.84, 1.0), tone) * brightness * exp(-away * away) * 0.45;
	}
	// Milchstraße als schwaches Band.
	float band = exp(-pow(dot(d, normalize(vec3(0.46, 0.2, -0.86))) * 4.2, 2.0));
	float patchy = texture(cloud_shape, d * 0.9).r * texture(cloud_shape, d * 2.3 + 0.4).r;
	return result + vec3(0.011, 0.012, 0.016) * band * patchy;
}

void sky() {
	if (AT_QUARTER_RES_PASS) {
		vec4 day = scatter(EYEDIR, sun_direction, turbidity, 14);
		vec3 air = day.rgb * sun_light;
		// Am Dämmerungshimmel ist der Horizont vielfach heller als der Rest; das Auge gleicht das aus.
		air /= 1.0 + max(air.r, max(air.g, air.b)) * twilight / 0.6;
		air += air_glow;
		if (moon_light > 0.0005) {
			air += scatter(EYEDIR, moon_direction, turbidity, 6).rgb * moon_light;
		}
		COLOR = air;
		ALPHA = day.a;
	} else if (AT_HALF_RES_PASS) {
		int steps = AT_CUBEMAP_PASS ? max(cloud_steps / 3, 8) : cloud_steps;
		float jitter = AT_CUBEMAP_PASS ? 0.5 : 0.25 + 0.5 * interleaved(FRAGCOORD.xy);
		vec4 cover = clouds(EYEDIR, QUARTER_RES_COLOR.rgb, jitter, steps);
		COLOR = cover.rgb;
		ALPHA = cover.a;
	} else {
		vec3 color = QUARTER_RES_COLOR.rgb;
		float clear = QUARTER_RES_COLOR.a;
		if (!AT_CUBEMAP_PASS && EYEDIR.y > -0.01) {
			float pixel = max(length(dFdx(EYEDIR)), length(dFdy(EYEDIR)));
			// 1 - cos(Winkel) verliert an Genauigkeit, das Kreuzprodukt nicht.
			float sun_angle = dot(EYEDIR, sun_direction) > 0.0 ? length(cross(EYEDIR, sun_direction)) : 2.0;
			const float SUN_RADIUS = 0.0052;
			float disc = 1.0 - smoothstep(SUN_RADIUS - pixel, SUN_RADIUS + pixel, sun_angle);
			if (disc > 0.0) {
				float rim = sqrt(max(1.0 - pow(min(sun_angle / SUN_RADIUS, 1.0), 2.0), 0.0));
				vec3 through = light_transmittance(200.0, sun_direction.y, turbidity);
				color += through * sun_light * 35.0 * disc * mix(0.45, 1.0, rim);
			}
			const float MOON_RADIUS = 0.0075;
			float moon_angle = dot(EYEDIR, moon_direction) > 0.0 ? length(cross(EYEDIR, moon_direction)) : 2.0;
			float moon = 1.0 - smoothstep(MOON_RADIUS - pixel, MOON_RADIUS + pixel, moon_angle);
			if (moon > 0.0) {
				vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), moon_direction));
				vec3 up = cross(moon_direction, right);
				vec2 place = vec2(dot(EYEDIR, right), dot(EYEDIR, up)) / MOON_RADIUS;
				vec3 normal = normalize(right * place.x + up * place.y - moon_direction * sqrt(max(1.0 - dot(place, place), 0.0)));
				float lit = smoothstep(-0.02, 0.22, dot(normal, sun_direction));
				float maria = texture(cloud_shape, vec3(place * 0.16 + 0.37, 0.61)).r;
				float tone = mix(0.5, 1.0, smoothstep(0.25, 0.7, maria));
				color = mix(color, color + vec3(1.0, 0.95, 0.86) * 0.55 * tone * lit * clear, moon);
			}
			float dark = 1.0 - smoothstep(-0.24, -0.1, sun_direction.y);
			if (dark > 0.0) {
				color += stars(EYEDIR, pixel) * dark * clear * (1.0 - moon);
			}
		}
		color = (color * (1.0 - HALF_RES_COLOR.a) + HALF_RES_COLOR.rgb) * balance;
		float below = smoothstep(-0.03, -0.2, EYEDIR.y);
		color = mix(color, ground_color, below);
		float path = fog_height / max(EYEDIR.y, 0.004);
		float veil = 1.0 - exp(-fog_density * path * (1.0 - below));
		color = mix(color, fog_color, max(veil, below * smoothstep(0.0005, 0.004, fog_density)));
		COLOR = max(color, vec3(0.0));
	}
}
