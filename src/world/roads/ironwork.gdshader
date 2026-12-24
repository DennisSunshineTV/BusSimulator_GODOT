shader_type spatial;
render_mode depth_draw_never;
// Deckel und Roste aus Gusseisen, ganz aus Abständen gezeichnet.
// UV: Meter ab der Mitte, x quer und y längs. COLOR: Art / 10 (Ironwork.Kind), Zufallszahl.

#include "res://src/rendering/weather/surface.gdshaderinc"

const int MANHOLE = 0;
const int GULLY = 1;
const int VALVE = 2;
const int HYDRANT = 3;

const vec3 IRON = vec3(0.062, 0.056, 0.052);
const vec3 RUST = vec3(0.12, 0.062, 0.035);
const vec3 FILL = vec3(0.105, 0.1, 0.092);
const vec3 TAR = vec3(0.028, 0.028, 0.029);

uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Etwas näher am Betrachter flimmert der Deckel nicht mit der Fahrbahn darunter.
	vec3 toward = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - world_position;
	VERTEX += normalize(toward) * (0.01 + length(toward) * 0.0006);
}

float box(vec2 p, vec2 size) {
	vec2 d = abs(p) - size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Erhabene Stellen (0 bis 1) auf dem Deckel.
float raised(vec2 p, int kind, float seed) {
	const float SOFT = 0.004;
	if (kind == MANHOLE) {
		float r = length(p);
		float ring = smoothstep(0.012, 0.012 - SOFT, abs(r - 0.372)) + smoothstep(0.014, 0.014 - SOFT, abs(r - 0.328));
		if (seed < 0.55) {
			// Betonfüllung mit Lüftungsöffnungen im Kranz.
			ring += smoothstep(0.009, 0.009 - SOFT, abs(r - 0.232));
			float turn = atan(p.y, p.x) / TAU * 16.0;
			float hole = max(abs(fract(turn) - 0.5) * r * TAU / 16.0 - 0.026, abs(r - 0.28) - 0.016);
			ring += (1.0 - smoothstep(0.0, SOFT, -hole)) * step(0.241, r) * step(r, 0.316) * 0.8;
		} else {
			// Geschlossener Gussdeckel mit Würfelmuster.
			vec2 grid = abs(fract(p / 0.062) - 0.5) * 0.062;
			ring += smoothstep(0.022, 0.022 - SOFT, max(grid.x, grid.y)) * step(r, 0.306);
		}
		return clamp(ring, 0.0, 1.0);
	}
	if (kind == GULLY) {
		float frame = smoothstep(-0.02 - SOFT, -0.02, box(p, vec2(0.15, 0.245)));
		float bars = smoothstep(0.013, 0.013 - SOFT, abs(fract(p.y / 0.052) - 0.5) * 0.052);
		return max(frame, max(bars, smoothstep(0.013, 0.013 - SOFT, abs(p.x))));
	}
	if (kind == VALVE) {
		float r = length(p);
		float ring = smoothstep(0.009, 0.009 - SOFT, abs(r - 0.094));
		return max(ring, smoothstep(0.012, 0.012 - SOFT, abs(p.x)) * step(r, 0.055));
	}
	if (kind == HYDRANT) {
		float d = length(vec2(max(abs(p.x) - 0.055, 0.0), p.y));
		float ring = smoothstep(0.01, 0.01 - SOFT, abs(d - 0.125));
		return max(ring, smoothstep(0.012, 0.012 - SOFT, abs(p.y)) * step(abs(p.x), 0.08));
	}
	vec2 leaf = vec2(p.x, abs(p.y) - 0.29);
	return smoothstep(-0.022, -0.022 + SOFT, box(leaf, vec2(0.36, 0.285)));
}

void fragment() {
	int kind = int(max(COLOR.r, 0.0) * 10.0 + 0.5);
	float seed = clamp(COLOR.g, 0.0, 1.0);
	vec2 p = UV;
	float r = length(p);
	float pixel = max(length(fwidth(UV)) * 0.7, 0.0005);
	// Abstand zum Rand des Deckels und der Fläche, die beim Einbau erneuert wurde.
	float edge = 0.0;
	float collar = 1.0;
	bool is_filled = false;
	if (kind == MANHOLE) {
		edge = r - 0.39;
		collar = seed * 5.0 - floor(seed * 5.0) < 0.6 ? r - 0.56 : box(p, vec2(0.56));
		is_filled = seed < 0.55 && r < 0.223;
	} else if (kind == GULLY) {
		edge = box(p, vec2(0.15, 0.245));
	} else if (kind == VALVE) {
		edge = r - 0.105;
	} else if (kind == HYDRANT) {
		edge = length(vec2(max(abs(p.x) - 0.055, 0.0), p.y)) - 0.14;
	} else {
		edge = box(p, vec2(0.37, 0.585));
		is_filled = box(vec2(p.x, abs(p.y) - 0.29), vec2(0.34, 0.265)) < 0.0;
	}
	float shape = clamp(0.5 - edge / pixel, 0.0, 1.0);
	float around = clamp(0.5 - collar / pixel, 0.0, 1.0);
	float seam = clamp((0.018 - abs(collar)) / pixel + 0.5, 0.0, 1.0) * min(1.0, 0.036 / pixel);
	float gap = clamp((0.007 - abs(edge)) / pixel + 0.5, 0.0, 1.0) * min(1.0, 0.014 / pixel);

	vec2 noise = texture(macro_noise, world_position.xz / 1.7).rg;
	float sharp = clamp(0.012 / pixel, 0.0, 1.0);
	float height = mix(0.55, raised(p, kind, seed), sharp);
	vec3 albedo = mix(IRON * 0.35, IRON * 1.5, height);
	float metal = 0.5 * height;
	float roughness = mix(0.85, 0.42, height);
	albedo = mix(albedo, RUST, smoothstep(0.45, 0.8, noise.r) * 0.5);
	if (is_filled) {
		albedo = FILL * mix(0.75, 1.2, noise.g) * mix(0.85, 1.12, texture(macro_noise, world_position.xz / 0.21).r);
		metal = 0.0;
		roughness = 0.88;
	} else if (kind == GULLY) {
		// Zwischen den Stäben ist es dunkel.
		albedo = mix(vec3(0.004), albedo, smoothstep(0.2, 0.7, height));
	}
	vec3 bed = vec3(0.052, 0.052, 0.054) * mix(0.85, 1.2, noise.g);
	albedo = mix(bed, albedo, shape);
	roughness = mix(0.9, roughness, shape);
	metal *= shape;
	float dark = max(gap, seam);
	albedo = mix(albedo, TAR * 0.6, dark);

	vec3 up = unit_normal(world_normal);
	vec3 normal = up;
	if (sharp > 0.05 && shape > 0.0 && !is_filled) {
		const float STEP = 0.003;
		vec2 slope = vec2(
			raised(p + vec2(STEP, 0.0), kind, seed) - raised(p - vec2(STEP, 0.0), kind, seed),
			raised(p + vec2(0.0, STEP), kind, seed) - raised(p - vec2(0.0, STEP), kind, seed));
		vec3 step_x = dFdx(world_position);
		vec3 step_y = dFdy(world_position);
		vec2 uv_x = dFdx(UV);
		vec2 uv_y = dFdy(UV);
		float turn = uv_x.x * uv_y.y - uv_y.x * uv_x.y;
		if (abs(turn) > 1e-12) {
			vec3 side = normalize((step_x * uv_y.y - step_y * uv_x.y) / turn);
			vec3 ahead = normalize((step_y * uv_x.x - step_x * uv_y.x) / turn);
			normal = normalize(up - (side * slope.x + ahead * slope.y) * 0.5 * sharp * shape);
		}
	}

	float wet = ground_weather.x;
	soak(albedo, roughness, mix(0.6, 0.2, metal), wet);
	// Unter Kanaldeckeln ist es wärmer, der Schnee taut dort zuerst.
	float melt = kind == MANHOLE ? 0.45 : 0.15;
	float cover = snow_cover(up.y, noise.g, max(ground_weather.w - melt * shape, 0.0));
	lay_snow(albedo, roughness, metal, cover);
	ALBEDO = albedo;
	METALLIC = metal;
	ROUGHNESS = roughness;
	SPECULAR = mix(0.4, 0.5, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(normal, up, cover)), 0.0)).xyz);
	ALPHA = max(shape, max(around * 0.75, dark));
}
