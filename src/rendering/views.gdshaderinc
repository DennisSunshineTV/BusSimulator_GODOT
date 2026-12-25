// Für welche Ansicht gerade gezeichnet wird. Mitunter genügt einer Nebenansicht weniger.
#ifndef VIEWS_GDSHADERINC
#define VIEWS_GDSHADERINC

// Schattenkarten entstehen aus einer anderen Lage als der des Betrachters.
bool is_shadow_view(mat4 camera, mat4 main_camera) {
	return distance(camera[3].xyz, main_camera[3].xyz) > 0.01;
}

// Nur die Spiegel blicken schräg durch ihre Bildfläche.
bool is_mirror_view(mat4 projection) {
	return abs(projection[2][0]) + abs(projection[2][1]) > 0.02;
}
#endif
