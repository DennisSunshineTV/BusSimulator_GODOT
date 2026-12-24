#[compute]
#version 450
// Leitet aus der Höhe Normalen und Verdeckung ab und schreibt die Texturen in voller Größe.

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 0, std430) restrict readonly buffer Heights { float heights[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Colors { uint colors[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Details { uint details[]; };
// Farbe, Normalen und ORM hintereinander, jeweils mit allen Mipmaps.
layout(set = 0, binding = 3, std430) restrict writeonly buffer Output { uint pixels[]; };

layout(push_constant, std430) uniform Settings {
	uint size;
	uint stride;        // Pixel je Textur einschließlich Mipmaps
	float texel;        // Meter je Pixel
	float reach;        // Reichweite der Verdeckung in Metern
	float cavity;       // Abdunklung der Farbe in Vertiefungen
	uint pad0;
	uint pad1;
	uint pad2;
} settings;

float height_at(ivec2 p) {
	int n = int(settings.size);
	p = (p + n * 4) % n;
	return heights[p.y * n + p.x];
}

void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	int n = int(settings.size);
	if (p.x >= n || p.y >= n) {
		return;
	}
	float here = height_at(p);
	// Sobel-Filter: ruhigere Normalen als zwei einzelne Nachbarn.
	float left = height_at(p + ivec2(-1, -1)) + 2.0 * height_at(p + ivec2(-1, 0)) + height_at(p + ivec2(-1, 1));
	float right = height_at(p + ivec2(1, -1)) + 2.0 * height_at(p + ivec2(1, 0)) + height_at(p + ivec2(1, 1));
	float above = height_at(p + ivec2(-1, -1)) + 2.0 * height_at(p + ivec2(0, -1)) + height_at(p + ivec2(1, -1));
	float below = height_at(p + ivec2(-1, 1)) + 2.0 * height_at(p + ivec2(0, 1)) + height_at(p + ivec2(1, 1));
	// Godot erwartet OpenGL-Normalen: +Y zeigt im Bild nach oben.
	vec3 normal = normalize(vec3(left - right, below - above, 8.0 * settings.texel));

	float blocked = 0.0;
	const int DIRECTIONS = 12;
	const int STEPS = 6;
	for (int d = 0; d < DIRECTIONS; d++) {
		float angle = 6.2831853 * (float(d) + 0.5) / float(DIRECTIONS);
		vec2 heading = vec2(cos(angle), sin(angle));
		float horizon = 0.0;
		for (int k = 1; k <= STEPS; k++) {
			float span = settings.reach * pow(float(k) / float(STEPS), 1.7);
			ivec2 to = ivec2(round(heading * max(span / settings.texel, float(k))));
			float away = length(vec2(to)) * settings.texel;
			horizon = max(horizon, (height_at(p + to) - here) / away);
		}
		blocked += horizon / sqrt(1.0 + horizon * horizon);
	}
	float open = 1.0 - blocked / float(DIRECTIONS);

	uint index = uint(p.y * n + p.x);
	vec4 color = unpackUnorm4x8(colors[index]);
	vec4 detail = unpackUnorm4x8(details[index]);
	open *= detail.z;
	color.rgb *= mix(1.0, sqrt(open), settings.cavity);
	pixels[index] = packUnorm4x8(color);
	pixels[settings.stride + index] = packUnorm4x8(vec4(normal * 0.5 + 0.5, 1.0));
	pixels[settings.stride * 2u + index] = packUnorm4x8(vec4(open, detail.x, detail.y, 1.0));
}
