// Altersspuren einer Asphaltdecke: Ausbesserungen, Leitungsgräben, Nähte und vergossene Risse.
// Setzt "macro_noise" und pattern.gdshaderinc voraus.

uniform sampler2D crack_map : filter_linear_mipmap_anisotropic, repeat_enable;

struct Asphalt {
	// Quer ab dem linken Rand und längs, in Metern.
	vec2 place;
	vec2 pixel;
	// Breite der Fahrbahn; 0 auf Kreuzungen und Höfen.
	float width;
	// Von frisch (0) bis vielfach geflickt (1).
	float age;
	// Zufallsbasis der Straße.
	float seed;
	bool in_town;
	// Autobahnen erhalten ganze neue Decken statt einzelner Flicken.
	bool is_patched;
};

// Legt ein rechteckig ausgeschnittenes Stück mit anderem Belag und vergossener Naht ein.
void lay_repair(
	inout vec3 albedo, inout float tar, vec2 offset, vec2 half_size, vec2 pixel, float tone
) {
	vec2 inside = clamp((half_size - abs(offset)) / pixel + 0.5, 0.0, 1.0);
	float seam = max(
		line(abs(offset.x) - half_size.x, 0.04, pixel.x) * inside.y,
		line(abs(offset.y) - half_size.y, 0.04, pixel.y) * inside.x);
	albedo *= mix(1.0, tone, inside.x * inside.y);
	tar = max(tar * (1.0 - inside.x * inside.y), seam);
}

float wobble(float along, float period, float shift) {
	return textureLod(macro_noise, vec2(along / period, shift), 0.0).r - 0.5;
}

void add_repairs(inout vec3 albedo, inout float tar, Asphalt road_top) {
	const float STRETCH = 57.0;
	const float LOT = 17.0;
	bool is_road = road_top.width > 0.0;
	vec2 place = road_top.place;
	float seed = road_top.seed;
	// Leitungsgraben längs der Straße und Hausanschlüsse quer dazu.
	if (is_road && road_top.in_town && fract(seed * 13.7) < 0.55) {
		float part = floor(place.y / STRETCH);
		vec3 trench = dice(vec2(part, seed * 71.0));
		float center = mix(0.8, road_top.width - 0.8, fract(seed * 29.3));
		float tone = mix(0.66, 1.0, trench.y);
		if (trench.x < 0.25 + road_top.age * 0.6) {
			float reach = STRETCH * mix(0.3, 0.5, trench.z);
			vec2 offset = vec2(place.x - center, place.y - (part + 0.5) * STRETCH);
			lay_repair(albedo, tar, offset, vec2(0.36, reach), road_top.pixel, tone);
		}
		float lot = floor(place.y / LOT);
		vec3 branch = dice(vec2(lot, seed * 53.0 + 5.0));
		if (branch.x < road_top.age * 0.45) {
			float side = branch.y < 0.5 ? 0.0 : road_top.width;
			vec2 offset = place - vec2((center + side) * 0.5, (lot + 0.2 + 0.6 * branch.z) * LOT);
			vec2 half_size = vec2(abs(center - side) * 0.5, 0.28);
			lay_repair(albedo, tar, offset, half_size, road_top.pixel, mix(0.7, 1.0, fract(branch.z * 7.0)));
		}
	}
	vec2 field = vec2(is_road ? road_top.width : 11.0, 12.0);
	vec2 cell = floor(place / field);
	vec3 choice = dice(cell + seed * 91.7);
	if (road_top.is_patched && choice.x < road_top.age * 0.55) {
		vec3 spot = dice(cell.yx * 1.7 + seed * 37.3 + 11.1);
		vec2 half_size = vec2(mix(0.4, 1.2, choice.y), mix(0.5, 2.3, choice.z * choice.z));
		half_size = min(half_size, field * 0.5);
		// Viele Flickstellen reichen bis an die Rinne.
		float across = is_road ? smoothstep(0.25, 0.75, spot.x) : spot.x;
		vec2 center = mix(half_size, field - half_size, vec2(across, spot.y));
		lay_repair(albedo, tar, place - cell * field - center, half_size, road_top.pixel, mix(0.62, 1.04, spot.z));
	}
}

// Mit Bitumen vergossene Risse, längs in den Rollspuren und quer über die Fahrbahn.
float sealed_cracks(Asphalt road_top) {
	const float BAND = 0.05;
	const float FIELD = 9.0;
	float amount = smoothstep(0.45, 0.95, road_top.age);
	float width = road_top.width > 0.0 ? road_top.width : 14.0;
	vec2 place = road_top.place;
	float seed = road_top.seed;
	float result = 0.0;
	if (amount <= 0.0) {
		return 0.0;
	}
	float here = textureLod(macro_noise, vec2(place.y / 230.0, seed + 0.61), 0.0).g;
	float drift = wobble(place.y, 47.0, seed) * 2.6 + wobble(place.y, 7.0, seed + 0.3) * 0.35;
	float center = width * (fract(seed * 5.3) < 0.5 ? 0.27 : 0.73) + drift;
	float ends = smoothstep(0.62 - 0.2 * amount, 0.64 - 0.2 * amount, here);
	result = line(place.x - center, BAND, road_top.pixel.x) * ends * step(0.0, road_top.width - 0.1);
	float cell = floor(place.y / FIELD);
	vec3 choice = dice(vec2(cell, seed * 43.0 + 2.0));
	if (choice.x < amount * 0.45) {
		float bend = wobble(place.x, 13.0, choice.z) * 1.5 + wobble(place.x, 2.3, choice.y) * 0.14;
		float offset = place.y - (cell + 0.3 + 0.4 * choice.y) * FIELD - bend;
		float from = choice.z < 0.35 ? width * 0.5 : 0.0;
		float to = choice.z > 0.7 ? width * 0.55 : width;
		float within = step(from, place.x) * step(place.x, to);
		result = max(result, line(offset, BAND, road_top.pixel.y) * within);
	}
	return result;
}

void age_asphalt(inout vec3 albedo, inout float roughness, Asphalt road_top, vec2 position, vec2 noise) {
	float age = road_top.age;
	// Auf Jahre abgefahrenem Asphalt heben sich die Körner weniger ab.
	albedo = mix(albedo, vec3(dot(albedo, vec3(0.333)) * 0.35 + 0.041), 0.35 + 0.2 * age);
	// Frisches Bitumen ist fast schwarz, abgefahrenes gibt das helle Gestein frei.
	albedo *= mix(vec3(0.72, 0.73, 0.75), vec3(1.5, 1.45, 1.36), age);
	float tar = 0.0;
	add_repairs(albedo, tar, road_top);
	float crack = texture(crack_map, position / 9.0).r;
	crack *= smoothstep(0.42, 0.68, noise.y) * smoothstep(0.35, 0.8, age);
	albedo *= 1.0 - 0.6 * crack;
	if (road_top.width > 4.8) {
		// Naht zwischen den beiden Fertigerbahnen.
		float shift = road_top.place.x - road_top.width * 0.5 - 0.19 - wobble(road_top.place.y, 13.0, 0.2) * 0.05;
		tar = max(tar, line(shift, 0.016, road_top.pixel.x) * smoothstep(0.2, 0.6, age) * 0.7);
	}
	tar = max(tar, sealed_cracks(road_top));
	albedo = mix(albedo, vec3(0.02, 0.02, 0.021), tar * 0.86);
	roughness = mix(roughness, 0.42, tar);
}
