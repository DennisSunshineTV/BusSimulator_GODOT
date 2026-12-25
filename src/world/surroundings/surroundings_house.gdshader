shader_type spatial;
// Haus im Umland. Das Mesh ist ein Einheitskörper: x längs und z quer von -0.5 bis 0.5, y nennt die
// Stufe (0 Boden, 1 Traufe, 2 First), UV.x ist 1 am Dach und 0.5 am Giebel.
// COLOR: Wandfarbe, a = Dachton in Sechzehnteln. INSTANCE_CUSTOM: Länge, Breite, Traufhöhe und
// Firsthöhe; ein negativer First ist die Spitze eines Turms.

#include "res://src/rendering/weather/surface.gdshaderinc"
#include "res://src/rendering/sky/cloud_light.gdshaderinc"

// Laternen, erleuchtete Fenster, siehe opening.gdshader.
global uniform vec4 town_lights;

const int ROOF_COUNT = 10;
const float BASEMENT = 1.5;
const vec2 PITCH = vec2(3.0, 2.8);
const vec2 WINDOW = vec2(1.25, 1.3);
const float SILL = 1.0;

// Ziegelfarben, Schiefer und Flachdach.
uniform vec3 roof_tones[ROOF_COUNT] : source_color;

varying vec3 world_position;
varying vec3 world_normal;
varying vec2 on_wall;
varying flat vec3 tint;
varying flat vec2 traits; // Zufallswert, Höhe der Fensterreihen (0 = keine)
varying float is_roof;

void vertex() {
	vec4 body = INSTANCE_CUSTOM;
	float rise = abs(body.w);
	bool is_spire = body.w < 0.0;
	bool covers = UV.x > 0.75 || (UV.x > 0.25 && is_spire);
	vec3 place = vec3(VERTEX.x * body.x, min(VERTEX.y, 1.0) * body.z + max(VERTEX.y - 1.0, 0.0) * rise, VERTEX.z * body.y);
	if (is_spire && VERTEX.y > 1.5) {
		place.x = 0.0;
	}
	vec3 normal = NORMAL;
	if (UV.x > 0.75) {
		normal = normalize(vec3(0.0, body.y * 0.5, sign(NORMAL.z) * rise));
		if (rise > 0.0 && !is_spire) {
			// Dachüberstand.
			float over = 0.45;
			place.x += sign(VERTEX.x) * over * 0.7;
			if (VERTEX.y < 1.5) {
				place.z += sign(VERTEX.z) * over;
				place.y -= over * rise / (body.y * 0.5);
			}
		}
	} else if (UV.x > 0.25 && is_spire) {
		normal = normalize(vec3(sign(NORMAL.x) * rise, body.x * 0.5, 0.0));
	}
	VERTEX = place;
	NORMAL = normal;
	on_wall = vec2(abs(NORMAL.x) > 0.5 ? place.z : place.x, place.y - BASEMENT);
	int tone = int(COLOR.a * 16.0 + 0.5);
	tint = covers ? roof_tones[min(tone, ROOF_COUNT - 1)] : linear_color(COLOR.rgb);
	is_roof = covers ? 1.0 : 0.0;
	world_position = (MODEL_MATRIX * vec4(place, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * normal);
	bool has_windows = !is_spire && !(tone == ROOF_COUNT - 1 && body.x > 40.0);
	traits = vec2(weather_hash(MODEL_MATRIX[3].xz * 0.37), has_windows ? body.z - BASEMENT : 0.0);
}

// Anteil eines Bildpunkts der Breite blur, der zwischen from und to liegt.
float span(float at, float from, float to, float blur) {
	return clamp((min(at + blur * 0.5, to) - max(at - blur * 0.5, from)) / blur, 0.0, 1.0);
}

void fragment() {
	vec3 albedo = tint;
	vec3 normal = unit_normal(world_normal);
	float roughness = 0.9;
	vec3 emission = vec3(0.0);
	if (is_roof < 0.5 && traits.y > 0.0) {
		vec2 blur = max(fwidth(on_wall), vec2(0.01));
		vec2 cell = floor(on_wall / PITCH);
		vec2 at = on_wall - cell * PITCH;
		vec2 low = vec2((PITCH.x - WINDOW.x) * 0.5, SILL);
		float sharp = span(at.x, low.x, low.x + WINDOW.x, blur.x) * span(at.y, low.y, low.y + WINDOW.y, blur.y);
		sharp *= step(0.0, cell.y) * step((cell.y + 1.0) * PITCH.y, traits.y + 0.6);
		// Ist ein Bildpunkt größer als der Abstand der Fenster, zählt nur ihr Anteil an der Wand.
		vec2 vague = smoothstep(PITCH * 0.5, PITCH * 1.2, blur);
		float far = max(vague.x, vague.y);
		float share = WINDOW.x * WINDOW.y / (PITCH.x * PITCH.y);
		float glass = mix(sharp, share, far);
		albedo = mix(albedo * (1.0 - 0.12 * smoothstep(0.8, 0.0, on_wall.y)), vec3(0.035, 0.04, 0.045), glass);
		roughness = mix(roughness, 0.25, glass * (1.0 - far));
		float seed = weather_hash(cell + traits.x * 97.0);
		float lit = mix(smoothstep(0.0, 0.02, town_lights.y - seed), town_lights.y, far);
		vec3 lamp = fract(seed * 53.0) < 0.75 ? vec3(1.0, 0.66, 0.34) : vec3(1.0, 0.83, 0.62);
		emission = lamp * glass * lit * mix(0.35, 0.8, fract(seed * 17.0));
	}
	float up = smoothstep(0.05, 0.4, normal.y);
	soak(albedo, roughness, 0.6, ground_weather.x * mix(0.25, 1.0, up));
	float cover = snow_cover(normal.y + 0.12, 0.3, ground_weather.z);
	albedo = mix(albedo, SNOW_COLOR, cover);
	ALBEDO = albedo * cloud_light(world_position, dot(normal, cloud_sun.xyz));
	EMISSION = emission * (1.0 - cover);
	ROUGHNESS = roughness;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
