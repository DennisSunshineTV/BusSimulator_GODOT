shader_type spatial;
render_mode cull_disabled;
// Allgemeine Oberfläche im Freien: nimmt Nässe und Schnee an. Farbe aus Textur, Eckpunkten
// und Grundton; wahlweise mit Projektion aus Weltkoordinaten.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"
#include "res://src/world/streaming/parts.gdshaderinc"

uniform sampler2D albedo_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile_size = 1.0;
uniform float roughness_scale = 1.0;
uniform float metallic = 0.0;
uniform float porosity = 0.6;
// Farbe der Eckpunkte (sRGB) verwenden.
uniform bool painted = false;
uniform bool textured = true;
uniform bool world_mapped = false;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	TAKE_RIGID_PART
#ifdef FROM_PARTS
	TANGENT = unpack_direction(part.extra.x);
	BINORMAL = cross(part.normal, TANGENT) * sign(part.extra.y);
#endif
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 up = unit_normal(FRONT_FACING ? world_normal : -world_normal);
	vec3 albedo = tint;
	float roughness = roughness_scale;
	float metal = metallic;
	vec3 normal = up;
	if (painted) {
		albedo *= linear_color(COLOR.rgb);
	}
	if (textured) {
		vec2 uv = UV;
		vec3 side = vec3(1.0, 0.0, 0.0);
		vec3 rise = vec3(0.0, 0.0, -1.0);
		if (world_mapped) {
			vec3 facing = abs(up);
			if (facing.y > 0.6) {
				uv = world_position.xz;
			} else if (facing.x > facing.z) {
				uv = vec2(world_position.z, -world_position.y);
				side = vec3(0.0, 0.0, 1.0);
				rise = vec3(0.0, 1.0, 0.0);
			} else {
				uv = vec2(world_position.x, -world_position.y);
				rise = vec3(0.0, 1.0, 0.0);
			}
		} else {
			side = (INV_VIEW_MATRIX * vec4(TANGENT, 0.0)).xyz;
			rise = (INV_VIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz;
			if (any(isnan(side)) || any(isnan(rise))) {
				side = vec3(0.0);
				rise = vec3(0.0);
			}
		}
		uv /= tile_size;
		albedo *= texture(albedo_map, uv).rgb;
		vec3 orm = texture(orm_map, uv).rgb;
		AO = orm.r;
		roughness *= orm.g;
		vec2 bump = texture(normal_map, uv).xy * 2.0 - 1.0;
		normal = normalize(up + side * bump.x + rise * bump.y);
	}
	vec2 noise = texture(macro_noise, world_position.xz / 5.7).rg;
	float level = smoothstep(0.7, 0.95, up.y);
	float wet = ground_weather.x * mix(0.45, 1.0, level);
	soak(albedo, roughness, porosity, wet);
	float puddle = level * smoothstep(1.0 - ground_weather.y * 0.5, 1.12 - ground_weather.y * 0.5, noise.r * 0.65 + noise.g * 0.55);
	if (puddle > 0.0) {
		float detail = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
		vec2 ripple = rain_ripples(world_position.xz, TIME, detail);
		albedo *= mix(1.0, 0.7, puddle);
		roughness = mix(roughness, 0.05, puddle);
		normal = normalize(mix(normal, vec3(ripple.x, 1.0, ripple.y), puddle));
	}
	float cover = snow_cover(up.y, noise.g, ground_weather.z);
	lay_snow(albedo, roughness, metal, cover);
	normal = normalize(mix(normal, normalize(up + vec3(noise.r - 0.5, 0.0, noise.g - 0.5) * 0.25), cover * 0.85));
	ALBEDO = albedo * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	ROUGHNESS = roughness;
	METALLIC = metal;
	SPECULAR = mix(0.4, 0.5, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
