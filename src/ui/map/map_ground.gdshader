shader_type canvas_item;
render_mode unshaded;
// Bodenarten der Karte: Die Farben mischen sich zwischen den Rasterpunkten, damit keine
// Treppenstufen entstehen. Aus der Ferne zählt der Mittelwert mehrerer Punkte.

#include "res://src/ui/map/map_window.gdshaderinc"

uniform sampler2D kinds : filter_nearest, repeat_disable;
uniform vec4 colors[11] : source_color;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec3 color_at(ivec2 cell, ivec2 size) {
	int kind = int(texelFetch(kinds, clamp(cell, ivec2(0), size - 1), 0).r * 255.0 + 0.5);
	return colors[min(kind, 10)].rgb;
}

vec3 mixed(vec2 at, ivec2 size) {
	vec2 cell = floor(at);
	vec2 part = smoothstep(0.15, 0.85, at - cell);
	ivec2 base = ivec2(cell);
	return mix(
		mix(color_at(base, size), color_at(base + ivec2(1, 0), size), part.x),
		mix(color_at(base + ivec2(0, 1), size), color_at(base + ivec2(1, 1), size), part.x), part.y
	);
}

void fragment() {
	ivec2 size = textureSize(kinds, 0);
	vec2 at = UV * vec2(size) - 0.5;
	float spread = max(max(fwidth(at.x), fwidth(at.y)) * 0.33, 0.0);
	vec3 color = mixed(at, size);
	if (spread > 0.4) {
		color += mixed(at + vec2(spread, spread), size) + mixed(at + vec2(-spread, spread), size)
			+ mixed(at + vec2(spread, -spread), size) + mixed(at - vec2(spread, spread), size);
		color *= 0.2;
	}
	// Vervielfacht statt ersetzt, damit Menü und Ladebildschirm die Karte ausblenden können.
	COLOR *= vec4(color, in_window(place));
}
