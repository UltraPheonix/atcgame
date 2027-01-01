shader_type spatial;
render_mode diffuse_burley;

global uniform float g_wetness;
#include "res://world/murk.gdshaderinc"
#include "res://world/photo.gdshaderinc"
uniform int kind = 1; // 0 runway, 1 taxiway asphalt, 2 concrete apron, 3 shoulder, 4 road, 5 paving
uniform vec2 origin = vec2(0.0); // another airport lies elsewhere in the world (small/place.gd)
uniform vec4 rwy = vec4(-1700.0, 1700.0, -400.0, 0.0); // x0, x1, z of the runway
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ph_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D ph_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float ph_s = 0.4;   // photograph from standing height: stones and pores
uniform sampler2D mid_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform float mid_s = 0.0333;                                                   // photograph from a drone: tyre marks, cracks, stains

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

// Sealed frost cracks across the paving: about every 14 m, never quite straight, not all of the way across. s = along, t = across
float tar_cracks(vec2 q, vec2 px, float hw) {
	float w = (texture(noise, vec2(q.y / 61.0, q.x / 700.0)).r - 0.5) * 5.0 + (texture(noise, vec2(q.y / 9.0, q.x / 300.0)).r - 0.5) * 0.7; float u = q.x + w; float id = floor(u / 14.0); float h = hash(vec2(id, floor(q.y / (hw * 2.0)) + 7.0));
	float d = abs(fract(u / 14.0) - 0.25 - 0.5 * h) * 14.0; float sp = max(px.x, 0.10); float part = smoothstep(0.0, 0.05, h - 0.35) * step(abs(fract(q.y / (hw * 2.0)) - 0.5), 0.2 + 0.4 * h);
	return clamp((0.05 + sp * 0.5 - d) / sp, 0.0, 1.0) * min(1.0, 0.10 / sp) * part;
}

