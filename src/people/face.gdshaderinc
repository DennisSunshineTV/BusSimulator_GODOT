// Gesicht: Augen, Brauen, Lippen, Bart und Falten. Rechnet in Kopfhöhen: Augen auf y = 0,
// Kinn bei -0,5, z zeigt nach vorn. Setzt person_common.gdshaderinc voraus.

uniform vec3 eye_color : source_color = vec3(0.3, 0.2, 0.12);
uniform vec3 hair_color : source_color = vec3(0.2, 0.13, 0.08);
// Nasenspitze in Kopfhöhen.
uniform vec3 nose_tip = vec3(0.0, -0.15, 0.468);
uniform float nose_width = 0.045;
uniform float lip_size = 1.0;
// Kinder haben im Verhältnis größere Augen und zartere Brauen.
uniform float eye_size = 1.0;
uniform float beard = 0.0;
uniform float age = 0.0;
uniform float feminine = 0.0;
uniform float makeup = 0.0;
// Mundwinkel: -1 hängend, 1 freundlich.
uniform float mood = 0.3;
// Versetzt Blinzeln und Blick von Mensch zu Mensch.
uniform float rhythm = 0.0;

const vec2 EYE = vec2(0.137, 0.0);

struct Face {
	vec3 albedo;
	float roughness;
	float specular;
	float height;      // Kopfhöhen
	float wet;         // 1 auf dem Augapfel
	vec2 ball;         // Lage auf dem Augapfel, -1 bis 1
};

float blink() {
	float beat = TIME * 0.27 + rhythm * 7.0;
	float number = floor(beat);
	float at = fract(beat) - 0.15 - 0.6 * grain_hash(vec2(number, rhythm * 91.0));
	return smoothstep(0.034, 0.012, abs(at));
}

vec2 gaze() {
	float beat = TIME * 0.45 + rhythm * 13.0;
	vec2 here = vec2(grain_hash(vec2(floor(beat), 3.0 + rhythm)), grain_hash(vec2(floor(beat), 9.0 + rhythm)));
	return (here - 0.5) * vec2(0.022, 0.008);
}

void paint_eye(inout Face face, vec3 at, float blur) {
	float outward = sign(at.x);
	vec2 e = (vec2(abs(at.x), at.y) - EYE) / eye_size;
	e.y -= e.x * 0.06;
	if (abs(e.x) > 0.13 || abs(e.y) > 0.13) {
		return;
	}
	vec3 skin = face.albedo;
	// Augenhöhle und Tränensack.
	face.albedo *= 1.0 - 0.2 * exp(-dot(e / vec2(0.1, 0.05), e / vec2(0.1, 0.05))) * vec3(0.7, 1.0, 0.95);
	face.albedo *= 1.0 - (0.08 + 0.12 * age) * bump(e.y + 0.05, 0.016) * smoothstep(0.09, 0.03, abs(e.x));
	face.height -= (0.0016 + 0.002 * age) * bump(e.y + 0.043 + e.x * e.x * 2.2, 0.006) * smoothstep(0.075, 0.03, abs(e.x));
	float along = e.x / 0.067;
	float arch = max(1.0 - pow(abs(along + 0.08), 2.3), 0.0);
	float upper = mix(0.0205 + 0.0045 * feminine - 0.003 * age, -0.012, blink()) * arch;
	float lower = -0.0175 * max(1.0 - pow(abs(along - 0.1), 2.6), 0.0);
	float open = min(upper - e.y, e.y - lower);
	float ball = inside(open, blur) * step(abs(along), 1.0);
	// Augapfel.
	vec2 pupil = vec2(e.x * outward, e.y - 0.003) - gaze();
	float radius = length(pupil);
	float turn = atan(pupil.y, pupil.x);
	vec3 white = vec3(0.56, 0.52, 0.49) * (1.0 - 0.3 * smoothstep(0.02, 0.066, abs(e.x)));
	white = mix(white, vec3(0.55, 0.28, 0.25), smoothstep(-0.8, -1.0, along) * 0.7);
	float fibers = 0.75 + 0.5 * grain(vec2(turn * 9.0, radius * 160.0));
	vec3 iris = eye_color * fibers * mix(1.5, 0.75, smoothstep(0.011, 0.024, radius));
	iris *= 1.0 - 0.75 * smoothstep(0.0205, 0.0265, radius);
	iris *= smoothstep(0.0095 - blur, 0.0095 + blur, radius);
	vec3 eyeball = mix(white, iris, inside(0.0268 - radius, blur * 1.2 + 0.0008));
	// Schatten der Lider und Wimpern auf dem Augapfel.
	eyeball *= mix(0.42, 1.0, smoothstep(0.0, 0.017, upper - e.y)) * mix(0.75, 1.0, smoothstep(0.0, 0.006, e.y - lower));
	face.albedo = mix(face.albedo, eyeball, ball);
	face.wet = ball;
	face.ball = vec2(e.x * outward, e.y) / 0.0585;
	// Wimpernkranz, Lidfalte.
	vec3 lash = mix(vec3(0.03, 0.022, 0.018), hair_color * 0.2, 0.3);
	float reach = smoothstep(1.12, 0.85, abs(along));
	float line = inside(0.0048 + 0.0035 * makeup - abs(e.y - upper - 0.003), blur + 0.001) * reach;
	face.albedo = mix(face.albedo, lash, line * (0.72 + 0.28 * makeup) * (1.0 - ball));
	float under = inside(0.0022 - abs(e.y - lower + 0.0016), blur + 0.0012) * reach;
	face.albedo = mix(face.albedo, lash, under * (0.28 + 0.4 * makeup) * (1.0 - ball));
	float crease = bump(e.y - upper - 0.019 + 0.004 * age, 0.0042) * smoothstep(1.25, 0.7, abs(along));
	face.albedo *= 1.0 - 0.34 * crease * vec3(0.8, 1.0, 1.0);
	face.height -= 0.004 * crease;
	face.albedo = mix(face.albedo, skin * vec3(0.72, 0.6, 0.62), makeup * 0.5 * smoothstep(0.03, 0.0, e.y - upper) * step(upper, e.y) * reach);
}

