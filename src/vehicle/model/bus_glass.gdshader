shader_type spatial;
// Ohne Schatten: Auf fast durchsichtigem Glas sieht man sie nicht, sie kosten aber so viel wie auf Beton.
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
// Verklebte Scheibe: getönt, mit schwarzem Siebdruckrand und Punktverlauf. Bei Niederschlag
// liegen Tropfen darauf, die das Bild dahinter brechen; die Wischer räumen sie ab.
// UV in Metern ab der Ecke oben links, COLOR.rg = Größe in Metern / 10.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(0.02, 0.03, 0.03);
uniform float opacity = 0.45;
const float BORDER = 0.05;
// Wasser auf ungewischten Flächen und Stärke des Niederschlags.
uniform float water = 0.0;
uniform float rate = 0.0;
// Fahrtwind drückt ablaufende Tropfen nach hinten (Meter je Sekunde).
uniform float airflow = 0.0;
uniform bool has_wipers = false;
// Drehpunkt: Abstand zur Mitte, Höhe über der Unterkante; Armlänge, halbe Blattlänge.
uniform vec4 wiper = vec4(0.62, 0.0, 0.84, 0.56);
uniform vec2 wiper_angles = vec2(0.65, 2.3);
// Hub 0 bis 1, Richtung, Ruhezeit und Hubdauer in Sekunden.
uniform vec4 wiper_state = vec4(0.0, 1.0, 100.0, 1.0);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Sekunden seit dem letzten Überstreichen durch einen Wischer.
float unwiped_seconds(vec2 place, vec2 size) {
	float seconds = 1000.0;
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		float x = (place.x - size.x * 0.5) * side - wiper.x;
		float y = size.y - place.y - wiper.y;
		float turn = x / wiper.z;
		if (abs(turn) > 1.0) {
			continue;
		}
		float angle = acos(turn);
		float share = (angle - wiper_angles.x) / (wiper_angles.y - wiper_angles.x);
		if (share < 0.0 || share > 1.0 || abs(y - sin(angle) * wiper.z) > wiper.w) {
			continue;
		}
		float at = acos(1.0 - 2.0 * share) / PI;
		float now = wiper_state.x;
		float strokes;
		if (wiper_state.y > 0.0) {
			strokes = at <= now ? now - at : now + at;
		} else {
			strokes = at >= now ? at - now : 2.0 - now - at;
		}
		float pause = wiper_state.y > 0.0 && at > now ? wiper_state.z : 0.0;
		seconds = min(seconds, strokes * wiper_state.w + pause);
	}
	return seconds;
}

// Tropfen eines Rasters: Lage im Tropfen (xy) und Deckung (z).
vec3 drops(vec2 place, float cell_size, float amount, float seed) {
	vec2 p = place / cell_size;
	vec2 cell = floor(p);
	float chance = hash(cell + seed);
	if (chance > amount) {
		return vec3(0.0);
	}
	float size = mix(0.16, 0.42, hash(cell + seed + 9.0)) * smoothstep(0.0, 0.12, amount - chance);
	vec2 center = 0.5 + (vec2(hash(cell + seed + 3.0), hash(cell + seed + 5.0)) - 0.5) * (1.0 - size * 2.0);
	vec2 local = (fract(p) - center) / max(size, 0.01);
	// Unrunde Ränder.
	local *= 1.0 + 0.16 * sin(atan(local.y, local.x) * 3.0 + chance * 40.0);
	local.y *= 0.86;
	return vec3(local, 1.0 - smoothstep(0.82, 1.0, length(local)));
}

// Ablaufende Tropfen mit dünner Spur.
vec3 rivulets(vec2 place, float amount) {
	const float WIDTH = 0.05;
	float column = floor(place.x / WIDTH);
	float chance = hash(vec2(column, 71.0));
	if (chance > amount * 0.8) {
		return vec3(0.0);
	}
	float pace = mix(0.06, 0.22, hash(vec2(column, 13.0)));
	float along = place.y - TIME * pace + chance * 9.0;
	float period = 0.55 + chance * 0.5;
	float local_y = mod(along, period);
	float wander = sin(place.y * 9.0 + column * 5.0) * 0.007 + sin(place.y * 23.0 + column) * 0.003;
	float x = place.x - (column + 0.5) * WIDTH - wander;
	vec2 head = vec2(x, local_y - period + 0.03) / vec2(0.006, 0.0085);
	float drop = 1.0 - smoothstep(0.75, 1.0, length(head));
	float trail = (1.0 - smoothstep(0.0012, 0.0026, abs(x))) * smoothstep(period - 0.32, period - 0.04, local_y);
	if (drop > 0.0) {
		return vec3(head, drop);
	}
	return vec3(x / 0.0026, 0.0, trail * 0.55);
}

