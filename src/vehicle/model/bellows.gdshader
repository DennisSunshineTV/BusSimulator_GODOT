shader_type spatial;
render_mode cull_disabled;
// Faltenbalg: UV2.x läuft vom vorderen (0) zum hinteren Portal (1). Die Punkte des
// hinteren Rahmens werden mit dessen Lage relativ zum vorderen mitbewegt.

uniform mat4 rear_frame;
uniform vec3 rubber : source_color = vec3(0.05, 0.05, 0.053);
uniform float folds = 11.0;
uniform float fold_depth = 0.055;
uniform float openness = 0.6;
varying float share;

void vertex() {
	share = UV2.x;
	vec3 at_front = vec3(VERTEX.xy, 0.0);
	vec3 at_rear = (rear_frame * vec4(VERTEX.xy, 0.0, 1.0)).xyz;
	vec3 out_front = NORMAL;
	vec3 out_rear = mat3(rear_frame) * NORMAL;
	vec3 along = at_rear - at_front;
	vec3 outward = normalize(mix(out_front, out_rear, share));
	float phase = share * folds * TAU;
	// Gedehnte Falten werden flacher, gestauchte tiefer.
	float pitch = max(length(along), 0.05);
	float depth = fold_depth * clamp(1.3 / pitch, 0.55, 1.5);
	float wave = 0.5 - 0.5 * cos(phase);
	float ends = smoothstep(0.0, 0.03, share) * smoothstep(1.0, 0.97, share);
	VERTEX = mix(at_front, at_rear, share) - outward * depth * wave * ends;
	float slope = -0.5 * sin(phase) * folds * TAU * depth / pitch * ends;
	NORMAL = normalize(outward - normalize(along) * slope);
}

void fragment() {
	float valley = 0.5 - 0.5 * cos(share * folds * TAU);
	ALBEDO = rubber * (1.0 - 0.55 * valley);
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
	AO = openness * (1.0 - 0.5 * valley);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
