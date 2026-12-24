#[compute]
#version 450
// Verkleinert eine Stufe: Farbe in linearem Licht, Normalen als Mittel ihrer Neigung.
// Verlorene Neigung erhöht die Rauheit, damit ferne Flächen nicht flimmern.

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 3, std430) restrict buffer Output { uint pixels[]; };

layout(push_constant, std430) uniform Settings {
	uint from_size;
	uint from_offset;
	uint to_offset;
	uint stride;
	uint is_cutout;    // 1: leere Bildpunkte zählen nicht mit
	uint pad0;
	uint pad1;
	uint pad2;
} settings;

void main() {
	uint half_size = max(settings.from_size / 2u, 1u);
	uvec2 p = gl_GlobalInvocationID.xy;
	if (p.x >= half_size || p.y >= half_size) {
		return;
	}
	vec4 color = vec4(0.0);
	vec4 loose = vec4(0.0);
	vec3 normal = vec3(0.0);
	vec4 orm = vec4(0.0);
	float total = 0.0;
	for (uint k = 0u; k < 4u; k++) {
		uvec2 q = min(p * 2u + uvec2(k & 1u, k >> 1u), uvec2(settings.from_size - 1u));
		uint index = settings.from_offset + q.y * settings.from_size + q.x;
		vec4 c = unpackUnorm4x8(pixels[index]);
		c.rgb = pow(c.rgb, vec3(2.2));
		color += 0.25 * vec4(c.rgb * c.a, c.a);
		loose += 0.25 * c;
		// Leere Bildpunkte freigestellter Bilder haben keine gültige Richtung.
		float share = settings.is_cutout == 1u ? c.a : 1.0;
		normal += share * (unpackUnorm4x8(pixels[settings.stride + index]).rgb * 2.0 - 1.0);
		orm += share * unpackUnorm4x8(pixels[settings.stride * 2u + index]);
		total += share;
	}
	normal = total > 0.001 ? normal / total : vec3(0.0, 0.0, 1.0);
	orm = total > 0.001 ? orm / total : vec4(1.0, 0.8, 0.0, 1.0);
	vec3 light = color.a > 0.0005 ? color.rgb / color.a : loose.rgb;
	uint index = settings.to_offset + p.y * half_size + p.x;
	pixels[index] = packUnorm4x8(vec4(pow(light, vec3(1.0 / 2.2)), color.a));
	float span = clamp(length(normal), 0.05, 1.0);
	float spread = min((1.0 - span) / span, 0.25);
	orm.g = sqrt(clamp(orm.g * orm.g + spread, 0.0, 1.0));
	pixels[settings.stride + index] = packUnorm4x8(vec4(normal * 0.5 + 0.5, 1.0));
	pixels[settings.stride * 2u + index] = packUnorm4x8(vec4(orm.rgb, 1.0));
}
