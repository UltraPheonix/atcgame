// The way back through the picture's tone curve (AgX, set up in world/world.gd): a colour that went through untone() arrives on the
// player's monitor as it was drawn. Only white is held back a little (tone_paper), so that text does not glow.
// The numbers are those of core/tone.gd; tests/light_test.gd compares them.
const float tone_exposure = 1.12;
const float tone_contrast = 1.25;
const float tone_saturation = 1.05;
const float tone_paper = 0.74;

vec3 tone_srgb(vec3 c) { return mix(12.92 * c, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
vec3 tone_linear(vec3 c) { return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }

vec3 untone(vec3 c) {
	c = max(c, vec3(0.0));
	float top = min(max(c.r, max(c.g, c.b)), 1.0); c *= 1.0 - (1.0 - tone_paper) * top * top;      // dark and middle colours keep their place, white becomes paper
	c = tone_srgb(c); float m = dot(c, vec3(1.0 / 3.0)); c = tone_linear(m + (c - m) / tone_saturation);
	vec3 v = mat3(vec3(0.570774518, 0.130619007, 0.089066981), vec3(0.377615922, 0.842960637, 0.187404665), vec3(0.051609560, 0.026420356, 0.723528354)) * c;
	v = clamp(v, vec3(0.0), vec3(0.99));
	float toe = 4.5555556 * pow(0.18, tone_contrast); vec3 s = max(v - 0.18, vec3(0.0));
	vec3 low = pow(toe * v / (1.0 - v), vec3(1.0 / tone_contrast)); vec3 high = 0.18 + s / (tone_contrast * 0.82 * (1.0 - s / 0.82));
	v = mix(low, high, step(vec3(0.18), v));
	return max(mat3(vec3(2.114473395, -0.370504268, -0.165931398), vec3(-1.027378470, 1.552926184, -0.254715528), vec3(-0.087094925, -0.182421916, 1.420646926)) * v, vec3(0.0)) / tone_exposure;
}
