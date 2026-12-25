// Eckpunkte aus der Textur eines PartAtlas. Gilt nur in der Fassung FROM_PARTS eines Shaders;
// sonst kommen die Eckpunkte wie üblich aus dem Mesh.
#ifdef FROM_PARTS
#include "res://src/rendering/views.gdshaderinc"

uniform sampler2D part_data : filter_nearest, repeat_disable;
// Genaue Formen enden in dieser Entfernung; negativ: Schlichte Formen beginnen dort. 0 = immer.
uniform float part_reach = 0.0;
// Ecken je Splitter.
uniform int part_corners = 72;

const int PART_TEXELS = 3;

struct PartVertex {
	vec3 place;
	vec3 normal;
	vec2 uv;
	// Baustoff und Zufallswert oder gepackte Tangente und Texturebene.
	vec2 extra;
	vec4 color;
};

vec3 unpack_direction(float code) {
	vec2 flat_part = vec2(mod(code, 4096.0), floor(code / 4096.0)) / 4094.0 * 2.0 - 1.0;
	vec3 direction = vec3(flat_part, 1.0 - abs(flat_part.x) - abs(flat_part.y));
	float fold = max(-direction.z, 0.0);
	direction.x += direction.x >= 0.0 ? -fold : fold;
	direction.y += direction.y >= 0.0 ? -fold : fold;
	return normalize(direction);
}

// splinter: letzter Wert des Exemplars, bei Kleinteilen -1 - Nummer; corner: VERTEX_ID.
PartVertex load_part(float splinter, int corner) {
	float number = splinter < 0.0 ? -1.0 - splinter : splinter;
	int texel = (int(number + 0.5) * part_corners + corner) * PART_TEXELS;
	int width = textureSize(part_data, 0).x;
	ivec2 at = ivec2(texel % width, texel / width);
	vec4 first = texelFetch(part_data, at, 0);
	vec4 second = texelFetch(part_data, at + ivec2(1, 0), 0);
	PartVertex result;
	result.place = first.xyz;
	result.normal = unpack_direction(first.w);
	result.uv = second.xy;
	result.extra = second.zw;
	result.color = texelFetch(part_data, at + ivec2(2, 0), 0);
	return result;
}

// Blendet die Form aus, die in dieser Entfernung nicht gilt. Kleinteile haben keine schlichte
// Form; sie schrumpfen vorher in ihren Ansatzpunkt. Spiegel zeigen stets die schlichte.
float part_size(float splinter, mat4 stand, mat4 main_camera, mat4 projection) {
	if (part_reach == 0.0) {
		return 1.0;
	}
	float away = distance(stand[3].xyz, main_camera[3].xyz);
	if (part_reach < 0.0) {
		return away > -part_reach || is_mirror_view(projection) ? 1.0 : 0.0;
	}
	return splinter < 0.0 ? 1.0 - smoothstep(part_reach * 0.8, part_reach, away) : step(away, part_reach);
}

// Erste Anweisung in vertex(): setzt Ort, Normale, UV und Farbe des Bauteils ein.
#define TAKE_PART PartVertex part = load_part(COLOR.a, VERTEX_ID); VERTEX = part.place * part_size(COLOR.a, MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX, PROJECTION_MATRIX); NORMAL = part.normal; UV = part.uv; COLOR = vec4(COLOR.rgb * part.color.rgb, part.color.a);
// Dasselbe für Shader, die am Umriss danach nichts mehr ändern: Ihre Teile werfen einen
// gemeinsamen Schatten.
#define TAKE_RIGID_PART TAKE_PART
#else
#define TAKE_PART
#define TAKE_RIGID_PART
#endif
