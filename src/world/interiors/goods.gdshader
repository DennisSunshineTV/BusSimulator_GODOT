shader_type spatial;
render_mode ambient_light_disabled;
// Waren in den Regalen. COLOR: Farbe der Packung (sRGB). INSTANCE_CUSTOM: Farbe des Aufdrucks,
// Zufallswert. UV2.x: Fläche mit Aufdruck, UV2.y: Form (Goods.Form).

#include "room_light.gdshaderinc"

// Von der Welt in den Raum.
uniform mat4 to_room;

varying vec3 place;
varying vec3 facing;
varying flat vec4 printed;
varying flat vec3 tone;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	place = (to_room * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(to_room) * (MODEL_NORMAL_MATRIX * NORMAL));
	printed = vec4(pow(INSTANCE_CUSTOM.rgb, vec3(2.2)), INSTANCE_CUSTOM.a);
	tone = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
}

void fragment() {
	vec3 color = tone;
	int form = int(UV2.y + 0.5);
	float gloss = form == 1 || form == 2 ? 0.7 : 0.25;
	float seed = printed.w * 91.0;
	if (UV2.x > 0.5 && form != 7) {
		// Farbfeld, Name in Blockbuchstaben, Bild und Kleingedrucktes.
		float band_from = 0.12 + 0.4 * hash(seed);
		float band = step(band_from, UV.y) * step(UV.y, band_from + 0.16 + 0.24 * hash(seed + 1.0));
		if (form == 1) {
			band = step(0.12, UV.y) * step(UV.y, 0.42);
		}
		color = mix(color, printed.rgb, band);
		float sharp = 1.0 - smoothstep(0.03, 0.12, max(fwidth(UV.x), fwidth(UV.y)));
		vec2 at = vec2((UV.x - 0.16) / 0.68, (UV.y - band_from - 0.05) / 0.11);
		if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0) {
			float letter = floor(at.x * 7.0);
			float ink = step(0.18, fract(at.x * 7.0)) * step(0.32, hash(letter + floor(at.y * 3.0) * 7.0 + seed));
			color = mix(color, vec3(step(dot(printed.rgb, vec3(0.4)), 0.22)) * 0.85, ink * sharp * band);
		}
		vec2 picture = (UV - vec2(0.5, fract(band_from + 0.5))) * vec2(1.0, 1.2);
		float spot = 1.0 - smoothstep(0.17, 0.2, length(picture));
		color = mix(color, printed.gbr * 0.8 + 0.1, spot * (1.0 - band) * step(0.4, hash(seed + 4.0)));
	} else if (form == 7) {
		// Kasten: Griffmulde und Rippen.
		float grip = step(abs(UV.x - 0.5), 0.22) * step(abs(UV.y - 0.78), 0.09) * UV2.x;
		color *= 1.0 - 0.75 * grip;
		color = mix(color, printed.rgb, step(abs(UV.y - 0.38), 0.13) * step(abs(UV.x - 0.5), 0.34) * UV2.x);
	} else if (form == 3) {
		// Kruste: oben dunkler, mit bemehlten Schnitten.
		float cut = smoothstep(0.86, 1.0, sin((facing.x + facing.z * 0.6) * 14.0 + seed)) * smoothstep(0.3, 0.8, facing.y);
		color = mix(color * mix(1.15, 0.8, facing.y), printed.rgb, cut * 0.6);
	}
	vec3 normal = normalize(facing) * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = color;
	ROUGHNESS = 1.0 - gloss * 0.7;
	SPECULAR = 0.3 * gloss;
	EMISSION = color * room_light(place, normal);
}
