shader_type spatial;
// Every airfield lamp is one instance: a glow that never gets smaller than about a pixel and a half, dimmed by
// distance, haze, beam direction and its circuit's brightness, plus a streak on wet pavement.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled, shadows_disabled;

global uniform float g_night;
global uniform float g_wetness;
global uniform float g_visibility_m;
uniform float level[24];

// 0 white, 1 yellow, 2 green, 3 red, 4 blue, 5 flash white, 6 lamp-warm, 7 LED flood
const vec3 COL[8] = {vec3(1.0, 0.80, 0.55), vec3(1.0, 0.50, 0.06), vec3(0.05, 1.0, 0.38), vec3(1.0, 0.045, 0.02), vec3(0.07, 0.20, 1.0), vec3(0.85, 0.93, 1.0), vec3(1.0, 0.64, 0.30), vec3(1.0, 0.88, 0.72)};

varying flat vec3 tint;
varying flat float streak;
varying flat float aura;
varying flat float wide;

// INSTANCE_CUSTOM: x heading (rad) the front beam shines to, y beam sharpness (0 = all round), z PAPI setting (deg) or 0, w flash code
//   flash: 0 steady, 1..2 rabbit position, 3/4 wig-wag halves, 5 both ends flash together
// COLOR: r front colour, g back colour (-1 none), b intensity, a circuit
void vertex() {
	vec3 lp = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - lp;
	float d = max(length(to), 0.5);
	vec2 th = normalize(to.xz + vec2(1e-5));
	vec2 fwd = vec2(sin(INSTANCE_CUSTOM.x), -cos(INSTANCE_CUSTOM.x));
	float ca = dot(th, fwd);
	float n = INSTANCE_CUSTOM.y;
	int grp = int(COLOR.a + 0.5);
	vec3 front = COL[int(COLOR.r + 0.5)];
	vec3 c;
	if (INSTANCE_CUSTOM.z > 0.5) {
		float el = degrees(asin(clamp(to.y / d, -1.0, 1.0)));
		c = mix(COL[3] * 1.15, COL[5], smoothstep(INSTANCE_CUSTOM.z - 0.04, INSTANCE_CUSTOM.z + 0.04, el)) * smoothstep(0.86, 0.97, ca);
	} else if (n < 0.01) {
		c = front;
	} else {
		float side = 0.10 + 0.05 * step(n, 3.0);
		float a = side + (1.0 - side) * pow(max(ca, 0.0), n);
		float b = side + (1.0 - side) * pow(max(-ca, 0.0), n);
		c = front * (ca > 0.0 ? a : (COLOR.g < -0.5 ? 0.03 : 0.0));
		if (COLOR.g > -0.5) { c += COL[int(COLOR.g + 0.5)] * (ca > 0.0 ? 0.0 : b); }
	}
	float f = INSTANCE_CUSTOM.w, on = 1.0;
	if (f > 5.5) { // rotating beacon: white one way, green the other, 12 turns a minute
		float h = TIME * 1.2566; float q = dot(th, vec2(sin(h), -cos(h)));
		c = COL[5] * pow(max(q, 0.0), 260.0) + COL[2] * 0.8 * pow(max(-q, 0.0), 260.0) + COL[0] * 0.012;
	}
	else if (f > 4.5) { on = step(fract(TIME * 1.6), 0.07) * 1.0; }
	else if (f > 3.5) { on = smoothstep(-0.25, 0.25, sin(TIME * 5.0)); }
	else if (f > 2.5) { on = smoothstep(-0.25, 0.25, -sin(TIME * 5.0)); }
	else if (f > 0.5) { on = step(abs(fract(TIME * 2.0) - (f - 1.0) * 0.92 - 0.03), 0.035); }
	float power = COLOR.b * level[grp] * on;
	float haze = exp(-2.6 * d / max(g_visibility_m, 100.0));
	float fall = min(1.0, pow(320.0 / d, 0.55));
	float lum = power * haze * fall * mix(grp >= 14 ? 0.8 : grp >= 6 && grp <= 9 ? 1.5 : 3.2, 2.6, g_night);
	tint = c * lum;

	float mpp = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // metres per pixel
	float res = max(VIEWPORT_SIZE.y / 1080.0, 0.8);
	float bright = clamp(max(tint.r, max(tint.g, tint.b)), 0.0, 6.0);
	float r_px = (1.75 + 0.55 * bright) * res;
	float core = max(0.09 + 0.03 * bright, r_px * mpp);
	float haze_halo = 1.0 + 1.6 * (1.0 - smoothstep(600.0, 7000.0, g_visibility_m));
	float damp = 1.0 - smoothstep(600.0, 9000.0, g_visibility_m); haze_halo += damp * (grp == 18 ? 6.0 : grp == 20 ? 2.0 : 0.8);   // big lamps wear a wide ring of lit droplets
	aura = 1.0 + 0.9 * damp; wide = haze_halo; float rad = core * 4.0 * haze_halo;
	streak = UV2.x;
	vec3 wp;
	if (UV2.x < 0.5) {
		vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
		wp = lp + (right * VERTEX.x + up * VERTEX.y) * rad + normalize(to) * min(grp == 18 || grp == 20 ? 1.1 : 0.15, d * 0.2); // floodlight and street-lamp heads are big: glow in front of them
		if (VERTEX.y < -0.5 && lp.y < 3.0 && CAMERA_POSITION_WORLD.y > 1.0) {
			// the lower half would be cut off by the pavement: slide it towards the eye until it lies on the surface
			vec3 ray = wp - CAMERA_POSITION_WORLD;
			if (ray.y < -0.001) { wp = CAMERA_POSITION_WORLD + ray * clamp((0.02 - CAMERA_POSITION_WORLD.y) / ray.y, 0.1, 1.0); }
		}
	} else {
		float wet = smoothstep(0.15, 0.9, g_wetness) * (grp >= 2 && grp <= 5 || grp >= 10 && grp <= 13 ? 0.0 : 1.0);
		vec3 u = vec3(th.x, 0.0, th.y), s = vec3(-th.y, 0.0, th.x);
		float h = max(to.y, 1.0);
		float len = min(d * 0.7, 22.0 * res * mpp * d / h) ;
		wp = vec3(lp.x, 0.012, lp.z) + s * VERTEX.x * core * 1.7 + u * (VERTEX.y * 0.5 + 0.5) * len;
		if (lp.y > 3.0) { // a lamp on a mast: its mirror image lies part of the way towards the eye, drawn out by the ripples
			float D = length(to.xz); float at = D * lp.y / max(lp.y + CAMERA_POSITION_WORLD.y, 1.0); float hl = clamp(at * 0.55, 3.0, 60.0);
			wp = vec3(lp.x, 0.014, lp.z) + s * VERTEX.x * max(core * 1.3, 0.9) + u * (at + VERTEX.y * hl); tint *= 0.16 * wet * step(60.0, D) * step(abs(lp.z + 20.0), 130.0);
		} else tint *= 0.30 * wet;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	if (max(tint.r, max(tint.g, tint.b)) < 0.0015) { VERTEX = vec3(0.0); POSITION = vec4(0.0, 0.0, -5.0, 1.0); }
	else { POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0)); }
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q) * 16.0 * wide * wide; // in core radii squared
	vec3 c;
	if (streak < 0.5) {
		float g = exp(-r2 * 1.5);
		float halo = 0.055 * aura / (1.0 + r2 * 0.9) * max(0.0, 1.0 - dot(q, q));
		float l = max(tint.r, max(tint.g, tint.b));
		c = tint * (g + halo) + vec3(l) * 0.35 * exp(-r2 * 5.0) * smoothstep(0.6, 3.0, l); // hot centre bleaches towards white
	} else {
		float y = UV.y;
		c = tint * exp(-q.x * q.x * 4.0) * (1.0 - y) * smoothstep(0.0, 0.10, y) * (0.75 + 0.25 * sin(y * 40.0 + tint.r * 9.0));
	}
	ALBEDO = c;
}
