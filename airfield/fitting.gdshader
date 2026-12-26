shader_type spatial;
// Elevated edge-light fittings: frangible stake, base plate and glass; each folds away beyond the range where it would be a pixel.
render_mode diffuse_burley;
varying float glass;
varying flat vec3 tint;
void vertex() {
	float d = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) * abs(1.7 / PROJECTION_MATRIX[1][1]);
	glass = COLOR.a; tint = INSTANCE_CUSTOM.rgb;
	VERTEX *= 1.0 - smoothstep(420.0, 520.0, d);
}
void fragment() {
	ALBEDO = glass > 0.5 ? mix(vec3(0.5), tint, 0.7) * 0.6 : COLOR.rgb;
	ROUGHNESS = glass > 0.5 ? 0.12 : 0.6; SPECULAR = 0.5;
}
