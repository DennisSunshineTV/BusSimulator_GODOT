// Deckenbeleuchtung im Innenraum.

uniform float cabin_light = 0.0;
// Vor dem ersten Lichtband bleibt es dunkler, damit nichts in der Frontscheibe spiegelt: Zwischen
// diesen beiden Stellen im Teil nimmt das Licht von vorn nach hinten zu.
instance uniform vec2 cabin_start = vec2(-1000.0, -999.0);

float cabin_glow(float along) {
	return cabin_light * mix(0.2, 1.0, smoothstep(cabin_start.x, cabin_start.y, along));
}
