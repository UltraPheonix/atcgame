shader_type spatial;
render_mode diffuse_burley;

global uniform float g_wetness;
uniform int kind = 1; // 0 runway, 1 taxiway asphalt, 2 concrete apron, 3 shoulder, 4 road, 5 paving
uniform vec4 rwy = vec4(-1700.0, 1700.0, -400.0, 0.0); // x0, x1, z of the runway
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

// Box-filtered coverage of lines of width w every `per` metres.
float joint(float x, float per, float w, float px) {
	float d = abs(mod(x + per * 0.5, per) - per * 0.5);
	float c = clamp(min(d + px * 0.5, w * 0.5) - max(d - px * 0.5, -w * 0.5), 0.0, px) / px;
	return mix(c, w / per, smoothstep(per * 0.25, per * 0.9, px));
}
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 p = wp.xz;
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 px = max(vec2(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y))), vec2(1e-4));
	vec4 far = texture(noise, p / 911.0);
	vec4 mid = texture(noise, p.yx / 173.0 + 0.31);
	vec4 near = texture(noise, p / 23.7);
	vec4 fine = texture(noise, p / 3.1);
	float tone = (far.r - 0.5) * 0.5 + (mid.r - 0.5) * 0.45 + (near.r - 0.5) * 0.3 + (fine.b - 0.5) * 0.28;
	vec3 col; float rough = 0.92; float grime = 0.0; float relief = 0.0;

	if (kind == 2) { // concrete: 7.5 m slabs
		vec2 c = floor(p / 7.5);
		float seen = 1.0 - smoothstep(2.0, 7.0, max(px.x, px.y));
		float slab = (hash(c) - 0.5) * seen;
		float fresh = step(0.965, hash(c + 71.0)) * seen;
		col = vec3(0.318, 0.308, 0.285) * (1.0 + tone * 0.65 + slab * 0.13);
		col = mix(col, vec3(0.42, 0.41, 0.385), fresh * 0.8);
		float j = max(joint(p.x, 7.5, 0.07, px.x), joint(p.y, 7.5, 0.07, px.y));
		float d = min(abs(mod(p.x + 3.75, 7.5) - 3.75), abs(mod(p.y + 3.75, 7.5) - 3.75));
		col *= 1.0 - 0.62 * j;
		col *= 1.0 - 0.10 * (1.0 - smoothstep(0.0, 0.9, d)) * seen; // dirt gathers along the joints
		grime = smoothstep(0.35, 0.95, mid.g) * 0.13 + smoothstep(0.35, 1.0, near.g) * 0.08;
		// the taxilane is darker where thousands of wheels have run
		float lane = exp(-pow((p.y + 70.0) / 7.5, 2.0));
		grime += lane * (0.20 + 0.25 * near.r);
		rough = 0.86;
	} else if (kind == 0) { // grooved runway asphalt
		float x = p.x, z = p.y - rwy.z;
		float lane = floor((z + 22.5) / 7.5);
		float lseen = 1.0 - smoothstep(3.0, 9.0, px.y);
		vec2 seg = vec2(floor((x + hash(vec2(lane, 3.0)) * 400.0) / 430.0), lane);
		col = vec3(0.074, 0.074, 0.075) * (1.0 + tone * 0.8 + (hash(seg) - 0.5) * 0.17 * lseen);
		float seam = joint(z, 7.5, 0.05, px.y) + 0.5 * joint(x, 430.0, 0.06, px.x);
		col *= 1.0 - 0.5 * seam;
		// touchdown rubber: two wheel bands fading into the grooves, streaked along the runway
		float d0 = x - rwy.x, d1 = rwy.y - x;
		float t0 = smoothstep(90.0, 330.0, d0) * (1.0 - smoothstep(430.0, 1050.0, d0));
		float t1 = smoothstep(90.0, 330.0, d1) * (1.0 - smoothstep(430.0, 1050.0, d1));
		float streak = texture(noise, vec2(x / 260.0, z / 3.3)).r * 0.65 + texture(noise, vec2(x / 61.0, z / 1.4 + 0.4)).r * 0.45;
		float az = abs(z);
		float band = exp(-pow((az - 3.9) / 2.6, 2.0)) + 0.42 * exp(-pow(z / 8.5, 2.0));
		float rub = clamp((t0 * 0.85 + t1) * band * smoothstep(0.12, 0.95, streak) * 1.35, 0.0, 0.93);
		rub = max(rub, 0.20 * exp(-pow(z / 5.0, 2.0)) * (0.4 + streak));
		col = mix(col, vec3(0.022, 0.022, 0.024), rub);
		// resurfaced patches
		vec2 pc = floor(vec2(x / 58.0, (z + 22.5) / 7.5));
		float patch = step(0.975, hash(pc + 9.0)) * lseen;
		col = mix(col, vec3(0.068, 0.068, 0.070) * (1.0 + tone), patch * 0.75);
		col = mix(col, vec3(0.03), mid.a * 0.16);
		relief = 1.0;
		rough = mix(0.93, 0.7, rub);
	} else if (kind == 1) { // taxiway asphalt
		vec2 pc = floor(p / vec2(47.0, 23.0) + 0.37);
		float seen = 1.0 - smoothstep(4.0, 16.0, max(px.x, px.y));
		col = vec3(0.086, 0.085, 0.083) * (1.0 + tone * 0.85 + (hash(pc) - 0.5) * 0.10 * seen);
		float patch = step(0.978, hash(floor(p / vec2(11.0, 7.0)) + 5.0)) * seen;
		col = mix(col, vec3(0.055, 0.055, 0.057) * (1.0 + tone), patch * 0.7);
		col = mix(col, vec3(0.022), near.a * 0.5 * smoothstep(0.42, 0.6, mid.g));
		grime = smoothstep(0.35, 0.95, mid.g) * 0.14;
	} else if (kind == 3) { // shoulders: older, paler, stained by grass and dust
		col = vec3(0.118, 0.114, 0.103) * (1.0 + tone * 0.95);
		col = mix(col, vec3(0.04), near.a * 0.35 * smoothstep(0.45, 0.6, mid.g));
		col = mix(col, vec3(0.115, 0.118, 0.066), smoothstep(0.40, 1.0, near.g) * 0.40);
		rough = 0.96;
	} else if (kind == 4) { // roads
		col = vec3(0.090, 0.089, 0.088) * (1.0 + tone * 0.8);
		col = mix(col, vec3(0.025), near.a * 0.6);
	} else { // pavers and footways
		float j = max(joint(p.x, 1.2, 0.03, px.x), joint(p.y, 1.2, 0.03, px.y));
		col = vec3(0.36, 0.335, 0.30) * (1.0 + tone * 0.5) * (1.0 - 0.45 * j);
	}
	col *= 1.0 - grime;

	// water: a dark film everywhere, standing water in the low spots
	float low = far.g * 0.35 + mid.g * 0.4 + near.r * 0.35;
	float pool = low * 0.72 + near.r * 0.22 + fine.b * 0.06; // standing water: shallow, soft-edged, in the low spots only
	float puddle = smoothstep(0.585, 0.74, pool + g_wetness * 0.02) * smoothstep(0.35, 0.95, g_wetness);
	puddle = mix(puddle, 0.28 * smoothstep(0.35, 0.95, g_wetness), smoothstep(0.25, 1.6, max(px.x, px.y))); // an even sheen far away
	float wet = clamp(g_wetness * (0.75 + 0.5 * near.g), 0.0, 1.0);
	col *= mix(1.0, 0.50, wet);
	rough = mix(rough, 0.34 + 0.10 * fine.b, wet);
	rough = mix(rough, 0.09, puddle);
	col *= mix(1.0, 0.86, puddle);

	vec2 bump = vec2(texture(noise, (p + vec2(0.02, 0.0)) / 3.1).b - fine.b, texture(noise, (p + vec2(0.0, 0.02)) / 3.1).b - fine.b);
	float bk = (1.0 - puddle) * (1.0 - smoothstep(0.01, 0.05, max(px.x, px.y)));
	vec3 n = normalize(vec3(-bump.x * bk * 2.5, 1.0, -bump.y * bk * 2.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = max(col, vec3(0.012));
	ROUGHNESS = rough;
	SPECULAR = mix(0.12, 0.5, wet);
}
