#[compute]
#version 450
// Gibt leeren Bildpunkten freigestellter Texturen die Farbe der nächstkleineren Stufe.
// Sonst zöge die Filterung an Blatträndern dunkle Säume. Läuft von klein nach groß.

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 3, std430) restrict buffer Output { uint pixels[]; };

layout(push_constant, std430) uniform Settings {
	uint size;
	uint offset;
	uint stride;
	uint pad0;
} settings;

void main() {
	uvec2 p = gl_GlobalInvocationID.xy;
	if (p.x >= settings.size || p.y >= settings.size) {
		return;
	}
	uint index = settings.offset + p.y * settings.size + p.x;
	vec4 color = unpackUnorm4x8(pixels[index]);
	if (color.a > 0.02) {
		return;
	}
	uint half_size = max(settings.size / 2u, 1u);
	uint below = settings.offset + settings.size * settings.size + (p.y / 2u) * half_size + p.x / 2u;
	vec4 near = unpackUnorm4x8(pixels[below]);
	pixels[index] = packUnorm4x8(vec4(near.rgb, color.a));
	pixels[settings.stride + index] = pixels[settings.stride + below];
	pixels[settings.stride * 2u + index] = pixels[settings.stride * 2u + below];
}
