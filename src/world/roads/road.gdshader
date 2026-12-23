shader_type spatial;
// Fahrbahndecke mit analytisch gezeichneten, stufenlos geglätteten Markierungen.
// UV: x = Abstand zur Mitte, y = Strecke (Meter).
// CUSTOM0: halbe Breite, Markierungsart, Abstand zur Wartelinie am Anfang / Ende.

const int STYLE_NONE = 0;
const int STYLE_TOWN = 1;
const int STYLE_RURAL = 2;
const int STYLE_MOTORWAY = 3;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D crack_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_size = 2.0;
// 1 für Asphalt: Risse, Flickstellen und Fahrspuren.
uniform float wear = 1.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec4 road;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	road = CUSTOM0;
}

// Deckung einer Linie der Breite "width", über die Pixelgröße gemittelt.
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

float markings(vec2 uv, vec2 pixel) {
	int style = int(road.x > 0.0 ? road.y + 0.5 : 0.0);
	float half_width = road.x;
	float paint = 0.0;
	if (style == STYLE_TOWN) {
		paint = line(uv.x, 0.12, pixel.x) * dashes(uv.y, 3.0, 6.0, pixel.y);
	} else if (style == STYLE_RURAL) {
		paint = line(uv.x, 0.12, pixel.x) * dashes(uv.y, 4.0, 8.0, pixel.y);
		paint = max(paint, line(abs(uv.x) - half_width + 0.3, 0.12, pixel.x));
	} else if (style == STYLE_MOTORWAY) {
		// Standstreifen rechts 2,5 m, Randstreifen links 1 m.
		float right_edge = half_width - 2.5;
		float left_edge = -half_width + 1.0;
		float lanes = max(1.0, floor((right_edge - left_edge) / 3.4));
		float lane = (right_edge - left_edge) / lanes;
		paint = max(line(uv.x - right_edge, 0.3, pixel.x), line(uv.x - left_edge, 0.15, pixel.x));
		float position = (uv.x - left_edge) / lane;
		float nearest = round(position);
		if (nearest > 0.5 && nearest < lanes - 0.5) {
			paint = max(paint,
				line((position - nearest) * lane, 0.15, pixel.x) * dashes(uv.y, 6.0, 12.0, pixel.y));
		}
	}
	// Wartelinie auf der Seite des ankommenden Verkehrs.
	float yield_dash = dashes(uv.x, 0.5, 0.25, pixel.x);
	if (uv.x < 0.0) {
		paint = max(paint, line(road.z - 0.35, 0.5, pixel.y) * yield_dash);
	} else {
		paint = max(paint, line(road.w - 0.35, 0.5, pixel.y) * yield_dash);
	}
	return paint;
}

void fragment() {
	vec2 position = world_position.xz;
	vec2 broad = texture(macro_noise, position / 61.0).rg;
	vec2 medium = texture(macro_noise, position / 7.3).rg;
	vec3 surface = texture(albedo_map, position / tile_size).rgb;
	vec3 orm = texture(orm_map, position / tile_size).rgb;
	vec2 bump = texture(normal_map, position / tile_size).xy * 2.0 - 1.0;

	surface *= mix(0.82, 1.16, broad.r) * mix(0.93, 1.07, medium.r);
	float roughness = orm.g;
	if (wear > 0.0) {
		// Ausgebesserte Stücke mit frischem, dunklem Belag.
		float patch_area = smoothstep(0.7, 0.715, texture(macro_noise, position / 43.0 + 0.37).g);
		surface *= mix(1.0, 0.72, patch_area * wear);
		// Rollspuren sind durch Reifenabrieb dunkler und glatter.
		float lane_center = road.x * 0.5;
		float track = exp(-pow((abs(abs(UV.x) - lane_center) - 0.85) / 0.32, 2.0));
		track *= step(2.4, road.x) * wear;
		surface *= 1.0 - 0.1 * track;
		roughness -= 0.06 * track;
		float crack = texture(crack_map, position / 9.0).r * smoothstep(0.45, 0.7, broad.g);
		surface *= 1.0 - 0.55 * crack * wear;
	}
	// Staub sammelt sich am Fahrbahnrand.
	if (road.x > 0.0) {
		float edge = smoothstep(0.7, 0.0, road.x - abs(UV.x)) * medium.g;
		surface = mix(surface, vec3(0.19, 0.17, 0.14), edge * 0.5);
	}

	float paint = markings(UV, max(fwidth(UV), vec2(0.001)));
	paint *= mix(0.72, 1.0, smoothstep(0.2, 0.5, medium.g)) * mix(0.8, 1.0, orm.r);
	ALBEDO = mix(surface, vec3(0.68, 0.68, 0.65), paint);
	AO = orm.r;
	ROUGHNESS = mix(roughness, 0.62, paint);
	SPECULAR = 0.4;
	vec3 normal = normalize(world_normal + vec3(bump.x, 0.0, -bump.y) * (1.0 - paint * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
