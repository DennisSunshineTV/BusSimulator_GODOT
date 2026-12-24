shader_type spatial;
render_mode cull_disabled;
// Mensch mit Kleidung. COLOR: Farbe (sRGB), a Werkstoff; UV in Metern; UV2: Faltenwurf,
// Verdeckung; CUSTOM0: Ort am Kopf oder Kleidungsstück, w Kennung (siehe SkinBuilder).

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/people/person_common.gdshaderinc"
#include "res://src/people/face.gdshaderinc"

const int SKIN = 0;
const int HEAD = 1;
const int WOVEN = 3;
const int DENIM = 4;
const int KNIT = 5;
const int SHELL = 6;
const int LEATHER = 7;
const int METAL = 8;

const int PLAIN = 0;
const int HAND = 2;
const int SHOE = 3;
const int BUTTONS = 4;
const int ZIP = 5;
const int SEAMS = 6;
const int RIB = 7;
const int LEG = 8;

uniform sampler2D fold_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fold_orm : filter_linear_mipmap_anisotropic, repeat_enable;
// 0 einfarbig, 1 Streifen, 2 Karo.
uniform int pattern = 0;
uniform vec3 pattern_color : source_color = vec3(0.8);
// Abgesteppte Daunenjacke.
uniform float quilted = 0.0;
uniform vec3 sole_color : source_color = vec3(0.7);
uniform float is_trainer = 1.0;
// 1 im Bus: kein Regen, weniger Himmel.
instance uniform float sheltered = 0.0;

varying vec4 place;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	place = CUSTOM0;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Fäden und Muster; "near" blendet feine Strukturen in der Ferne aus.
void weave(int matter, int part, vec2 uv, float fold, inout vec3 albedo, inout float rough, inout float height) {
	float pixel = max(fwidth(uv.x), fwidth(uv.y));
	if (part != LEG && part != PLAIN && pattern == 1) {
		albedo = mix(albedo, pattern_color, smoothstep(0.22, 0.28, abs(fract(uv.y / 0.045) - 0.5)));
	} else if (part != LEG && pattern == 2 && matter == WOVEN) {
		vec2 bars = smoothstep(vec2(0.24), vec2(0.27), abs(fract(uv / 0.052) - 0.5));
		albedo = mix(albedo, pattern_color, (bars.x + bars.y) * 0.42);
	}
	if (matter == DENIM) {
		float twill = 0.5 + 0.5 * sin((uv.x + uv.y) * TAU / 0.0016);
		float near = smoothstep(0.0009, 0.0003, pixel);
		float yarn = grain(vec2(uv.x * 900.0, uv.y * 60.0)) * 0.5 + grain(uv * vec2(70.0, 34.0)) * 0.5;
		// Verwaschen auf Oberschenkel und Knie, dunkel an den Nähten.
		float washed = 0.35 * smoothstep(0.0, -0.05, place.z) * smoothstep(0.55, 0.15, abs(uv.y - 0.32) * 1.6);
		albedo *= 0.82 + 0.3 * yarn + 0.22 * (twill - 0.5) * near;
		albedo = mix(albedo, albedo * 1.7 + 0.03, washed);
		if (part == LEG) {
			float seam = abs(abs(place.z) - 0.0);
			albedo *= 1.0 - 0.35 * bump(seam, 0.0035);
			height += 0.0012 * bump(seam, 0.004);
		}
	} else if (matter == KNIT) {
		float size = part == RIB ? 0.0062 : 0.0085;
		float near = smoothstep(size * 0.55, size * 0.18, pixel);
		float rib = 0.5 + 0.5 * cos(uv.x * TAU / size);
		if (part != RIB) {
			// Rechte Maschen: kleine V in Reihen.
			float leg = abs(fract(uv.x / size) - 0.5);
			rib = 0.5 + 0.5 * cos((uv.y / size * 1.25 + leg * 1.7) * TAU);
			rib *= smoothstep(0.02, 0.16, leg);
		}
		albedo *= 1.0 - 0.32 * (1.0 - rib) * near;
		height += (part == RIB ? 0.0013 : 0.0007) * rib * near;
		rough = 0.96;
	} else if (matter == WOVEN) {
		albedo *= 0.94 + 0.12 * grain(uv * vec2(420.0, 60.0)) * smoothstep(0.003, 0.0008, pixel);
	} else if (matter == SHELL) {
		rough = 0.56;
		if (quilted > 0.0 && part != RIB) {
			float along = fract(uv.y / 0.072);
			float puff = sqrt(max(1.0 - pow(abs(along * 2.0 - 1.0), 2.6), 0.0));
			height += 0.011 * puff;
			albedo *= 0.62 + 0.38 * smoothstep(0.0, 0.35, puff);
		}
	}
}

