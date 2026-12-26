shader_type spatial;
// Wände und Dächer aller Gebäude.
// UV: x waagerecht, y aufwärts (Meter, Wände: Höhe über Erdgeschossboden).
// COLOR: Grundfarbe (sRGB). CUSTOM0: Baustoff, Zufallswert, Oberkante, Sockelhöhe.
// Die Nachkommastelle des Baustoffs trägt das Alter: -0.4 frisch gestrichen, +0.4 verwittert.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/streaming/parts.gdshaderinc"
#include "res://src/world/interiors/doorways.gdshaderinc"

const int LAYER_COUNT = 11;
const int PLASTER = 0;
const int ROOF_TILES = 4;
const int FLAT_ROOF = 6;
const int SHEET_METAL = 7;
const int SLATE = 8;
const int PLAIN_TILES = 9;

uniform sampler2DArray albedo_maps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_maps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_maps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float tile_sizes[LAYER_COUNT];
// Gleicht die mittlere Helligkeit einfärbbarer Texturen aus.
uniform float gains[LAYER_COUNT];

// Sockelputz: Zementgrau, Anthrazit, Sandstein, Hellgrau.
const vec3 PLINTHS[4] = {
	vec3(0.235, 0.23, 0.22), vec3(0.075, 0.077, 0.08), vec3(0.29, 0.235, 0.165), vec3(0.4, 0.395, 0.38)
};

varying vec3 world_position;
varying vec3 world_normal;
varying flat vec4 surface;

// Höhe eines Trapezblechs über eine Welle: Steg von 0.33 bis 0.43, Rücklauf von 0.83 bis 0.93.
float sheet_profile(float phase) {
	phase = fract(phase);
	return smoothstep(0.31, 0.45, phase) - smoothstep(0.81, 0.95, phase);
}

