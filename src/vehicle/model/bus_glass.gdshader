shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never;
// Verklebte Scheibe: getönt, mit schwarzem Siebdruckrand und Punktverlauf.
// UV in Metern ab der Ecke oben links, COLOR.rg = Größe in Metern / 10.

uniform vec3 tint : source_color = vec3(0.02, 0.03, 0.03);
uniform float opacity = 0.45;
uniform float border = 0.05;

void fragment() {
	vec2 size = COLOR.rg * 10.0;
	vec2 inside = min(UV, size - UV);
	float edge = min(inside.x, inside.y);
	float blur = max(fwidth(edge), 0.0005);
	float frame = 1.0 - smoothstep(border - blur, border, edge);
	// Punktraster läuft nach innen aus; aus der Ferne wird es zum Grauverlauf.
	float fade = clamp(1.0 - (edge - border) / 0.035, 0.0, 1.0);
	vec2 cell = fract(UV / 0.007) - 0.5;
	float dots = 1.0 - smoothstep(0.0, 0.12, length(cell) - 0.55 * fade);
	float coarse = clamp(max(fwidth(UV.x), fwidth(UV.y)) / 0.004, 0.0, 1.0);
	frame = max(frame, step(border, edge) * step(0.001, fade) * mix(dots, fade * 0.6, coarse));
	float facing = abs(dot(NORMAL, VIEW));
	float fresnel = pow(1.0 - facing, 5.0);
	ALBEDO = mix(tint, vec3(0.012), frame);
	ALPHA = clamp(mix(opacity, 1.0, max(frame, fresnel)), 0.0, 1.0);
	PREMUL_ALPHA_FACTOR = ALPHA;
	ROUGHNESS = 0.03;
	SPECULAR = 0.55;
}
