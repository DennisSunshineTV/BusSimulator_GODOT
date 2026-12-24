#[compute]
#version 450
// Erhält die Deckung freigestellter Bilder: zählt die Deckungswerte einer Stufe (Modus 0) oder
// hebt sie an (Modus 1). Beim Verkleinern verschwänden sonst dünne Zweige und Halme.

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 3, std430) restrict buffer Output { uint pixels[]; };
layout(set = 0, binding = 5, std430) restrict buffer Bins { uint bins[256]; };

layout(push_constant, std430) uniform Settings {
	uint size;
	uint offset;
	uint mode;
	float gain;
} settings;

void main() {
	uvec2 p = gl_GlobalInvocationID.xy;
	if (p.x >= settings.size || p.y >= settings.size) {
		return;
	}
	uint index = settings.offset + p.y * settings.size + p.x;
	uint value = pixels[index] >> 24u;
	if (settings.mode == 0u) {
		atomicAdd(bins[value], 1u);
		return;
	}
	uint raised = min(uint(float(value) * settings.gain + 0.5), 255u);
	pixels[index] = (pixels[index] & 0x00FFFFFFu) | (raised << 24u);
}
