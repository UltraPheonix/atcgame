shader_type spatial;
// Landing and taxi lights seen from the side: the beam itself, where haze, drizzle or fog lets it show. The instance's z axis runs along the beam (length in m),
// custom = half width at the far end, brightness. One flat strip that turns about its axis to face the eye.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec2 q; varying float k; varying vec3 col;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 z = MODEL_MATRIX[2].xyz; float len = length(z); vec3 a = z / len; vec3 to = CAMERA_POSITION_WORLD - o; float d = max(length(to), 0.1); vec3 s = normalize(cross(a, to) + vec3(1e-5, 0.0, 0.0));
	q = vec2(UV.x * 2.0 - 1.0, UV.y); float w = mix(0.25, INSTANCE_CUSTOM.x, q.y);
	float c = dot(a, to / d); k = INSTANCE_CUSTOM.y * (0.45 + 1.6 * pow(max(c, 0.0), 3.0)) * smoothstep(0.995, 0.93, abs(c)); col = COLOR.rgb;   // droplets throw light forwards; end-on the lamp's own glare takes over
	vec3 p = o + z * q.y + s * q.x * w; if (k < 0.001) p = o; POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() { float y = clamp(q.y, 0.0, 1.0); float x = clamp(q.x, -1.0, 1.0); float e = max(0.0, 1.0 - x * x); ALBEDO = col * k * e * e * (1.0 - y) * (1.0 - y) / (0.08 + y * 1.7); ALPHA = 1.0; }
