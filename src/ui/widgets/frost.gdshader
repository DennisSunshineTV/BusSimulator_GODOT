shader_type canvas_item;
// Milchglas: verwischt, was hinter der Fläche liegt, und tönt es mit deren Farbe.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float tint : hint_range(0.0, 1.0) = 0.84;
const float BLUR = 3.6;

void fragment() {
	vec2 reach = SCREEN_PIXEL_SIZE * exp2(BLUR);
	vec3 behind = textureLod(screen, SCREEN_UV, BLUR).rgb * 0.25;
	for (int step = 0; step < 8; step++) {
		float angle = float(step) * TAU / 8.0 + 0.3;
		behind += textureLod(screen, SCREEN_UV + vec2(cos(angle), sin(angle)) * reach, BLUR).rgb * 0.09375;
	}
	COLOR = vec4(mix(behind, COLOR.rgb, tint), COLOR.a);
}