void fragment() {
	vec2 p = wp.xz - origin;
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 px = max(vec2(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y))), vec2(1e-4));
	vec4 far = texture(noise, p / 911.0);
	vec4 mid = texture(noise, p.yx / 173.0 + 0.31);
	vec4 near = texture(noise, p / 23.7);
	vec4 fine = texture(noise, p / 3.1);
	float tone = (far.r - 0.5) * 0.5 + (mid.r - 0.5) * 0.45 + (near.r - 0.5) * 0.3 + (fine.b - 0.5) * 0.28;
	vec3 col; float rough = 0.92; float grime = 0.0; float relief = 0.0;
	// how the photographs lie: each slab of concrete is a piece of its own, asphalt is one sheet whose pieces melt into each other
	float big = max(px.x, px.y); float near_k = 1.0 - smoothstep(0.06, 0.22, big); vec4 grit = vec4(1.0, 1.0, 1.0, 0.5); vec2 slope = vec2(0.0); vec3 air = vec3(1.0);
	vec2 sa, sb; float sf; vec2 flip = vec2(1.0); vec2 at = p; photo_pair(mid.a, sa, sb, sf);
	if (kind == 2) { vec2 c = floor(p / 7.5); flip = sign(vec2(hash(c + 5.0), hash(c + 9.0)) - 0.5) + 1e-3; at = p + vec2(hash(c + 31.0), hash(c + 37.0)) * 7.0; }
	if (near_k > 0.0) { float tf = sf; grit = photo_a(ph_a, at * flip * ph_s, dx * flip * ph_s, dy * flip * ph_s, sa, sb, tf); slope = photo_n(ph_n, at * flip * ph_s, dx * flip * ph_s, dy * flip * ph_s, sa, sb, tf) * flip * near_k; grit = mix(vec4(1.0, 1.0, 1.0, 0.5), grit, near_k); }
	if (kind == 2) air = photo_tone(mid_a, at * flip.yx * mid_s, dx * flip.yx * mid_s, dy * flip.yx * mid_s);
	else if (kind < 5) { photo_pair(far.a, sa, sb, sf); air = photo_a(mid_a, p * mid_s, dx * mid_s, dy * mid_s, sa, sb, sf).rgb; }
	float dirt = air.g - 1.0;
	tone *= 0.55;

	if (kind == 2) { // concrete: 7.5 m slabs
		vec2 c = floor(p / 7.5);
		float seen = 1.0 - smoothstep(2.0, 7.0, max(px.x, px.y));
		float slab = (hash(c) - 0.5) * seen;
		// poured in bays over the years: six slabs by five, each with its own cement; single slabs broken out and replaced since
		vec2 bay = floor((c + vec2(0.0, 2.0)) / vec2(6.0, 5.0)); float age = hash(bay + 13.0); float bseen = 1.0 - smoothstep(10.0, 30.0, max(px.x, px.y));
		float fresh = step(0.965, hash(c + 71.0)) * seen; float old = step(0.95, hash(c + 23.0)) * seen;
		col = vec3(0.312, 0.306, 0.290) * (1.0 + tone * 0.55 + slab * 0.13 + (age - 0.5) * 0.17 * bseen);
		col = mix(col, col * vec3(1.05, 1.0, 0.92), step(0.62, age) * bseen * 0.8);
		col *= mix(vec3(1.0), air, 0.30 + 0.60 * hash(c + 53.0)) * grit.rgb;                                        // some slabs have seen twenty years of oil, others were poured last summer
		col = mix(col, vec3(0.395, 0.390, 0.372), fresh * 0.75); col *= 1.0 - 0.17 * old;
		float j = max(joint(p.x, 7.5, 0.07, px.x), joint(p.y, 7.5, 0.07, px.y));
		float d = min(abs(mod(p.x + 3.75, 7.5) - 3.75), abs(mod(p.y + 3.75, 7.5) - 3.75));
		col *= 1.0 - 0.62 * j;
		// slot drains along the backs of the stands and beside the taxilane, with the damp streak they catch
		float dr = min(abs(p.y + 22.0), abs(p.y + 95.0)); float dw = max(px.y, 0.45); col = mix(col, vec3(0.045), clamp((0.225 + px.y * 0.5 - dr) / dw, 0.0, 1.0) * min(1.0, 0.45 / dw) * 0.85); grime += 0.10 * exp(-dr * dr * 0.35) * (0.4 + near.r);
		// corners that spalled and were patched with asphalt
		vec2 cq = fract(p / 7.5) * 7.5; float cp = step(0.94, hash(c + 41.0)) * seen; col = mix(col, vec3(0.095), cp * (1.0 - smoothstep(0.75, 0.75 + px.x + 0.04, max(cq.x, cq.y) + (near.r - 0.5) * 0.5)) * 0.8);		col *= 1.0 - 0.10 * (1.0 - smoothstep(0.0, 0.9, d)) * seen; // dirt gathers along the joints
		grime += smoothstep(0.35, 0.95, mid.g) * 0.13 + smoothstep(0.35, 1.0, near.g) * 0.08;
		// the taxilane is darker where thousands of wheels have run
		float lane = exp(-pow((p.y + 70.0) / 7.5, 2.0));
		grime += lane * (0.20 + 0.25 * near.r);
		rough = 0.86 + 0.25 * dirt - 0.10 * (grit.a - 0.5);
	} else if (kind == 0) { // grooved runway asphalt
		float x = p.x, z = p.y - rwy.z;
		float lane = floor((z + 22.5) / 7.5);
		float lseen = 1.0 - smoothstep(3.0, 9.0, px.y);
		vec2 seg = vec2(floor((x + hash(vec2(lane, 3.0)) * 400.0) / 430.0), lane);
		col = vec3(0.096, 0.097, 0.099) * (1.0 + tone * 0.55 + (hash(seg) - 0.5) * 0.20 * lseen);
		col *= mix(1.0, 1.22, smoothstep(9.0, 21.0, abs(z) + (near.r - 0.5) * 4.0));   // nobody rolls on the outer lanes: they bleach
		col *= mix(vec3(1.0), air, 0.65) * grit.rgb; col *= 1.0 - 0.35 * joint(x, 0.038, 0.007, px.x) * (1.0 - smoothstep(0.010, 0.035, px.x));   // grooves across, 38 mm apart
		float seam = joint(z, 7.5, 0.05, px.y) + 0.5 * joint(x, 430.0, 0.06, px.x);
		col *= 1.0 - 0.5 * seam;
		// touchdown rubber: two wheel bands fading into the grooves, streaked along the runway
		float d0 = x - rwy.x, d1 = rwy.y - x;
		float t0 = smoothstep(90.0, 330.0, d0) * (1.0 - smoothstep(430.0, 1050.0, d0));
		float t1 = smoothstep(90.0, 330.0, d1) * (1.0 - smoothstep(430.0, 1050.0, d1));
		float streak = texture(noise, vec2(x / 260.0, z / 3.3)).r * 0.65 + texture(noise, vec2(x / 61.0, z / 1.4 + 0.4)).r * 0.45;
		float az = abs(z);
		float band = exp(-pow((az - 3.9) / 2.6, 2.0)) + 0.42 * exp(-pow(z / 8.5, 2.0));
		float rub = clamp((t0 * 0.85 + t1) * band * smoothstep(0.12, 0.95, streak + (grit.a - 0.5) * 0.35 - dirt * 0.4) * 1.35, 0.0, 0.93);
		rub = max(rub, 0.20 * exp(-pow(z / 5.0, 2.0)) * (0.4 + streak));
		col = mix(col, vec3(0.022, 0.022, 0.024), rub);
		// resurfaced patches
		vec2 pc = floor(vec2(x / 58.0, (z + 22.5) / 7.5));
		float patch = step(0.975, hash(pc + 9.0)) * lseen;
		col = mix(col, vec3(0.062, 0.062, 0.064) * (1.0 + tone * 0.6), patch * 0.80);
		col = mix(col, vec3(0.034), max(tar_cracks(vec2(x, z), px, 22.5) * 0.55, mid.a * 0.10));
		relief = 1.0;
		rough = mix(0.93, 0.7, rub);
	} else if (kind == 1) { // taxiway asphalt
		// laid in lanes along the direction of travel, resurfaced a stretch at a time; frost cracks run across and are sealed with tar
		float dz = min(min(abs(p.y + 220.0), abs(p.y + 145.0)), abs(p.y + 600.0)); vec2 q = dz < 11.5 ? vec2(p.x, dz) : vec2(p.y, abs(mod(p.x + 175.0, 350.0) - 175.0)); vec2 qx = dz < 11.5 ? px : px.yx;
		float seen = 1.0 - smoothstep(4.0, 16.0, max(px.x, px.y)); float lseen = 1.0 - smoothstep(1.5, 4.5, qx.y);
		float stretch = hash(vec2(floor(q.x / 185.0 + hash(vec2(floor(p.y / 60.0), 3.0))), dz < 11.5 ? floor(p.y / 60.0) : floor(p.x / 170.0) + 50.0));
		float lane = floor(q.y / 3.83); col = vec3(0.112, 0.113, 0.114) * (1.0 + tone * 0.55 + (stretch - 0.5) * 0.34 * seen + (hash(vec2(lane + floor(q.x / 185.0) * 7.0, stretch)) - 0.5) * 0.12 * lseen);
		col *= 1.0 - 0.38 * joint(q.y, 3.83, 0.06, qx.y); col *= air * grit.rgb;
		col = mix(col, col * vec3(1.20, 1.17, 1.10), smoothstep(7.5, 11.0, q.y + (near.r - 0.5) * 3.0));       // dust and bleach where no wheel goes
		float patch = step(0.978, hash(floor(p / vec2(11.0, 7.0)) + 5.0)) * seen;
		col = mix(col, vec3(0.060, 0.060, 0.062) * (1.0 + tone * 0.6), patch * 0.8);
		col = mix(col, vec3(0.030), max(tar_cracks(vec2(q.x, dz < 11.5 ? p.y : p.x), qx, 11.5) * (0.35 + 0.65 * step(stretch, 0.55)), near.a * 0.40 * smoothstep(0.42, 0.6, mid.g)));
		grime = smoothstep(0.35, 0.95, mid.g) * 0.10;
	} else if (kind == 3) { // shoulders: older, paler, stained by grass and dust
		col = vec3(0.158, 0.155, 0.148) * (1.0 + tone * 0.75) * air * grit.rgb;
		col = mix(col, vec3(0.05), near.a * 0.35 * smoothstep(0.45, 0.6, mid.g));
		col = mix(col, vec3(0.140, 0.140, 0.088), smoothstep(0.55, 1.0, near.g) * 0.40);
		rough = 0.96;
	} else if (kind == 4) { // roads
		col = vec3(0.090, 0.089, 0.088) * (1.0 + tone * 0.8) * air * grit.rgb;
		col = mix(col, vec3(0.025), near.a * 0.6);
	} else { // pavers and footways
		float j = max(joint(p.x, 1.2, 0.03, px.x), joint(p.y, 1.2, 0.03, px.y));
		col = vec3(0.36, 0.335, 0.30) * (1.0 + tone * 0.5) * (1.0 - 0.45 * j) * grit.rgb;
	}
	if (kind != 2) rough += 0.30 * (0.5 - grit.a) * 0.4 + 0.15 * dirt;            // stone tops are polished, tar between them is dull
	col *= 1.0 - grime;

	// water: a dark film everywhere, standing water in the low spots
	float low = far.g * 0.35 + mid.g * 0.4 + near.r * 0.35;
	float pool = low * 0.72 + near.r * 0.22 + fine.b * 0.06 + (0.5 - grit.a) * 0.05; // standing water: shallow, soft-edged, in the low spots only
	float puddle = smoothstep(0.585, 0.74, pool + g_wetness * 0.02) * smoothstep(0.35, 0.95, g_wetness);
	puddle = mix(puddle, 0.28 * smoothstep(0.35, 0.95, g_wetness), smoothstep(0.25, 1.6, max(px.x, px.y))); // an even sheen far away
	float wet = clamp(g_wetness * (0.75 + 0.5 * near.g), 0.0, 1.0);
	col *= mix(1.0, kind == 2 ? 0.40 : 0.50, wet);
	rough = mix(rough, 0.24 + 0.10 * fine.b, wet);
	rough = mix(rough, 0.06, puddle);
	col *= mix(1.0, 0.86, puddle);

	vec2 tilt = slope * (1.0 - puddle) * mix(1.0, 0.6, wet);
	vec3 n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = max(col, vec3(0.012));
	ROUGHNESS = clamp(rough, 0.05, 1.0); EMISSION = murk(wp, CAMERA_POSITION_WORLD);
	SPECULAR = mix(kind == 2 ? 0.22 : 0.42, 0.5, wet);   // tar and stone chips mirror a little sky when seen at a low angle
}
