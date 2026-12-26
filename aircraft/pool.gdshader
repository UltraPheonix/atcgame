shader_type spatial;
// Soft pool of lamp light on the pavement. Instance custom: x = brightness.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec2 q; varying float k; varying vec3 col;
void vertex() { q = UV; k = INSTANCE_CUSTOM.x; col = COLOR.rgb; }
// clamped: multisampling extrapolates UV past the edge and pow() of a negative number is not a number
void fragment() { vec2 q0 = clamp(q, vec2(0.0), vec2(1.0)); float w = mix(0.12, 0.95, pow(q0.y, 0.8)); float x = abs(q0.x - 0.5) * 2.0 / w; float a = exp(-x * x * 2.6) * smoothstep(0.0, 0.10, q0.y) * pow(1.0 - q0.y, 1.6); ALBEDO = col * a * k; }