// Knopfleiste, Reißverschluss und Taschen auf der Vorderseite.
void trim(int part, vec2 uv, inout vec3 albedo, inout float rough, inout float height, inout float metallic) {
	float x = uv.x;
	float blur = fwidth(uv.x) + 0.0003;
	if (part == BUTTONS && place.z < 0.0) {
		float edge = abs(abs(x) - 0.016);
		albedo *= 1.0 - 0.28 * bump(edge, 0.0016 + blur);
		height += 0.0008 * inside(0.016 - abs(x), 0.002);
		vec2 button = vec2(x, (fract(uv.y / 0.088) - 0.5) * 0.088);
		float radius = length(button);
		float disc = inside(0.0056 - radius, blur);
		vec3 tone = mix(vec3(0.62, 0.6, 0.56), albedo * 0.45, step(0.35, dot(albedo, vec3(0.33))));
		tone *= 1.0 - 0.7 * inside(0.001 - abs(radius - 0.0018), blur * 0.5);
		albedo = mix(albedo * (1.0 - 0.4 * bump(radius - 0.0062, 0.0015 + blur)), tone, disc);
		rough = mix(rough, 0.3, disc);
		height += 0.0016 * disc;
	} else if (part == ZIP && place.z < 0.0) {
		albedo *= 1.0 - 0.45 * inside(0.009 - abs(x), 0.002 + blur);
		float teeth = inside(0.0028 - abs(x), blur);
		float notch = step(0.5, fract(uv.y / 0.0032 + step(0.0, x) * 0.5));
		albedo = mix(albedo, vec3(0.42) * mix(0.75, 0.5 + notch, smoothstep(0.002, 0.0006, blur)), teeth);
		metallic = teeth * 0.7;
		rough = mix(rough, 0.35, teeth);
	}
}

// Schuh: Sohle, Naht an der Kappe und Schnürung. "place" zählt ab der Ferse.
void shoe(inout vec3 albedo, inout float rough, inout float height) {
	float sole = inside(0.021 - place.y - 0.004 * smoothstep(-0.2, -0.26, place.z), 0.0012);
	float along = -place.z;
	float cap = bump(along - 0.21 + abs(place.x) * 0.5, 0.0018);
	albedo *= 1.0 - 0.3 * cap * (1.0 - sole);
	height -= 0.0008 * cap;
	float laces = smoothstep(0.024, 0.019, abs(place.x)) * smoothstep(0.1, 0.11, along) * smoothstep(0.175, 0.165, along) * step(0.05, place.y);
	float row = abs(fract((along + abs(place.x) * 0.35) / 0.0125) - 0.5);
	float lace = inside(0.24 - row, 0.09) * laces;
	albedo = mix(albedo * (1.0 - 0.35 * laces), mix(albedo * 0.6, vec3(0.75), is_trainer), lace);
	height += 0.002 * lace;
	rough = mix(0.42, 0.72, is_trainer);
	vec3 rubber = sole_color * (0.88 + 0.12 * step(0.5, fract(place.y / 0.005)));
	albedo = mix(albedo, rubber, sole);
	rough = mix(rough, 0.75, sole);
}

