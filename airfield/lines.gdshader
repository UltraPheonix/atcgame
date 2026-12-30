shader_type spatial;
// Painted markings. Every stripe is a thin ribbon that knows its own width: the vertex stage widens it to at least
// a pixel, the fragment stage computes how much of the pixel is paint. Lines stay crisp up close and never crawl far away.
render_mode blend_mix, depth_draw_never, cull_disabled;

global uniform float g_wetness;
#include "res://world/murk.gdshaderinc"
uniform sampler2D glyphs : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wp;
varying float vlat;
varying float vs;
varying flat float hw;
varying flat vec4 pat; // length, dash period, dash on, kind (0 paint, 1 soft stain ribbon, 2 glyph, 3 blotch)

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hw = abs(CUSTOM0.z);
	vs = UV.x; vlat = 0.0;
	float kind = UV2.x < 0.0 ? -UV2.x : 0.0;
	pat = vec4(UV.y, UV2.x, UV2.y, kind);
	if (kind < 1.5) {
		float side = CUSTOM0.z >= 0.0 ? 1.0 : -1.0;
		vec3 lat = vec3(CUSTOM0.x, 0.0, CUSTOM0.y);
		vec3 al = normalize(vec3(CUSTOM0.y, 0.0, -CUSTOM0.x));
		vec4 c = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
		vec4 cl = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(lat, 0.0));
		vec4 ca = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(al, 0.0));
		float w = max(c.w, 0.3);
		vec2 hv = VIEWPORT_SIZE * 0.5;
		vec2 sl = (cl.xy * w - c.xy * cl.w) / (w * w) * hv;
		vec2 sa = (ca.xy * w - c.xy * ca.w) / (w * w) * hv;
		float area = abs(sl.x * sa.y - sl.y * sa.x);
		float ml = clamp(length(sa) / max(area, 1e-6), 0.0, 30.0); // metres per pixel across the line
		float ms = clamp(length(sl) / max(area, 1e-6), 0.0, 30.0);
		vlat = (hw + ml) * side;
		vs += CUSTOM0.w * ms;
		wp += lat * vlat + al * CUSTOM0.w * ms;
		VERTEX = wp; // the node sits at the origin
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

float paint_int(float s, float per, float on) {
	return floor(s / per) * on + min(mod(s, per), on);
}

void fragment() {
	float a = COLOR.a;
	float wear = texture(noise, wp.xz / 7.0).r * 0.6 + texture(noise, wp.zx / 43.0).g * 0.4;
	if (pat.w < 1.5) {
		float pl = max(length(vec2(dFdx(vlat), dFdy(vlat))), 1e-4);
		float cov;
		if (pat.w > 0.5) {
			float q = vlat / hw;
			cov = exp(-q * q * 3.2) * (0.55 + 0.9 * wear) * smoothstep(0.0, 14.0, vs) * smoothstep(0.0, 14.0, pat.x - vs);
		} else {
			cov = clamp(min(vlat + pl * 0.5, hw) - max(vlat - pl * 0.5, -hw), 0.0, pl) / pl;
			float ps = max(length(vec2(dFdx(vs), dFdy(vs))), 1e-4);
			float s0 = clamp(vs - ps * 0.5, 0.0, pat.x), s1 = clamp(vs + ps * 0.5, 0.0, pat.x);
			if (pat.y > 0.0) { cov *= clamp((paint_int(s1, pat.y, pat.z) - paint_int(s0, pat.y, pat.z)) / ps, 0.0, 1.0); }
			else { cov *= (s1 - s0) / ps; }
			cov *= mix(0.62, 1.0, smoothstep(0.26, 0.46, wear));
		}
		a *= cov;
	} else if (pat.w < 2.5) {
		float sd = texture(glyphs, UV).r;
		float w = clamp(fwidth(sd) * 0.75, 0.01, 0.5);
		a *= smoothstep(0.502 - w, 0.502 + w, sd) * mix(0.62, 1.0, smoothstep(0.26, 0.46, wear));
	} else {
		vec2 q = UV * 2.0 - 1.0;
		float r = length(q) + (texture(noise, wp.xz / 9.0).r - 0.5) * 1.3;
		a *= (1.0 - smoothstep(0.15, 0.95, r)) * (0.4 + texture(noise, wp.xz / 3.1).g);
	}
	if (a < 0.002) discard;
	float grey = dot(COLOR.rgb, vec3(0.3, 0.6, 0.1)); float film = pat.w < 0.5 || pat.w > 1.5 && pat.w < 2.5 ? 0.30 * smoothstep(0.35, 0.75, texture(noise, wp.xz / 29.0).r) : 0.0;   // tyres and dust leave a grey film on paint
	ALBEDO = mix(COLOR.rgb, vec3(0.10 + 0.35 * grey), film) * mix(1.0, 0.72, g_wetness);
	ALPHA = a;
	ROUGHNESS = mix(0.8, 0.22, g_wetness);
	SPECULAR = 0.4; EMISSION = murk(wp, CAMERA_POSITION_WORLD);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
