shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Drahtzäune als bemalte Fläche, weich überblendet, damit auch dünnste Drähte sichtbar bleiben. UV in Metern, COLOR: Drahtfarbe (sRGB), a = Muster:
// 0 Maschendraht, 1 Doppelstabmatte.

#include "res://src/rendering/weather/surface.gdshaderinc"

const float DIAMOND = 0.055;
const float WIRE = 0.0032;
const float ROD_STEP = 0.05;
const float ROD = 0.006;
const float RAIL_STEP = 0.2;
const float RAIL = 0.0085;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Deckung eines Streifenmusters; bleibt auch richtig, wenn viele Streifen in einen Bildpunkt fallen.
float stripes(float at, float step_size, float width) {
	float pixel = max(fwidth(at), 0.0001);
	float away = abs(fract(at / step_size + 0.5) - 0.5) * step_size;
	float sharp = clamp((width * 0.5 - away) / pixel + 0.5, 0.0, 1.0) * min(width / pixel, 1.0);
	return mix(sharp, width / step_size, smoothstep(0.35, 0.8, pixel / step_size));
}

void fragment() {
	float cover;
	if (COLOR.a < 0.5) {
		vec2 turned = vec2(UV.x + UV.y, UV.x - UV.y) * 0.7071;
		cover = max(stripes(turned.x, DIAMOND, WIRE), stripes(turned.y, DIAMOND, WIRE));
		cover = max(cover, max(stripes(UV.y - 0.04, 0.55, 0.005), 0.0));
	} else {
		cover = max(stripes(UV.x, ROD_STEP, ROD), stripes(UV.y - 0.03, RAIL_STEP, RAIL * 2.0));
	}
	vec3 albedo = pow(COLOR.rgb, vec3(2.2));
	float roughness = 0.5;
	soak(albedo, roughness, 0.1, ground_weather.x * 0.7);
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = 0.2;
	ALPHA = cover;
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? world_normal : -world_normal, 0.0)).xyz);
}
