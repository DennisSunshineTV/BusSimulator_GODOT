// Weicher Wechsel zwischen den Detailstufen eines Baums. Beide Stufen teilen sich im
// Übergang die Bildpunkte nach demselben Muster, dadurch bleibt die Krone geschlossen.

#include "res://src/rendering/views.gdshaderinc"

// Entfernungen in Metern: ab wann und bis wann sichtbar, darin die Breite des Übergangs.
uniform vec3 visible_range = vec3(-1.0, 1.0e6, 8.0);
// Dasselbe für den Schattenwurf: Er kommt schon früher von einfacheren Stufen.
uniform vec3 shadow_range = vec3(-1.0, 1.0e6, 8.0);
// Dasselbe für die Spiegel des Busses: Ihre kleinen Bilder kommen ohne die feinste Stufe aus.
uniform vec3 mirror_range = vec3(-1.0, 1.0e6, 8.0);

// x = Anteil am nahen, y = Anteil am fernen Ende, 1 = voll sichtbar.
vec2 tree_presence(vec3 root, vec3 eye, bool is_shadow, mat4 projection) {
	vec3 limits = is_shadow ? shadow_range : is_mirror_view(projection) ? mirror_range : visible_range;
	float away = distance(root, eye);
	return vec2(
		clamp((away - limits.x) / limits.z, 0.0, 1.0),
		clamp((limits.y + limits.z - away) / limits.z, 0.0, 1.0)
	);
}

bool is_faded_out(vec2 presence, vec2 pixel) {
	float pattern = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return pattern > presence.y || 1.0 - pattern > presence.x + 0.0001;
}
