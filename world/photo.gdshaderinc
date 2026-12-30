// Photographs of real ground laid over the shaders' own colours (tools/make_photo.py, world/photo.gd).
// rgb = tone against the photo's own mean (GREY = 1), a = height 0..1; normal maps point up along -v, as photographed.
// A photo is never seen to repeat: each spot mixes two far apart pieces of it, and which two changes slowly over the ground.
const float PHOTO_GREY = 4.632;      // 1 / linear grey of 128: brings the mean tone back to 1

// k is any slow noise 0..1. Returns the two shifts and how far the second one has taken over.
void photo_pair(float k, out vec2 a, out vec2 b, out float f) { float l = k * 9.0; float i = floor(l); f = l - i; a = sin(vec2(3.0, 7.0) * i) * 1.7; b = sin(vec2(3.0, 7.0) * (i + 1.0)) * 1.7; }

// Colour and height. The higher piece wins at the seam, so blades and stones are not cut in half.
vec4 photo_a(sampler2D tex, vec2 uv, vec2 dx, vec2 dy, vec2 a, vec2 b, inout float f) {
	vec4 p = textureGrad(tex, uv + a, dx, dy); vec4 q = textureGrad(tex, uv + b, dx, dy);
	f = smoothstep(0.30, 0.70, f + 0.25 * (q.a - p.a)); vec4 c = mix(p, q, f); return vec4(c.rgb * PHOTO_GREY, c.a);
}
vec2 photo_n(sampler2D tex, vec2 uv, vec2 dx, vec2 dy, vec2 a, vec2 b, float f) { vec2 n = mix(textureGrad(tex, uv + a, dx, dy).rg, textureGrad(tex, uv + b, dx, dy).rg, f) * 2.0 - 1.0; return vec2(n.x, -n.y); }

// One copy only, for tones that are already broken up by something else.
vec3 photo_tone(sampler2D tex, vec2 uv, vec2 dx, vec2 dy) { return textureGrad(tex, uv, dx, dy).rgb * PHOTO_GREY; }
