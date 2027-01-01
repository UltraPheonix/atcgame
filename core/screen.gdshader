shader_type spatial;
// The front of a real monitor: a lit image a millimetre behind a sheet of black glass that also reflects the room.
// Between the picture and the frame a narrow black border stays dark; the raised frame keeps the room's light off the outermost millimetres.
// Far away it is a clean picture; lean in and the pixels, fingerprints and dust appear.
render_mode cull_back, specular_schlick_ggx;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://core/tone.gdshaderinc"
uniform vec2 res = vec2(1024.0, 768.0);
uniform float brightness = 1.3; // 1.3 = the picture arrives exactly as it was drawn
uniform float hover = 0.0;
uniform float power = 1.0;      // 0 = switched off, 1 = warm
uniform float age = 0.0;        // 0 = new .. 1 = worn out
uniform float fault = 0.0;      // 0 = clean signal .. 1 = barely a picture
uniform float seed = 0.0;
uniform float smudge = 0.5;     // fingerprints: touchscreens collect them
uniform int kind = 0;           // 0 modern LCD, 1 old LCD, 2 tube

varying vec2 span;              // size of the glass in metres
varying flat vec4 tip[7];       // the fingertips: place, cosine and sine of their turn. The same for the whole glass, so not worked out again in every pixel

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21) + seed * 0.013); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	span = abs(VERTEX.xy) * 2.0;
	for (int i = 0; i < 7; i++) {
		float a = hash(vec2(float(i), 9.0)) * 2.0 - 1.0; vec2 at = vec2(hash(vec2(float(i), 2.0)), 0.25 + 0.7 * hash(vec2(float(i), 5.0))) * vec2(res.x / res.y, 1.0);
		tip[i] = vec4(at * 0.4, cos(a), sin(a));
	}
}
// One fingertip: an oval of fine ridges.
float finger(vec2 p, vec4 f) {
	vec2 d = p - f.xy; d = vec2(f.z * d.x + f.w * d.y, f.z * d.y - f.w * d.x);
	float r = length(d * vec2(1.0, 0.72)); if (r >= 0.0075) return 0.0;      // no finger here, no ridges
	return smoothstep(0.0075, 0.0045, r) * (0.55 + 0.45 * sin(length(d + vec2(0.0, 0.004)) * 9000.0));
}

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 spot = (UV - 0.5) * span; float rim = kind == 0 ? 0.0022 : 0.0035; vec2 pic = span - 2.0 * rim;      // metres on the glass; the lit part
	vec2 slip2 = vec2(-dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) / (ndv + 0.35) * (kind == 0 ? 0.0008 : 0.0022);   // the picture lies deeper than the glass
	vec2 uv = (spot + slip2) / pic + 0.5;
	vec2 c2 = uv - 0.5;
	if (kind == 2) { uv += c2 * dot(c2, c2) * 0.10; c2 = uv - 0.5; }
	vec2 box = abs(c2) * pic - pic * 0.5 + 0.0016; float beyond = length(max(box, vec2(0.0))) + min(max(box.x, box.y), 0.0) - 0.0016; float blur = max(fwidth(beyond), 0.00012);
	float edge = 1.0 - smoothstep(-blur, blur, beyond);
	vec2 wall = span * 0.5 - abs(spot); float lip = min(wall.x, wall.y);                                          // distance to the frame

	// a bad cable or feed: rows slip sideways, colours drop out
	if (fault > 0.001) {
		float t = floor(TIME * 14.0); float row = floor(uv.y * mix(18.0, 60.0, hash(vec2(t, 3.0))));
		float slip = step(1.0 - fault * 0.55, hash(vec2(row, t)));
		uv.x += slip * (hash(vec2(row, t + 7.0)) - 0.5) * 0.16 * fault;
	}
	vec2 px = uv * res;
	float texel = 1.0 / max(length(dFdx(px)), 1e-4);                    // screen pixels per monitor pixel
	float close = smoothstep(2.5, 7.0, texel);
	vec2 snap = (floor(px) + 0.5 + clamp((fract(px) - 0.5) * max(texel, 1.0), -0.5, 0.5) * (1.0 - close * 0.6)) / res;
	vec3 c = texture(tex, mix(uv, snap, close)).rgb;
	if (kind == 2) { // a tube glows past its edges and draws in lines
		vec2 o = 1.6 / res;
		c = c * 0.62 + (textureLod(tex, uv + vec2(o.x, 0.0), 1.5).rgb + textureLod(tex, uv - vec2(o.x, 0.0), 1.5).rgb + textureLod(tex, uv + vec2(0.0, o.y), 2.5).rgb) * 0.17;
		c *= 1.0 - 0.28 * smoothstep(1.2, 3.0, texel) * (0.5 + 0.5 * cos(px.y * 6.2832));
		c *= 0.97 + 0.03 * sin(TIME * 47.0 + uv.y * 5.0);
	}
	// red, green and blue stripes with the dark grid between them
	vec2 cell = fract(px);
	vec3 stripe = vec3(smoothstep(0.36, 0.26, abs(cell.x - 0.17) * 1.9), smoothstep(0.36, 0.26, abs(cell.x - 0.50) * 1.9), smoothstep(0.36, 0.26, abs(cell.x - 0.83) * 1.9));
	stripe *= smoothstep(0.50, 0.40, abs(cell.y - 0.5));
	c = mix(c, c * stripe * 2.6, close * smoothstep(5.0, 12.0, texel));

	float off = 1.0 - ndv;
	float worn = kind == 0 ? age * 0.5 : mix(0.35, 1.0, age);
	c *= mix(1.0, kind == 1 ? 0.45 : 0.78, off * off);                  // looking from the side
	if (kind == 1) c = mix(c, c.brg * 0.5 + c * 0.5, off * off * 0.35);
	c = mix(c, c * vec3(1.0, 0.95, 0.80), worn * 0.7);                  // an old backlight turns yellow
	float corner = 1.0 - dot(c2, c2) * mix(0.10, 0.55, worn);
	c *= corner * mix(1.0, 0.72, worn);
	vec3 black = vec3(0.0035, 0.0045, 0.0065) * (1.0 + worn * 3.0) * (0.7 + 0.6 * noise(UV * 3.0 + seed)); // no monitor is truly black
	if (age > 0.55 && hash(floor(px) + 17.0) > 1.0 - (age - 0.5) * 9e-6) c = vec3(0.0, 1.0, 0.25);          // a stuck pixel
	if (fault > 0.001) {
		float snow = hash(px * 0.5 + fract(TIME) * 91.0);
		c = mix(c, vec3(snow * 0.35), fault * fault * 0.8);
		c *= 1.0 - fault * 0.6 * step(0.93, hash(vec2(floor(TIME * 9.0), 1.0)));
	}
	EMISSION = (untone(c) * edge + black * 0.25 * edge) * (brightness / 1.3) * power + vec3(0.02, 0.05, 0.07) * hover * (1.0 - edge) * power;

	// the glass: its coating swallows most of the room; windows and lamps stay as soft dim shapes, broken by finger marks
	vec2 m = UV * vec2(res.x / res.y, 1.0);
	float prints = 0.0; float wipe = 0.0;
	if (smudge > 0.01) {
		for (int i = 0; i < 7; i++) prints += finger(m * 0.4, tip[i]);
		// short swipes, all leaning the way a right hand moves, and the broad bows of a cloth
		vec2 w = mat2(vec2(0.940, 0.342), vec2(-0.342, 0.940)) * spot;
		float swipe = smoothstep(0.70, 0.90, noise(w * vec2(75.0, 9.0) + 11.0)) * (0.5 + 0.5 * noise(w * vec2(900.0, 25.0)));
		wipe = noise(vec2(length(spot - vec2(0.05, 0.34)) * 90.0, atan(spot.y - 0.34, spot.x - 0.05) * 3.0)) * noise(spot * 14.0 + 5.0);
		prints = clamp(prints + 0.55 * swipe + 0.30 * smoothstep(0.55, 0.85, noise(m * vec2(2.2, 5.0) + 3.0)) * noise(m * 38.0), 0.0, 1.0) * smudge;
	}
	float dust = step(0.9975, hash(floor(m * 420.0))) * (0.3 + age);
	// What the glass gives back must not lie on the picture as a brown veil: a page drawn at 10,12,13 arrived at 47,40,36 in the evening sun. The coating of a good
	// monitor swallows all but a few thousandths; dust and finger marks still catch the light.
	ALBEDO = vec3(kind == 0 ? 0.0012 : 0.006) + vec3(0.040) * dust + vec3(0.007) * prints + vec3(0.002) * wipe * smudge;
	IRRADIANCE = vec4(vec3(kind == 0 ? 0.25 : 0.6), 1.0);
	ROUGHNESS = clamp((kind == 0 ? 0.15 : (kind == 1 ? 0.36 : 0.08)) + prints * 0.28 + wipe * smudge * 0.10 + 0.02 * noise(m * 900.0), 0.05, 1.0);
	SPECULAR = kind == 0 ? 0.15 : 0.40;
	AO = mix(0.22, 1.0, smoothstep(0.0, 0.008, lip)); AO_LIGHT_AFFECT = 0.5;
	METALLIC = 0.0;
}

// Matt glass: a lamp in the room is a soft haze on it, never a white spot over the picture.
void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	float h = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	SPECULAR_LIGHT += d * ATTENUATION * LIGHT_COLOR * pow(h, 90.0) * (LIGHT_IS_DIRECTIONAL ? 0.030 : 0.012);
}
