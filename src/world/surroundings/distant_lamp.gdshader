shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Lichtpunkt einer fernen Straßenlaterne. In der Nähe übernimmt die Leuchtscheibe der Laterne.

// Leuchtstärke der Straßenlaternen (x).
global uniform vec4 town_lights;

// Zwischen diesen Entfernungen blendet der Punkt ein.
const vec2 BEGIN = vec2(210.0, 380.0);
const float DIAMETER = 0.7;
const float LEAST_PIXELS = 2.4;

varying float strength;

void vertex() {
	vec3 head = MODEL_MATRIX[3].xyz;
	float away = distance(head, INV_VIEW_MATRIX[3].xyz);
	float pixel = 2.0 * away / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float size = max(DIAMETER, pixel * LEAST_PIXELS);
	// Weit weg deckt die Lampe nur noch einen Teil des Punkts, leuchtet aber stärker, als es der
	// Fläche nach wäre: Das Auge überstrahlt helle Punkte.
	strength = town_lights.x * smoothstep(BEGIN.x, BEGIN.y, away) * pow(DIAMETER / size, 0.75);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= strength > 0.002 ? size : 0.0;
}

void fragment() {
	float edge = 1.0 - smoothstep(0.25, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = vec3(1.0, 0.74, 0.45) * 7.0;
	ALPHA = clamp(edge * strength, 0.0, 1.0);
}