void fragment() {
	vec2 size = COLOR.rg * 10.0;
	vec2 inside = min(UV, size - UV);
	float edge = min(inside.x, inside.y);
	float blur = max(fwidth(edge), 0.0005);
	float frame = 1.0 - smoothstep(BORDER - blur, BORDER, edge);
	// Punktraster läuft nach innen aus; aus der Ferne wird es zum Grauverlauf.
	float fade = clamp(1.0 - (edge - BORDER) / 0.035, 0.0, 1.0);
	vec2 cell = fract(UV / 0.007) - 0.5;
	float dots = 1.0 - smoothstep(0.0, 0.12, length(cell) - 0.55 * fade);
	float coarse = clamp(max(fwidth(UV.x), fwidth(UV.y)) / 0.004, 0.0, 1.0);
	frame = max(frame, step(BORDER, edge) * step(0.001, fade) * mix(dots, fade * 0.6, coarse));
	float facing = abs(dot(NORMAL, VIEW));
	float fresnel = pow(1.0 - facing, 5.0);
	vec3 color = mix(tint, vec3(0.012), frame);
	float alpha = clamp(mix(opacity, 1.0, max(frame, fresnel)), 0.0, 1.0);
	vec3 emission = vec3(0.0);

	if (water > 0.002) {
		float amount = water;
		if (has_wipers) {
			amount = min(amount, unwiped_seconds(UV, size) * (0.05 + rate * 0.4));
		}
		vec2 place = UV;
		float texel = max(fwidth(UV.x), fwidth(UV.y));
		vec3 drop = rivulets(place + vec2(0.0, airflow * 0.002), smoothstep(0.35, 1.0, amount));
		if (drop.z < 0.3) {
			drop = drops(place, 0.034, amount * 0.42, 0.0);
		}
		if (drop.z < 0.3) {
			drop = drops(place + 0.013, 0.017, amount * 0.6, 40.0);
		}
		if (drop.z < 0.3) {
			drop = drops(place + 0.007, 0.0085, amount * 0.75, 90.0);
		}
		// Aus der Ferne bleibt nur ein feuchter Schleier.
		float near = 1.0 - smoothstep(0.0025, 0.007, texel);
		float cover = drop.z * near;
		if (cover > 0.01) {
			// Wie eine kleine Kugellinse: kopfstehendes, stark verkleinertes Umfeld.
			mat2 to_screen = inverse(mat2(dFdx(UV), dFdy(UV)));
			vec2 bend = to_screen * drop.xy;
			float reach = min(length(drop.xy), 1.0);
			vec2 shift = length(bend) > 0.0 ? normalize(bend) * reach * reach * 0.16 : vec2(0.0);
			shift.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
			vec3 seen = textureLod(screen, clamp(SCREEN_UV - shift, 0.001, 0.999), 2.0).rgb;
			float rim = 1.0 - 0.5 * smoothstep(0.55, 1.0, reach);
			emission = seen * rim * (1.0 - opacity * 0.8) * cover * (1.0 - frame);
			alpha = max(alpha, cover);
			color *= 1.0 - cover;
		}
		alpha = max(alpha, (1.0 - near) * water * 0.12);
	}
	ALBEDO = color;
	EMISSION = emission / max(alpha, 0.001);
	ALPHA = alpha;
	PREMUL_ALPHA_FACTOR = alpha;
	ROUGHNESS = 0.03;
	// Von innen spiegelt sich nur der dunkle Wagen in der Scheibe, nicht der Himmel darüber.
	SPECULAR = FRONT_FACING ? 0.55 : 0.12;
}
