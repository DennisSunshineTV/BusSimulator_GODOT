// Analytisch gezeichnete Muster auf Straßen, über die Pixelgröße gemittelt.

// Deckung einer Linie der Breite "width".
float line(float offset, float width, float pixel) {
	float coverage = clamp((width * 0.5 - abs(offset)) / pixel + 0.5, 0.0, 1.0);
	return coverage * min(1.0, width / pixel);
}

float dashes(float along, float dash, float gap, float pixel) {
	float period = dash + gap;
	float offset = mod(along, period) - dash * 0.5;
	offset = min(abs(offset), period - abs(offset));
	float sharp = clamp((dash * 0.5 - offset) / pixel + 0.5, 0.0, 1.0);
	return mix(sharp, dash / period, smoothstep(period * 0.3, period, pixel));
}

// Drei Zufallszahlen von 0 bis 1.
vec3 dice(vec2 place) {
	vec3 mixed = fract(vec3(place.xyx) * vec3(0.1031, 0.1030, 0.0973));
	mixed += dot(mixed, mixed.yxz + 33.33);
	return fract((mixed.xxy + mixed.yzz) * mixed.zyx);
}
