shader_type spatial;
render_mode ambient_light_disabled;
// Böden, Wände, Decken und Möbel begehbarer Räume.
// UV: Meter. COLOR: Farbe (sRGB). UV2: Muster (InteriorCanvas.Look), Glanz.

#include "room_light.gdshaderinc"

const int PAINT = 0;
const int TILES = 1;
const int PLANKS = 2;
const int CARPET = 3;
const int CEILING = 4;
const int METAL = 5;
const int CONCRETE = 6;
const int CLOTH = 7;
const int SCREEN = 8;
const int WOOD = 9;
const int BRICK = 10;
const int GLOW = 11;

uniform sampler2D noise_map : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 place;
varying vec3 facing;
varying flat vec2 look;
varying flat vec3 eye;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

// 1 auf den Fugen eines Rasters, in der Ferne gemittelt.
float joints(vec2 at, vec2 size, float width) {
	vec2 pixel = max(fwidth(at), vec2(0.0004));
	vec2 near = abs(fract(at / size + 0.5) - 0.5) * size;
	vec2 line = clamp((width - near) / pixel + 0.5, 0.0, 1.0) * min(vec2(1.0), 2.0 * width / pixel);
	return max(line.x, line.y);
}

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	look = UV2;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	COLOR.rgb = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
}

void fragment() {
	int kind = int(look.x + 0.5);
	float gloss = look.y;
	vec3 color = COLOR.rgb;
	vec3 normal = normalize(facing);
	vec3 glow = vec3(0.0);
	float metal = 0.0;
	float grain = texture(noise_map, UV * 0.9).r;
	if (kind == TILES) {
		vec2 tile = floor(UV / 0.6 + 0.5);
		color *= 0.93 + 0.1 * hash(tile) + 0.05 * (grain - 0.5);
		float joint = joints(UV + 0.3, vec2(0.6), 0.0022);
		color *= 1.0 - 0.38 * joint;
		gloss *= 1.0 - joint;
	} else if (kind == PLANKS) {
		float row = floor(UV.x / 0.19);
		vec2 at = vec2(UV.x, UV.y + hash(vec2(row, 3.0)) * 1.3);
		vec2 board = vec2(row, floor(at.y / 1.3));
		float fibre = texture(noise_map, vec2(UV.x * 5.0, UV.y * 0.35) + hash(board) * 7.0).r;
		color *= (0.82 + 0.3 * hash(board)) * (0.8 + 0.4 * fibre);
		color *= 1.0 - 0.5 * joints(at, vec2(0.19, 1.3), 0.0012);
	} else if (kind == WOOD) {
		color *= 0.78 + 0.44 * texture(noise_map, vec2(UV.x * 0.35, UV.y * 4.0) + hash(COLOR.rg)).r;
	} else if (kind == CARPET || kind == CLOTH) {
		color *= 0.8 + 0.4 * texture(noise_map, UV * 7.0).r;
		gloss = 0.0;
	} else if (kind == CONCRETE) {
		color *= 0.7 + 0.45 * texture(noise_map, UV * 0.21).g + 0.2 * (grain - 0.5);
	} else if (kind == BRICK) {
		vec2 at = vec2(UV.x + 0.1 * step(0.5, fract(UV.y / 0.2)), UV.y);
		float joint = joints(at, vec2(0.2, 0.1), 0.0018);
		color *= 0.93 + 0.1 * hash(floor(at / vec2(0.2, 0.1) + 0.5));
		color *= 1.0 - 0.3 * joint;
		gloss *= 1.0 - joint;
	} else if (kind == METAL) {
		metal = 0.75;
		color *= 0.9 + 0.2 * texture(noise_map, vec2(UV.x * 0.4, UV.y * 9.0)).r;
	} else if (kind == CEILING) {
		float lamp = lamp_mask(place.xz, 0.004);
		color *= 1.0 - 0.3 * joints(place.xz - lamp_grid.xy, vec2(0.625), 0.006) * (1.0 - lamp);
		color *= 0.95 + 0.1 * texture(noise_map, UV * 6.0).r;
		glow = lamp_color() * lamp * 1.7 * lamp_level;
	} else if (kind == SCREEN) {
		// Zeilen und Felder wie auf einer Bedienoberfläche.
		vec2 cell = floor(UV / vec2(0.012, 0.02));
		float text = step(0.45, hash(cell)) * step(0.3, fract(UV.y / 0.02)) * step(0.35, hash(vec2(cell.y, 2.0)));
		text *= 1.0 - smoothstep(0.004, 0.012, fwidth(UV.y));
		glow = mix(color, vec3(0.75), text * 0.7) * 0.9 * lamp_level;
		color = vec3(0.01);
		gloss = 0.7;
	} else if (kind == GLOW) {
		glow = color * 1.8 * lamp_level;
	} else {
		color *= 0.97 + 0.06 * grain;
	}
	vec3 view = normalize(eye - place);
	vec3 gleam = lamp_gleam(place, normal, view, gloss);
	vec3 lit = room_light(place, normal);
	ALBEDO = color * (1.0 - metal * 0.5);
	ROUGHNESS = mix(0.95, 0.25, gloss);
	SPECULAR = 0.4 * gloss;
	EMISSION = color * lit * (1.0 - metal * 0.45) + gleam * mix(vec3(1.0), color * 9.0, metal) + glow;
}
