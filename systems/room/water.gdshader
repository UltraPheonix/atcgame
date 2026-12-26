shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// The thin stream from the tap: it wobbles, shines and gets thinner.
uniform float clock = 0.0;
void vertex() { float y = VERTEX.y * 60.0 + clock * 40.0; VERTEX.xz *= 1.0 + 0.12 * sin(y) + 0.08 * sin(y * 0.37 + 1.0); VERTEX.x += 0.0006 * sin(clock * 9.0 + VERTEX.y * 14.0); }
void fragment() { float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0); ALBEDO = vec3(0.80, 0.90, 0.95); ROUGHNESS = 0.05; SPECULAR = 0.7; ALPHA = 0.22 + 0.55 * f; }
