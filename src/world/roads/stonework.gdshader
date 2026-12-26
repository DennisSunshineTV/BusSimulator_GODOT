shader_type spatial;
// Rinnen, Bordsteine, Einfassungen und Rillenplatten. Steine und Fugen entstehen aus der Lage
// entlang der Straße.
// UV: x = quer zum Bauteil, y = Strecke (Meter).
// COLOR: Bauteil / 10 (RoadsideMesher.Stone), Zufallsbasis der Straße, Alter.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/interiors/doorways.gdshaderinc"
#include "res://src/world/roads/pattern.gdshaderinc"

const int PLATES = 1;
const int SETTS = 2;
const int ROWS = 3;
const int KERB = 4;
const int EDGING = 5;
const int PLATFORM = 6;
const int TACTILE = 7;

uniform sampler2D grain_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
// Kehrwert der mittleren Helligkeit von grain_map.
uniform float grain_gain = 1.0;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
#ifdef DOORWAYS
	if (in_room(world_position.xz) || in_doorway(world_position)) {
		discard;
	}
#endif
	int stone = int(COLOR.r * 10.0 + 0.5);
	float variation = clamp(COLOR.g, 0.0, 1.0);
	float age = clamp(COLOR.b, 0.0, 1.0);
	vec2 pixel = max(fwidth(UV), vec2(0.0005));

	// Größe der Steine (quer, längs) und Fugenbreite.
	vec2 size = vec2(8.0, 1.0);
	float joint_width = 0.007;
	vec3 tone = mix(vec3(0.27, 0.262, 0.248), vec3(0.135, 0.135, 0.14), step(0.62, variation));
	float spread = 0.1;
	if (stone == PLATES) {
		size = vec2(8.0, 0.5);
		tone = vec3(0.25, 0.243, 0.23);
	} else if (stone == SETTS) {
		size = vec2(0.1, 0.115);
		joint_width = 0.014;
		tone = vec3(0.115, 0.115, 0.12);
		spread = 0.32;
	} else if (stone == ROWS) {
		size = vec2(0.15, 0.24);
		joint_width = 0.01;
		tone = mix(vec3(0.215, 0.208, 0.196), vec3(0.13, 0.13, 0.135), step(0.5, fract(variation * 7.0)));
		spread = 0.18;
	} else if (stone == PLATFORM) {
		tone = vec3(0.42, 0.41, 0.385);
		spread = 0.05;
	} else if (stone == TACTILE) {
		size = vec2(0.3, 0.3);
		joint_width = 0.005;
		tone = vec3(0.47, 0.46, 0.43);
		spread = 0.05;
	}
	float row = floor(UV.x / size.x);
	float shift = stone == TACTILE ? 0.0 : mod(row, 2.0) * 0.5;
	float along = UV.y / size.y + shift;
	vec2 inside = vec2(fract(UV.x / size.x), fract(along));
	vec2 away = min(inside, 1.0 - inside) * size;
	vec3 random = dice(vec2(row + variation * 57.0, floor(along)) + 3.7);
	float joint = max(
		size.x < 5.0 ? line(away.x, joint_width, pixel.x) : 0.0, line(away.y, joint_width, pixel.y));

	vec2 grain_uv = vec2(UV.x + world_position.x * 0.3, UV.y) / 0.7;
	float grain = dot(texture(grain_map, grain_uv).rgb, vec3(0.333)) * grain_gain;
	vec2 broad = texture(macro_noise, world_position.xz / 23.0).rg;
	vec2 fine = texture(macro_noise, world_position.xz / 1.9 + world_position.y).rg;

	vec3 albedo = tone * mix(0.72, 1.28, clamp(grain, 0.0, 2.0) * 0.5) * (1.0 + (random.x - 0.5) * 2.0 * spread);
	albedo *= mix(1.06, 0.86, age) * mix(0.9, 1.08, broad.r);
	float roughness = 0.86;

	// Reifenabrieb und Spritzschmutz am Bordstein, Sand und Laubreste in der Rinne.
	float dirt = 0.0;
	if (stone == KERB || stone == PLATFORM) {
		dirt = smoothstep(0.07, 0.0, UV.x) * 0.65 + smoothstep(0.55, 0.85, fine.r) * 0.25;
	} else if (stone <= ROWS) {
		dirt = smoothstep(0.12, 0.3, UV.x) * mix(0.25, 0.75, fine.g) + smoothstep(0.5, 0.8, fine.r) * 0.3;
	} else {
		dirt = smoothstep(0.5, 0.85, fine.r) * 0.3;
	}
	dirt *= stone == PLATFORM || stone == TACTILE ? 0.45 : mix(0.5, 1.0, age);
	albedo = mix(albedo, vec3(0.085, 0.077, 0.064), clamp(dirt, 0.0, 0.9) * 0.6);
	// In den Fugen wächst Moos.
	float moss = smoothstep(0.42, 0.75, broad.g) * age;
	albedo = mix(albedo, mix(vec3(0.055, 0.05, 0.043), vec3(0.06, 0.085, 0.028), moss), joint * 0.88);
	roughness = mix(roughness, 0.95, joint);

	// Achsen des Bauteils im Raum, aus den Ableitungen von Lage und UV.
	vec3 step_x = dFdx(world_position);
	vec3 step_y = dFdy(world_position);
	vec2 uv_x = dFdx(UV);
	vec2 uv_y = dFdy(UV);
	float turn = uv_x.x * uv_y.y - uv_y.x * uv_x.y;
	vec3 up = unit_normal(world_normal);
	vec3 normal = up;
	if (abs(turn) > 1e-12) {
		vec3 across = normalize((step_x * uv_y.y - step_y * uv_x.y) / turn);
		vec3 ahead = normalize((step_y * uv_x.x - step_x * uv_y.x) / turn);
		// Gebrochene Kanten neben den Fugen.
		vec2 edge = smoothstep(vec2(joint_width * 2.2), vec2(0.0), away) * sign(inside - 0.5);
		edge *= clamp(joint_width * 3.0 / pixel, 0.0, 1.0);
		vec3 tilt = ahead * edge.y + across * (size.x < 5.0 ? edge.x : 0.0);
		if (stone == TACTILE) {
			float phase = UV.x / 0.0375 * TAU;
			float seen = clamp(0.012 / pixel.x, 0.0, 1.0);
			tilt += across * sin(phase) * 0.9 * seen;
			albedo *= mix(1.0, 0.82 + 0.18 * cos(phase), seen);
		}
		normal = normalize(up + tilt * 0.55 + (across * (fine.r - 0.5) + ahead * (fine.g - 0.5)) * 0.12);
	}

	float level = smoothstep(0.7, 0.95, up.y);
	float wet = ground_weather.x * mix(0.45, 1.0, level);
	soak(albedo, roughness, 0.6, wet);
	// Die Rinne führt das Wasser ab und steht als Erste voll.
	float depth = stone <= ROWS ? 0.42 : 0.0;
	float brim = 1.0 - ground_weather.y * 0.5;
	float puddle = level * smoothstep(brim, brim + 0.12, broad.g * 0.4 + fine.r * 0.45 + depth);
	if (puddle > 0.0) {
		float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
		vec2 ripple = rain_ripples(world_position.xz, TIME, near);
		albedo *= mix(1.0, 0.65, puddle);
		roughness = mix(roughness, 0.05, puddle);
		normal = normalize(mix(normal, vec3(ripple.x, 1.0, ripple.y), puddle));
	}
	float metal = 0.0;
	float cover = snow_cover(up.y, fine.g, ground_weather.z);
	lay_snow(albedo, roughness, metal, cover);
	normal = normalize(mix(normal, up, cover * 0.85));
	ALBEDO = albedo * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	ROUGHNESS = roughness;
	AO = 1.0 - joint * 0.5;
	SPECULAR = mix(0.35, 0.5, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
