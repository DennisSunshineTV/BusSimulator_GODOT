shader_type spatial;
render_mode cull_disabled;
// Haar als Hülle aus Strähnen, die entlang UV.y laufen. UV2.x geht am Haaransatz und an den
// Spitzen gegen 0; dort bleiben nur einzelne Strähnen stehen.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/people/person_common.gdshaderinc"

uniform float curl = 0.0;
instance uniform float sheltered = 0.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	uv.x += 0.004 * sin(uv.y * 38.0 + grain(uv * vec2(24.0, 3.0)) * 6.0) * (1.0 + 2.5 * curl);
	float near = smoothstep(0.0022, 0.0005, fwidth(UV.x));
	float lock = grain(uv * vec2(130.0, 7.0));
	float strand = grain(uv * vec2(900.0, 16.0));
	float hairs = mix(lock, lock * 0.5 + strand * 0.5, near);
	float edge = clamp(UV2.x, 0.0, 1.0);
	ALPHA = edge > 0.98 ? 1.0 : smoothstep(0.0, 0.12, edge - (hairs * 0.85 - 0.1) * (1.0 - edge * 0.55));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 color = linear_color(COLOR.rgb);
	color *= 0.55 + 0.85 * hairs;
	// Strähnen kippen die Normale quer; so entstehen die typischen Glanzbänder.
	vec3 across = normalize(TANGENT);
	vec3 normal = normalize(NORMAL + across * (hairs - 0.5) * 0.95 + BINORMAL * (grain(uv * vec2(60.0, 22.0)) - 0.5) * (0.25 + curl));
	ALBEDO = color * mix(cloud_light(world_position, 0.5), 1.0, sheltered);
	NORMAL = FRONT_FACING ? normal : -normal;
	ROUGHNESS = mix(0.46, 0.3, ground_weather.x * falling_weather.x * (1.0 - sheltered));
	SPECULAR = 0.38;
	BACKLIGHT = color * 0.35;
	AO = clamp(UV2.y, 0.0, 1.0) * (FRONT_FACING ? 1.0 : 0.45) * mix(1.0, 0.45, sheltered);
	AO_LIGHT_AFFECT = 0.35;
}