void paint_brow(inout Face face, vec3 at, float blur) {
	vec2 e = vec2(abs(at.x), at.y) - vec2(EYE.x, 0.087 + 0.008 * feminine);
	float along = (e.x + 0.082) / 0.178;
	if (along < -0.1 || along > 1.1 || abs(e.y) > 0.08) {
		return;
	}
	float middle = 0.026 * (1.0 - pow(abs(along - 0.62) / 0.62, 2.0)) - 0.014;
	float half_width = mix(0.0145, 0.0045, smoothstep(0.35, 1.0, along)) * mix(1.12, 0.72, feminine) * smoothstep(-0.02, 0.12, along);
	half_width *= 1.0 - 2.2 * (eye_size - 1.0);
	float hairs = grain(vec2(e.x * 260.0 - e.y * 330.0, e.y * 60.0 + e.x * 30.0));
	float cover = smoothstep(half_width + 0.004 + blur, half_width - 0.006, abs(e.y - middle) + (hairs - 0.5) * 0.009);
	cover *= smoothstep(1.02, 0.9, along) * smoothstep(-0.02, 0.06, along);
	vec3 color = hair_color * mix(0.55, 0.8, smoothstep(0.1, 0.5, hair_color.g));
	face.albedo = mix(face.albedo, color * (0.7 + 0.5 * hairs), cover * mix(0.82, 0.68, feminine));
	face.height += 0.002 * cover;
	face.roughness = mix(face.roughness, 0.65, cover);
}

float paint_lips(inout Face face, vec3 at, float blur) {
	float x = abs(at.x);
	if (x > 0.14 || at.y > -0.2 || at.y < -0.39) {
		return 0.0;
	}
	float corner = 0.096 + 0.004 * feminine;
	float line = -0.2935 + 0.0065 * mood * smoothstep(0.02, corner, x) + 0.002 * bump(x, 0.02);
	float taper = pow(max(1.0 - pow(x / corner, 2.2), 0.0), 0.75);
	float upper = line + (0.0255 * lip_size - 0.0055 * bump(x, 0.014)) * taper;
	float lower = line - 0.033 * lip_size * taper;
	float lips = inside(min(upper - at.y, at.y - lower), blur + 0.003);
	vec3 tone = face.albedo * mix(vec3(0.86, 0.62, 0.6), vec3(0.84, 0.46, 0.46), 0.35 + 0.65 * max(feminine * 0.6, makeup));
	tone *= 0.92 + 0.16 * grain(vec2(at.x * 240.0, at.y * 30.0));
	face.albedo = mix(face.albedo, tone, lips * 0.88);
	face.roughness = mix(face.roughness, 0.34 - 0.1 * makeup, lips);
	float gap = bump(at.y - line, 0.0032 + blur * 0.5) * smoothstep(corner + 0.012, corner - 0.012, x);
	face.albedo *= 1.0 - 0.72 * gap;
	face.height -= 0.004 * gap;
	// Mundwinkel und Schatten unter der Unterlippe.
	face.albedo *= 1.0 - 0.25 * bump(x - corner, 0.012) * bump(at.y - line, 0.012);
	face.albedo *= 1.0 - 0.14 * bump(at.y + 0.356, 0.016) * smoothstep(0.09, 0.03, x);
	return lips;
}

