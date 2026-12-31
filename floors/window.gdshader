shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// A window of a floor nobody is on, seen from outside: behind the glass a simple room is worked out per pixel (ceiling with lamps, back wall, floor),
// so that the drum is never empty and glows warmly at night. UV: metres along the face and height in the tower; floor_y takes the height of that floor away.
uniform vec3 room = vec3(0.4);        // ceiling light of that floor
uniform float day = 1.0;              // 0 night .. 1 day
uniform float seed = 0.0;
uniform float floor_y = 0.0;          // without it the eye starts far above the ceiling, looks backwards and the lamps blind the whole airfield
varying vec3 dir;
varying vec3 at;
void vertex() {
	at = vec3(UV.x, UV.y - floor_y, 0.0);
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 v = VERTEX - eye;
	dir = vec3(dot(v, normalize(TANGENT)), v.y, -dot(v, NORMAL));
}
void fragment() {
	vec3 d = normalize(dir); vec3 p = at;
	d.x += step(abs(d.x), 0.0001) * 0.0001; d.y += step(abs(d.y), 0.0001) * 0.0001;
	float ty = ((d.y > 0.0 ? 3.0 : 0.0) - p.y) / d.y; float tz = 5.5 / max(d.z, 0.001);
	float t = max(min(ty, tz), 0.0); vec3 h = p + d * t; vec3 c;
	if (tz < ty) { // back wall: panels, a door, something dark in front of it
		float k = fract(h.x / 1.3 + seed); c = mix(vec3(0.36, 0.29, 0.22), vec3(0.22, 0.17, 0.12), step(0.96, k)); c *= 0.55 + 0.45 * smoothstep(0.0, 2.8, h.y);
		c = mix(c, vec3(0.05), step(h.y, 1.05) * step(0.35, fract(h.x / 2.9 + seed * 2.0)));
		c += vec3(0.10, 0.22, 0.30) * step(1.1, h.y) * step(h.y, 1.55) * step(0.55, fract(h.x / 0.83 + seed)) * 1.2;
	} else if (d.y > 0.0) { // ceiling with round lamps
		vec2 q = fract(vec2(h.x / 1.8, h.z / 1.7) + 0.5) - 0.5; c = vec3(0.34, 0.31, 0.28) + vec3(1.0, 0.86, 0.68) * 7.0 * (1.0 - smoothstep(0.035, 0.055, length(q)));
	} else c = vec3(0.10, 0.10, 0.11);
	c *= exp(-h.z * 0.10);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.012, 0.016, 0.018); ROUGHNESS = 0.05; SPECULAR = 0.75; METALLIC = 0.0;
	EMISSION = c * (room * 1.15 + vec3(0.20, 0.24, 0.28) * day * exp(-h.z * 0.4)) * (1.0 - f) * vec3(0.80, 0.90, 0.88);
}
