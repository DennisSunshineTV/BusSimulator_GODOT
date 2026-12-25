// Neigt die Normale nach einem Höhenfeld in Metern, ohne Tangenten zu brauchen.
vec3 embossed(vec3 normal, vec3 position, float height) {
	vec3 across = dFdx(position);
	vec3 upward = dFdy(position);
	vec3 a = cross(upward, normal);
	vec3 b = cross(normal, across);
	float area = dot(across, a);
	vec3 slope = sign(area) * (dFdx(height) * a + dFdy(height) * b);
	return normalize(abs(area) * normal - slope);
}
