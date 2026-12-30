shader_type spatial;
// The light that hangs in the air under a floodlight mast when it drizzles or fog lies on the apron. One upright card per mast, turned to the eye.
// Instance custom: x, z of the way the lamps point; y height of the head.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
#include "res://world/murk.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float level = 0.0;
varying vec2 q; varying flat float lean; varying flat float h; varying flat float far;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; h = INSTANCE_CUSTOM.y; vec3 f = CAMERA_POSITION_WORLD - o; float d = length(f); f.y = 0.0; f = normalize(f + vec3(1e-4, 0.0, 0.0)); vec3 r = vec3(f.z, 0.0, -f.x);
	lean = dot(r, vec3(INSTANCE_CUSTOM.x, 0.0, INSTANCE_CUSTOM.z)); q = vec2((UV.x - 0.5) * 100.0 + lean * 18.0, (0.5 - UV.y) * h * 1.5 - h * 0.25); far = exp(-g_murk.a * d * 0.8);
	VERTEX = o + r * q.x + vec3(0.0, q.y, 0.0) + f * 1.5; if (g_murk.r * level < 0.0004) VERTEX = o;
}
void fragment() {
	float r = length(q); vec2 dir = q / max(r, 0.01); vec2 ax = normalize(vec2(lean * 0.80, -0.72)); float c = dot(dir, ax);
	float cone = smoothstep(0.10, 0.80, c); float n = texture(noise, vec2(q.x / 90.0 + lean, q.y / 60.0 - TIME * 0.006)).r;
	float a = (cone * 9.0 / (r + 5.0) * (0.65 + 0.7 * n) + 26.0 / (r * r + 9.0)) * smoothstep(-h - 1.0, -h * 0.55, q.y) * smoothstep(50.0, 22.0, abs(q.x - lean * 18.0)) * smoothstep(h * 0.5, h * 0.15, q.y);
	ALBEDO = g_murk.rgb * (a * level * far * 1.5); ALPHA = 1.0;
}