void vertex() {
	surface = CUSTOM0;
	TAKE_RIGID_PART
#ifdef FROM_PARTS
	surface = vec4(part.extra, 100.0, -100.0);
#endif
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
#ifdef DOORWAYS
	if (in_doorway(world_position)) {
		discard;
	}
#endif
	int layer = int(surface.x + 0.5);
	float age = clamp((surface.x - float(layer)) / 0.8 + 0.5, 0.0, 1.0);
	vec3 uv = vec3(vec2(UV.x, -UV.y) / tile_sizes[layer] + surface.y * 7.0, float(layer));
	vec3 albedo = texture(albedo_maps, uv).rgb * gains[layer];
	vec3 orm = texture(orm_maps, uv).rgb;
	vec2 bump = texture(normal_maps, uv).xy * 2.0 - 1.0;
	vec3 tint = linear_color(COLOR.rgb);
	vec3 normal = unit_normal(world_normal);
	vec3 right = abs(normal.y) < 0.99 ? normalize(cross(vec3(0.0, 1.0, 0.0), normal)) : vec3(1.0, 0.0, 0.0);
	vec3 upward = cross(normal, right);
	float roughness = orm.g;
	float metallic = 0.0;

	vec2 noise = texture(macro_noise, vec2(UV.x, UV.y * 0.8) / 6.0 + surface.y).rg;
	if (layer == SHEET_METAL) {
		// Trapezblech mit 25 cm Raster. Die Neigung wird über den Bildpunkt gemittelt, sonst
		// entstehen in der Ferne Moiré-Muster.
		float phase = UV.x * 4.0;
		float reach = max(fwidth(phase) * 1.4, 0.02);
		float slope = (sheet_profile(phase + reach * 0.5) - sheet_profile(phase - reach * 0.5)) / reach;
		bump = vec2(slope * 0.1 * (1.0 - smoothstep(0.45, 0.9, reach)), 0.0);
		albedo = vec3(mix(0.93, 1.05, noise.r));
		roughness = 0.42;
		metallic = 0.25;
	} else if (layer == FLAT_ROOF) {
		// Verschweißte Bahnen, einen Meter breit; COLOR.a ist der Anteil der Kiesschüttung.
		float bare = 1.0 - COLOR.a;
		float pixel = max(fwidth(UV.x), 0.001);
		float seam = clamp((0.03 - abs(fract(UV.x) - 0.5)) / pixel + 0.5, 0.0, 1.0) * min(1.0, 0.06 / pixel);
		vec2 broad = texture(macro_noise, UV / 23.0 + surface.y * 9.0).rg;
		albedo = mix(albedo, vec3(1.0 - 0.3 * seam), bare);
		// Wo Wasser stehen bleibt, sammelt sich Schmutz.
		albedo *= mix(1.05, 0.78, smoothstep(0.3, 0.8, broad.r * 0.7 + noise.r * 0.3)) * mix(0.93, 1.05, noise.g);
		bump *= COLOR.a;
		orm = mix(orm, vec3(1.0, 0.8, 0.0), bare);
		roughness = orm.g;
	} else if (layer == ROOF_TILES || layer == PLAIN_TILES || layer == SLATE) {
		// Moos und Ruß in unregelmäßigen Flecken.
		float moss = smoothstep(0.52, 0.8, noise.r) * (layer == SLATE ? 0.3 : 0.6) * age;
		albedo *= mix(1.0, mix(0.8, 1.14, noise.g), 0.4 + 0.6 * age);
		tint = mix(tint, vec3(0.09, 0.1, 0.055), moss);
	} else {
		albedo *= mix(1.0, mix(0.9, 1.07, noise.r), 0.3 + 0.7 * age);
	}
	albedo *= tint;

	bool is_wall = abs(normal.y) < 0.3 && surface.z < 99.0;
	if (is_wall) {
		// Regenfahnen unter der Traufe, Spritzwasser am Sockel.
		float streaks = texture(macro_noise, vec2(UV.x / 2.3, UV.y / 40.0) + surface.y * 3.0).g;
		float below_eaves = smoothstep(2.2, 0.0, surface.z - UV.y);
		albedo *= 1.0 - mix(0.04, 0.32, age) * below_eaves * smoothstep(0.45, 0.75, streaks);
		float splash = smoothstep(0.9, 0.0, UV.y) * noise.g;
		albedo = mix(albedo, albedo * vec3(0.72, 0.69, 0.62), splash * mix(0.2, 0.9, age));
		if (layer == PLASTER && age > 0.62) {
			// Ausgebesserter Putz mit etwas anderem Ton.
			vec2 patches = texture(macro_noise, UV / 9.0 + surface.y * 5.0).rg;
			float mended = smoothstep(0.655, 0.665, patches.r) * smoothstep(0.62, 0.9, age);
			albedo = mix(albedo, albedo * mix(0.8, 1.12, step(0.5, fract(surface.y * 23.0))), mended * 0.7);
		}
		float plinth = 1.0 - smoothstep(-0.004, 0.004, UV.y - surface.w);
		vec3 base = PLINTHS[int(fract(surface.y * 37.0) * 4.0)] * mix(0.85, 1.1, noise.r);
		base *= mix(0.62, 1.0, smoothstep(-1.1, -0.1, UV.y - surface.w + noise.g * 0.5));
		albedo = mix(albedo, base, plinth);
	}
	// Dächer werden ganz nass, Wände nur am Sockel und in Streifen.
	float exposed = smoothstep(0.05, 0.4, normal.y);
	float splashed = is_wall ? smoothstep(1.4, 0.0, UV.y) * 0.8 : 0.3;
	float wet = ground_weather.x * max(exposed, splashed * (0.4 + noise.r));
	soak(albedo, roughness, layer == SHEET_METAL ? 0.15 : 0.65, wet);
	vec3 relief = normalize(normal + right * bump.x + upward * bump.y);
	float cover = snow_cover(normal.y + 0.12, clamp(noise.g * 0.6 + (1.0 - orm.r) * 0.5, 0.0, 1.0), ground_weather.z);
	lay_snow(albedo, roughness, metallic, cover);
	relief = normalize(mix(relief, normal, cover * 0.8));
	ALBEDO = albedo * cloud_light(world_position, dot(relief, cloud_sun.xyz));
	AO = mix(orm.r, 1.0, cover);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = mix(0.35, 0.5, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(relief, 0.0)).xyz);
}
