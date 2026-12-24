shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// Nimmt Bäume für die Fernbilder auf: Farbe oder Richtung der Oberfläche, ohne Licht.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_enable;
uniform bool is_leaf = false;
uniform bool shows_normal = false;
// Tiefere Teile, etwa Wurzeln, ragten sonst in das Bild darunter.
uniform float lowest = 0.0;

varying vec3 shape;
varying float height;

void vertex() {
	shape = MODEL_NORMAL_MATRIX * NORMAL;
	height = VERTEX.y;
}

void fragment() {
	if (height < lowest) {
		discard;
	}
	vec4 albedo = texture(albedo_map, UV);
	vec3 orm = texture(orm_map, UV).rgb;
	if (is_leaf) {
		ALPHA = albedo.a;
		ALPHA_SCISSOR_THRESHOLD = 0.45;
	}
	vec3 value = albedo.rgb * mix(0.5, 1.05, COLOR.b) * mix(0.65, 1.0, orm.r);
	if (shows_normal) {
		vec2 bump = texture(normal_map, UV).xy * 2.0 - 1.0;
		vec3 view_shape = normalize((VIEW_MATRIX * vec4(normalize(shape), 0.0)).xyz);
		if (!is_leaf && !FRONT_FACING) {
			view_shape = -view_shape;
		}
		vec3 normal = normalize(view_shape + (normalize(TANGENT) * bump.x + normalize(BINORMAL) * bump.y) * 0.5);
		vec3 coded = normal * 0.5 + 0.5;
		// Die Ausgabe wandelt nach sRGB um; hier im Voraus zurückrechnen.
		value = mix(coded / 12.92, pow((coded + 0.055) / 1.055, vec3(2.4)), step(0.04045, coded));
	}
	ALBEDO = value;
}
