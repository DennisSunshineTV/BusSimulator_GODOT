shader_type spatial;
// Innenraumflächen mit Eckpunktfarbe. Das Himmelslicht wird gedämpft, weil es nur
// durch die Scheiben hereinkommt.

uniform float roughness = 0.65;
uniform float metallic = 0.0;
uniform float openness = 0.45;
// Narbung in Metern; 0 schaltet sie ab.
uniform float grain = 0.0;
uniform float speckle = 0.0;
// Tiefe der Narbung in Metern.
uniform float relief = 0.0;
uniform sampler2D grain_noise : filter_linear_mipmap_anisotropic, repeat_enable;

#include "cabin_light.gdshaderinc"
#include "res://src/rendering/emboss.gdshaderinc"

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = abs(NORMAL);
	COLOR.rgb = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
}

void fragment() {
	vec2 uv = facing.y > 0.6 ? place.xz : (facing.x > facing.z ? place.zy : place.xy);
	vec3 color = COLOR.rgb;
	float rough = roughness;
	if (grain > 0.0) {
		float n = texture(grain_noise, uv / grain).r;
		color *= 0.9 + 0.2 * n;
		rough += (n - 0.5) * 0.15;
		// Nur aus der Nähe; fern würde die Narbung flimmern.
		float near = 1.0 - smoothstep(0.0006, 0.002, fwidth(uv.x) + fwidth(uv.y));
		if (relief * near > 0.0) {
			NORMAL = embossed(NORMAL, VERTEX, n * relief * near);
		}
	}
	if (speckle > 0.0) {
		float s = texture(grain_noise, uv * 9.0).r;
		color += speckle * (smoothstep(0.62, 0.7, s) - 0.6 * smoothstep(0.38, 0.3, s)) * 0.05;
	}
	ALBEDO = color;
	METALLIC = metallic;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.4;
	AO = openness;
	EMISSION = color * cabin_glow(place.z) * (0.75 + 0.25 * facing.y);
}
