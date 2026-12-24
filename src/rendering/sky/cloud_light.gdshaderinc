// Wandernde Wolkenschatten. Die Sonne der Szene ist schon so weit gedämpft, wie es am Ort der
// Kamera nötig ist; hier wird nur der Unterschied dazu ausgeglichen.

// Lichtdurchlass der Wolken, siehe cloud_shadow.gdshader.
global uniform sampler2D cloud_shadow : filter_linear, repeat_enable;
// Verschiebung des Musters (xy), Durchlass am Ort der Kamera (z), Stärke der Sonne gegenüber dem
// Himmelslicht (w).
global uniform vec4 cloud_frame;
// Richtung zur Sonne (xyz), Kehrwert der Musterbreite (w).
global uniform vec4 cloud_sun;

// Helligkeit gegenüber dem Licht, mit dem die Szene rechnet; "facing" ist der Einfall der Sonne.
float cloud_light(vec3 place, float facing) {
	float direct = max(facing, 0.0) * cloud_frame.w;
	vec2 at = place.xz - cloud_sun.xz / max(cloud_sun.y, 0.05) * place.y + cloud_frame.xy;
	float gap = textureLod(cloud_shadow, at * cloud_sun.w, 0.0).r;
	return (1.0 + direct * gap) / (1.0 + direct * cloud_frame.z);
}
