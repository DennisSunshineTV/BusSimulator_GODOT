shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
// Regenstriche und Schneeflocken. INSTANCE_CUSTOM enthält vier Zufallszahlen, die Bewegung
// entsteht hier. Lampen beleuchten den Niederschlag wie Nebel, unabhängig von der Seite.

global uniform vec3 wind;

uniform float reach = 14.0;
uniform float strength = 0.5;
uniform float snow_share = 0.0;
uniform vec3 eye_velocity;
uniform vec3 sky_light = vec3(0.3);
uniform vec3 sun_light = vec3(0.0);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform mat4 shelters[4];
uniform int shelter_count = 0;

varying float opacity;
varying flat float flake;

// Belichtungszeit der gedachten Kamera.
const float SHUTTER = 0.02;

void vertex() {
	vec3 random = INSTANCE_CUSTOM.rgb;
	float number = INSTANCE_CUSTOM.a;
	flake = number < snow_share ? 1.0 : 0.0;
	float pace = mix(0.8, 1.2, fract(number * 57.0));
	vec3 fall = mix(vec3(wind.x * 0.75, -8.5 * pace, wind.z * 0.75), vec3(wind.x, -1.25 * pace, wind.z), flake);
	float box = reach * 2.0;
	vec3 sway = flake * vec3(sin(TIME * 1.3 * pace + number * 40.0), 0.0, cos(TIME * 1.1 * pace + number * 70.0)) * 0.35;
	vec3 place = random * box + fall * TIME + sway;
	vec3 eye = CAMERA_POSITION_WORLD;
	place = mod(place - eye + reach, box) - reach + eye;

	vec3 away = place - eye;
	float distance_to_eye = length(away);
	opacity = 1.0 - smoothstep(reach * 0.6, reach, distance_to_eye);
	opacity *= smoothstep(0.7, 2.0, distance_to_eye);
	opacity *= step(fract(number * 13.7), strength * 1.05);
	for (int i = 0; i < shelter_count; i++) {
		vec3 local = (shelters[i] * vec4(place, 1.0)).xyz;
		if (abs(local.x) < 1.0 && abs(local.z) < 1.0 && local.y < 1.0) {
			opacity = 0.0;
		}
	}

	// Strich entlang der scheinbaren Bewegung.
	vec3 motion = (fall - eye_velocity) * SHUTTER;
	vec3 view = away / max(distance_to_eye, 0.001);
	vec3 along = motion - view * dot(motion, view);
	float stretch = length(along);
	along = stretch > 0.0001 ? along / stretch : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(along, view));
	float width = mix(0.0028, mix(0.011, 0.024, fract(number * 7.0)), flake);
	// Nie schmaler als ein Bildpunkt; dafür entsprechend durchsichtiger.
	float pixel = distance_to_eye * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	pixel = abs(pixel);
	opacity *= clamp(width / pixel, 0.12, 1.0) * mix(0.55, 0.95, flake);
	width = max(width, pixel);
	float size = max(stretch, width);
	if (opacity <= 0.004) {
		size = 0.0;
		width = 0.0;
	}
	vec3 world = place + side * VERTEX.x * width + along * VERTEX.y * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shape = (1.0 - p.x * p.x) * smoothstep(1.0, 0.5, abs(p.y));
	if (flake > 0.5) {
		shape *= smoothstep(1.0, 0.35, length(p));
	}
	float forward = max(dot(-VIEW, (VIEW_MATRIX * vec4(sun_direction, 0.0)).xyz), 0.0);
	vec3 lit = sky_light * mix(1.15, 1.0, flake) + sun_light * (0.12 + 0.6 * pow(forward, 6.0));
	ALBEDO = vec3(mix(0.35, 0.8, flake));
	EMISSION = lit * mix(0.8, 0.9, flake);
	ALPHA = shape * opacity;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// Umgebungslicht steckt bereits in der eigenen Berechnung.
	AO = 0.0;
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float forward = pow(max(dot(-VIEW, LIGHT), 0.0), 4.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.25 + forward) / PI;
	}
}