void fragment() {
	int matter = int(COLOR.a * 16.0);
	int part = int(place.w + 0.5);
	vec3 albedo = linear_color(COLOR.rgb);
	float shade = clamp(UV2.y, 0.0, 1.0);
	float fold = clamp(UV2.x, 0.0, 1.0);
	float rough = 0.88;
	float height = 0.0;
	float metallic = 0.0;
	SPECULAR = 0.25;
	vec3 normal = normalize(NORMAL);
	if (matter == HEAD) {
		float blur = max(max(fwidth(place.x), fwidth(place.y)), 0.0004) * 0.75;
		float mottle = grain(place.xy * 46.0 + place.z * 31.0) * 0.6 + grain(place.xy * 190.0 + place.z * 70.0) * 0.4;
		Face face = paint_face(place.xyz, albedo * (0.95 + 0.1 * mottle), blur);
		albedo = face.albedo;
		rough = mix(face.roughness + (mottle - 0.5) * 0.12, 0.06, face.wet);
		SPECULAR = mix(face.specular, 0.65, face.wet);
		height = (face.height + 0.0007 * mottle * smoothstep(0.004, 0.0012, blur)) * 0.22;
		normal = embossed(normal, VERTEX, height * (1.0 - face.wet));
		BACKLIGHT = albedo * vec3(0.3, 0.09, 0.05) * (1.0 - face.wet);
	} else if (matter == SKIN) {
		float mottle = grain(UV * 130.0) * 0.6 + grain(UV * 420.0) * 0.4;
		albedo *= 0.94 + 0.12 * mottle;
		rough = 0.52 + (mottle - 0.5) * 0.12;
		SPECULAR = 0.4;
		if (part == HAND) {
			// Knöchel und Kuppen sind stärker durchblutet.
			albedo *= mix(vec3(1.0), vec3(1.03, 0.86, 0.84), smoothstep(0.4, 0.9, grain(UV * 26.0)));
		}
		BACKLIGHT = albedo * vec3(0.26, 0.08, 0.045);
	} else if (matter == METAL) {
		rough = 0.35;
		SPECULAR = 0.5;
	} else {
		vec2 crease = UV / 0.55 + rhythm * vec2(7.3, 3.1);
		vec3 bent = texture(fold_normal, crease).xyz * 2.0 - 1.0;
		float strength = fold * (matter == DENIM ? 1.15 : matter == KNIT ? 0.55 : 1.0);
		if (part == SHOE) {
			strength = 0.12;
		}
		normal = normalize(normal + (TANGENT * bent.x + BINORMAL * bent.y) * strength);
		shade *= mix(1.0, texture(fold_orm, crease).r * 0.75 + 0.35, min(strength, 1.0) * 0.9);
		if (part == SHOE) {
			shoe(albedo, rough, height);
			SPECULAR = 0.4;
		} else {
			weave(matter, part, UV, fold, albedo, rough, height);
			trim(part, UV, albedo, rough, height, metallic);
			if (matter == LEATHER) {
				rough = 0.45 + 0.15 * grain(UV * 240.0);
				SPECULAR = 0.45;
			} else if (matter == SHELL) {
				SPECULAR = 0.35;
			} else {
				// Feiner Flaum lässt Stoff am Rand heller wirken.
				RIM = matter == KNIT ? 0.35 : 0.2;
				RIM_TINT = 0.6;
			}
		}
		normal = embossed(normal, VERTEX, height);
	}
	float outside = 1.0 - sheltered;
	vec3 up = unit_normal(world_normal);
	float wet = ground_weather.x * falling_weather.x * outside * smoothstep(-0.2, 0.7, up.y);
	soak(albedo, rough, matter <= HEAD ? 0.1 : 0.55, wet * 0.8);
	ALBEDO = max(albedo, vec3(0.0)) * mix(1.0, cloud_light(world_position, 0.5), outside);
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = metallic;
	NORMAL = FRONT_FACING ? normal : -normal;
	AO = shade * mix(1.0, 0.45, sheltered);
	AO_LIGHT_AFFECT = 0.35;
}