void paint_beard(inout Face face, vec3 at, float lips) {
	float x = abs(at.x);
	// Wangenlinie von den Koteletten zum Mundwinkel, dazu der Oberlippenbart.
	float cheek = mix(-0.255, -0.02, smoothstep(0.1, 0.29, x + max(0.1 - at.z, 0.0) * 0.8));
	float area = smoothstep(0.03, -0.03, at.y - cheek) * smoothstep(-0.62, -0.5, at.y);
	area *= smoothstep(-0.02, 0.06, at.z + 0.02);
	float moustache = smoothstep(0.012, -0.012, at.y + 0.205) * smoothstep(0.125, 0.09, x) * step(-0.3, at.y);
	area = max(area, moustache) * (1.0 - lips);
	area *= 1.0 - 0.75 * bump(x, 0.012) * smoothstep(-0.27, -0.24, at.y);
	float hairs = grain(vec2(at.x * 330.0, at.y * 210.0)) * 0.6 + grain(vec2(at.x * 90.0, at.y * 70.0 + at.z * 90.0)) * 0.4;
	float full = smoothstep(0.25, 0.75, beard);
	float cover = area * mix(beard * 1.4, smoothstep(0.12, 0.5, hairs + beard * 0.5), full);
	face.albedo = mix(face.albedo, mix(face.albedo * 0.62, hair_color * (0.55 + 0.6 * hairs), full), clamp(cover, 0.0, 0.95));
	face.height += 0.004 * full * cover * hairs;
	face.roughness = mix(face.roughness, 0.7, cover * full);
}

void paint_wrinkles(inout Face face, vec3 at) {
	float x = abs(at.x);
	float worn = smoothstep(0.35, 1.0, age);
	// Falte von den Nasenflügeln zu den Mundwinkeln.
	float path = mix(0.062, 0.122, smoothstep(-0.17, -0.3, at.y));
	float fold = bump(x - path, 0.012) * smoothstep(-0.155, -0.19, at.y) * smoothstep(-0.34, -0.28, at.y) * step(0.1, at.z);
	face.height -= 0.007 * fold * (0.18 + 0.82 * age);
	face.albedo *= 1.0 - 0.16 * fold * (0.15 + age) * vec3(0.7, 1.0, 1.0);
	// Stirn und Augenwinkel.
	float brow = smoothstep(0.11, 0.15, at.y) * smoothstep(0.29, 0.23, at.y) * smoothstep(0.22, 0.12, x);
	float lines = pow(0.5 + 0.5 * sin((at.y + 0.012 * sin(at.x * 21.0)) * 190.0), 4.0);
	vec2 corner = vec2(x - 0.205, at.y - 0.002);
	float rays = pow(0.5 + 0.5 * sin(atan(corner.y, corner.x) * 11.0), 3.0) * smoothstep(0.0, 0.012, corner.x) * smoothstep(0.06, 0.02, length(corner));
	face.height -= 0.0032 * worn * (brow * lines + rays);
	face.albedo *= 1.0 - 0.14 * worn * (brow * lines + rays);
}

Face paint_face(vec3 at, vec3 skin, float blur) {
	Face face = Face(skin, 0.5, 0.42, 0.0, 0.0, vec2(0.0));
	float x = abs(at.x);
	float front = smoothstep(0.02, 0.2, at.z);
	// Durchblutung: Wangen, Nase und Kinn röter, Stirn gelblicher, Bartzone kühler.
	float rosy = 0.55 * exp(-pow((x - 0.18) / 0.075, 2.0) - pow((at.y + 0.12) / 0.075, 2.0));
	rosy += 0.6 * exp(-pow(x / 0.05, 2.0) - pow((at.y - nose_tip.y) / 0.05, 2.0));
	rosy += 0.25 * exp(-pow(x / 0.08, 2.0) - pow((at.y + 0.43) / 0.05, 2.0));
	rosy *= front;
	face.albedo *= mix(vec3(1.0), vec3(1.06, 0.8, 0.78), rosy * (0.75 + 0.35 * makeup));
	face.albedo *= mix(vec3(1.0), vec3(0.985, 1.0, 0.95), smoothstep(0.1, 0.2, at.y) * front);
	face.roughness -= 0.09 * front * smoothstep(0.09, 0.03, x);
	if (at.z < 0.02) {
		return face;
	}
	float lips = paint_lips(face, at, blur);
	paint_beard(face, at, lips);
	paint_wrinkles(face, at);
	paint_brow(face, at, blur);
	paint_eye(face, at, blur);
	// Nasenlöcher und Falte am Nasenflügel.
	vec2 hole = vec2(x - 0.024, at.y - nose_tip.y + 0.047) / vec2(0.0165, 0.011);
	face.albedo *= 1.0 - 0.8 * smoothstep(1.3, 0.5, length(hole)) * step(0.3, at.z);
	float wing = bump(length(vec2(x - nose_width * 1.05, (at.y - nose_tip.y + 0.02) * 1.1)) - 0.034, 0.006) * smoothstep(nose_width, nose_width * 1.5, x);
	face.albedo *= 1.0 - 0.2 * wing;
	return face;
}
