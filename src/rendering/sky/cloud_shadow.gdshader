shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Lichtdurchlass der Wolkendecke entlang der Sonnenrichtung, einmal für das ganze Rauschmuster.
// UV = Ort an der Wolkenunterseite, wiederholt sich wie das Muster selbst.
// Rechnet wie CloudField.transmittance().

uniform sampler3D cloud_shape : filter_linear, repeat_enable;
uniform vec3 direction = vec3(0.0, 1.0, 0.0);
uniform float cover = 0.5;
uniform float thickness = 1000.0;
// Trübung der Wolken je Meter.
uniform float extinction = 0.02;
uniform float span = 9500.0;

const int STEPS = 10;

void fragment() {
	float reach = min(thickness / max(direction.y, 0.02), thickness * 4.0);
	float optical = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float level = (float(i) + 0.5) / float(STEPS);
		vec3 p = vec3(UV.x * span, 0.0, UV.y * span) + direction * reach * level;
		float profile = smoothstep(0.0, 0.12, level) * (1.0 - smoothstep(mix(0.25, 0.75, cover), 1.0, level));
		optical += clamp((texture(cloud_shape, p / span).r - 1.0 + cover * profile) / 0.3, 0.0, 1.0);
	}
	COLOR = vec4(vec3(exp(-optical * reach / float(STEPS) * extinction)), 1.0);
}
