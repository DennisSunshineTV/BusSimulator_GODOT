// Ausschnitt der Karte: abgerundetes Fenster in Koordinaten der Oberfläche.

uniform vec4 window = vec4(0.0, 0.0, 1.0, 1.0); // Mitte und halbe Größe
uniform float corner = 0.0;
uniform float stretch = 1.0; // Vergrößerung der ganzen Anzeige

// Bildpunkte je Meter, abgelesen an der Lage der Karte.
float zoom_of(mat4 plane) {
	return length(plane[0].xy) / stretch;
}

float in_window(vec2 place) {
	vec2 away = abs(place - window.xy) - window.zw + corner;
	float outside = length(max(away, 0.0)) + min(max(away.x, away.y), 0.0) - corner;
	return clamp(0.5 - outside, 0.0, 1.0);
}
