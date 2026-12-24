shader_type spatial;
render_mode depth_draw_never;
// Aufgeklebtes oder hinterleuchtetes Zeichen aus dem Symbolbogen.

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Hinterleuchtung der Schalter bei Nacht.
uniform float glow = 0.0;
uniform float openness = 1.0;

void fragment() {
	vec4 ink = texture(sheet, UV);
	vec3 color = ink.rgb * max(COLOR.rgb, vec3(0.0));
	ALBEDO = color;
	ALPHA = clamp(ink.a * COLOR.a, 0.0, 1.0);
	ROUGHNESS = 0.45;
	AO = openness;
	EMISSION = color * glow;
}
